local _, addon = ...

local SellAssist = { hooked = false, owner = "sell-assist" }
addon.SellAssist = SellAssist

local WIDTH = 230
local ROW_HEIGHT = 18

local function inCombat()
    return InCombatLockdown and InCombatLockdown()
end

local function call(object, method, ...)
    if not object or type(object[method]) ~= "function" then return nil end
    local ok, value = pcall(object[method], object, ...)
    if ok then return value end
end

local function shown(object)
    return object and call(object, "IsShown") == true
end

local function itemID(item)
    if type(item) == "number" then return tonumber(item) end
    if type(item) == "string" then
        return addon.ItemKey.itemID(item) or tonumber(item)
    end
    local ok, id = addon.Compat.call("C_Item.GetItemID", item)
    if ok and tonumber(id) then return tonumber(id) end
    if type(item) == "table" then return tonumber(item.itemID) end
end

local function itemKey(item, id)
    if type(item) == "string" then
        return addon.ItemKey.fromLink(item, true) or tostring(id)
    end
    local link = call(item, "GetItemLink")
    if type(link) == "string" then return addon.ItemKey.fromLink(link, true) or tostring(id) end
    local ok, linkValue = addon.Compat.call("C_Item.GetItemLink", item)
    if ok and type(linkValue) == "string" then return addon.ItemKey.fromLink(linkValue, true) or tostring(id) end
    return tostring(id)
end

local function createPanel(parent)
    if SellAssist.frame or inCombat() or not parent then return SellAssist.frame end
    local frame = addon.Widgets.sidePanel(parent, addon.L.SELL_TITLE, WIDTH)
    if not frame then return nil end
    frame.rows = {}
    for index = 1, 6 do
        local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetFont((STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"), 11, "")
        label:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -26 - (index - 1) * ROW_HEIGHT)
        label:SetWidth(112)
        label:SetJustifyH("LEFT")
        label:SetTextColor(0.92, 0.86, 0.72)
        label:SetWordWrap(false)
        local value = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        value:SetFont((STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"), index == 3 and 13 or 11, "")
        value:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -26 - (index - 1) * ROW_HEIGHT)
        -- Ancho completo: con oro, plata, cobre y la confianza no cabría en media columna.
        value:SetWidth(WIDTH - 16)
        value:SetJustifyH("RIGHT")
        value:SetWordWrap(false)
        frame.rows[index] = { label = label, value = value }
    end
    frame.warning = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.warning:SetFont((STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"), 11, "")
    frame.warning:SetWidth(WIDTH - 16)
    frame.warning:SetWordWrap(true)
    frame.warning:SetTextColor(1, 0.35, 0.2)
    frame.useButton = addon.Widgets.frame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.useButton:SetSize(WIDTH - 16, 24)
    frame.useButton:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -80)
    frame.useButton:SetText(addon.L.SELL_USE)
    frame.useButton:SetScript("OnClick", function()
        if inCombat() or not SellAssist.suggestion or not SellAssist.sellFrame then return end
        local input = SellAssist.sellFrame.PriceInput
        if input and type(input.SetAmount) == "function" then pcall(input.SetAmount, input, SellAssist.suggestion.price) end
    end)
    frame:Hide()
    SellAssist.frame = frame
    return frame
end

local function visibleSellFrame(auction)
    for _, name in ipairs({ "CommoditiesSellFrame", "ItemSellFrame" }) do
        local sellFrame = auction and auction[name]
        if shown(sellFrame) then return sellFrame, name == "CommoditiesSellFrame" end
    end
end

local function currentItem(sellFrame)
    local display = sellFrame and sellFrame.ItemDisplay
    local item = call(display, "GetItem")
    local id = itemID(item)
    if not id and display then id = itemID(call(display, "GetItemID")) end
    if not id then return nil end
    return item, id, itemKey(item, id)
end

-- Blizzard busca el equipo con la clave completa (nivel y sufijo); con la clave base del id los
-- resultados de la lista no aparecen y el mínimo de otros quedaba vacío.
local function searchKey(item, id)
    if type(item) == "table" then
        local ok, key = addon.Compat.call("C_AuctionHouse.GetItemKeyFromItem", item)
        if ok and type(key) == "table" then return key end
    end
    local ok, key = addon.Compat.call("C_AuctionHouse.MakeItemKey", id)
    if ok then return key end
end

local function readOtherMin(item, id, key, commodity)
    local listings = {}
    local countOK, count
    local auctionKey = not commodity and (searchKey(item, id) or key) or nil
    if commodity then countOK, count = addon.Compat.call("C_AuctionHouse.GetNumCommoditySearchResults", id)
    else countOK, count = addon.Compat.call("C_AuctionHouse.GetNumItemSearchResults", auctionKey) end
    if not countOK then return nil end
    count = math.min(50, math.max(0, tonumber(count) or 0))
    for index = 1, count do
        local ok, info
        if commodity then ok, info = addon.Compat.call("C_AuctionHouse.GetCommoditySearchResultInfo", id, index)
        else ok, info = addon.Compat.call("C_AuctionHouse.GetItemSearchResultInfo", auctionKey, index) end
        if ok and type(info) == "table" then
            if commodity then
                listings[#listings + 1] = { price = info.unitPrice, qty = info.quantity, own = info.numOwnerItems or 0 }
            else
                listings[#listings + 1] = { price = info.buyoutAmount, qty = info.quantity or 1, own = info.containsOwnerItem == true }
            end
        end
    end
    return addon.Sell.otherMin(listings)
end

local function deposit(item, id, commodity, duration, quantity)
    local path = commodity and "C_AuctionHouse.CalculateCommodityDeposit" or "C_AuctionHouse.CalculateItemDeposit"
    local argument = item
    if commodity then argument = id end
    local ok, value = addon.Compat.call(path, argument, duration, quantity)
    if ok and tonumber(value) then return tonumber(value) end
end

local function render(frame, value, minPrice, suggestion, depositValue)
    local function money(amount) return addon.Theme.money(amount) end
    local refClass = value.ref and tostring(value.ref.class or ""):upper()
    local confidence = refClass == "GAME" and addon.L.SELL_CONF_GAME
        or refClass == "OBS" and addon.L.SELL_CONF_OBS
        or refClass == "EST" and addon.L.SELL_CONF_EST
        or refClass == "EXT" and addon.L.SELL_CONF_EXT
    local rows = {
        { addon.L.SELL_REF, value.ref and (money(value.ref.price) .. " |cff999999(" .. tostring(confidence or refClass) .. ")|r") or addon.L.SELL_NONE },
        { addon.L.SELL_MIN, minPrice and money(minPrice) or addon.L.SELL_NONE },
        { addon.L.SELL_SUGGESTED, suggestion and money(suggestion.price) or addon.L.SELL_NONE },
        { addon.L.SELL_NET, suggestion and money(suggestion.net) or addon.L.SELL_NONE },
    }
    if depositValue then rows[#rows + 1] = { addon.L.SELL_DEPOSIT, money(depositValue) } end
    -- Sin la cifra del vendedor el aviso no se puede comprobar.
    if suggestion and suggestion.warning == "vendor" and value.vendor then rows[#rows + 1] = { addon.L.SELL_VENDOR, money(value.vendor.price) } end
    local y = frame.contentTop
    for index, row in ipairs(frame.rows) do
        local data = rows[index]
        if data then
            row.label:SetText(data[1])
            row.value:SetText(data[2])
            row.label:ClearAllPoints()
            row.label:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -y)
            row.value:ClearAllPoints()
            row.value:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -y)
            row.label:Show(); row.value:Show()
            if data[1] == addon.L.SELL_SUGGESTED then row.value:SetTextColor(1, 0.82, 0.2)
            elseif data[1] == addon.L.SELL_NET then row.value:SetTextColor(0.4, 0.9, 0.4)
            else row.value:SetTextColor(0.92, 0.86, 0.72) end
            y = y + ROW_HEIGHT
        else
            row.label:Hide(); row.value:Hide()
        end
    end
    local warning = suggestion and suggestion.warning
    local warningText = warning == "vendor" and addon.L.SELL_WARN_VENDOR or warning == "crashed" and addon.L.SELL_WARN_CRASHED
        or not minPrice and addon.L.SELL_WARN_NOLIVE or ""
    frame.warning:SetText(warningText)
    if warningText ~= "" then
        frame.warning:ClearAllPoints()
        frame.warning:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -y)
        y = y + 30
        frame.warning:Show()
    else
        frame.warning:Hide()
    end
    local buttonTop = y + 6
    frame.useButton:ClearAllPoints()
    frame.useButton:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -buttonTop)
    frame:SetHeight(buttonTop + 24 + 8)
    frame.useButton:SetEnabled(suggestion ~= nil)
end

function SellAssist:hide()
    addon.Timer.cancelAll(self.owner)
    self.timer = nil
    self.active = false
    if inCombat() then self.hidePending = true; return false end
    self.hidePending = false
    if self.frame then self.frame:Hide() end
    return true
end

local function update()
    if inCombat() then return false end
    if addon.Settings.get("sellAssist") == false then SellAssist:hide(); return false end
    local auction = _G and _G.AuctionHouseFrame
    if not shown(auction) then SellAssist:hide(); return false end
    local sellFrame, commodity = visibleSellFrame(auction)
    if not sellFrame then SellAssist:hide(); return false end
    local item, id, key = currentItem(sellFrame)
    if not item or not id then SellAssist:hide(); return false end
    local parent = auction
    local frame = createPanel(parent)
    if not frame then return false end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", auction, "TOPRIGHT", 4, -30)
    local quantity = tonumber(call(sellFrame.QuantityInput, "GetQuantity")) or 1
    quantity = math.max(1, quantity)
    local duration = call(sellFrame.Duration, "GetDuration")
    -- Con equipo, CalculateItemDeposit falla en Forever; el panel de Blizzard ya tiene el importe.
    local depositValue = deposit(item, id, commodity, duration, quantity) or tonumber(call(sellFrame.Deposit, "GetAmount"))
    local db = GoldPilotDB or {}
    local value = addon.Valuation.value(db, addon.AuctionHouse:houseKey(), key, time())
    local minPrice = readOtherMin(item, id, key, commodity)
    -- Sin el precio actual de la subasta no se sugiere nada: una referencia guardada puede ser de
    -- otra variante o estar desfasada, y aplicarla a ciegas hace perder oro.
    local suggestion = minPrice and addon.Sell.suggest({ min = minPrice, ref = value.ref and value.ref.price,
        refClass = value.ref and value.ref.class, vendor = value.vendor and value.vendor.price,
        quantity = quantity, deposit = depositValue,
        cut = db.houses and db.houses[addon.AuctionHouse:houseKey()] and db.houses[addon.AuctionHouse:houseKey()].cut }) or nil
    GoldPilotDB = GoldPilotDB or {}
    GoldPilotDB.diag = GoldPilotDB.diag or {}
    local okLink, link = addon.Compat.call("C_Item.GetItemLink", item)
    GoldPilotDB.diag.venta = { fecha = time(), itemID = id, clave = tostring(key), enlace = okLink and link or nil,
        material = commodity == true, referencia = value.ref and value.ref.price, clase = value.ref and value.ref.class,
        visto = value.ref and value.ref.t, minimo = minPrice }
    SellAssist.sellFrame, SellAssist.item, SellAssist.itemID, SellAssist.commodity = sellFrame, item, id, commodity
    SellAssist.suggestion = suggestion
    SellAssist.active = true
    SellAssist.lastQuantity, SellAssist.lastDuration = quantity, duration
    render(frame, value, minPrice, suggestion, depositValue)
    frame:Show()
    if not SellAssist.timer then
        SellAssist.timer = addon.Timer.every(0.5, function()
            if inCombat() then return true end
            local liveAuction = _G and _G.AuctionHouseFrame
            if addon.Settings.get("sellAssist") == false or not shown(liveAuction) then
                SellAssist:hide()
                return false
            end
            local currentSell = visibleSellFrame(liveAuction)
            if not currentSell then SellAssist:hide(); SellAssist.timer = nil; return false end
            local q = tonumber(call(currentSell.QuantityInput, "GetQuantity")) or 1
            local d = call(currentSell.Duration, "GetDuration")
            if currentSell ~= SellAssist.sellFrame or q ~= SellAssist.lastQuantity or d ~= SellAssist.lastDuration then update() end
            return true
        end, SellAssist.owner)
    end
    return true
end

local function onCommodityResults(id)
    if SellAssist.active and SellAssist.commodity and tonumber(id) == SellAssist.itemID then update() end
end

local function onItemResults(key)
    local id = type(key) == "table" and tonumber(key.itemID) or tonumber(key)
    if SellAssist.active and not SellAssist.commodity and id == SellAssist.itemID then update() end
end

local function hookAuction()
    if inCombat() or SellAssist.hooked then return end
    local auction = _G and _G.AuctionHouseFrame
    if not auction then return end
    SellAssist.hooked = true
    -- SetPostItem salta antes de que Blizzard muestre el panel de venta: se espera a que esté visible.
    local function deferred() addon.Timer.after(0.1, update, "sell-assist-hook") end
    for _, name in ipairs({ "CommoditiesSellFrame", "ItemSellFrame" }) do
        local display = auction[name] and auction[name].ItemDisplay
        if display and type(display.SetItem) == "function" then
            pcall(hooksecurefunc, display, "SetItem", deferred)
        end
    end
    if type(auction.SetPostItem) == "function" then pcall(hooksecurefunc, auction, "SetPostItem", deferred) end
end

addon.Modules:register("sell-assist", {
    onEnable = function()
        addon.Events:subscribe("sell-assist", "AUCTION_HOUSE_SHOW", function()
            if inCombat() then return end
            hookAuction()
            update()
        end)
        addon.Events:subscribe("sell-assist", "PLAYER_REGEN_ENABLED", function()
            if SellAssist.hidePending then SellAssist:hide(); return end
            hookAuction()
            update()
        end)
        addon.Events:subscribe("sell-assist", "AUCTION_HOUSE_CLOSED", function() SellAssist:hide() end)
        addon.Events:subscribe("sell-assist", "COMMODITY_SEARCH_RESULTS_UPDATED", onCommodityResults)
        addon.Events:subscribe("sell-assist", "ITEM_SEARCH_RESULTS_UPDATED", onItemResults)
    end,
})

return SellAssist
