local _, addon = ...

local SellAssist = { hooked = false, owner = "sell-assist", strategy = "undercut" }
addon.SellAssist = SellAssist

local WIDTH = 250
local ROW_HEIGHT = 18
local BUTTON_GAP = 3
local STRATEGY_WIDTH = math.floor((WIDTH - 16 - BUTTON_GAP * 2) / 3)
local STRATEGIES = {
    { key = "undercut", label = "-1c" },
    { key = "match", label = "=" },
    { key = "ref", label = "Ref" },
}

local update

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
        label:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -(frame.contentTop + 26) - (index - 1) * ROW_HEIGHT)
        label:SetWidth(112)
        label:SetJustifyH("LEFT")
        label:SetTextColor(0.92, 0.86, 0.72)
        label:SetWordWrap(false)
        local value = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        value:SetFont((STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"), index == 3 and 13 or 11, "")
        value:SetPoint("LEFT", label, "RIGHT", 4, 0)
        value:SetPoint("RIGHT", frame, "RIGHT", -8, 0)
        value:SetJustifyH("RIGHT")
        value:SetWordWrap(false)
        frame.rows[index] = { label = label, value = value }
    end
    frame.warning = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.warning:SetFont((STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"), 11, "")
    frame.warning:SetWidth(WIDTH - 16)
    frame.warning:SetWordWrap(true)
    frame.warning:SetTextColor(1, 0.35, 0.2)
    local pill = addon.Widgets.frame("Frame", nil, frame)
    pill:SetSize(36, 16)
    pill:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -8, -7)
    local pillFill = pill:CreateTexture(nil, "BACKGROUND")
    pillFill:SetAllPoints()
    pillFill:SetColorTexture(0.32, 0.29, 0.25, 0.85)
    pill.fill, pill.bg = pillFill, pillFill
    local pillLabel = pill:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pillLabel:SetFont((STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"), 10, "")
    pillLabel:SetPoint("CENTER", pill, "CENTER", 0, 0)
    pillLabel:SetText("—")
    pillLabel:SetTextColor(0.95, 0.92, 0.82)
    pill.label, pill.text = pillLabel, pillLabel
    frame.statusPill = pill
    frame.strategyButtons = {}
    for index, spec in ipairs(STRATEGIES) do
        local button = addon.Widgets.subTab(frame, STRATEGY_WIDTH, spec.label)
        button:SetSize(STRATEGY_WIDTH, 20)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", frame, "TOPLEFT", 8 + (index - 1) * (STRATEGY_WIDTH + BUTTON_GAP), -frame.contentTop)
        button.strategy = spec.key
        button:SetScript("OnClick", function()
            if inCombat() then return end
            SellAssist.strategy = spec.key
            if SellAssist.active then update() end
        end)
        frame.strategyButtons[#frame.strategyButtons + 1] = button
        frame.strategyButtons[spec.key] = button
    end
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
    local y = frame.contentTop + 26
    for index, row in ipairs(frame.rows) do
        local data = rows[index]
        if data then
            row.label:SetText(data[1])
            row.value:SetText(data[2])
            row.label:ClearAllPoints()
            row.label:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -y)
            row.value:ClearAllPoints()
            row.value:SetPoint("LEFT", row.label, "RIGHT", 4, 0)
            row.value:SetPoint("RIGHT", frame, "RIGHT", -8, 0)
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
        local warningHeight = 24
        if type(frame.warning.GetStringHeight) == "function" then
            local ok, measured = pcall(frame.warning.GetStringHeight, frame.warning)
            if ok then warningHeight = math.max(24, math.ceil(tonumber(measured) or 0)) end
        end
        y = y + warningHeight
        frame.warning:Show()
    else
        frame.warning:Hide()
    end
    local pill = frame.statusPill
    if pill then
        local statusText, fillColor, textColor = "OK", { 0.20, 0.46, 0.24, 0.95 }, { 0.88, 0.97, 0.82 }
        if not minPrice then
            statusText, fillColor, textColor = "—", { 0.32, 0.29, 0.25, 0.85 }, { 0.85, 0.82, 0.74 }
        elseif warning == "vendor" then
            statusText, fillColor, textColor = "!", { 0.62, 0.44, 0.14, 0.95 }, { 1, 0.92, 0.72 }
        elseif warning == "crashed" then
            statusText, fillColor, textColor = "!", { 0.62, 0.22, 0.18, 0.95 }, { 1, 0.85, 0.78 }
        end
        if pill.fill and pill.fill.SetColorTexture then pill.fill:SetColorTexture(unpack(fillColor)) end
        if pill.label then
            pill.label:SetText(statusText)
            pill.label:SetTextColor(unpack(textColor))
        end
    end
    for _, button in ipairs(frame.strategyButtons or {}) do
        if button.setActive then button:setActive(button.strategy == (SellAssist.strategy or "undercut")) end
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

function update()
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
    local vendorUnit = value.vendor and tonumber(value.vendor.price)
    if depositValue and vendorUnit and vendorUnit > 0 and addon.DepositRates then
        addon.DepositRates.learn(duration, depositValue, vendorUnit, quantity, addon.DepositRates.MIN_DEPOSIT)
    end
    local minPrice = readOtherMin(item, id, key, commodity)
    -- Sin el precio actual de la subasta no se sugiere nada: una referencia guardada puede ser de
    -- otra variante o estar desfasada, y aplicarla a ciegas hace perder oro.
    local houseKey = addon.AuctionHouse:houseKey()
    local cut = db.houses and db.houses[houseKey] and db.houses[houseKey].cut
    local refPrice = value.ref and value.ref.price
    local info = { ref = refPrice, refClass = value.ref and value.ref.class,
        vendor = value.vendor and value.vendor.price, quantity = quantity, deposit = depositValue, cut = cut }
    local strategy = SellAssist.strategy or "undercut"
    local suggestion
    if strategy == "match" and minPrice then
        info.min = minPrice + 1
        suggestion = addon.Sell.suggest(info)
        if suggestion then
            local realCut = tonumber(cut)
            if not realCut or realCut < 0 or realCut > 0.99 then realCut = addon.Sell.CUT end
            suggestion.price = math.max(1, minPrice)
            suggestion.basis = "match"
            suggestion.net = math.floor(suggestion.price * quantity * (1 - realCut)) - (tonumber(depositValue) or 0)
            suggestion.floor = info.vendor and math.ceil(info.vendor / (1 - realCut)) or nil
            if suggestion.floor and suggestion.price < suggestion.floor then suggestion.warning = "vendor"
            elseif refPrice and minPrice < 0.7 * refPrice then suggestion.warning = "crashed"
            else suggestion.warning = nil end
        end
    elseif strategy == "ref" and refPrice then
        suggestion = addon.Sell.suggest(info)
    else
        info.min = minPrice
        suggestion = minPrice and addon.Sell.suggest(info) or nil
    end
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
