local _, addon = ...

local TradingUI = { filter = "all", account = true, period = 30, search = "" }
addon.TradingUI = TradingUI

local GREEN, RED, GRAY = { 0.35, 0.9, 0.4 }, { 0.9, 0.45, 0.35 }, { 0.65, 0.65, 0.65 }
local GOLD, MUTED, SOFT = { 1, 0.82, 0.2 }, { 0.55, 0.5, 0.42 }, { 0.78, 0.72, 0.55 }
local UNKNOWN_ICON = "Interface/Icons/INV_Misc_QuestionMark"
local FILTERS = { "all", "resale", "stock", "personal" }

local function combat() return InCombatLockdown and InCombatLockdown() end
local function visible()
    return addon.Main and addon.Main.frame and addon.Main.frame.IsShown and addon.Main.frame:IsShown()
end
local function now()
    local ok, value = addon.Compat.call("time")
    return ok and tonumber(value) or 0
end
local function currentCharacter()
    local ok, name = addon.Compat.call("UnitName", "player")
    return ok and type(name) == "string" and name or "unknown"
end
local function signed(value)
    value = tonumber(value) or 0
    if value == 0 then return addon.Theme.money(0), GRAY end
    return (value < 0 and "-" or "+") .. addon.Theme.money(math.abs(value)), value > 0 and GREEN or RED
end
local function shortSigned(value)
    value = tonumber(value) or 0
    if value == 0 then return addon.Theme.shortMoney(0), GRAY end
    return (value < 0 and "-" or "+") .. addon.Theme.shortMoney(math.abs(value)), value > 0 and GREEN or RED
end
local function allEntries(db)
    local entries, years = {}, {}
    for key in pairs(db and db.ledger or {}) do years[#years + 1] = key end
    table.sort(years, function(a, b) return (tonumber(a) or 0) < (tonumber(b) or 0) end)
    for _, key in ipairs(years) do
        for _, entry in ipairs(db.ledger[key]) do entries[#entries + 1] = entry end
    end
    return entries
end
-- El cliente solo encuentra por nombre los objetos que ya tiene cargados; si no, queda para el próximo escaneo.
local function itemIcon(item)
    local itemID = item.itemID or addon.Ledger.itemID(GoldPilotDB, item.name)
    if not itemID then
        local ok, found = addon.Compat.call("C_Item.GetItemInfoInstant", item.name)
        if not ok or not tonumber(found) then ok, found = addon.Compat.call("GetItemInfoInstant", item.name) end
        itemID = ok and tonumber(found) or nil
        if itemID then addon.Ledger.learn(GoldPilotDB, item.name, itemID) end
    end
    return itemID and addon.InventoryUI.itemIcon(itemID) or UNKNOWN_ICON
end
local function filterLabel(filter)
    return addon.L["TRADING_FILTER_" .. string.upper(filter or "all")]
end
local function periodLabel(period)
    if period == 7 then return addon.L.LEDGER_PERIOD_7 end
    if period == 0 then return addon.L.LEDGER_PERIOD_ALL end
    return addon.L.LEDGER_PERIOD_30
end
local function include(item, filter)
    if filter == "personal" then return item.active and item.personal == true end
    if item.personal then return false end
    if filter == "stock" then return item.stock > 0 end
    if filter == "resale" then return item.active and (item.bought > 0 or item.resold > 0) end
    return item.active
end
local function detailLines(item, entries, account)
    local L, lines = addon.L, {}
    local function add(label, right, color, gap)
        lines[#lines + 1] = { text = label, right = right, color = SOFT, rightColor = color, gap = gap }
    end
    local function section(label)
        lines[#lines + 1] = { text = label, color = MUTED, size = 11, gap = 10 }
    end
    -- La ficha no tiene desplazamiento: cada bloque ocupa dos líneas y los vacíos no se pintan.
    local function block(label, count, total, color, subLabel, subValue)
        add(string.format(label, count), total, color, 10)
        if subLabel then add(subLabel, subValue, color) end
    end
    lines[#lines + 1] = { text = item.name, color = GOLD, size = 14 }
    local balance, balanceColor = signed(item.balance)
    add(L.LEDGER_BALANCE, balance, balanceColor)
    if item.sold > 0 then
        section(L.LEDGER_SALES)
        add(L.LEDGER_UNITS, tostring(item.sold))
        add(L.LEDGER_SALE_GROSS, addon.Theme.money(item.gross))
        add(L.LEDGER_CUT, addon.Theme.money(item.cut))
        add(L.LEDGER_DEPOSIT, addon.Theme.money(item.deposit))
        add(L.LEDGER_NET, addon.Theme.money(item.net), item.net > 0 and GREEN or item.net < 0 and RED or GRAY)
        add(L.LEDGER_AVERAGE, addon.Theme.money(math.floor(item.gross / item.sold)))
    end
    if item.bought > 0 then
        section(L.LEDGER_PURCHASES)
        add(L.LEDGER_UNITS, tostring(item.bought))
        add(L.LEDGER_SPENT, addon.Theme.money(item.spent))
        add(L.LEDGER_AVERAGE, addon.Theme.money(math.floor(item.spent / item.bought)))
    end
    if item.resold > 0 then
        local profit, color = signed(item.resaleProfit)
        local unit = signed(math.floor(item.resaleProfit / item.resold + 0.5))
        block(L.TRADING_RESOLD, item.resold, profit, color, L.TRADING_PER_UNIT, unit)
    end
    if item.vendorSold > 0 then add(string.format(L.TRADING_VENDOR, item.vendorSold), addon.Theme.money(item.vendorIncome), nil, 10) end
    if item.other > 0 then block(L.TRADING_OTHER, item.other, addon.Theme.money(item.otherIncome)) end
    if item.stock > 0 then
        block(L.TRADING_UNSOLD, item.stock, addon.Theme.money(item.stockCost))
        local id = item.itemID or addon.Ledger.itemID(GoldPilotDB, item.name)
        local price = id and addon.Valuation.value(GoldPilotDB or {}, addon.AuctionHouse.houseKey(), id, now()).ref
        if price then
            local estimated = item.stock * math.floor(price.price * (1 - addon.Sell.CUT))
            local possible, color = signed(estimated - item.stockCost)
            add(L.TRADING_ESTIMATED .. " " .. addon.Theme.badge(price.class), addon.Theme.money(estimated), color)
            add(L.TRADING_POSSIBLE, possible, color)
        else
            add(L.TRADING_ESTIMATED, L.TRADING_NO_PRICE, GRAY)
        end
    end
    if item.returned > 0 then add(L.LEDGER_RETURNED, tostring(item.returned), nil, 10) end
    local chars = {}
    if account then
        for name in pairs(item.chars) do chars[#chars + 1] = name end
        table.sort(chars)
    end
    if #chars > 1 then
        section(L.LEDGER_BY_CHARACTER)
        for _, name in ipairs(chars) do
            local value, color = signed(item.chars[name])
            add(name, value, color)
        end
    end
    section(L.LEDGER_RECENT)
    local kinds = { sell = L.LEDGER_SALE, buy = L.LEDGER_PURCHASE, return_ = L.LEDGER_RETURN }
    for i = 1, math.min(3, #entries) do
        local entry = entries[i]
        local kind = entry.kind == "return" and kinds.return_ or entry.kind == "sell" and entry.venue == "vendor" and L.LEDGER_VENDOR_SALE or kinds[entry.kind]
        local text = string.format(kind, tonumber(entry.qty) or 0)
        text = text .. " |cff8a8a8a" .. addon.Theme.age(math.max(0, now() - (tonumber(entry.t) or 0))) .. "|r"
        local net, netColor = signed(entry.net)
        add(text, net, netColor)
    end
    return lines
end
function TradingUI:refresh()
    if combat() or not visible() or not self.page or addon.Main.activeTab ~= "trading" then return false end
    GoldPilotDB, GoldPilotCharDB = GoldPilotDB or {}, GoldPilotCharDB or {}
    GoldPilotDB.personal = GoldPilotDB.personal or {}
    if GoldPilotCharDB.ledgerAccount == nil then GoldPilotCharDB.ledgerAccount = true end
    if GoldPilotCharDB.ledgerPeriod == nil then GoldPilotCharDB.ledgerPeriod = 30 end
    self.filter = GoldPilotCharDB.tradingFilter or "all"
    self.account = GoldPilotCharDB.ledgerAccount == true
    self.period = tonumber(GoldPilotCharDB.ledgerPeriod) or 30
    local since = self.period == 0 and 0 or now() - self.period * 86400
    local char
    if not self.account then char = currentCharacter() end
    local items, totals = addon.Trading.analyze(allEntries(GoldPilotDB), GoldPilotDB.personal,
        { since = since, char = char })
    table.sort(items, function(a, b)
        local aa, bb = math.abs(a.balance), math.abs(b.balance)
        if aa ~= bb then return aa > bb end
        if a.last ~= b.last then return a.last > b.last end
        return a.name < b.name
    end)
    local rows, selected = {}, nil
    local query = string.lower(self.search or "")
    for _, item in ipairs(items) do
        if include(item, self.filter) and (query == "" or string.find(string.lower(item.name or ""), query, 1, true)) then
            local right, color
            if self.filter == "stock" then right, color = string.format(addon.L.TRADING_STOCK_ROW, item.stock), GRAY
            elseif self.filter == "resale" and item.resold > 0 then right, color = signed(item.resaleProfit)
            else right, color = signed(item.balance) end
            rows[#rows + 1] = { key = item.name, text = item.name, right = right, rightColor = color,
                icon = itemIcon(item), item = item }
            if self.selectedName == item.name then selected = item end
        end
    end
    if not selected then
        if #rows > 0 then
            selected = rows[1].item
            self.selectedName = selected.name
        else
            self.selectedName = nil
        end
    end
    self.widgets.list.selected = self.selectedName
    self.widgets.list:setRows(rows)
    local resale, resaleColor = shortSigned(totals.resaleProfit)
    local balance, balanceColor = shortSigned(totals.ledgerBalance)
    self.widgets.metrics:setItems({
        { label = addon.L.LEDGER_GROSS, value = addon.Theme.shortMoney(totals.net) },
        { label = addon.L.LEDGER_SPENT, value = addon.Theme.shortMoney(totals.spent) },
        { label = addon.L.TRADING_RESALE, value = resale, color = resaleColor },
        { label = addon.L.TRADING_STOCK, value = addon.Theme.shortMoney(totals.stockCost) },
        { label = addon.L.LEDGER_BALANCE, value = balance, color = balanceColor },
    })
    for _, item in ipairs(self.widgets.metrics.items) do
        if item.value and item.value.SetFont then
            item.value:SetFont((STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"), 13, "")
        end
    end
    local hasRecords = false
    for _, year in pairs(GoldPilotDB.ledger or {}) do
        if #year > 0 then hasRecords = true; break end
    end
    if #rows == 0 then
        self.page.emptyText:SetText(hasRecords and addon.L.LEDGER_EMPTY_PERIOD or addon.L.TRADING_EMPTY)
        self.page.emptyText:Show()
    else
        self.page.emptyText:Hide()
    end
    self.filterButton:SetText(filterLabel(self.filter))
    self.periodButton:SetText(periodLabel(self.period))
    self.scopeButton:SetText(self.account and addon.L.INVENTORY_SCOPE_ACCOUNT or addon.L.INVENTORY_SCOPE_CHARACTER)
    self.personalButton:SetEnabled(selected ~= nil)
    self.personalButton:SetText(selected and selected.personal and addon.L.TRADING_UNMARK_PERSONAL or addon.L.TRADING_MARK_PERSONAL)
    if selected then
        self.widgets.detail:setLines(detailLines(selected,
            addon.Ledger.entries(GoldPilotDB, since, char, selected.name, 3), self.account))
    else
        self.widgets.detail:setLines({ { text = addon.L.TRADING_PICK, color = GRAY } })
    end
    return true
end

function TradingUI:build(page)
    if self.page == page and page._tradingBuilt then return self:refresh() end
    self.page, page._tradingBuilt = page, true
    self.widgets = { list = addon.Widgets.list(page, nil, 372), detail = addon.Widgets.detail(page),
        metrics = addon.Widgets.metrics(page, {}) }
    self.widgets.list:ClearAllPoints()
    self.widgets.list:SetPoint("TOPLEFT", page, "TOPLEFT", 20, -108)
    self.widgets.list:SetSize(372, 336)
    self.widgets.detail:ClearAllPoints()
    self.widgets.detail:SetPoint("TOPLEFT", page, "TOPLEFT", 424, -104)
    self.widgets.detail:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -14, 62)
    self.widgets.detail.contentWidth = 298
    self.widgets.metrics:ClearAllPoints()
    self.widgets.metrics:SetPoint("TOPLEFT", page, "TOPLEFT", 76, -12)
    self.widgets.metrics.contentWidth = 668
    local background = addon.Widgets.panel(page, self.widgets.list.GetFrameLevel and self.widgets.list:GetFrameLevel() - 1)
    background:SetPoint("TOPLEFT", page, "TOPLEFT", 14, -104)
    background:SetPoint("BOTTOMRIGHT", page, "BOTTOMLEFT", 418, 34)
    page.emptyText = background:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    page.emptyText:SetPoint("CENTER", background, "CENTER", 0, 0)
    if page.emptyText.SetWidth then page.emptyText:SetWidth(340) end
    page.emptyText:Hide()
    self.filterButton = addon.Widgets.selector(page, 150)
    self.filterButton:SetPoint("TOPLEFT", page, "TOPLEFT", 16, -72)
    self.filterButton:SetScript("OnClick", function()
        if combat() then return end
        local index = 1
        for i, key in ipairs(FILTERS) do if key == self.filter then index = i end end
        GoldPilotCharDB = GoldPilotCharDB or {}
        GoldPilotCharDB.tradingFilter = FILTERS[index % #FILTERS + 1]
        self:refresh()
    end)
    self.periodButton = addon.Widgets.selector(page, 150)
    self.periodButton:SetPoint("TOPLEFT", page, "TOPLEFT", 176, -72)
    self.periodButton:SetScript("OnClick", function()
        if combat() then return end
        local periods = { 7, 30, 0 }
        local current = GoldPilotCharDB and tonumber(GoldPilotCharDB.ledgerPeriod) or 30
        local index = current == 7 and 1 or current == 30 and 2 or 3
        GoldPilotCharDB = GoldPilotCharDB or {}
        GoldPilotCharDB.ledgerPeriod = periods[index % #periods + 1]
        self:refresh()
    end)
    self.scopeButton = addon.Widgets.selector(page, 150)
    self.scopeButton:SetPoint("TOPLEFT", page, "TOPLEFT", 336, -72)
    self.scopeButton:SetScript("OnClick", function()
        if combat() then return end
        GoldPilotCharDB = GoldPilotCharDB or {}
        GoldPilotCharDB.ledgerAccount = GoldPilotCharDB.ledgerAccount ~= true
        self:refresh()
    end)
    self.filterBox = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
    self.filterBox:SetSize(190, 24)
    self.filterBox:SetPoint("TOPRIGHT", page, "TOPRIGHT", -16, -72)
    if self.filterBox.SetAutoFocus then self.filterBox:SetAutoFocus(false) end
    local hint = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hint:SetPoint("LEFT", self.filterBox, "LEFT", 8, 0)
    if hint.SetTextColor then hint:SetTextColor(0.5, 0.5, 0.5) end
    hint:SetText(addon.L.INVENTORY_FILTER)
    self.filterHint = hint
    local function updateFilterHint(box)
        local empty = ((box and box:GetText()) or "") == ""
        if empty and not (box and box.HasFocus and box:HasFocus()) then hint:Show() else hint:Hide() end
        if self.filterClear and self.filterClear.SetShown then self.filterClear:SetShown(not empty) end
    end
    self.filterBox:SetScript("OnTextChanged", function(box)
        updateFilterHint(box)
        if combat() then return end
        self.search = box:GetText() or ""
        self:refresh()
    end)
    self.filterBox:SetScript("OnEditFocusGained", function() hint:Hide() end)
    self.filterBox:SetScript("OnEditFocusLost", updateFilterHint)
    self.filterBox:SetScript("OnEscapePressed", function(box)
        box:SetText("")
        if box.ClearFocus then box:ClearFocus() end
    end)
    self.filterBox:SetScript("OnEnterPressed", function(box) if box.ClearFocus then box:ClearFocus() end end)
    self.filterClear = addon.Widgets.frame("Button", nil, self.filterBox)
    self.filterClear:SetSize(18, 18)
    self.filterClear:SetPoint("RIGHT", self.filterBox, "RIGHT", -4, 0)
    if self.filterClear.SetNormalFontObject then self.filterClear:SetNormalFontObject("GameFontNormalSmall") end
    self.filterClear:SetText("x")
    self.filterClear:Hide()
    self.filterBox.clearButton = self.filterClear
    self.filterClear:SetScript("OnClick", function()
        if combat() then return end
        self.filterBox:SetText("")
        self.search = ""
        updateFilterHint(self.filterBox)
        self:refresh()
    end)
    updateFilterHint(self.filterBox)
    self.personalButton = addon.Widgets.frame("Button", nil, page, "UIPanelButtonTemplate")
    self.personalButton:SetSize(322, 24)
    self.personalButton:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 424, 34)
    self.personalButton:SetScript("OnClick", function()
        if combat() or not self.selectedName then return end
        GoldPilotDB = GoldPilotDB or {}
        GoldPilotDB.personal = GoldPilotDB.personal or {}
        if GoldPilotDB.personal[self.selectedName] then GoldPilotDB.personal[self.selectedName] = nil
        else GoldPilotDB.personal[self.selectedName] = true end
        self:refresh()
    end)
    self.note = page:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    self.note:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 424, 8)
    self.note:SetWidth(320)
    self.note:SetText(addon.L.TRADING_NOTE)
    if self.note.SetTextColor then self.note:SetTextColor(0.55, 0.55, 0.55) end
    self.widgets.list.onSelect = function(row)
        if combat() then return end
        self.selectedName = row.item.name
        self:refresh()
    end
    return self:refresh()
end

addon.Main:registerTab("trading", function(page) TradingUI:build(page) end, addon.L.TAB_TRADING)

addon.Modules:register("trading-ui", { onEnable = function()
    local delays = { MAIL_INBOX_UPDATE = 1, GET_ITEM_INFO_RECEIVED = 0.1 }
    for _, event in ipairs({ "MAIL_INBOX_UPDATE", "MAIL_CLOSED", "GET_ITEM_INFO_RECEIVED" }) do
        addon.Events:subscribe("trading-ui", event, function()
            if visible() and addon.Main.activeTab == "trading" then TradingUI:refresh() end
        end, delays[event] or 1)
    end
end })

return TradingUI
