local _, addon = ...

-- Lista de la compra: objetos con un precio máximo por unidad y las unidades que se quieren.
-- Usa los mismos datos que las gangas (escaneo completo, vigilancia y búsqueda en vivo):
-- una oferta es lo que se vende a ese precio o menos, hasta las unidades que faltan.
-- Se guarda en GoldPilotDB.shopping[itemID] = { max = cobres por unidad, qty = unidades que
-- faltan, bought = unidades compradas }, para toda la cuenta.
local Shopping = {
    MAX_BUY = 200,  -- unidades por clic, como en las gangas
    items = {},     -- [itemID] = { below = { precio, unidades, ... } (≤ max), min, max }
    version = 0,
}
addon.Shopping = Shopping

local function validID(itemID)
    itemID = tonumber(itemID)
    if not itemID or itemID < 1 or itemID ~= math.floor(itemID) then return nil end
    return itemID
end

local function entries()
    if type(GoldPilotDB) ~= "table" then return {} end
    if type(GoldPilotDB.shopping) ~= "table" then GoldPilotDB.shopping = {} end
    return GoldPilotDB.shopping
end

local function changed(itemID, isNew)
    Shopping.version = Shopping.version + 1
    addon.Events:send("GOLDPILOT_SHOPPING_CHANGED", itemID, isNew)
end

function Shopping.get(itemID)
    itemID = validID(itemID)
    return itemID and entries()[itemID] or nil
end

-- Precio máximo por unidad si aún se quieren unidades; nil si no está en la lista o ya está completo.
function Shopping.limit(itemID)
    local entry = Shopping.get(itemID)
    if entry and (tonumber(entry.qty) or 0) > 0 then return tonumber(entry.max) end
    return nil
end

function Shopping.wants(itemID)
    return Shopping.limit(itemID) ~= nil
end

-- Precio máximo más alto de la lista (la vigilancia no corta la ronda por debajo de él).
function Shopping.highest()
    local highest = 0
    for itemID in pairs(entries()) do
        local limit = Shopping.limit(itemID)
        if limit and limit > highest then highest = limit end
    end
    return highest
end

-- Recalcula las ofertas de un objeto con los anuncios que hay en memoria.
function Shopping.evaluate(itemID)
    itemID = validID(itemID)
    if not itemID then return nil end
    local previous = Shopping.items[itemID]
    local limit = Shopping.limit(itemID)
    local list = limit and addon.Scanner.house().byItem[itemID]
    local below = {}
    if list then
        for i = 1, #list - 1, 2 do
            local price, units = tonumber(list[i]), tonumber(list[i + 1])
            if price and units and price > 0 and units > 0 and price <= limit then
                below[#below + 1] = { price, units }
            end
        end
    end
    if #below == 0 then
        if previous then
            Shopping.items[itemID] = nil
            changed(itemID, false)
        end
        return nil
    end
    table.sort(below, function(a, b) return a[1] < b[1] end)
    local flat = {}
    for _, entry in ipairs(below) do
        flat[#flat + 1] = entry[1]
        flat[#flat + 1] = entry[2]
    end
    local record = { itemID = itemID, below = flat, min = flat[1], max = limit }
    Shopping.items[itemID] = record
    changed(itemID, previous == nil)
    return record
end

function Shopping.evaluateAll()
    for itemID in pairs(entries()) do Shopping.evaluate(itemID) end
end

-- Añade o cambia un objeto. Devuelve false si los datos no son válidos.
function Shopping.set(itemID, max, qty)
    itemID, max, qty = validID(itemID), tonumber(max), tonumber(qty)
    if not itemID or not max or max < 1 or not qty or qty < 1 then return false end
    local list = entries()
    local old = list[itemID]
    list[itemID] = { max = math.floor(max), qty = math.floor(qty), bought = old and tonumber(old.bought) or 0 }
    Shopping.evaluate(itemID)
    changed(itemID, old == nil)
    if addon.Scanner.isOpen then addon.Scanner:urgent(itemID) end
    return true
end

function Shopping.remove(itemID)
    itemID = validID(itemID)
    if not itemID or not entries()[itemID] then return end
    entries()[itemID] = nil
    Shopping.items[itemID] = nil
    -- Sus anuncios solo seguían en memoria por la lista: si no es ganga, fuera.
    if not addon.Deals.items[itemID] then addon.Scanner.house().byItem[itemID] = nil end
    changed(itemID, false)
end

-- Tras una compra de GoldPilot: descuenta las unidades que faltan.
function Shopping.bought(itemID, qty)
    local entry = Shopping.get(itemID)
    qty = tonumber(qty) or 0
    if not entry or qty <= 0 then return end
    entry.qty = math.max(0, (tonumber(entry.qty) or 0) - qty)
    entry.bought = (tonumber(entry.bought) or 0) + qty
    Shopping.evaluate(itemID)
    changed(itemID, false)
end

-- Lo que compraría un clic: commodities, las unidades más baratas hasta las que faltan,
-- MAX_BUY y el oro; equipo, el anuncio más barato entero si no pasa de las que faltan
-- (la ficha de Blizzard compra el anuncio completo).
function Shopping.buyable(record, wanted, money, isCommodity)
    local below = record.below
    if isCommodity == false then
        local price, units = below[1], below[2]
        if units > wanted or (money and price * units > money) then return 0, 0 end
        return units, price * units
    end
    local maxQty = math.min(wanted, Shopping.MAX_BUY)
    local qty, cost = 0, 0
    for i = 1, #below - 1, 2 do
        local price, units = below[i], below[i + 1]
        local take = math.min(units, maxQty - qty)
        if money then take = math.min(take, math.floor((money - cost) / price)) end
        if take <= 0 then break end
        qty, cost = qty + take, cost + take * price
        if qty >= maxQty then break end
    end
    return qty, cost
end

local function totalUnits(record)
    local total = 0
    for i = 2, #record.below, 2 do total = total + record.below[i] end
    return total
end

-- Todas las entradas de la lista para la pantalla: primero las que tienen oferta comprable.
-- Cada fila lleva kind = "shopping" y los campos que usa la compra (itemID, name,
-- isCommodity, min, max, buyQty, buyCost).
function Shopping.list()
    local money
    if addon.Settings.get("affordable") ~= false then
        local ok, value = addon.Compat.call("GetMoney")
        money = ok and tonumber(value) or nil
    end
    local list = {}
    for itemID, entry in pairs(entries()) do
        local meta = addon.Vendor.meta(itemID)
        if not addon.Vendor.info[itemID] then addon.Vendor.request(itemID) end
        local wanted = tonumber(entry.qty) or 0
        local record = Shopping.items[itemID]
        local isCommodity = addon.Vendor.isCommodity(itemID)
        local qty, cost = 0, 0
        if record and wanted > 0 then qty, cost = Shopping.buyable(record, wanted, money, isCommodity) end
        list[#list + 1] = {
            kind = "shopping", itemID = itemID, name = meta.name, icon = meta.icon, quality = meta.quality,
            isCommodity = isCommodity, max = tonumber(entry.max), wanted = wanted,
            bought = tonumber(entry.bought) or 0, min = record and record.min,
            offerQty = record and totalUnits(record) or 0,
            buyQty = qty, buyCost = cost,
        }
    end
    table.sort(list, function(a, b)
        if (a.buyQty > 0) ~= (b.buyQty > 0) then return a.buyQty > 0 end
        return (a.name or "") < (b.name or "")
    end)
    return list
end

addon.Modules:register("shopping", {
    onEnable = function()
        -- Tras un escaneo, antes de que el análisis de gangas suelte lo que no es ganga.
        addon.Events:subscribe("shopping", "GOLDPILOT_SCAN_DONE", Shopping.evaluateAll)
        addon.Events:subscribe("shopping", "GOLDPILOT_ITEM_KIND", function(itemID)
            if Shopping.get(itemID) then changed(tonumber(itemID), false) end
        end)
    end,
})

return Shopping
