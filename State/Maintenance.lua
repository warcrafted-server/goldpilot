local _, addon = ...

local Maintenance = {}
addon.Maintenance = Maintenance

local DAY = 86400
local LINK_DAYS = 30
local VENDOR_MAX = 5000

-- Claves tal cual están guardadas en bolsas o banco (incluye variantes "id:bonus").
local function inventoryKeys(db)
    local keys = {}
    for _, char in pairs(type(db.chars) == "table" and db.chars or {}) do
        if type(char) == "table" then
            for _, field in ipairs({ "bags", "bank" }) do
                for key in pairs(type(char[field]) == "table" and char[field] or {}) do
                    keys[key] = true
                end
            end
        end
    end
    return keys
end

local function addItemID(set, key)
    local itemID = addon.ItemKey.itemID(key)
    if itemID then set[itemID] = true end
end

-- Objetos que el addon sigue usando en algún sitio; los precios guardados de los demás
-- son los primeros que se descartan.
local function referencedIDs(db, skipLinks)
    local set = {}
    local function addKeys(list)
        if type(list) == "table" then
            for key in pairs(list) do addItemID(set, key) end
        end
    end
    for _, char in pairs(type(db.chars) == "table" and db.chars or {}) do
        if type(char) == "table" then
            addKeys(char.bags)
            addKeys(char.bank)
            addKeys(char.equipped)
        end
    end
    addKeys(db.watch)
    addKeys(db.reserved)
    addKeys(db.shopping)
    addKeys(db.vendorOK)
    addKeys(db.unsellable)
    if not skipLinks then addKeys(db.links) end
    for _, house in pairs(type(db.deals) == "table" and db.deals or {}) do
        if type(house) == "table" then addKeys(house.items) end
    end
    for _, house in pairs(type(db.prices) == "table" and db.prices or {}) do
        addKeys(house)
    end
    local stock = type(db.profit) == "table" and db.profit.stock or nil
    for _, list in pairs(type(stock) == "table" and stock or {}) do addKeys(list) end
    return set
end

local function countEntries(list)
    local count = 0
    for _ in pairs(list) do count = count + 1 end
    return count
end

local function sortKeys(list)
    table.sort(list, function(a, b) return tostring(a) < tostring(b) end)
end

-- Enlaces de equipo vistos: se conservan si se han visto en los últimos 30 días, si el
-- objeto sigue en el inventario de algún personaje o si el addon aún lo usa (stock,
-- gangas o lista de la compra).
function Maintenance.pruneLinks(db, now)
    local links = type(db.links) == "table" and db.links or nil
    now = tonumber(now)
    if not links or not now then return 0 end
    local seen = type(db.linkSeen) == "table" and db.linkSeen or {}
    local kept = inventoryKeys(db)
    local referenced = referencedIDs(db, true)
    local limit = now - LINK_DAYS * DAY
    local dropped = 0
    for key in pairs(links) do
        local stamp = tonumber(seen[key])
        if not stamp then
            -- Enlaces guardados antes de existir linkSeen: se dan por vistos ahora para
            -- no borrarlos en la primera poda.
            seen[key] = now
        elseif stamp < limit then
            local itemID = addon.ItemKey.itemID(key)
            if not kept[key] and not (itemID and referenced[itemID]) then
                links[key] = nil
                seen[key] = nil
                dropped = dropped + 1
            end
        end
    end
    for key in pairs(seen) do
        if links[key] == nil then seen[key] = nil end
    end
    if next(seen) == nil then db.linkSeen = nil else db.linkSeen = seen end
    if next(links) == nil then db.links = nil end
    return dropped
end

-- Precios de vendedor: como máximo VENDOR_MAX; si sobran, se quitan primero los objetos
-- que no aparecen en ningún otro sitio y, después, los que no están en el inventario.
function Maintenance.pruneVendorPrices(db)
    local prices = type(db.vendorPrices) == "table" and db.vendorPrices or nil
    if not prices then return 0 end
    local excess = countEntries(prices) - VENDOR_MAX
    if excess <= 0 then return 0 end
    local referenced = referencedIDs(db)
    local inventory = {}
    for key in pairs(inventoryKeys(db)) do addItemID(inventory, key) end
    local spare, rest = {}, {}
    for key in pairs(prices) do
        local itemID = addon.ItemKey.itemID(key)
        if itemID and referenced[itemID] then rest[#rest + 1] = key else spare[#spare + 1] = key end
    end
    sortKeys(spare)
    sortKeys(rest)
    local dropped = 0
    local function drop(list)
        for index = 1, #list do
            if excess <= 0 then return end
            prices[list[index]] = nil
            excess = excess - 1
            dropped = dropped + 1
        end
    end
    drop(spare)
    if excess > 0 then
        local outside, inside = {}, {}
        for _, key in ipairs(rest) do
            local itemID = addon.ItemKey.itemID(key)
            if itemID and inventory[itemID] then inside[#inside + 1] = key else outside[#outside + 1] = key end
        end
        sortKeys(outside)
        sortKeys(inside)
        drop(outside)
        drop(inside)
    end
    return dropped
end

function Maintenance.prune(db, now)
    if type(db) ~= "table" then return end
    Maintenance.pruneLinks(db, now)
    Maintenance.pruneVendorPrices(db)
end

local function schedule(delay)
    addon.Compat.call("C_Timer.After", delay, function()
        if addon.safeMode then return end
        local combatOK, combat = addon.Compat.call("InCombatLockdown")
        if combatOK and combat then schedule(30); return end
        local ok, current = addon.Compat.call("time")
        if ok and tonumber(current) then
            current = tonumber(current)
            addon.Prices.prune(GoldPilotDB or {}, current)
            addon.Visits.prune(GoldPilotDB or {}, current)
            Maintenance.prune(GoldPilotDB or {}, current)
        end
    end)
end

addon.Modules:register("maintenance", {
    onEnable = function()
        -- Los módulos se activan dentro de PLAYER_LOGIN, así que ese evento llegaría tarde; el siguiente se
        -- repite en cada pantalla de carga y basta con el primero.
        local done = false
        addon.Events:subscribe("maintenance", "PLAYER_ENTERING_WORLD", function()
            if done then return end
            done = true
            schedule(10)
        end)
    end,
})
