local _, addon = ...

-- Importación única de los datos de AHBot (lista de la compra, registro de ganancias y lista
-- negra) para quien venga de él. Solo se lee AHBotDB: GoldPilot no escribe nada en él.
local ImportAHBot = {}
addon.ImportAHBot = ImportAHBot

local function isTable(value)
    return type(value) == "table"
end

local function addNumber(target, key, value)
    value = tonumber(value)
    if value then target[key] = (tonumber(target[key]) or 0) + value end
end

-- Copia lo que falte y suma lo que ya exista. Devuelve lo importado (objetos de la lista,
-- días de ganancias y objetos de la lista negra) o nil si ya se había importado.
function ImportAHBot.run(db, source)
    if not isTable(db) or not isTable(source) then return nil end
    if db.importedAHBot == true then return nil end
    local imported = { shopping = 0, days = 0, unsellable = 0 }

    -- La lista de GoldPilot manda: solo se copian los objetos que aún no estén en ella.
    if isTable(source.shopping) then
        if not isTable(db.shopping) then db.shopping = {} end
        for itemID, entry in pairs(source.shopping) do
            if isTable(entry) and db.shopping[itemID] == nil then
                db.shopping[itemID] = { max = entry.max, qty = entry.qty, bought = entry.bought }
                imported.shopping = imported.shopping + 1
            end
        end
    end

    if isTable(source.unsellable) then
        if not isTable(db.unsellable) then db.unsellable = {} end
        for itemID, value in pairs(source.unsellable) do
            if value and db.unsellable[itemID] ~= true then
                db.unsellable[itemID] = true
                imported.unsellable = imported.unsellable + 1
            end
        end
    end

    if isTable(source.ledger) then
        if not isTable(db.profit) then db.profit = {} end
        local profit = db.profit
        if isTable(source.ledger.stock) then
            if not isTable(profit.stock) then profit.stock = {} end
            for character, items in pairs(source.ledger.stock) do
                if isTable(items) then
                    local list = profit.stock[character]
                    if not isTable(list) then
                        list = {}
                        profit.stock[character] = list
                    end
                    for itemID, entry in pairs(items) do
                        if isTable(entry) then
                            local target = list[itemID]
                            if not isTable(target) then
                                target = { qty = 0, cost = 0 }
                                list[itemID] = target
                            end
                            addNumber(target, "qty", entry.qty)
                            addNumber(target, "cost", entry.cost)
                        end
                    end
                end
            end
        end
        if isTable(source.ledger.days) then
            if not isTable(profit.days) then profit.days = {} end
            for key, entry in pairs(source.ledger.days) do
                if isTable(entry) then
                    imported.days = imported.days + 1
                    local target = profit.days[key]
                    if not isTable(target) then
                        target = {}
                        profit.days[key] = target
                    end
                    for _, field in ipairs({ "bought", "spent", "sold", "revenue", "profit" }) do
                        addNumber(target, field, entry[field])
                    end
                    if isTable(entry.items) then
                        if not isTable(target.items) then target.items = {} end
                        for itemID, item in pairs(entry.items) do
                            if isTable(item) then
                                local itemTarget = target.items[itemID]
                                if not isTable(itemTarget) then
                                    itemTarget = {}
                                    target.items[itemID] = itemTarget
                                end
                                for _, field in ipairs({ "bought", "spent", "sold", "revenue", "profit" }) do
                                    addNumber(itemTarget, field, item[field])
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    db.importedAHBot = true
    return imported
end

local function addonLoaded(name)
    local ok, loaded = addon.Compat.call("C_AddOns.IsAddOnLoaded", name)
    if not ok then ok, loaded = addon.Compat.call("IsAddOnLoaded", name) end
    return ok and loaded == true
end

addon.Events:subscribe("import", "PLAYER_LOGIN", function()
    local db = GoldPilotDB
    if not addon.safeMode and type(db) == "table" and type(_G.AHBotDB) == "table" and db.importedAHBot ~= true then
        local imported = ImportAHBot.run(db, _G.AHBotDB)
        if imported then
            addon.Log:info(string.format(addon.L.IMPORT_AHBOT_DONE, imported.shopping, imported.days,
                imported.unsellable))
        end
    end
    -- Las SavedVariables de un addon desactivado no se cargan: si AHBot sigue cargado, sigue activo.
    if addonLoaded("AHBot") then addon.Log:info(addon.L.IMPORT_AHBOT_CONFLICT) end
end)

return ImportAHBot
