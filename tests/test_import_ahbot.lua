local function withGlobals(values, callback)
    local old = {}
    for name, value in pairs(values) do
        old[name] = _G[name]
        _G[name] = value
    end
    local ok, err = pcall(callback)
    for name in pairs(values) do _G[name] = old[name] end
    if not ok then error(err) end
end

-- Firma estable de una tabla: sirve para comprobar que AHBotDB no cambia.
local function signature(value)
    if type(value) ~= "table" then return type(value) .. ":" .. tostring(value) end
    local keys = {}
    for key in pairs(value) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local parts = {}
    for _, key in ipairs(keys) do parts[#parts + 1] = tostring(key) .. "=" .. signature(value[key]) end
    return "{" .. table.concat(parts, ",") .. "}"
end

local function ahbotData()
    return {
        shopping = {
            [2589] = { max = 500, qty = 20, bought = 5 },
            [2770] = { max = 120, qty = 40, bought = 0 },
        },
        unsellable = { [7070] = true, [1234] = false },
        ledger = {
            stock = {
                ["Ana-Reino"] = { [2589] = { qty = 10, cost = 190 } },
                ["Beto-Reino"] = { [2770] = { qty = 4, cost = 100 } },
            },
            days = {
                ["2026-11-30"] = { bought = 2, spent = 20, sold = 2, revenue = 40, profit = 20,
                    items = { [2589] = { bought = 2, spent = 20, sold = 2, revenue = 40, profit = 20 } } },
            },
        },
    }
end

local function said(mock, text)
    for _, line in ipairs(mock.output) do
        if string.find(line, text, 1, true) then return true end
    end
    return false
end

return {
    ["importación de AHBot: solo una vez y sin tocar AHBotDB"] = function(addon, mock)
        GoldPilotDB = {}
        local source = ahbotData()
        local before = signature(source)
        local imported = addon.ImportAHBot.run(GoldPilotDB, source)
        assert(imported ~= nil and imported.shopping == 2 and imported.days == 1 and imported.unsellable == 1)
        assert(GoldPilotDB.importedAHBot == true)
        assert(signature(source) == before, "AHBotDB no se modifica")
        local after = signature(GoldPilotDB)
        assert(addon.ImportAHBot.run(GoldPilotDB, source) == nil, "la segunda vez no importa")
        assert(signature(GoldPilotDB) == after, "la segunda vez no cambia nada")
        assert(signature(source) == before, "AHBotDB sigue igual")
    end,

    ["importación de AHBot: no pisa la lista propia y suma stock, días y lista negra"] = function(addon, mock)
        GoldPilotDB = {
            shopping = {
                [2589] = { max = 900, qty = 1, bought = 0 },
                [5555] = { max = 10, qty = 2, bought = 1 },
            },
            profit = {
                stock = { ["Ana-Reino"] = { [2589] = { qty = 5, cost = 95 } } },
                days = {
                    ["2026-11-30"] = { bought = 1, spent = 10, sold = 1, revenue = 20, profit = 10,
                        cost = 10, failed = 2,
                        items = { [2589] = { bought = 1, spent = 10, sold = 1, revenue = 20, profit = 10 } } },
                },
            },
            unsellable = { [7070] = true, [9999] = true },
        }
        addon.ImportAHBot.run(GoldPilotDB, ahbotData())
        assert(GoldPilotDB.shopping[2589].max == 900 and GoldPilotDB.shopping[2589].qty == 1,
            "se queda la entrada propia")
        assert(GoldPilotDB.shopping[2770].max == 120 and GoldPilotDB.shopping[2770].qty == 40
            and GoldPilotDB.shopping[2770].bought == 0, "se copia la que falta")
        assert(GoldPilotDB.shopping[5555].qty == 2, "no se toca lo demás")
        local ana = GoldPilotDB.profit.stock["Ana-Reino"][2589]
        assert(ana.qty == 15 and ana.cost == 285, "el stock se suma al del personaje")
        local beto = GoldPilotDB.profit.stock["Beto-Reino"][2770]
        assert(beto.qty == 4 and beto.cost == 100, "el stock del personaje nuevo se copia")
        local day = GoldPilotDB.profit.days["2026-11-30"]
        assert(day.bought == 3 and day.spent == 30 and day.sold == 3 and day.revenue == 60
            and day.profit == 30, "los totales del día se suman")
        assert(day.cost == 10 and day.failed == 2, "los campos propios del día no se tocan")
        assert(day.items[2589].bought == 3 and day.items[2589].spent == 30 and day.items[2589].sold == 3
            and day.items[2589].revenue == 60 and day.items[2589].profit == 30, "los totales por objeto se suman")
        assert(GoldPilotDB.unsellable[7070] == true and GoldPilotDB.unsellable[9999] == true)
        assert(GoldPilotDB.unsellable[1234] == nil, "solo se unen los marcados")
    end,

    ["importación de AHBot: en el inicio importa y avisa, y el segundo inicio no repite"] = function(addon, mock)
        local source = ahbotData()
        local before = signature(source)
        GoldPilotDB = { settings = {} }
        withGlobals({ AHBotDB = source }, function()
            mock.fire("PLAYER_LOGIN")
        end)
        assert(GoldPilotDB.importedAHBot == true and GoldPilotDB.shopping[2589] ~= nil)
        assert(GoldPilotDB.profit.stock["Ana-Reino"][2589].qty == 10)
        assert(said(mock, string.format(addon.L.IMPORT_AHBOT_DONE, 2, 1, 1)), "aviso de importación")
        assert(signature(source) == before, "AHBotDB no se modifica")
        local shopping = GoldPilotDB.shopping[2589]
        withGlobals({ AHBotDB = source }, function()
            mock.fire("PLAYER_LOGIN")
        end)
        assert(GoldPilotDB.shopping[2589] == shopping, "no se vuelve a importar")
    end,

    ["importación de AHBot: avisa del conflicto solo si AHBot está cargado"] = function(addon, mock)
        GoldPilotDB = { settings = {} }
        local conflict = addon.L.IMPORT_AHBOT_CONFLICT
        local count = 0
        for _, line in ipairs(mock.output) do
            if string.find(line, conflict, 1, true) then count = count + 1 end
        end
        assert(count == 0)
        withGlobals({ C_AddOns = { IsAddOnLoaded = function(name) return name == "AHBot" end } }, function()
            mock.fire("PLAYER_LOGIN")
        end)
        count = 0
        for _, line in ipairs(mock.output) do
            if string.find(line, conflict, 1, true) then count = count + 1 end
        end
        assert(count == 1, "con AHBot cargado avisa: " .. count)
        withGlobals({ C_AddOns = { IsAddOnLoaded = function() return false end } }, function()
            mock.fire("PLAYER_LOGIN")
        end)
        count = 0
        for _, line in ipairs(mock.output) do
            if string.find(line, conflict, 1, true) then count = count + 1 end
        end
        assert(count == 1, "sin AHBot no avisa: " .. count)
    end,
}
