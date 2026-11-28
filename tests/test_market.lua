local function withMarket(value, callback)
    local old = GoldPilotMarket
    GoldPilotMarket = value
    local ok, err = pcall(callback)
    GoldPilotMarket = old
    if not ok then error(err) end
end

return {
    ["market lee itemID numerico, cadena numerica y variante exacta"] = function(addon)
        withMarket({ format = 1, generated = 900, houses = { Alliance = { t = 800, items = {
            [42] = "2:10:5:4:3.5:9", ["42:1-2"] = "3:12:7:5:2.0:8",
        } } } }, function()
            assert(addon.Market.get("Alliance", 42).p50 == 10)
            assert(addon.Market.get("Alliance", "42").qty == 5)
            assert(addon.Market.get("Alliance", "42:1-2").p50 == 12)
            assert(addon.Market.get("Alliance", "42:1") == nil)
        end)
    end,
    ["market rechaza formato, casa y cadenas invalidas"] = function(addon)
        withMarket({ format = 2, houses = {} }, function() assert(addon.Market.get("Alliance", 1) == nil) end)
        withMarket({ format = 1, houses = { Alliance = { items = { [1] = "1:2:3:4:5:6" } } } }, function()
            assert(addon.Market.get("Alliance", 1) == nil)
        end)
        withMarket({ format = 1, houses = { Alliance = { t = 10, items = { [1] = "bad" } } } }, function()
            assert(addon.Market.get("Alliance", 1) == nil)
        end)
    end,
    ["market house da la hora sin contar objetos y rechaza datos no validos"] = function(addon)
        withMarket({ format = 1, houses = { Alliance = { t = 7, items = { [1] = "1:2:3:4:5:6" } } } }, function()
            local house = addon.Market.house("Alliance")
            assert(house.t == 7 and house.items[1] and addon.Market.house("Horde") == nil)
            GoldPilotMarket.format = 2
            assert(addon.Market.house("Alliance") == nil)
        end)
        withMarket(nil, function() assert(addon.Market.house("Alliance") == nil) end)
    end,
    ["market filtra fotos caducadas y conserva fotos recientes"] = function(addon)
        local oldMarket, oldTime = _G.GoldPilotMarket, _G.time
        local ok, err = pcall(function()
            local now = 4000000
            _G.time = function() return now end
            _G.GoldPilotMarket = { format = 1, houses = { Alliance = { t = now - addon.Market.maxAge - 1,
                items = { [42] = "1:10:5:4:3.5:9" } } } }
            assert(addon.Market.house("Alliance") == nil)
            assert(addon.Market.get("Alliance", 42) == nil)
            _G.GoldPilotMarket.houses.Alliance.t = now - 29 * 86400
            assert(addon.Market.house("Alliance") ~= nil)
            assert(addon.Market.get("Alliance", 42) ~= nil)
            _G.time = nil
            assert(addon.Market.house("Alliance") ~= nil)
            _G.time = function() error("time unavailable") end
            assert(addon.Market.house("Alliance") ~= nil)
        end)
        _G.GoldPilotMarket, _G.time = oldMarket, oldTime
        if not ok then error(err) end
    end,
    ["market respeta appPrices y status informa aunque este apagado"] = function(addon)
        GoldPilotDB = { settings = { appPrices = false } }
        withMarket({ format = 1, generated = 1, houses = { Alliance = { t = 2, items = { [1] = "1:2:3:4:5:6" } } } }, function()
            assert(addon.Market.get("Alliance", 1) == nil)
            local status = addon.Market.status()
            assert(status.loaded and status.valid and status.houses.Alliance.items == 1)
        end)
        GoldPilotDB = nil
    end,
    ["market valuation respeta prioridad y caducidad"] = function(addon)
        local db = { prices = { Alliance = { [42] = "700:1:20:3||" } } }
        withMarket({ format = 1, houses = { Alliance = { t = 190000, items = { [42] = "1:10:5:4:3.5:9" } } } }, function()
            local ref = addon.Valuation.reference(db, "Alliance", 42, 1000)
            assert(ref.src == "OBS" and ref.price == 20)
            ref = addon.Valuation.reference(db, "Alliance", 42, 200000)
            assert(ref.src == "market" and ref.price == 10)
            GoldPilotMarket.houses.Alliance.t = 1
            assert(addon.Valuation.reference({}, "Alliance", 42, 200000) == nil)
        end)
    end,
    ["market requiere minListed en sesiones"] = function(addon)
        withMarket({ format = 1, houses = { Alliance = { t = 100, items = { [42] = "1:100:2:4:1:2" } } } }, function()
            local _, kind = addon.Sessions.unit({}, "Alliance", 42, 100)
            assert(kind == "vendor" or kind == "none")
            GoldPilotMarket.houses.Alliance.items[42] = "1:100:3:4:1:2"
            local unit, listedKind = addon.Sessions.unit({}, "Alliance", 42, 100)
            assert(listedKind == "auction" and unit > 0)
        end)
    end,
    ["diag muestra estado de market con y sin datos"] = function(addon, mock)
        withMarket(nil, function()
            SlashCmdList.GOLDPILOT("diag")
            local missing = false
            for _, line in ipairs(mock.output) do if string.find(line, addon.L.DIAG_MARKET_MISSING, 1, true) then missing = true end end
            assert(missing and GoldPilotDB.diag.market.loaded == false)
        end)
        withMarket({ format = 1, houses = { Horde = { t = 1, items = { [5] = "1:2:3:4:5:6" } } } }, function()
            SlashCmdList.GOLDPILOT("diag")
            assert(GoldPilotDB.diag.market.valid and GoldPilotDB.diag.market.houses.Horde.items == 1)
            local houseLine = false
            for _, line in ipairs(mock.output) do
                if string.find(line, "Datos de mercado de Horde:", 1, true) or string.find(line, "Horde market data:", 1, true) then
                    houseLine = line
                    break
                end
            end
            assert(houseLine and not string.find(houseLine, "hace hace", 1, true) and not string.find(houseLine, " old", 1, true))
        end)
    end,
}
