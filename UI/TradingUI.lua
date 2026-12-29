local _, addon = ...

-- Página «Negocio»: dos vistas con su botón, Comercio (por objeto) y Ganancias (el informe de UI/ProfitUI.lua).
local TradingUI = { view = "trading", filter = "all", account = true, period = 30, search = "" }
addon.TradingUI = TradingUI

local GREEN, RED, GRAY = { 0.35, 0.9, 0.4 }, { 0.9, 0.45, 0.35 }, { 0.65, 0.65, 0.65 }
local GOLD, MUTED, SOFT = { 1, 0.82, 0.2 }, { 0.49, 0.49, 0.49 }, { 0.68, 0.68, 0.68 }
local UNKNOWN_ICON = "Interface/Icons/INV_Misc_QuestionMark"
local FILTERS = { "all", "resale", "stock", "personal" }
local SECTIONS = { "PERSONAL", "STOCK", "GAIN", "LOSS", "OTHER" }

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
local function sectionKey(item)
    if item.personal then return "personal" end
    if item.stock > 0 then return "stock" end
    if item.balance > 0 then return "gain" end
    if item.balance < 0 then return "loss" end
    return "other"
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
    lines[#lines].box = (tonumber(item.balance) or 0) > 0 and "green" or "dark"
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
    if combat() or not visible() or not self.page or addon.Main.activeTab ~= "trading"
        or self.view ~= "trading" then return false end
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
    local refreshCause = self.refreshCause or "manual"
    local cacheKey = tostring(self.period) .. ":" .. tostring(char)
    local analysis = addon.Refresh.cached("trading", cacheKey, refreshCause, function()
        local items, totals = addon.Trading.analyze(allEntries(GoldPilotDB), GoldPilotDB.personal,
            { since = since, char = char })
        return { items = items, totals = totals }
    end)
    self.refreshCause = nil
    local items, totals = analysis.items, analysis.totals
    table.sort(items, function(a, b)
        local aa, bb = math.abs(a.balance), math.abs(b.balance)
        if aa ~= bb then return aa > bb end
        if a.last ~= b.last then return a.last > b.last end
        return a.name < b.name
    end)
    local sections, byKey, selected = {}, {}, nil
    for _, key in ipairs(SECTIONS) do
        local section = { key = string.lower(key), title = addon.L["TRADING_SECTION_" .. key], rows = {} }
        sections[#sections + 1], byKey[section.key] = section, section
    end
    local query = string.lower(self.search or "")
    for _, item in ipairs(items) do
        if include(item, self.filter) and (query == "" or string.find(string.lower(item.name or ""), query, 1, true)) then
            local right, color
            if self.filter == "stock" then right, color = string.format(addon.L.TRADING_STOCK_ROW, item.stock), GRAY
            elseif self.filter == "resale" and item.resold > 0 then right, color = signed(item.resaleProfit)
            else right, color = signed(item.balance) end
            local nativeRow = { key = item.name, name = item.name, title = item.name, meta = right, metaColor = color,
                icon = itemIcon(item), item = item,
                -- Solo al enseñarla: recorre todo el libro de cuentas.
                detail = function(row)
                    local ledgerEntries = addon.Ledger.entries(GoldPilotDB, since, char, item.name, 3)
                    local detail = detailLines(item, ledgerEntries, self.account)
                    local lines = {}
                    for _, line in ipairs(detail) do
                        if line.right then
                            lines[#lines + 1] = { kind = "entry", text = line.text, meta = line.right, color = line.color, metaColor = line.rightColor }
                        else
                            lines[#lines + 1] = { kind = line.size and "head" or "text", text = line.text, color = line.color }
                        end
                    end
                    lines[#lines + 1] = { kind = "text", text = addon.L.TRADING_NOTE }
                    return { title = row.item.name, lines = lines, buttons = { {
                        text = row.item.personal and addon.L.TRADING_UNMARK_PERSONAL or addon.L.TRADING_MARK_PERSONAL,
                        enabled = true,
                        onClick = function()
                            if combat() then return end
                            GoldPilotDB.personal[row.item.name] = row.item.personal and nil or true
                            addon.Refresh.invalidate("trading")
                            self:refresh()
                        end,
                    } } }
                end }
            local section = byKey[sectionKey(item)]
            section.rows[#section.rows + 1] = nativeRow
            if self.selectedName == item.name then selected = item end
        end
    end
    local activeSections, count = {}, 0
    for _, section in ipairs(sections) do
        if #section.rows > 0 then section.count = #section.rows; activeSections[#activeSections + 1] = section; count = count + #section.rows end
    end
    if not selected then
        if count > 0 then
            selected = activeSections[1].rows[1].item
            self.selectedName = selected.name
        else
            self.selectedName = nil
        end
    end
    local hasRecords = false
    for _, year in pairs(GoldPilotDB.ledger or {}) do
        if #year > 0 then hasRecords = true; break end
    end
    self.widgets.list.selectedKey = self.selectedName
    self.widgets.list:SetModel({ sections = activeSections,
        empty = { title = hasRecords and addon.L.LEDGER_EMPTY_PERIOD or addon.L.TRADING_EMPTY } })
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
    self.filterButton:SetText(filterLabel(self.filter))
    self.periodButton:SetText(periodLabel(self.period))
    self.scopeButton:SetText(self.account and addon.L.INVENTORY_SCOPE_ACCOUNT or addon.L.INVENTORY_SCOPE_CHARACTER)
    return true
end

function TradingUI:build(page)
    if self.page == page and page._tradingBuilt then return self:refresh() end
    self.page, page._tradingBuilt = page, true
    self.widgets = { metrics = addon.Widgets.metrics(page, {}) }
    addon.Widgets.placeMetrics(page, self.widgets.metrics)
    self.widgets.list = addon.NativeList.New(page, { top = 132, card = "trading" })
    self.widgets.detail = self.widgets.list and self.widgets.list.detail
    if not self.widgets.list then return false end
    self.filterButton = addon.Widgets.selector(page, 150)
    self.filterButton:SetPoint("TOPLEFT", page, "TOPLEFT", 16, -100)
    self.filterButton:SetOptions(
        function()
            local options = {}
            for _, key in ipairs(FILTERS) do
                options[#options + 1] = { value = key, label = filterLabel(key) }
            end
            return options
        end,
        function(value) return self.filter == value end,
        function(value)
            if combat() then return end
            GoldPilotCharDB = GoldPilotCharDB or {}
            GoldPilotCharDB.tradingFilter = value
            self:refresh()
        end)
    self.periodButton = addon.Widgets.selector(page, 150)
    self.periodButton:SetPoint("TOPLEFT", page, "TOPLEFT", 176, -100)
    self.periodButton:SetOptions(
        function()
            local options = {}
            for _, value in ipairs({ 7, 30, 0 }) do
                options[#options + 1] = { value = value, label = periodLabel(value) }
            end
            return options
        end,
        function(value) return self.period == value end,
        function(value)
            if combat() then return end
            GoldPilotCharDB = GoldPilotCharDB or {}
            GoldPilotCharDB.ledgerPeriod = value
            self:refresh()
        end)
    self.scopeButton = addon.Widgets.selector(page, 150)
    self.scopeButton:SetPoint("TOPLEFT", page, "TOPLEFT", 336, -100)
    self.scopeButton:SetOptions(
        function()
            return {
                { value = false, label = addon.L.INVENTORY_SCOPE_CHARACTER },
                { value = true, label = addon.L.INVENTORY_SCOPE_ACCOUNT },
            }
        end,
        function(value) return self.account == value end,
        function(value)
            if combat() then return end
            GoldPilotCharDB = GoldPilotCharDB or {}
            GoldPilotCharDB.ledgerAccount = value == true
            self:refresh()
        end)
    self.filterBox = addon.Widgets.searchBox(page, 190, addon.L.INVENTORY_FILTER, function(value)
        if combat() then return end
        self.search = value or ""
        self:refresh()
    end)
    self.filterBox:SetPoint("TOPRIGHT", page, "TOPRIGHT", -16, -100)
    self.filterHint = self.filterBox.hint
    self.filterClear = self.filterBox.clearButton
    self.widgets.list.onSelect = function(row)
        if combat() then return end
        self.selectedName = row.name
        self:refresh()
    end
    return self:refresh()
end

local function paintView(self)
    for name, view in pairs(self.views) do
        local active = name == self.view
        view.frame:SetShown(active)
        if active then view.button:LockHighlight() else view.button:UnlockHighlight() end
        view.button.active = active
    end
    if self.view == "profit" then return addon.ProfitUI:buildPage(self.views.profit.frame) end
    return self:build(self.views.trading.frame)
end

function TradingUI:selectView(name)
    if combat() or not self.views or not self.views[name] then return false end
    self.view = name
    paintView(self)
    return true
end

function TradingUI:buildViews(page)
    if not self.views then
        self.views = {}
        for index, view in ipairs({ { "trading", addon.L.TAB_TRADING }, { "profit", addon.L.TAB_PROFIT } }) do
            local frame = CreateFrame("Frame", nil, page)
            frame:SetAllPoints(page)
            local button = addon.Native.Button(page, view[2], 110, function() self:selectView(view[1]) end)
            -- A la derecha del logo, que tapa la esquina.
            button:SetPoint("TOPLEFT", page, "TOPLEFT", 76 + (index - 1) * 114, -10)
            self.views[view[1]] = { frame = frame, button = button }
        end
    end
    return paintView(self)
end

function TradingUI:open(view)
    if combat() then return addon.Main:show() end
    self.view = view
    if not addon.Main:show() then return false end
    addon.Main.selectTab("trading")
    return true
end

addon.Main:registerTab("trading", function(page) TradingUI:buildViews(page) end, addon.L.TAB_BUSINESS)

addon.Modules:register("trading-ui", { onEnable = function()
    for _, event in ipairs({ "MAIL_INBOX_UPDATE", "MAIL_CLOSED", "GOLDPILOT_ITEMS_LOADED",
        "GOLDPILOT_PROFIT_CHANGED" }) do
        addon.Events:subscribe("trading-ui", event, function()
            addon.Refresh.invalidate("trading")
            TradingUI.refreshCause = event
            if visible() and addon.Main.activeTab == "trading" and TradingUI.view == "trading" then
                addon.Refresh.schedule("trading", event, function() TradingUI:refresh() end)
            end
        end)
    end
end })

return TradingUI
