local _, addon = ...

local ItemData = { cache = {}, requested = {}, auctionableCache = {}, loaded = {}, loadPending = false }
addon.ItemData = ItemData

local function pack(...)
    return { n = select("#", ...), ... }
end

-- Índice itemID -> claves en caché, para invalidar sin recorrer toda la caché en cada evento.
ItemData.index = {}

local function remember(key, itemID, price)
    ItemData.cache[key] = price
    local keys = ItemData.index[itemID]
    if not keys then keys = {}; ItemData.index[itemID] = keys end
    keys[key] = true
end

local function vendorPrice(key)
    local itemID = addon.ItemKey.itemID(key)
    if not itemID then return nil end
    -- Lo que el mercader no compra no tiene precio de vendedor, aunque el cliente muestre uno.
    if addon.Vendor and addon.Vendor.unsellable(itemID) then return 0 end
    if ItemData.cache[key] ~= nil then return ItemData.cache[key] end
    local stored = type(GoldPilotDB) == "table" and type(GoldPilotDB.vendorPrices) == "table"
        and tonumber(GoldPilotDB.vendorPrices[itemID]) or nil
    local lookup = itemID
    if type(key) == "string" and string.find(key, ":", 1, true) then
        lookup = GoldPilotDB and GoldPilotDB.links and GoldPilotDB.links[key] or itemID
    end
    local values = pack(addon.Compat.call("C_Item.GetItemInfo", lookup))
    if not values[1] then values = pack(addon.Compat.call("GetItemInfo", lookup)) end
    if values[1] and values[2] ~= nil then
        local price = tonumber(values[12])
        if price ~= nil then
            remember(key, itemID, price)
            -- El precio de vendedor no cambia: se guarda para reutilizarlo y para que el programa lo lea.
            if price > 0 and type(GoldPilotDB) == "table" then
                if type(GoldPilotDB.vendorPrices) ~= "table" then GoldPilotDB.vendorPrices = {} end
                GoldPilotDB.vendorPrices[itemID] = price
            end
        end
        return price
    end
    -- Sin datos del objeto no se pide nada: el precio guardado hace de caché.
    if stored then
        remember(key, itemID, stored)
        return stored
    end
    if not ItemData.requested[itemID] then
        ItemData.requested[itemID] = true
        addon.Compat.call("C_Item.RequestLoadItemDataByID", itemID)
    end
end

function ItemData.auctionable(itemID)
    itemID = tonumber(itemID)
    if not itemID or itemID < 1 or itemID ~= math.floor(itemID) then return nil end
    if ItemData.auctionableCache[itemID] ~= nil then return ItemData.auctionableCache[itemID] end
    local ok, name, _, _, _, _, _, _, _, _, _, _, _, _, bindType = addon.Compat.call("C_Item.GetItemInfo", itemID)
    if not ok or name == nil then
        ok, name, _, _, _, _, _, _, _, _, _, _, _, _, bindType = addon.Compat.call("GetItemInfo", itemID)
    end
    if not ok or name == nil then
        if not ItemData.requested[itemID] then
            ItemData.requested[itemID] = true
            addon.Compat.call("C_Item.RequestLoadItemDataByID", itemID)
        end
        return nil
    end
    bindType = tonumber(bindType)
    if not bindType then return nil end
    ItemData.auctionableCache[itemID] = bindType ~= 1 and bindType ~= 4
    return ItemData.auctionableCache[itemID]
end

function ItemData:received(itemID, success)
    itemID = tonumber(itemID)
    if not itemID then return end
    for key in pairs(self.index[itemID] or {}) do self.cache[key] = nil end
    self.index[itemID] = nil
    self.auctionableCache[itemID] = nil
    self.requested[itemID] = nil
    if success == false or self.loaded[itemID] then return end
    self.loaded[itemID] = true
    if self.loadPending then return end
    self.loadPending = true
    addon.Timer.after(1, function()
        ItemData.loadPending = false
        addon.Events:send("GOLDPILOT_ITEMS_LOADED")
    end, "item-data-loaded")
end

addon.Valuation.registerVendor(vendorPrice)
addon.Modules:register("item-data", {
    onEnable = function()
        addon.Events:subscribe("item-data", "GET_ITEM_INFO_RECEIVED", function(itemID, success)
            ItemData:received(itemID, success)
        end)
    end,
})

return ItemData
