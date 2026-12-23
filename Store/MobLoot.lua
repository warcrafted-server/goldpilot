local _, addon = ...

local MobLoot = {}
addon.MobLoot = MobLoot

MobLoot.maxMobs = 2000

local function validID(value)
    value = tonumber(value)
    if value and value > 0 and value == math.floor(value) then return value end
end

function MobLoot.record(db, mobID, fresh, coin, items)
    mobID = validID(mobID)
    if type(db) ~= "table" or not mobID then return false end
    db.mobLoot = type(db.mobLoot) == "table" and db.mobLoot or {}
    local entry = db.mobLoot[mobID]
    if type(entry) ~= "table" then
        entry = { n = 0, coin = 0, items = {} }
        db.mobLoot[mobID] = entry
    end
    entry.items = type(entry.items) == "table" and entry.items or {}
    if fresh then entry.n = (tonumber(entry.n) or 0) + 1 end
    entry.coin = (tonumber(entry.coin) or 0) + (tonumber(coin) or 0)
    for key, amount in pairs(type(items) == "table" and items or {}) do
        amount = tonumber(amount)
        if amount and amount > 0 then entry.items[key] = (tonumber(entry.items[key]) or 0) + amount end
    end
    local count = 0
    for id in pairs(db.mobLoot) do count = count + 1 end
    while count > MobLoot.maxMobs do
        local removeID, least
        for id, candidate in pairs(db.mobLoot) do
            local n = tonumber(type(candidate) == "table" and candidate.n) or 0
            if not least or n < least then removeID, least = id, n end
        end
        if removeID == nil then break end
        db.mobLoot[removeID] = nil
        count = count - 1
    end
    return true
end

function MobLoot.average(db, mobID, priceFn)
    mobID = validID(mobID)
    local entry = mobID and type(db) == "table" and type(db.mobLoot) == "table" and db.mobLoot[mobID]
    local n = type(entry) == "table" and tonumber(entry.n) or nil
    if not n or n <= 0 then return nil, 0 end
    local total = tonumber(entry.coin) or 0
    for key, amount in pairs(type(entry.items) == "table" and entry.items or {}) do
        local ok, price = pcall(priceFn or function() end, key)
        price = ok and tonumber(price) or nil
        if price and price > 0 then total = total + price * (tonumber(amount) or 0) end
    end
    return total / n, n
end

return MobLoot
