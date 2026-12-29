local _, addon = ...

local NowUI = {}
addon.NowUI = NowUI

local COLORS = {
    auction = { 0.35, 0.9, 0.4 }, vendor = { 1, 0.8, 0.25 }, mail = { 0.4, 0.75, 1 },
    elsewhere = { 0.75, 0.55, 1 }, trend_up = { 0.35, 0.9, 0.4 },
    trend_down = { 0.9, 0.45, 0.35 }, refresh = { 0.6, 0.6, 0.6 }, zone = { 0.95, 0.75, 0.3 },
    sell_now = { 0.35, 0.9, 0.4 }, sell_wait = { 0.9, 0.7, 0.3 },
    craft = { 0.45, 0.85, 1.0 },
}
local ICONS = {
    auction = "INV_Misc_Coin_01", vendor = "INV_Misc_Bag_10", mail = "INV_Letter_15",
    elsewhere = "INV_Box_01", trend_up = "INV_Misc_Coin_02",
    trend_down = "INV_Misc_Coin_06", refresh = "INV_Misc_Note_01", zone = "INV_Misc_Map_01",
    sell_now = "INV_Misc_Coin_02", sell_wait = "INV_Misc_PocketWatch_01",
    craft = "INV_Misc_Gear_01",
}
local AMOUNT_COLORS = { green = { 0.39, 0.9, 0.46 }, gold = { 1, 0.82, 0.4 } }

local SECTIONS = {
    { key = "auction", title = "NOW_SECTION_AUCTION", ids = { auction = true } },
    { key = "vendor", title = "NOW_SECTION_VENDOR", ids = { vendor = true } },
    { key = "mail", title = "NOW_SECTION_MAIL", ids = { mail = true, mail_other = true } },
    { key = "elsewhere", title = "NOW_SECTION_ELSEWHERE", ids = { elsewhere = true } },
    { key = "trend", title = "NOW_SECTION_TREND", ids = { trend_up = true, trend_down = true } },
    { key = "timing", title = "NOW_SECTION_TIMING", ids = { sell_now = true, sell_wait = true } },
    { key = "zone", title = "NOW_SECTION_ZONE", ids = { zone = true } },
    { key = "craft", title = "NOW_SECTION_CRAFT", ids = { craft = true } },
    { key = "refresh", title = "NOW_SECTION_REFRESH", ids = { refresh = true } },
}
local SECTION_OF = {}
for _, section in ipairs(SECTIONS) do
    for id in pairs(section.ids) do SECTION_OF[id] = section end
end

local function combat()
    return InCombatLockdown and InCombatLockdown()
end

local function visible()
    return addon.Main and addon.Main.frame and addon.Main.frame.IsShown and addon.Main.frame:IsShown()
end

local function currentTime()
    local ok, value = addon.Compat.call("time")
    return ok and tonumber(value) or 0
end

local function confidence(value)
    if value >= 0.75 then return addon.L.NOW_HIGH end
    if value >= 0.5 then return addon.L.NOW_MEDIUM end
    return addon.L.NOW_LOW
end

local function confidenceColor(value)
    if value >= 0.75 then return { 0.39, 0.9, 0.46 } end
    if value >= 0.5 then return { 1, 0.82, 0.4 } end
    return { 0.57, 0.57, 0.57 }
end

local function cardKey(card)
    return table.concat({ tostring(card.id or card.kind), tostring(card.char or ""), tostring(card.where or "") }, "|")
end

local function mapName(mapID)
    local ok, info = addon.Compat.call("C_Map.GetMapInfo", mapID)
    if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then return info.name end
    return string.format(addon.L.NOW_ZONE_UNKNOWN, mapID)
end

local function amount(card)
    if card.id == "refresh" then return "" end
    if (card.id == "mail" or card.id == "mail_other") and (card.gain or 0) <= 0 then
        local total = (card.mailCount or 0) > 0 and card.mailCount or (card.count or 0)
        return string.format(total == 1 and addon.L.NOW_MAIL_COUNT_ONE or addon.L.NOW_MAIL_COUNT, total)
    end
    local value = addon.Theme.money(math.abs(card.gain or 0))
    if card.id == "zone" then return "+" .. value .. addon.L.NOW_PER_HOUR end
    if card.id == "trend_up" or card.id == "trend_down" or card.id == "sell_now" or card.id == "sell_wait" then
        return (card.gain < 0 and "-" or "+") .. value
    end
    return "+" .. value
end

local function title(card)
    local L, id = addon.L, card.id
    if id == "auction" then return string.format(card.count == 1 and L.NOW_AUCTION_ONE or L.NOW_AUCTION, card.count) end
    if id == "vendor" then return string.format(card.count == 1 and L.NOW_VENDOR_ONE or L.NOW_VENDOR, card.count) end
    if id == "mail" then return L.NOW_MAIL end
    if id == "mail_other" then return string.format(L.NOW_MAIL_OTHER, card.char or "unknown") end
    if id == "elsewhere" then
        return string.format(card.where == "bank" and L.NOW_ELSEWHERE_BANK or L.NOW_ELSEWHERE_BAGS, card.char or "unknown")
    end
    if id == "trend_up" then return L.NOW_TREND_UP end
    if id == "trend_down" then return L.NOW_TREND_DOWN end
    if id == "sell_now" then return L.NOW_SELL_NOW end
    if id == "sell_wait" then return L.NOW_SELL_WAIT end
    if id == "craft" then return string.format(card.count == 1 and L.NOW_CRAFT_ONE or L.NOW_CRAFT, card.count) end
    if id == "zone" then return string.format(L.NOW_ZONE, mapName(card.mapID)) end
    return L.NOW_REFRESH
end

local function reason(card, current)
    local L = addon.L
    local id = card.id
    if id == "auction" then return card.crowded and L.NOW_REASON_CROWDED or L.NOW_REASON_AUCTION end
    if id == "vendor" then return L.NOW_REASON_VENDOR end
    if id == "mail" or id == "mail_other" then
        if card.count == 0 then return L.NOW_REASON_MAIL_GOLD end
        if card.gain > 0 then
            return string.format(card.count == 1 and L.NOW_REASON_MAIL_BOTH_ONE or L.NOW_REASON_MAIL_BOTH, card.count)
        end
        return string.format(card.count == 1 and L.NOW_REASON_MAIL_ITEMS_ONE or L.NOW_REASON_MAIL_ITEMS, card.count)
    end
    if id == "elsewhere" then
        if not card.seen or card.seen == 0 then
            return string.format(card.count == 1 and L.NOW_REASON_ELSEWHERE_ONE or L.NOW_REASON_ELSEWHERE, card.count)
        end
        local age = addon.Theme.age(current - card.seen)
        if card.count == 1 then return string.format(L.NOW_REASON_ELSEWHERE_SEEN_ONE, age) end
        return string.format(L.NOW_REASON_ELSEWHERE_SEEN, card.count, age)
    end
    if id == "trend_up" or id == "trend_down" then
        local percent = addon.Advice.defaults.trendPercent
        if card.count == 1 then return string.format(L.NOW_REASON_TREND_ONE, percent) end
        return string.format(L.NOW_REASON_TREND, card.count, percent)
    end
    if id == "sell_now" or id == "sell_wait" then
        local suffix = id == "sell_now" and "SELL_NOW" or "SELL_WAIT"
        local percent = addon.Advice.defaults.timingPercent
        if card.count == 1 then return string.format(L["NOW_REASON_" .. suffix .. "_ONE"], percent) end
        return string.format(L["NOW_REASON_" .. suffix], card.count, percent)
    end
    if id == "zone" then
        return string.format(L.NOW_REASON_ZONE, math.floor((tonumber(card.active) or 0) / 60))
    end
    if id == "craft" then return L.NOW_REASON_CRAFT end
    return string.format(card.count == 1 and L.NOW_REASON_REFRESH_ONE or L.NOW_REASON_REFRESH, card.count)
end

local function whyText(card, current)
    local L, id = addon.L, card.id
    if id == "auction" then
        local why = L.NOW_WHY_AUCTION
        if card.crowded then why = why .. " " .. L.NOW_WHY_CROWDED end
        return why
    end
    if id == "vendor" then return L.NOW_WHY_VENDOR end
    if id == "mail" or id == "mail_other" then
        if card.seen and card.seen > 0 then return string.format(L.NOW_WHY_MAIL, addon.Theme.age(current - card.seen)) end
        if id == "mail_other" then return string.format(L.NOW_WHY_MAIL_OTHER, card.char or "unknown") end
        return L.NOW_WHY_MAIL_NEVER
    end
    if id == "elsewhere" then
        local place = L[card.where == "bank" and "NOW_PLACE_BANK" or "NOW_PLACE_BAGS"]
        if card.seen and card.seen > 0 then
            return string.format(L.NOW_WHY_ELSEWHERE, card.char or "unknown", place, addon.Theme.age(current - card.seen))
        end
        return string.format(L.NOW_WHY_ELSEWHERE_NEVER, card.char or "unknown", place)
    end
    if id == "trend_up" or id == "trend_down" then return L.NOW_WHY_TREND end
    if id == "sell_now" then return L.NOW_WHY_SELL_NOW end
    if id == "sell_wait" then return L.NOW_WHY_SELL_WAIT end
    if id == "zone" then return L.NOW_WHY_ZONE end
    if id == "craft" then return L.NOW_WHY_CRAFT end
    return L.NOW_WHY_REFRESH
end

local function detailLines(card, current)
    local L, lines = addon.L, {}
    if card.id ~= "refresh" then
        local green = card.id == "auction" or card.id == "craft" or card.id == "sell_now" or card.id == "trend_up"
        lines[#lines + 1] = { kind = "entry", text = amount(card), meta = confidence(card.confidence or 0),
            color = green and AMOUNT_COLORS.green or AMOUNT_COLORS.gold,
            metaColor = confidenceColor(card.confidence or 0) }
    end
    lines[#lines + 1] = { kind = "head", text = L.NOW_WHY }
    lines[#lines + 1] = { kind = "text", text = whyText(card, current) }
    local hours = card.expires and math.floor((card.expires - current) / 3600)
    if hours and hours >= 0 and hours < 72 then
        lines[#lines + 1] = { kind = "text", text = string.format(L.NOW_MAIL_EXPIRES, math.max(1, hours)) }
    end
    if (card.id == "mail" or card.id == "mail_other") and not (card.mails and #card.mails > 0) then
        lines[#lines + 1] = { kind = "text", text = L.NOW_MAIL_OPEN }
    end
    if card.id == "zone" and card.items and #card.items > 0 then
        lines[#lines + 1] = { kind = "head", text = L.NOW_ZONES_TOP }
        for _, item in ipairs(card.items) do
            lines[#lines + 1] = { kind = "entry",
                text = string.format(L.NOW_ZONE_LINE, mapName(item.mapID), math.floor((tonumber(item.active) or 0) / 60)),
                meta = addon.Theme.money(item.value or 0) .. L.NOW_PER_HOUR }
        end
    elseif card.mails and #card.mails > 0 then
        lines[#lines + 1] = { kind = "head", text = L.NOW_MAILS }
        for _, mail in ipairs(card.mails) do
            local label = mail.name or L.NOW_MAIL_UNNAMED
            if mail.qty and mail.qty > 1 then label = label .. " ×" .. tostring(mail.qty) end
            lines[#lines + 1] = { kind = "entry", text = label,
                meta = (mail.money or 0) > 0 and addon.Theme.money(mail.money) or nil }
        end
        local more = (card.mailCount or 0) - #card.mails
        if more > 0 then lines[#lines + 1] = { kind = "entry", text = string.format(L.NOW_MORE, more) } end
    elseif card.items and #card.items > 0 then
        lines[#lines + 1] = { kind = "head", text = L.NOW_TOP }
        for _, item in ipairs(card.items) do
            local name = item.name or addon.InventoryUI.itemName(item.itemID, item.key)
            local right
            if card.id == "trend_up" or card.id == "trend_down" or card.id == "sell_now" or card.id == "sell_wait" then
                right = (item.percent < 0 and "-" or "+") .. tostring(math.abs(item.percent)) .. "%"
            else
                right = addon.Theme.money(math.abs(item.value or 0))
            end
            lines[#lines + 1] = { kind = "entry", text = name .. " ×" .. tostring(item.qty), meta = right }
        end
        if card.count > #card.items and card.id ~= "mail" and card.id ~= "mail_other" then
            lines[#lines + 1] = { kind = "entry", text = string.format(L.NOW_MORE, card.count - #card.items) }
        end
    end
    if card.oldest then
        lines[#lines + 1] = { kind = "entry", text = L.NOW_OLDEST, meta = addon.Theme.age(current - card.oldest) }
    end
    return lines
end

local function openInventory(card)
    if combat() then return end
    local ok, current = addon.Compat.call("UnitName", "player")
    addon.InventoryUI.account = card and card.char and card.char ~= "" and (not ok or card.char ~= current) or false
    addon.InventoryUI.filter = ""
    if addon.InventoryUI.filterBox then addon.InventoryUI.filterBox:SetText("") end
    addon.Main.tabsBar:select("inventory")
end

local function openCraft()
    if combat() then return end
    addon.Main.tabsBar:select("craft")
end

function NowUI:detailFor(row, current)
    self.selected = row.entry
    local card = row.entry.card
    local id = card.id
    local buttons = {}
    if id == "auction" or id == "vendor" or id == "elsewhere" then
        buttons[#buttons + 1] = { text = addon.L.NOW_VIEW_INVENTORY, onClick = function() openInventory(card) end }
    elseif id == "craft" then
        buttons[#buttons + 1] = { text = addon.L.NOW_OPEN_CRAFT, onClick = openCraft }
    end
    return { title = row.entry.title, lines = detailLines(card, current), buttons = buttons }
end

function NowUI:refresh()
    if combat() or not visible() or not self.page or addon.Main.activeTab ~= "now" then return false end
    GoldPilotCharDB = GoldPilotCharDB or {}
    if GoldPilotCharDB.nowAccount == nil then GoldPilotCharDB.nowAccount = false end
    self.scopeButton:SetText(GoldPilotCharDB.nowAccount and addon.L.INVENTORY_SCOPE_ACCOUNT
        or addon.L.INVENTORY_SCOPE_CHARACTER)
    local marketAge = addon.Market.age(addon.AuctionHouse.houseKey(), currentTime())
    if marketAge and marketAge > addon.Market.staleAfter then
        self.marketWarning:SetText(string.format(addon.L.MARKET_STALE, addon.Theme.age(marketAge)))
        self.marketWarning:Show()
    else self.marketWarning:Hide() end
    local db, current = GoldPilotDB or {}, currentTime()
    local charOk, char = addon.Compat.call("UnitName", "player")
    if not charOk or type(char) ~= "string" then char = "unknown" end
    local function quality(key)
        local link = db.links and db.links[key] or key
        local ok, _, _, itemQuality = addon.Compat.call("C_Item.GetItemInfo", link)
        if not ok then ok, _, _, itemQuality = addon.Compat.call("GetItemInfo", link) end
        return ok and itemQuality or nil
    end
    local built = addon.Refresh.cached("now", "advice:" .. tostring(GoldPilotCharDB.nowAccount), self.refreshCause or "manual", function()
        return addon.Advice.build({ db = db, houseKey = addon.AuctionHouse.houseKey(), char = char,
            now = current, quality = quality, account = GoldPilotCharDB.nowAccount,
            session = GoldPilotCharDB.session, auctionable = addon.ItemData.auctionable })
    end)
    self.refreshCause = nil
    local data = {}
    for i, card in ipairs(built.cards or {}) do
        if i > 6 then break end
        local id = card.id == "mail_other" and "mail" or card.id
        data[#data + 1] = { key = cardKey(card), card = card, title = title(card), reason = reason(card, current),
            right = amount(card), rightColor = COLORS[id], confidence = card.id == "refresh" and "" or confidence(card.confidence or 0),
            confidenceColor = confidenceColor(card.confidence or 0),
            icon = "Interface/Icons/" .. (ICONS[id] or ICONS.refresh), accent = COLORS[id] }
    end
    local sections, byKey = {}, {}
    for _, definition in ipairs(SECTIONS) do
        local section = { key = definition.key, title = addon.L[definition.title], rows = {} }
        sections[#sections + 1] = section
        byKey[definition.key] = section
    end
    for _, item in ipairs(data) do
        local definition = SECTION_OF[item.card.id] or SECTIONS[#SECTIONS]
        local row = {
            key = item.key,
            title = item.title,
            subtitle = item.reason,
            meta = item.right,
            metaColor = item.rightColor,
            icon = item.icon,
            entry = item,
            detail = function(selectedRow) return NowUI:detailFor(selectedRow, current) end,
        }
        local section = byKey[definition.key]
        section.rows[#section.rows + 1] = row
    end
    local activeSections = {}
    for _, section in ipairs(sections) do
        if #section.rows > 0 then
            section.count = #section.rows
            activeSections[#activeSections + 1] = section
        end
    end
    local emptyText = next(db.prices or {}) == nil and addon.L.NOW_EMPTY_SCAN or addon.L.NOW_EMPTY
    if #data == 0 then self.selected = nil end
    self.list:SetModel({ sections = activeSections, empty = { title = emptyText } })
    local totals = built.totals or {}
    self.widgets.metrics:setItems({
        { label = addon.L.NOW_METRIC_TOTAL, value = addon.Theme.money(totals.now or 0), color = { 0.5, 0.88, 0.54 } },
        { label = addon.L.NOW_METRIC_MAIL, value = addon.Theme.money(totals.mail or 0) },
        { label = addon.L.NOW_METRIC_ELSEWHERE, value = addon.Theme.money(totals.elsewhere or 0) },
        { label = addon.L.NOW_METRIC_PRICES,
            value = db.scan and type(db.scan.t) == "number" and type(db.scan.items) == "number"
                and addon.Theme.age(current - db.scan.t) or addon.L.NOW_NEVER },
    })
    return true
end

function NowUI:build(page)
    if self.page == page and page._nowBuilt then return self:refresh() end
    self.page, page._nowBuilt = page, true
    self.widgets = { metrics = addon.Widgets.metrics(page, {}) }
    addon.Widgets.placeMetrics(page, self.widgets.metrics)
    self.scopeButton = addon.Widgets.selector(page, 150)
    self.scopeButton:SetPoint("TOPLEFT", page, "TOPLEFT", 16, -100)
    self.marketWarning = page:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    self.marketWarning:SetPoint("LEFT", self.scopeButton, "RIGHT", 10, 0)
    self.marketWarning:SetWidth(540); self.marketWarning:SetWordWrap(false)
    self.marketWarning:SetJustifyH("LEFT")
    self.marketWarning:SetTextColor(0.8, 0.48, 0.24)
    self.marketWarning:Hide()
    self.scopeButton:SetOptions(
        function()
            return {
                { value = false, label = addon.L.INVENTORY_SCOPE_CHARACTER },
                { value = true, label = addon.L.INVENTORY_SCOPE_ACCOUNT },
            }
        end,
        function(value) return (GoldPilotCharDB and GoldPilotCharDB.nowAccount == true) == value end,
        function(value)
            if combat() then return end
            GoldPilotCharDB = GoldPilotCharDB or {}
            GoldPilotCharDB.nowAccount = value == true
            addon.Refresh.invalidate("now")
            self:refresh()
        end)
    local function hookScript(script, handler)
        if self.scopeButton.HookScript then self.scopeButton:HookScript(script, handler)
        else self.scopeButton:SetScript(script, handler) end
    end
    hookScript("OnEnter", function(button)
        GameTooltip:SetOwner(button, "ANCHOR_TOP")
        GameTooltip:AddLine(addon.L.NOW_SCOPE_HELP, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    hookScript("OnLeave", function() GameTooltip:Hide() end)
    self.list = addon.NativeList.New(page, { top = 132, card = "now" })
    if not self.list then return false end
    self.widgets.list = self.list
    return self:refresh()
end

addon.Main:registerTab("now", function(page) NowUI:build(page) end)

addon.Modules:register("now-ui", { onEnable = function()
    local function refresh(cause)
        addon.Refresh.invalidate("now")
        NowUI.refreshCause = cause
        if visible() and addon.Main.activeTab == "now" then
            addon.Refresh.schedule("now", cause, function() NowUI:refresh() end)
        end
    end
    for _, event in ipairs({ "BAG_UPDATE_DELAYED", "MAIL_INBOX_UPDATE", "GOLDPILOT_ITEMS_LOADED",
        "GOLDPILOT_PRICES_RECORDED", "GOLDPILOT_VENDOR_PRICES",
        "GOLDPILOT_SETTING_CHANGED",
        "AUCTION_HOUSE_CLOSED", "BANKFRAME_OPENED" }) do
        addon.Events:subscribe("now-ui", event, function() refresh(event) end)
    end
end })

return NowUI
