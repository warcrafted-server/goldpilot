local _, addon = ...

local MyAuctions = { owner = "my-auctions", queried = false, active = false }
addon.MyAuctions = MyAuctions

local WIDTH, ROW_HEIGHT = 420, 20
local GOLD = { 0.9, 0.72, 0.29 }
local RED, GREEN, PALE, GRAY = { 1, 0.3, 0.25 }, { 0.4, 0.9, 0.4 }, { 0.92, 0.82, 0.55 }, { 0.65, 0.65, 0.65 }

local function call(object, method, ...)
    if not object or type(object[method]) ~= "function" then return nil end
    local ok, value = pcall(object[method], object, ...)
    if ok then return value end
end

local function shown(object) return object and call(object, "IsShown") == true end
local function inCombat() return InCombatLockdown and InCombatLockdown() end
-- Gangas y Mis subastas comparten el comprobador en vivo: ocultar una no debe retirar los ids de la otra.
local watchState
local function clearLive()
    watchState = nil
    addon.Scanner:watch({})
end

-- watch() reordena la cola del comprobador; con el mismo conjunto de ids no aporta nada.
local function setLive(ids)
    local map, count = {}, 0
    for _, id in ipairs(ids) do
        id = tonumber(id)
        if id and not map[id] then map[id] = true; count = count + 1 end
    end
    if watchState and watchState.count == count then
        local same = true
        for id in pairs(map) do
            if not watchState.map[id] then same = false; break end
        end
        if same then return end
    end
    watchState = { map = map, count = count }
    addon.Scanner:watch(ids)
end

local function api(path, ...)
    local ok, a, b = addon.Compat.call(path, ...)
    if ok then return a, b end
end

local render

local function createPanel(parent)
    if MyAuctions.frame or not parent or inCombat() then return MyAuctions.frame end
    local frame = addon.Widgets.sidePanel(parent, addon.L.MYAUCTIONS_TITLE, WIDTH)
    if not frame then return nil end
    frame.summary = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.summary:SetFont((STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"), 11, "")
    frame.summary:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -frame.contentTop)
    frame.rows = {}
    for i = 1, 8 do
        local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetFont((STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"), 10, ""); label:SetWidth(140); label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        local value = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        value:SetFont((STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"), 10, ""); value:SetWidth(76); value:SetJustifyH("RIGHT")
        value:SetWordWrap(false)
        local button = addon.Widgets.frame("Button", nil, frame, "UIPanelButtonTemplate")
        button:SetSize(66, 18)
        local bg = frame:CreateTexture(nil, "BORDER")
        bg:SetColorTexture(unpack(i % 2 == 0 and { 0.14, 0.11, 0.08, 0.45 } or { 0.09, 0.07, 0.05, 0.2 }))
        bg:Hide()
        local widgets = { label = label, value = value, button = button, bg = bg }
        -- El cierre se crea una sola vez y lee los datos guardados por la última pasada.
        button:SetScript("OnClick", function()
            local row = widgets.row
            if not row or row.state ~= "undercut" or inCombat() then return end
            local auctionID = row.auction.auctionID
            local now = time()
            if MyAuctions.confirmID == auctionID and now <= (MyAuctions.confirmUntil or 0) then
                MyAuctions.confirmID = nil
                local ok = addon.Compat.call("C_AuctionHouse.CancelAuction", auctionID)
                if ok then addon.Log:info(string.format(addon.L.MYAUCTIONS_CANCELED, addon.Theme.money(row.suggestion and row.suggestion.price or math.max(1, row.min - 1)))) end
            else
                MyAuctions.confirmID, MyAuctions.confirmUntil = auctionID, now + 4
                local cost = api("C_AuctionHouse.GetCancelCost", auctionID)
                MyAuctions.confirmText = cost and (addon.L.MYAUCTIONS_CONFIRM .. " " .. addon.Theme.money(cost)) or addon.L.MYAUCTIONS_CONFIRM
                widgets.button:SetText(MyAuctions.confirmText)
                addon.Timer.after(4, function() if MyAuctions.confirmID == auctionID then MyAuctions.confirmID = nil; render() end end, MyAuctions.owner)
            end
        end)
        frame.rows[i] = widgets
    end
    frame.more = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.more:SetFont((STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"), 10, "")
    frame.more:SetTextColor(unpack(GRAY))
    frame.more:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -1)
    frame.hint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.hint:SetFont((STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"), 10, ""); frame.hint:SetWidth(WIDTH - 16)
    frame.hint:SetWordWrap(true)
    frame.hint:SetTextColor(unpack(GRAY)); frame.hint:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -1)
    frame:Hide(); MyAuctions.frame = frame
    return frame
end

local function itemKey(info, commodity)
    local id = tonumber(info.itemKey and info.itemKey.itemID)
    if commodity then return id end
    return (info.itemLink and addon.ItemKey.fromLink(info.itemLink, true)) or id
end

-- Durante un escaneo el cliente deja de dar a ratos los datos del objeto: se recuerdan los ya vistos,
-- o la fila alternaría entre el nombre y el enlace, y entre material y objeto.
local names, commodities = {}, {}

local function itemName(info, keyInfo)
    local auctionID = info.auctionID or info.itemLink
    local name = type(keyInfo) == "table" and keyInfo.itemName
    if type(name) ~= "string" or name == "" then
        name = type(info.itemLink) == "string" and string.match(info.itemLink, "%[([^%]]+)%]") or info.name
    end
    if type(name) == "string" and name ~= "" then
        if auctionID then names[auctionID] = name end
        return name
    end
    if auctionID and names[auctionID] then return names[auctionID] end
    local id = info.itemKey and info.itemKey.itemID
    if id then addon.Compat.call("C_Item.RequestLoadItemDataByID", id) end
    return "..."
end

local function ownedAuctions()
    local rows = api("C_AuctionHouse.GetOwnedAuctions")
    if type(rows) == "table" then return rows end
    local count = tonumber(api("C_AuctionHouse.GetNumOwnedAuctions")) or 0
    rows = {}
    for i = 1, count do
        local info = api("C_AuctionHouse.GetOwnedAuctionInfo", i)
        if type(info) == "table" then rows[#rows + 1] = info end
    end
    return rows
end

local function converted()
    local result = {}
    for _, info in ipairs(ownedAuctions()) do
        local id, buyout = tonumber(info.itemKey and info.itemKey.itemID), tonumber(info.buyoutAmount)
        local keyInfo = api("C_AuctionHouse.GetItemKeyInfo", info.itemKey)
        if id and type(keyInfo) == "table" then commodities[id] = keyInfo.isCommodity == true end
        local isCommodity = id and commodities[id] == true
        if id and buyout and buyout > 0 then
            local quantity = math.max(1, tonumber(info.quantity) or 1)
            local key = itemKey(info, isCommodity)
            local name = itemName(info, keyInfo)
            result[#result + 1] = { auctionID = info.auctionID, itemID = id, key = key, name = name,
                quantity = quantity, unitPrice = isCommodity and buyout or math.floor(buyout / quantity),
                commodity = isCommodity, status = info.status, timeLeft = info.timeLeftSeconds }
        end
    end
    return result
end
MyAuctions.convertOwned = converted

function render()
    if inCombat() then return end
    local auction = _G and _G.AuctionHouseFrame
    local panel = createPanel(auction)
    if not panel then return end
    local frame = auction and auction.AuctionsFrame
    if addon.Settings.get("myAuctions") == false or not shown(frame) then MyAuctions:hide(); return end
    local auctions = converted()
    local ids = {}
    for _, entry in ipairs(auctions) do
        if tonumber(entry.status) ~= 1 and #ids < 25 then ids[#ids + 1] = entry.itemID end
    end
    setLive(ids)
    local rows, summary = addon.Owned.review(auctions, function(key, owned)
        local db = GoldPilotDB or {}
        local houseKey = addon.AuctionHouse:houseKey()
        local value = addon.Valuation.value(db, houseKey, key, time())
        local data = { ref = value.ref and value.ref.price, vendor = value.vendor and value.vendor.price }
        local live = addon.Scanner.liveFor(owned.itemID, time())
        -- Una consulta sin respuesta deja fecha pero ni precio ni «sin anuncios»: no cuenta como comprobada.
        if not live or not (live.min or live.gone) then data.checking = true; return data end
        data.live, data.t = true, live.t
        if owned.commodity == false and type(key) == "string" and string.find(key, ":", 1, true) then
            -- Cada sufijo del equipo es un mercado aparte: un anuncio de otro sufijo no te rebaja el tuyo.
            local variant = live.variants and live.variants[key]
            if variant then data.min = variant.min else data.gone = true end
        else
            data.min, data.gone = live.min, live.gone
        end
        if not data.min and not data.gone then data.checking = true end
        return data
    end, time())
    panel.summary:SetText(string.format(addon.L.MYAUCTIONS_SUMMARY, summary.undercut, summary.ok, summary.sold))
    panel.summary:SetTextColor(unpack(summary.undercut > 0 and RED or PALE))
    local count = math.min(8, #rows)
    for index, widgets in ipairs(panel.rows) do
        local row = rows[index]
        widgets.row = row
        if row then
            local y = -(panel.contentTop + 20) - (index - 1) * ROW_HEIGHT
            if widgets.bg.ClearAllPoints then widgets.bg:ClearAllPoints() end
            widgets.bg:SetPoint("TOPLEFT", panel, "TOPLEFT", 6, y)
            widgets.bg:SetPoint("BOTTOMRIGHT", panel, "TOPRIGHT", -6, y - ROW_HEIGHT)
            widgets.bg:Show()
            widgets.label:ClearAllPoints(); widgets.label:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, y)
            widgets.label:SetWidth(140)
            widgets.label:SetText(addon.Widgets.truncate(row.auction.name, 21)); widgets.label:SetTextColor(unpack(PALE)); widgets.label:Show()
            widgets.value:ClearAllPoints(); widgets.value:SetPoint("TOPLEFT", panel, "TOPLEFT", 156, y)
            local state, color, text
            if row.state == "undercut" then state, color, text = addon.L.MYAUCTIONS_UNDERCUT, RED,
                string.format(addon.L.MYAUCTIONS_UNDERCUT, addon.Theme.shortMoney(row.min))
            elseif row.state == "ok" then state, color, text = addon.L.MYAUCTIONS_OK, GREEN, ""
            elseif row.state == "sold" then state, color, text = addon.L.MYAUCTIONS_SOLD, GOLD, addon.L.MYAUCTIONS_SOLD
            elseif row.state == "checking" then state, color, text = addon.L.MYAUCTIONS_CHECKING, GRAY, addon.L.MYAUCTIONS_CHECKING
            else state, color, text = addon.L.MYAUCTIONS_UNKNOWN, GRAY, addon.L.MYAUCTIONS_UNKNOWN end
            widgets.value:SetText(addon.Theme.shortMoney(row.auction.unitPrice))
            widgets.value:SetTextColor(unpack(PALE)); widgets.value:Show()
            widgets.state = widgets.state or panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            if widgets.state.SetFont then widgets.state:SetFont((STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"), 10, "") end
            if widgets.state.SetJustifyH then widgets.state:SetJustifyH("RIGHT") end
            if widgets.state.SetWordWrap then widgets.state:SetWordWrap(false) end
            widgets.state:ClearAllPoints()
            widgets.state:SetPoint("TOPRIGHT", panel, "TOPRIGHT", row.state == "undercut" and -76 or -8, y)
            if widgets.state.SetWidth then widgets.state:SetWidth(row.state == "undercut" and 104 or 80) end
            widgets.state:SetText(text ~= "" and text or state)
            widgets.stateKind = row.state
            if widgets.state.SetTextColor then widgets.state:SetTextColor(unpack(color)) end
            widgets.state:Show()
            widgets.button:ClearAllPoints(); widgets.button:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, y + 1)
            if row.state == "undercut" then
                -- Se redibuja cada 0,5 s: mientras espera la confirmación debe conservar el «¿Seguro?».
                local confirming = MyAuctions.confirmID == row.auction.auctionID and MyAuctions.confirmText
                widgets.button:SetText(confirming or addon.L.MYAUCTIONS_CANCEL); widgets.button:Show()
            else widgets.button:Hide() end
        else widgets.label:Hide(); widgets.value:Hide(); widgets.button:Hide(); widgets.bg:Hide(); if widgets.state then widgets.state:Hide() end end
    end
    if #rows > count then
        panel.more:ClearAllPoints(); panel.more:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -(panel.contentTop + 20) - count * ROW_HEIGHT)
        panel.more:SetText(string.format(addon.L.MYAUCTIONS_MORE, #rows - count)); panel.more:Show()
    else panel.more:Hide() end
    if summary.undercut > 0 or summary.sold > 0 then
        panel.hint:ClearAllPoints(); panel.hint:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -(panel.contentTop + 20) - count * ROW_HEIGHT - (#rows > count and 17 or 0))
        panel.hint:SetText(addon.L.MYAUCTIONS_HINT); panel.hint:Show()
    else panel.hint:Hide() end
    local lines = math.max(1, count) * ROW_HEIGHT
    if #rows == 0 then
        panel.rows[1].label:SetText(addon.L.MYAUCTIONS_EMPTY); panel.rows[1].label:SetTextColor(unpack(GRAY)); panel.rows[1].label:Show()
        panel:SetHeight(panel.contentTop + 28)
    else panel:SetHeight(panel.contentTop + 20 + lines + (#rows > count and 18 or 0) + ((summary.undercut > 0 or summary.sold > 0) and 30 or 8)) end
    panel:ClearAllPoints(); panel:SetPoint("TOPLEFT", auction, "TOPRIGHT", 4, -30); panel:Show()
    MyAuctions.active = true
end

function MyAuctions:hide()
    addon.Timer.cancelAll(self.owner); self.timer = nil; self.active = false; self.queried = false
    clearLive()
    if inCombat() then self.hidePending = true; return false end
    self.hidePending = false
    if self.frame then self.frame:Hide() end
    return true
end

local function poll()
    if inCombat() then return true end
    local auction = _G and _G.AuctionHouseFrame
    local visible = addon.Settings.get("myAuctions") ~= false and shown(auction and auction.AuctionsFrame)
    if not visible then
        if addon.Settings.get("myAuctions") == false then MyAuctions:hide()
        else
            local wasActive = MyAuctions.active
            if MyAuctions.frame then MyAuctions.frame:Hide() end
            MyAuctions.active, MyAuctions.queried = false, false
            if wasActive then clearLive() end
        end
        return true
    end
    if not MyAuctions.queried then
        MyAuctions.queried = true
        addon.Compat.call("C_AuctionHouse.QueryOwnedAuctions", {})
    end
    render()
    return true
end

function MyAuctions:start()
    if not self.timer then self.timer = addon.Timer.every(0.5, poll, self.owner) end
end

addon.Modules:register("my-auctions", {
    onEnable = function()
        addon.Events:subscribe("my-auctions", "AUCTION_HOUSE_SHOW", function()
            MyAuctions:start()
        end)
        addon.Events:subscribe("my-auctions", "AUCTION_HOUSE_CLOSED", function() MyAuctions:hide() end)
        addon.Events:subscribe("my-auctions", "OWNED_AUCTIONS_UPDATED", function() if MyAuctions.active then render() end end)
        addon.Events:subscribe("my-auctions", "GOLDPILOT_LIVE_PRICE", function() if MyAuctions.active then render() end end)
        addon.Events:subscribe("my-auctions", "COMMODITY_SEARCH_RESULTS_UPDATED", function() if MyAuctions.active then render() end end)
        addon.Events:subscribe("my-auctions", "ITEM_SEARCH_RESULTS_UPDATED", function() if MyAuctions.active then render() end end)
        addon.Events:subscribe("my-auctions", "PLAYER_REGEN_ENABLED", function()
            if MyAuctions.hidePending then MyAuctions:hide(); return end
            poll()
        end)
        addon.Events:subscribe("my-auctions", "GOLDPILOT_SETTING_CHANGED", function(key, value)
            if key == "myAuctions" then
                if value then MyAuctions:start() else MyAuctions:hide() end
            end
        end)
    end,
})

return MyAuctions
