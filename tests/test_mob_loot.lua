local function frame()
    local result = { lines = {} }
    function result:AddLine(line) self.lines[#self.lines + 1] = line end
    return result
end

return {
    ["MobLoot registra botín fresco y deduplica cadáveres reabiertos"] = function(addon)
        local db = {}
        assert(addon.MobLoot.record(db, 123, true, 50, { [25] = 2 }))
        assert(addon.MobLoot.record(db, 123, false, 0, {}))
        assert(db.mobLoot[123].n == 1 and db.mobLoot[123].coin == 50 and db.mobLoot[123].items[25] == 2)
        assert(addon.MobLoot.record(db, 123, false, 25, { [25] = 1 }))
        assert(db.mobLoot[123].n == 1 and db.mobLoot[123].coin == 75 and db.mobLoot[123].items[25] == 3)
    end,
    ["MobLoot calcula la media por saqueo e ignora objetos sin precio"] = function(addon)
        local db = {}
        addon.MobLoot.record(db, 123, true, 100, { [25] = 2, [26] = 4 })
        addon.MobLoot.record(db, 123, true, 0, { [25] = 1 })
        local average, n = addon.MobLoot.average(db, 123, function(key) return key == 25 and 50 or nil end)
        assert(average == 125 and n == 2)
    end,
    ["tooltip de unidad requiere tres saqueos y muestra vendedor y subasta reciente"] = function(addon)
        time = function() return 100000 end
        GetCoinTextureString = function(value) return tostring(value) end
        UnitGUID = function() return "Creature-0-1-2-3-123-456" end
        UnitIsPlayer = function() return false end
        InCombatLockdown = function() return false end
        GoldPilotDB = { mobLoot = { [123] = { n = 2, coin = 20, items = { [25] = 2 } } } }
        addon.Valuation.vendor = function() return { price = 100 } end
        addon.Valuation.value = function() return { ref = { price = 200 } } end
        addon.AuctionHouse.houseKey = function() return "Horde" end
        addon.Modules:enableAll()
        local short = frame()
        addon.Tooltip:addUnit(short, nil, "mouseover")
        assert(#short.lines == 0)
        GoldPilotDB.mobLoot[123].n = 3
        local result = frame()
        addon.Tooltip:addUnit(result, nil, "mouseover")
        assert(#result.lines == 2)
        assert(string.find(result.lines[1], "73", 1, true) and string.find(result.lines[1], "3", 1, true))
        assert(string.find(result.lines[2], "133", 1, true), "neto de comisión")
        addon.ItemData.auctionable = function() return false end
        local bound = frame()
        addon.Tooltip:addUnit(bound, nil, "mouseover")
        assert(#bound.lines == 1, "lo que no se puede subastar no cuenta a precio de subasta")
    end,
    ["tooltip de unidad respeta jugador, ajuste, modo seguro y combate"] = function(addon)
        time = function() return 100000 end
        UnitGUID = function() return "Creature-0-1-2-3-123-456" end
        UnitIsPlayer = function() return false end
        InCombatLockdown = function() return false end
        GoldPilotDB = { mobLoot = { [123] = { n = 3, coin = 300, items = {} } } }
        addon.AuctionHouse.houseKey = function() return "Horde" end
        addon.Modules:enableAll()
        local result = frame()
        UnitIsPlayer = function() return true end
        addon.Tooltip:addUnit(result, nil, "mouseover")
        UnitIsPlayer = function() return false end
        GoldPilotDB.settings = { mobLoot = false }
        addon.Tooltip:addUnit(result, nil, "mouseover")
        GoldPilotDB.settings = { tooltip = false }
        addon.Tooltip:addUnit(result, nil, "mouseover")
        GoldPilotDB.settings = nil
        addon.safeMode = true
        addon.Tooltip:addUnit(result, nil, "mouseover")
        addon.safeMode = false
        InCombatLockdown = function() return true end
        addon.Tooltip:addUnit(result, nil, "mouseover")
        assert(#result.lines == 0)
    end,
}
