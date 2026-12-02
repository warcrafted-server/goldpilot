local _, addon = ...

-- Datos estáticos del objeto: precio de vendedor, nombre, icono, nivel y si es commodity.
-- info[itemID] solo se rellena cuando GetItemInfo ya tiene el objeto cargado.
local Vendor = { info = {}, requested = {}, commodity = {}, keys = {} }
addon.Vendor = Vendor

local function validID(itemID)
    itemID = tonumber(itemID)
    if not itemID or itemID < 1 or itemID ~= math.floor(itemID) then return nil end
    return itemID
end

local function readInfo(itemID)
    local ok, name, _, quality, level, _, _, _, stack, _, texture, sellPrice = addon.Compat.call("C_Item.GetItemInfo", itemID)
    if not ok or name == nil then
        ok, name, _, quality, level, _, _, _, stack, _, texture, sellPrice = addon.Compat.call("GetItemInfo", itemID)
    end
    if not ok or name == nil or tonumber(sellPrice) == nil then return nil end
    return {
        name = name, quality = tonumber(quality), level = tonumber(level) or 0,
        stack = tonumber(stack) or 1, icon = texture, sell = tonumber(sellPrice),
    }
end

-- Objetos que el mercader rechaza aunque el cliente les dé precio de venta (datos del
-- cliente y del servidor de Forever que no coinciden). Se marcan al intentar venderlos.
function Vendor.unsellable(itemID)
    itemID = validID(itemID)
    return itemID ~= nil and type(GoldPilotDB) == "table" and type(GoldPilotDB.unsellable) == "table"
        and GoldPilotDB.unsellable[itemID] == true
end

function Vendor.markUnsellable(itemID)
    itemID = validID(itemID)
    if not itemID or type(GoldPilotDB) ~= "table" or Vendor.unsellable(itemID) then return false end
    if type(GoldPilotDB.unsellable) ~= "table" then GoldPilotDB.unsellable = {} end
    GoldPilotDB.unsellable[itemID] = true
    addon.Events:send("GOLDPILOT_BLACKLIST_CHANGED", itemID, true)
    return true
end

function Vendor.unmarkUnsellable(itemID)
    itemID = validID(itemID)
    if not itemID or not Vendor.unsellable(itemID) then return false end
    GoldPilotDB.unsellable[itemID] = nil
    addon.Events:send("GOLDPILOT_BLACKLIST_CHANGED", itemID, false)
    return true
end

-- Sin pedir nada al servidor: nil si el objeto aún no está cargado; 0 si el mercader no lo compra.
function Vendor.peek(itemID)
    itemID = validID(itemID)
    if not itemID then return nil end
    if Vendor.unsellable(itemID) then return 0 end
    local info = Vendor.info[itemID]
    if not info then
        info = readInfo(itemID)
        if info then Vendor.info[itemID] = info end
    end
    return info and info.sell
end

-- Como peek, pero si falta el dato lo pide (una sola vez hasta que llegue).
function Vendor.price(itemID)
    itemID = validID(itemID)
    if not itemID then return nil end
    local price = Vendor.peek(itemID)
    if price == nil then Vendor.request(itemID) end
    return price
end

function Vendor.request(itemID)
    itemID = validID(itemID)
    if not itemID or Vendor.requested[itemID] or Vendor.info[itemID] then return false end
    Vendor.requested[itemID] = true
    addon.Compat.call("C_Item.RequestLoadItemDataByID", itemID)
    return true
end

-- Llega el dato de un objeto: permite volver a leerlo (y a pedirlo si falló).
function Vendor.received(itemID)
    itemID = validID(itemID)
    if not itemID then return end
    Vendor.requested[itemID] = nil
    if not Vendor.info[itemID] then
        local info = readInfo(itemID)
        if info then Vendor.info[itemID] = info end
    end
end

-- El tipo de resultado de una búsqueda en vivo es la prueba definitiva.
function Vendor.setCommodity(itemID, value)
    itemID = validID(itemID)
    if itemID and type(value) == "boolean" then Vendor.commodity[itemID] = value end
end

-- true/false solo si se sabe con certeza (resultado de una búsqueda en vivo o datos de la
-- clave en la subasta). nil = desconocido: no se adivina por el tamaño de pila, porque hay
-- objetos apilables que la subasta vende como equipo y comprarlos como commodity falla.
function Vendor.isCommodity(itemID)
    itemID = validID(itemID)
    if not itemID then return nil end
    local known = Vendor.commodity[itemID]
    if known ~= nil then return known end
    local key = Vendor.keys[itemID]
    if not key then
        local okKey, made = addon.Compat.call("C_AuctionHouse.MakeItemKey", itemID)
        key = okKey and type(made) == "table" and made or nil
    end
    if key then
        local okInfo, keyInfo = addon.Compat.call("C_AuctionHouse.GetItemKeyInfo", key)
        if okInfo and type(keyInfo) == "table" and type(keyInfo.isCommodity) == "boolean" then
            Vendor.commodity[itemID] = keyInfo.isCommodity
            return keyInfo.isCommodity
        end
    end
    return nil
end

-- Clave real que da la subasta (resumen de la vigilancia): la variante más barata.
function Vendor.setKey(itemID, key)
    itemID = validID(itemID)
    if itemID and type(key) == "table" then Vendor.keys[itemID] = key end
end

-- Clave de búsqueda: la real si se conoce; si no, los commodities sin nivel y el equipo
-- con su nivel de objeto.
function Vendor.itemKey(itemID)
    itemID = validID(itemID)
    if not itemID then return nil end
    if Vendor.keys[itemID] then return Vendor.keys[itemID] end
    local ok, key
    local info = Vendor.info[itemID]
    if Vendor.isCommodity(itemID) == false and info and info.level > 0 then
        ok, key = addon.Compat.call("C_AuctionHouse.MakeItemKey", itemID, info.level)
    else
        ok, key = addon.Compat.call("C_AuctionHouse.MakeItemKey", itemID)
    end
    return ok and type(key) == "table" and key or nil
end

function Vendor.meta(itemID)
    itemID = validID(itemID)
    local info = itemID and Vendor.info[itemID]
    if not info then return { name = itemID and ("#" .. itemID) or "?" } end
    local icon = info.icon
    if icon == nil or icon == "" then
        local ok, value = addon.Compat.call("C_Item.GetItemIconByID", itemID)
        if ok and value ~= nil and value ~= "" then icon = value end
    end
    return { name = info.name, icon = icon, quality = info.quality }
end

addon.Modules:register("vendor", {
    onEnable = function()
        addon.Events:subscribe("vendor", "GET_ITEM_INFO_RECEIVED", Vendor.received)
        addon.Events:subscribe("vendor", "ITEM_DATA_LOAD_RESULT", Vendor.received)
        addon.Events:subscribe("vendor", "ITEM_KEY_ITEM_INFO_RECEIVED", function(itemID)
            if Vendor.isCommodity(itemID) ~= nil then addon.Events:send("GOLDPILOT_ITEM_KIND", tonumber(itemID)) end
        end)
    end,
})

return Vendor
