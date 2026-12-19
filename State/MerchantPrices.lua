local _, addon = ...

-- Lo que COBRA un vendedor por sus objetos (hilo, tintes, planos…). El juego solo da lo que
-- paga el vendedor (sellPrice), así que el precio de compra se aprende al abrir cada vendedor
-- y se guarda en GoldPilotDB.vendorBuy[itemID] = { p = cobres por unidad, t = fecha, u = true
-- si el stock es ilimitado }. Engine/Crafting lo usa para valorar los reactivos de vendedor.
local MerchantPrices = {}
addon.MerchantPrices = MerchantPrices

local MAX_ITEMS = 4000 -- tope de objetos guardados; al pasarlo se olvidan los más antiguos

local function inCombat()
    local ok, value = addon.Compat.call("InCombatLockdown")
    return ok and value == true
end

local function now()
    local ok, value = addon.Compat.call("time")
    return ok and tonumber(value) or 0
end

-- { name, price, quantity, numAvailable, purchasable, extendedCost } de la fila i, con la API
-- nueva (tabla) o la clásica (valores sueltos).
local function readRow(index)
    local ok, info = addon.Compat.call("C_MerchantFrame.GetItemInfo", index)
    if ok and type(info) == "table" and tonumber(info.price) then
        return { price = tonumber(info.price), quantity = tonumber(info.stackCount),
            available = tonumber(info.numAvailable), purchasable = info.isPurchasable ~= false,
            extended = info.hasExtendedCost == true }
    end
    local values = { addon.Compat.call("GetMerchantItemInfo", index) }
    if values[1] ~= true then return nil end
    -- ok, name, texture, price, quantity, numAvailable, isPurchasable, isUsable, extendedCost
    return { price = tonumber(values[4]), quantity = tonumber(values[5]), available = tonumber(values[6]),
        purchasable = values[7] ~= false, extended = values[9] == true }
end

local function itemIDOf(index)
    local ok, link = addon.Compat.call("GetMerchantItemLink", index)
    if ok and type(link) == "string" then
        local id = tonumber(string.match(link, "item:(%d+)"))
        if id then return id end
    end
    local good, id = addon.Compat.call("GetMerchantItemID", index)
    if good and tonumber(id) then return tonumber(id) end
end

local function prune(book)
    local count = 0
    for _ in pairs(book) do count = count + 1 end
    if count <= MAX_ITEMS then return end
    local ordered = {}
    for itemID, entry in pairs(book) do ordered[#ordered + 1] = { itemID, tonumber(entry.t) or 0 } end
    table.sort(ordered, function(a, b) return a[2] < b[2] end)
    for i = 1, count - MAX_ITEMS do book[ordered[i][1]] = nil end
end

-- Anota los precios del vendedor abierto; devuelve cuántos objetos ha anotado.
function MerchantPrices.capture()
    if inCombat() then return 0 end
    local ok, total = addon.Compat.call("GetMerchantNumItems")
    total = ok and tonumber(total) or 0
    if total <= 0 then return 0 end
    GoldPilotDB = GoldPilotDB or {}
    if type(GoldPilotDB.vendorBuy) ~= "table" then GoldPilotDB.vendorBuy = {} end
    local book, stamp, noted = GoldPilotDB.vendorBuy, now(), 0
    for index = 1, total do
        local row = readRow(index)
        local itemID = row and row.price and row.price > 0 and row.purchasable and not row.extended and itemIDOf(index)
        if itemID then
            local quantity = math.max(1, row.quantity or 1)
            book[itemID] = { p = math.max(1, math.ceil(row.price / quantity)), t = stamp,
                u = (row.available == nil or row.available < 0) or nil }
            noted = noted + 1
        end
    end
    prune(book)
    if noted > 0 then addon.Events:send("GOLDPILOT_VENDOR_PRICES", noted) end
    return noted
end

-- Precio por unidad al que el vendedor vende el objeto, y si su stock es ilimitado; nil si no se
-- conoce. Un objeto de stock limitado puede no estar disponible: quien lo usa debe tenerlo en cuenta.
function MerchantPrices.price(itemID)
    local entry = type(GoldPilotDB) == "table" and type(GoldPilotDB.vendorBuy) == "table"
        and GoldPilotDB.vendorBuy[tonumber(itemID)]
    if type(entry) ~= "table" or not tonumber(entry.p) then return nil end
    return tonumber(entry.p), entry.u == true, tonumber(entry.t)
end

-- Al abrir el vendedor se avisa en el chat de lo anotado, para saber que funciona.
local function captureAndSay()
    if inCombat() then return end
    local noted = MerchantPrices.capture()
    if noted > 0 then
        addon.Log:info(string.format(addon.L.MERCHANT_PRICES_NOTED, noted))
    else
        addon.Log:info(addon.L.MERCHANT_PRICES_NONE)
    end
end

addon.Modules:register("merchant-prices", {
    onEnable = function()
        addon.Events:subscribe("merchant-prices", "MERCHANT_SHOW", captureAndSay, 0.5)
        addon.Events:subscribe("merchant-prices", "MERCHANT_UPDATE", function() MerchantPrices.capture() end, 1)
    end,
})

return MerchantPrices
