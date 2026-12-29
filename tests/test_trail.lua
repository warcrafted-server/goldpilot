local function close(a, b, epsilon)
    return math.abs(a - b) <= (epsilon or 1e-6)
end

return {
    ["Trail codifica celdas, rellena saltos cortos y descarta mapas corruptos"] = function(addon)
        local db = {}
        assert(addon.Trail.cell(0, 0) == 0)
        local col, row = addon.Trail.cell(1, 1)
        assert(col == 99 and row == 99)
        assert(addon.Trail.cell(-0.1, 0.5) == nil)
        assert(addon.Trail.cell("x", 0.5) == nil)
        assert(addon.Trail.mark(db, 1, 0, 0) == 1)
        assert(#db.trail[1] == 2500 and db.trail[1]:match("^[0-9a-f]+$"))
        local original = db.trail[1]
        assert(addon.Trail.mark(db, 1, 0, 0) == 0 and db.trail[1] == original)
        assert(addon.Trail.mark(db, 1, 0.05, 0, 0, 0) == 5)
        local walked = addon.Trail.walked(db, 1)
        for index = 0, 5 do assert(walked[index]) end
        assert(addon.Trail.mark(db, 1, 0.25, 0, 0.05, 0) == 1)
        walked = addon.Trail.walked(db, 1)
        assert(walked[25] and not walked[10] and not walked[24])
        db.trail[2] = string.rep("g", 2500)
        assert(addon.Trail.walked(db, 2) == nil)
        assert(addon.Trail.mark(db, 2, 0.99, 0.99) == 1)
        assert(#db.trail[2] == 2500 and db.trail[2]:match("^[0-9a-f]+$"))
        assert(addon.Trail.mark(db, 0, 0.5, 0.5) == 0)
    end,
    ["TrailRecorder solo marca durante sesión o ruta y olvida muestras descartadas"] = function(addon, mock)
        local oldTaxi, oldDead = _G.UnitOnTaxi, _G.UnitIsDeadOrGhost
        local oldMap, oldChar, oldDB = _G.C_Map, _G.GoldPilotCharDB, _G.GoldPilotDB
        local ok, err = pcall(function()
            _G.UnitOnTaxi = function() return false end
            _G.UnitIsDeadOrGhost = function() return false end
            _G.C_Map = {
                GetBestMapForUnit = function() return 7 end,
                GetPlayerMapPosition = function()
                    return { x = mock.mapX, y = mock.mapY }
                end,
            }
            _G.GoldPilotDB, _G.GoldPilotCharDB = {}, {}
            addon.TrailRecorder.previous = nil
            addon.TrailRecorder:sample()
            assert(addon.Trail.walked(GoldPilotDB, 7) == nil)
            GoldPilotCharDB.session = { last = time() }
            assert(addon.TrailRecorder:sample())
            mock.mapX = 0.53
            assert(addon.TrailRecorder:sample())
            local walked = addon.Trail.walked(GoldPilotDB, 7)
            assert(walked[5050] and walked[5051] and walked[5052] and walked[5053])
            UnitOnTaxi = function() return true end
            mock.mapX = 0.8
            assert(not addon.TrailRecorder:sample())
            UnitOnTaxi = function() return false end
            assert(addon.TrailRecorder:sample())
            local afterTaxi = addon.Trail.walked(GoldPilotDB, 7)
            assert(afterTaxi[5080] and not afterTaxi[5060])
            UnitIsDeadOrGhost = function() return true end
            assert(not addon.TrailRecorder:sample())
            UnitIsDeadOrGhost = function() return false end
            addon.Settings.set("trail", false)
            assert(not addon.TrailRecorder:sample())
            addon.Settings.set("trail", true)
            GoldPilotCharDB.session = nil
            addon.RouteFollow.plan = { mapID = 7 }
            assert(addon.TrailRecorder:sample())
        end)
        addon.TrailRecorder.previous = nil
        _G.UnitOnTaxi, _G.UnitIsDeadOrGhost = oldTaxi, oldDead
        _G.C_Map, _G.GoldPilotCharDB, _G.GoldPilotDB = oldMap, oldChar, oldDB
        assert(ok, err)
    end,
    ["TrailRecorder solo tiene temporizador mientras hay algo que registrar"] = function(addon, mock)
        local oldTime, oldDB, oldChar = _G.time, GoldPilotDB, GoldPilotCharDB
        local ok, err = pcall(function()
            local clock = 1000
            _G.time = function() return clock end
            GoldPilotDB, GoldPilotCharDB = {}, {}
            local recorder = addon.TrailRecorder
            assert(not recorder:wake() and #mock.timers == 0)
            GoldPilotCharDB.session = { last = clock }
            assert(recorder:wake() and #mock.timers == 1)
            assert(not recorder:wake() and #mock.timers == 1)
            mock.flushTimers()
            assert(#mock.timers == 1)
            clock = clock + addon.Sessions.defaults.idle + 1
            mock.flushTimers()
            assert(#mock.timers == 0)
            GoldPilotDB.settings = { trail = false }
            GoldPilotCharDB.session = { last = clock }
            assert(not recorder:wake() and #mock.timers == 0)
        end)
        _G.time, GoldPilotDB, GoldPilotCharDB = oldTime, oldDB, oldChar
        if not ok then error(err) end
    end,
    ["TrailPath sigue terreno recorrido, calcula distancias y es determinista"] = function(addon)
        local stops = { { x = 0.20, y = 0.50 }, { x = 0.40, y = 0.50 } }
        local direct = addon.TrailPath.legs(stops, nil, { width = 4000 })
        assert(#direct == 2 and #direct[1].segments == 1)
        assert(close(direct[1].yards, 800) and close(direct[1].unknownYards, 800))
        assert(direct[1].unknown)
        local walked = {}
        for col = 20, 40 do walked[40 * 100 + col] = true end
        for row = 40, 60 do walked[row * 100 + 20] = true; walked[row * 100 + 40] = true end
        for col = 20, 40 do walked[60 * 100 + col] = true end
        local legs = addon.TrailPath.legs(stops, walked, { width = 4000, height = 4000 })
        local again = addon.TrailPath.legs(stops, walked, { width = 4000, height = 4000 })
        assert(#legs[1].segments > 1 and legs[1].yards == again[1].yards)
        assert(legs[1].yards > 800 and legs[1].unknownYards < legs[1].yards)
        assert(legs[1].segments[1].x1 == again[1].segments[1].x1)
        assert(#addon.TrailPath.legs({ stops[1] }, walked) == 0)
        local same = addon.TrailPath.legs({ { x = 0.205, y = 0.505 }, { x = 0.209, y = 0.509 } }, walked,
            { width = 1000, height = 1000 })
        assert(#same[1].segments == 1 and close(same[1].segments[1].x2, 0.209))
    end,
    ["TrailPath calcula veinticuatro tramos repartidos por el mapa en menos de tres segundos"] = function(addon)
        local stops = {}
        for index = 0, 23 do
            stops[#stops + 1] = { x = ((index * 37) % 97 + 1) / 100,
                y = ((index * 61) % 97 + 1) / 100 }
        end
        local start = os.clock()
        local legs = addon.TrailPath.legs(stops, {})
        assert(#legs == 24 and os.clock() - start < 3)
    end,
}
