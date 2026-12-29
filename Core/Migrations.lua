local _, addon = ...

addon.Migrations = { steps = { [1] = function() end } }

addon.Migrations.steps[2] = function(db)
    local function mergeSections(sectionName, timestamp)
        local section = db[sectionName]
        if type(section) ~= "table" then return end
        local keys = {}
        for key in pairs(section) do
            local prefix = type(key) == "string" and string.match(key, "^(.-)%-[^%-]+$")
            if prefix then
                keys[#keys + 1] = key
            end
        end
        for _, key in ipairs(keys) do
            local value = section[key]
            local prefix = string.match(key, "^(.-)%-[^%-]+$")
            if prefix then
                if section[prefix] == nil then
                    section[prefix] = value
                else
                    local target = section[prefix]
                    if sectionName == "prices" and type(value) == "table" and type(target) == "table" then
                        for itemID, observation in pairs(value) do
                            local existing = target[itemID]
                            if type(observation) == "table" and (type(existing) ~= "table" or (tonumber(observation.last and observation.last.t) or 0) > (tonumber(existing.last and existing.last.t) or 0)) then
                                target[itemID] = observation
                            end
                        end
                    elseif type(value) == "table" and type(target) == "table" and (tonumber(value[timestamp]) or 0) > (tonumber(target[timestamp]) or 0) then
                        section[prefix] = value
                    end
                end
                section[key] = nil
            end
        end
    end
    mergeSections("prices", "last")
    mergeSections("houses", "lastSeen")
    mergeSections("chars", "seen")
end

addon.Migrations.steps[3] = function(db)
    local result = {}
    for houseKey, house in pairs(db.prices or {}) do
        local converted = {}
        for itemKey, value in pairs(house) do
            local itemID = addon.ItemKey.itemID(itemKey)
            if not (itemID and addon.ItemKey.isGear(itemID)) then
                local last, daily, weekly
                if type(value) == "table" then
                    last, daily, weekly = value.last, value.d or "", value.w or ""
                elseif type(value) == "string" then
                    local parts = { string.match(value, "^([^|]*)|([^|]*)|([^|]*)$") }
                    if #parts == 3 then
                        local t, min, p50, qty = string.match(parts[1], "^([^:]+):([^:]+):([^:]+):([^:]+)$")
                        if t then last, daily, weekly = { t = tonumber(t), min = tonumber(min), p50 = tonumber(p50), qty = tonumber(qty) }, parts[2], parts[3] end
                    end
                end
                if last and tonumber(last.t) and tonumber(last.min) and tonumber(last.p50) and tonumber(last.qty) then
                    converted[itemKey] = string.format("%.0f:%.0f:%.0f:%.0f|%s|%s", last.t,
                        math.max(1, math.floor(last.min)), math.max(1, math.floor(last.p50)),
                        math.max(1, math.floor(last.qty)), daily, weekly)
                end
            end
        end
        result[houseKey] = converted
    end
    db.prices = result
end

-- Lo ya vendido al mercader prueba que el servidor lo compra; de paso se borran los ajustes
-- de las gangas de reventa, que ya no existen.
addon.Migrations.steps[4] = function(db)
    if type(db.vendorOK) ~= "table" then db.vendorOK = {} end
    for _, entries in pairs(type(db.ledger) == "table" and db.ledger or {}) do
        if type(entries) == "table" then
            for _, entry in ipairs(entries) do
                if type(entry) == "table" and entry.kind == "sell" and entry.venue == "vendor" then
                    local itemID = tonumber(entry.itemID) or addon.Ledger.itemID(db, entry.name)
                    if itemID then db.vendorOK[itemID] = true end
                end
            end
        end
    end
    if type(db.settings) == "table" then
        db.settings.deals = nil
        db.settings.dealsSmall = nil
        if db.settings.affordable == nil then db.settings.affordable = db.settings.dealsAffordable end
        db.settings.dealsAffordable = nil
    end
end

-- La «Mi lista» antigua guardaba solo el precio máximo: pasa a la lista de la compra con
-- cantidad por defecto y sin compras; lo que no tiene un máximo válido no sirve.
addon.Migrations.steps[5] = function(db)
    if type(db.shopping) ~= "table" then return end
    for key, entry in pairs(db.shopping) do
        local max = type(entry) == "table" and tonumber(entry.max) or nil
        if not max or max < 1 then
            db.shopping[key] = nil
        elseif not tonumber(entry.qty) then
            db.shopping[key] = { max = math.floor(max), qty = 200, bought = 0 }
        end
    end
end

-- La lista de probados del paso 4 salía del libro antiguo, que anotaba como vendido lo que el
-- mercader rechazaba (el polvo cegador quedó como probado). Se vacía: cada objeto vuelve a
-- probarse con su primera venta real.
addon.Migrations.steps[6] = function(db)
    db.vendorOK = {}
end

-- Copia profunda con memoria de tablas ya copiadas: si una migración muta una subtabla antes
-- de fallar, db.backup debe conservar lo anterior, y las referencias circulares no deben colgar.
local function snapshot(value, seen)
    local copy = {}
    seen[value] = copy
    for key, item in pairs(value) do
        if type(item) == "table" then
            copy[key] = seen[item] or snapshot(item, seen)
        else
            copy[key] = item
        end
    end
    return copy
end

function addon.Migrations:run(db)
    local schema = tonumber(db.schema) or 0
    while schema < #self.steps do
        local step = self.steps[schema + 1]
        if type(step) ~= "function" then return false end
        local backup, seen = {}, {}
        for key, value in pairs(db) do
            if key ~= "backup" then
                if type(value) == "table" then
                    backup[key] = seen[value] or snapshot(value, seen)
                else
                    backup[key] = value
                end
            end
        end
        local ok, err = pcall(step, db)
        if not ok then
            db.backup = backup
            addon.safeMode = true
            addon.Log:error("Falló la migración " .. (schema + 1) .. ": " .. tostring(err))
            return false
        end
        schema = schema + 1
        db.schema = schema
    end
    return true
end
