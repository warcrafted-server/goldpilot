local _, addon = ...

-- Lista negra automática: el cliente de Forever da precio de venta a algunos objetos que el
-- servidor no compra (el polvo cegador, por ejemplo). Con el mercader abierto se recuerda qué
-- objeto se intenta vender; si el juego responde que el mercader no lo quiere, el objeto se
-- marca como invendible y deja de ser ganga.
local Merchant = { open = false }
addon.Merchant = Merchant

local WINDOW = 3 -- segundos entre el intento de venta y el error del mercader
local SALE_DELAY = 1 -- segundos tras el clic para ver si el montón ha menguado
local REFUSAL_DELAY = 3 -- si a los 3 s sigue igual, el mercader no lo ha querido
local CONTAINER_CLASS = 1 -- las bolsas con algo dentro no se venden: no es un rechazo
local last -- { itemID, t }
local pendings = {} -- ventas por confirmar: { itemID, count, bag, slot, name, price }
local hooked = false
local buybackHooked = false

local function character()
    local ok, name = addon.Compat.call("UnitName", "player")
    return ok and type(name) == "string" and name ~= "" and name or "unknown"
end

local function itemName(itemID, link)
    local name = type(link) == "string" and string.match(link, "%[([^%]]+)%]") or nil
    if name then return name end
    local ok, found = addon.Compat.call("C_Item.GetItemNameByID", itemID)
    if ok and type(found) == "string" and found ~= "" then return found end
    ok, found = addon.Compat.call("GetItemInfo", itemID)
    return ok and type(found) == "string" and found ~= "" and found or nil
end

local function clock()
    local ok, value = addon.Compat.call("GetTime")
    if ok and tonumber(value) then return tonumber(value) end
    ok, value = addon.Compat.call("time")
    return ok and tonumber(value) or 0
end

local function timestamp()
    local ok, value = addon.Compat.call("time")
    return ok and tonumber(value) or 0
end

local function containerID(bag, slot)
    local ok, itemID = addon.Compat.call("C_Container.GetContainerItemID", bag, slot)
    if ok and tonumber(itemID) then return tonumber(itemID) end
    ok, itemID = addon.Compat.call("GetContainerItemID", bag, slot)
    if ok and tonumber(itemID) then return tonumber(itemID) end
    local good, info = addon.Compat.call("C_Container.GetContainerItemInfo", bag, slot)
    return good and type(info) == "table" and tonumber(info.itemID) or nil
end

-- Unidades que quedan en la ranura; los clientes nuevos devuelven una tabla en C_Container
-- y los antiguos, icono, cantidad, ... en GetContainerItemInfo.
local function stackCount(bag, slot)
    local ok, info = addon.Compat.call("C_Container.GetContainerItemInfo", bag, slot)
    if ok and type(info) == "table" then return tonumber(info.stackCount) end
    local good, _, count = addon.Compat.call("GetContainerItemInfo", bag, slot)
    return good and tonumber(count) or nil
end

-- Quita un pendiente de la lista; false si ya no estaba (el rechazo del mercader lo descartó).
local function forget(pending)
    for i = #pendings, 1, -1 do
        if pendings[i] == pending then
            table.remove(pendings, i)
            return true
        end
    end
    return false
end

-- Marca el objeto como probado con el vendedor: el juego ha aceptado la venta.
local function markVendorOK(itemID)
    if addon.Deals and addon.Deals.markVendorOK then
        addon.Deals.markVendorOK(itemID)
        return
    end
    GoldPilotDB = GoldPilotDB or {}
    if type(GoldPilotDB.vendorOK) ~= "table" then GoldPilotDB.vendorOK = {} end
    GoldPilotDB.vendorOK[itemID] = true
end

local function isContainer(itemID)
    local ok, _, _, _, _, _, classID = addon.Compat.call("GetItemInfoInstant", itemID)
    return ok and tonumber(classID) == CONTAINER_CLASS
end

-- Una ventana de confirmación del juego (objetos reembolsables) retiene la venta hasta que se
-- responde: mientras esté visible, una ranura sin cambiar no prueba que el mercader la rechace.
local function popupShown()
    for index = 1, 4 do
        local popup = _G["StaticPopup" .. index]
        local kind = type(popup)
        if (kind == "table" or kind == "userdata") and type(popup.IsShown) == "function" then
            local ok, shown = pcall(popup.IsShown, popup)
            if ok and shown then return true end
        end
    end
    return false
end

-- El mercader no compra el objeto: a la lista negra y, si se compró con GoldPilot, su coste
-- es una pérdida.
local function refused(itemID)
    for i = #pendings, 1, -1 do
        if pendings[i].itemID == itemID then table.remove(pendings, i) end
    end
    -- Aunque ya estuviera en la lista (puesto a mano), lo comprado con GoldPilot pasa a pérdidas.
    if addon.Profit then addon.Profit.lost(itemID) end
    if not addon.Vendor.markUnsellable(itemID) then return end
    addon.Log:info(string.format(addon.L.UNSELLABLE_MARKED, addon.Vendor.meta(itemID).name))
    if addon.Deals then addon.Deals.evaluate(itemID) end
end
Merchant.refused = refused

-- Un segundo después del clic, la ranura ya no tiene el objeto (vendido entero) o tiene
-- menos unidades (vendido en parte). Si sigue igual se mira otra vez a los 3 s: si tampoco ha
-- cambiado, el mercader no se lo ha llevado. Forever no da los errores de rechazo de Blizzard
-- (ni GoldPilot ni AHBot anotaron nunca el polvo cegador), así que esto es lo que cuenta.
local function confirmSale(pending)
    if not forget(pending) then return end
    local sold
    if containerID(pending.bag, pending.slot) ~= pending.itemID then
        sold = pending.count
    else
        local left = stackCount(pending.bag, pending.slot)
        if left and left < pending.count then sold = pending.count - left end
    end
    if not sold or sold <= 0 then
        if isContainer(pending.itemID) then return end
        if pending.rechecked then
            -- Con el mercader ya cerrado o una confirmación pendiente la venta no está resuelta:
            -- se descarta el pendiente sin marcar nada.
            if not Merchant.open or popupShown() then return end
            refused(pending.itemID)
            return
        end
        pending.rechecked = true
        pendings[#pendings + 1] = pending
        addon.Timer.after(REFUSAL_DELAY - SALE_DELAY, function() confirmSale(pending) end, "merchant-sale")
        return
    end
    GoldPilotDB = GoldPilotDB or {}
    if addon.Ledger then
        addon.Ledger.vendorSale(GoldPilotDB, character(), timestamp(), pending.itemID,
            pending.name, sold, pending.price)
    end
    -- En el registro de ganancias solo cuentan las unidades compradas con GoldPilot.
    if addon.Profit and addon.Profit.inStock(pending.itemID) then
        addon.Profit.sold(pending.itemID, sold)
    end
    markVendorOK(pending.itemID)
end

local function usedItem(bag, slot)
    if not Merchant.open or addon.safeMode then return end
    local itemID = containerID(bag, slot)
    if not itemID then return end
    last = { itemID = itemID, t = clock() }
    local ok, info = addon.Compat.call("C_Container.GetContainerItemInfo", bag, slot)
    if not ok or type(info) ~= "table" then info = nil end
    local vendor = addon.Valuation.vendor(itemID)
    local price = vendor and tonumber(vendor.price) or 0
    if price <= 0 then return end
    -- El mismo clic puede llegar por los dos ganchos (global y C_Container): no se cuenta dos veces.
    for i = 1, #pendings do
        local other = pendings[i]
        if other.bag == bag and other.slot == slot and other.itemID == itemID then return end
    end
    local count = stackCount(bag, slot)
    if not count or count <= 0 then return end
    local name = itemName(itemID, info and info.hyperlink) or ("#" .. itemID)
    local pending = { itemID = itemID, count = count, bag = bag, slot = slot, name = name, price = price }
    pendings[#pendings + 1] = pending
    addon.Timer.after(SALE_DELAY, function() confirmSale(pending) end, "merchant-sale")
end

-- El índice de recompra no trae el ID: se saca de la API nueva o del enlace del objeto.
local function buybackItemID(index)
    local ok, itemID = addon.Compat.call("C_Container.GetBuybackItemID", index)
    if ok and tonumber(itemID) then return tonumber(itemID) end
    ok, itemID = addon.Compat.call("GetBuybackItemID", index)
    if ok and tonumber(itemID) then return tonumber(itemID) end
    local good, link = addon.Compat.call("GetBuybackItemLink", index)
    if good and type(link) == "string" then
        return tonumber(string.match(link, "item:(%d+)"))
    end
    return nil
end

local function boughtBack(index)
    if addon.safeMode then return end
    local ok, name, _, _, qty = addon.Compat.call("GetBuybackItemInfo", index)
    if not ok or type(name) ~= "string" or name == "" then return end
    qty = tonumber(qty) or 1
    local itemID = buybackItemID(index)
    -- Recompra antes de que la venta se haya confirmado: no hay venta que deshacer, y el
    -- pendiente se descarta para que la ranura repuesta no pase por un rechazo del mercader.
    for i = #pendings, 1, -1 do
        local pending = pendings[i]
        if (itemID and pending.itemID == itemID) or (not itemID and pending.name == name) then
            table.remove(pendings, i)
            return
        end
    end
    GoldPilotDB = GoldPilotDB or {}
    addon.Ledger.vendorUndo(GoldPilotDB, character(), name, qty)
    -- Si esas unidades se habían contado como venta, la recompra también las deshace.
    if itemID and addon.Profit and addon.Profit.soldToday(itemID) > 0 then
        addon.Profit.unsold(itemID, qty)
    end
end

-- Textos de error del juego que significan «el mercader no compra esto».
local function isRefusal(message)
    for _, name in ipairs({ "ERR_VENDOR_DOESNT_BUY", "ERR_ITEM_UNSELLABLE" }) do
        local text = _G[name]
        if type(text) == "string" and text == message then return true end
    end
    return false
end

-- Resumen de la visita al mercader en el chat, y a cero para la siguiente.
local function flushVisit()
    addon.Timer.cancelAll("merchant-visit")
    local profit = addon.Profit
    if not profit then return end
    if profit.visit.sold > 0 then
        addon.Log:info(string.format(addon.L.PROFIT_VISIT, profit.visit.sold,
            profit.money(profit.visit.profit), profit.money(profit.summary(1).profit)))
    end
    profit.resetVisit()
end

-- UI_ERROR_MESSAGE trae (tipo, mensaje) en los clientes modernos y (mensaje) en los antiguos.
local function onError(...)
    if not Merchant.open or not last or clock() - last.t > WINDOW then return end
    local message
    for i = 1, select("#", ...) do
        local value = select(i, ...)
        if type(value) == "string" then message = value end
    end
    if not message then return end
    if not isRefusal(message) then
        -- Para saber qué texto da Forever: los últimos errores con el mercader abierto.
        GoldPilotDB = GoldPilotDB or {}
        GoldPilotDB.diag = GoldPilotDB.diag or {}
        local list = type(GoldPilotDB.diag.merchantErrors) == "table" and GoldPilotDB.diag.merchantErrors or {}
        table.insert(list, 1, { t = timestamp(), itemID = last.itemID, mensaje = message })
        while #list > 10 do table.remove(list) end
        GoldPilotDB.diag.merchantErrors = list
        return
    end
    local itemID = last.itemID
    last = nil
    refused(itemID)
end

addon.Modules:register("merchant", {
    onEnable = function()
        if not hooked and type(hooksecurefunc) == "function" then
            local container = type(C_Container) == "table" and type(C_Container.UseContainerItem) == "function"
            if container then hooked = pcall(hooksecurefunc, C_Container, "UseContainerItem", usedItem) end
            if type(UseContainerItem) == "function" then
                hooked = pcall(hooksecurefunc, "UseContainerItem", usedItem) or hooked
            end
        end
        if not buybackHooked and type(hooksecurefunc) == "function" and addon.Compat.has("BuybackItem") then
            buybackHooked = pcall(hooksecurefunc, "BuybackItem", boughtBack)
        end
        addon.Events:subscribe("merchant", "MERCHANT_SHOW", function()
            Merchant.open = true
            flushVisit() -- el resumen de la visita anterior, si aún no había salido
        end)
        addon.Events:subscribe("merchant", "MERCHANT_CLOSED", function()
            Merchant.open = false
            last = nil
            -- Las ventas de justo antes de cerrar se confirman al segundo: el resumen, después.
            addon.Timer.after(SALE_DELAY + 0.5, flushVisit, "merchant-visit")
        end)
        addon.Events:subscribe("merchant", "UI_ERROR_MESSAGE", onError)
    end,
})

return Merchant
