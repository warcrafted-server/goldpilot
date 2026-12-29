local _, addon = ...

local LIST_TOP = 132

local InventoryUI = { account = false, hideReserved = false, onlyWatched = false, filter = "" }
addon.InventoryUI = InventoryUI

local function inCombat()
    return InCombatLockdown and InCombatLockdown()
end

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

local function itemLookup(key, itemID)
    return type(key) == "string" and GoldPilotDB and GoldPilotDB.links and GoldPilotDB.links[key] or itemID
end

local function itemName(itemID, key)
    local lookup = itemLookup(key, itemID)
    local ok, name = addon.Compat.call("C_Item.GetItemInfo", lookup)
    if not ok then ok, name = addon.Compat.call("GetItemInfo", lookup) end
    if ok and type(name) == "string" and name ~= "" then return name end
    addon.Compat.call("C_Item.RequestLoadItemDataByID", itemID)
    return "[" .. itemID .. "]"
end

local function itemIcon(itemID, key)
    local lookup = itemLookup(key, itemID)
    local ok, icon = addon.Compat.call("C_Item.GetItemIconByID", lookup)
    if ok then return icon end
    ok, _, _, _, _, _, _, _, _, icon = addon.Compat.call("GetItemInfo", lookup)
    return ok and icon or nil
end

InventoryUI.itemName, InventoryUI.itemIcon = itemName, itemIcon

local function matches(name, filter)
    return filter == "" or string.find(string.lower(name), string.lower(filter), 1, true) ~= nil
end

local ACTION_COLORS = { auction = { 0.35, 0.9, 0.4 }, vendor = { 1, 0.8, 0.25 }, none = { 0.65, 0.65, 0.65 } }
local STALE_COLOR = { 0.5, 0.5, 0.5 }
local DIM = { 0.54, 0.54, 0.54 }
local LOSS_COLOR = { 0.9, 0.45, 0.35 }
local MAX_PLACES = 4

local SECTIONS = {
    { key = "auction", title = "INVENTORY_SECTION_AUCTION" },
    { key = "vendor", title = "INVENTORY_SECTION_VENDOR" },
    { key = "none", title = "INVENTORY_SECTION_NONE" },
    { key = "stale", title = "INVENTORY_SECTION_STALE" },
}

local function sectionKey(row)
    if row.stale then return "stale" end
    if row.action == "auction" then return "auction" end
    if row.action == "vendor" then return "vendor" end
    return "none"
end

local function formatRow(row)
    local name = itemName(row.itemID, row.key)
    local right = row.unitBest and addon.Theme.money(row.valueBest) or addon.L.INVENTORY_NO_PRICE
    local actionColor = row.action == "auction" and ACTION_COLORS.auction
        or row.action == "vendor" and ACTION_COLORS.vendor or nil
    local color = row.stale and STALE_COLOR or (row.action == "none" and ACTION_COLORS.none or nil)
    local marks = ""
    if row.reserved then marks = marks .. "|cffffd266[R]|r " end
    if row.watched then marks = marks .. "|cff66ccff[*]|r " end
    return {
        key = row.key, itemID = row.itemID, name = name,
        title = marks .. name,
        subtitle = "×" .. row.qty,
        meta = right,
        color = color,
        metaColor = row.stale and color or actionColor or color,
        icon = itemIcon(row.itemID, row.key),
        row = row,
    }
end

-- La ficha responde por orden: qué hago, cuánto gano, por qué y dónde lo tengo.
local function detailLines(row)
    local L, money = addon.L, addon.Theme.money
    local lines = {}
    local function head(title) lines[#lines + 1] = { kind = "head", text = title } end
    local function entry(label, meta, metaColor)
        lines[#lines + 1] = { kind = "entry", text = label, meta = meta, metaColor = metaColor }
    end

    entry(L.INVENTORY_BEST_OPTION, L["INVENTORY_ACTION_" .. string.upper(row.action)], ACTION_COLORS[row.action])
    if row.action ~= "none" then
        entry(string.format(L.INVENTORY_YOU_GET, row.qtySellable), money(row.valueBest))
    end

    head(L.INVENTORY_PER_UNIT)
    entry(L.TOOLTIP_ROW_VENDOR, row.vendorUnit and money(row.vendorUnit) or L.TOOLTIP_NO_VENDOR,
        row.vendorUnit and nil or DIM)
    local observation = row.qtyAuction > 0 and addon.Prices.get(GoldPilotDB or {}, addon.AuctionHouse.houseKey(), row.key)
    if observation then
        local cut = GoldPilotDB and GoldPilotDB.houses and GoldPilotDB.houses[addon.AuctionHouse.houseKey()]
        cut = cut and tonumber(cut.cut) or 0.05
        local net = math.floor(observation.p50 * (1 - cut))
        entry(L.TOOLTIP_ROW_LAST, money(observation.min))
        entry(L.TOOLTIP_ROW_MEDIAN, money(observation.p50))
        entry(string.format(L.INVENTORY_NET_UNIT, math.floor(cut * 100 + 0.5)), money(net))
        if row.vendorUnit and not row.stale then
            local gain = net - row.vendorUnit
            entry(L.INVENTORY_DIFFERENCE, (gain < 0 and "-" or "+") .. money(math.abs(gain)),
                gain > 0 and ACTION_COLORS.auction or LOSS_COLOR)
        end
        head(L.INVENTORY_MARKET)
        entry(L.TOOLTIP_ROW_FORSALE, string.format(L.TOOLTIP_UNITS, observation.qty))
        local age = addon.Theme.age(math.max(0, now() - observation.t))
        if row.stale then entry(L.INVENTORY_SEEN, age .. " - " .. L.TOOLTIP_STALE, DIM)
        else entry(L.INVENTORY_SEEN, age) end
    elseif row.qtyAuction > 0 then
        entry(L.TOOLTIP_ROW_AUCTION, L.TOOLTIP_NO_AUCTION, DIM)
    end

    head(L.INVENTORY_WHERE)
    for i, part in ipairs(row.breakdown) do
        if i > MAX_PLACES then
            entry(string.format(L.INVENTORY_MORE_PLACES, #row.breakdown - MAX_PLACES), "")
            break
        end
        entry(part.char .. " · " .. (part.where == "bags" and L.INVENTORY_BAGS or L.INVENTORY_BANK),
            tostring(part.qty))
    end
    if row.qtyReserved > 0 then entry(L.INVENTORY_RESERVED_COUNT, tostring(row.qtyReserved)) end
    if row.qtyBound > 0 then entry(L.INVENTORY_BOUND_COUNT, tostring(row.qtyBound)) end
    return lines
end

local function buttonHelp(button, text)
    if not button or not button.SetScript then return end
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(self.helpTitle or "", 1, 0.82, 0.2)
        GameTooltip:AddLine(text, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function reserve(ui)
    if inCombat() or not ui.selected then return end
    GoldPilotDB = GoldPilotDB or {}
    GoldPilotDB.reserved = GoldPilotDB.reserved or {}
    local selected = ui.selected
    local maxReserve = math.max(0, selected.qty - selected.qtyBound)
    if IsShiftKeyDown and IsShiftKeyDown() then
        local current = tonumber(GoldPilotDB.reserved[selected.key] or GoldPilotDB.reserved[selected.itemID]) or 0
        GoldPilotDB.reserved[selected.key] = math.min(maxReserve, current + 1)
        addon.Refresh.invalidate("inventory")
        ui:refresh()
        return
    end
    if selected.reserved then
        GoldPilotDB.reserved[selected.key] = nil
        GoldPilotDB.reserved[selected.itemID] = nil
        addon.Refresh.invalidate("inventory")
        ui:refresh()
        return
    end
    GoldPilotDB.reserved[selected.key] = math.min(maxReserve,
        (tonumber(GoldPilotDB.reserved[selected.key]) or 0) + selected.qty)
    addon.Refresh.invalidate("inventory")
    ui:refresh()
end

local function watch(ui)
    if inCombat() or not ui.selected then return end
    GoldPilotDB = GoldPilotDB or {}
    GoldPilotDB.watch = GoldPilotDB.watch or {}
    GoldPilotDB.watch[ui.selected.itemID] = not GoldPilotDB.watch[ui.selected.itemID] or nil
    addon.Refresh.invalidate("inventory")
    ui:refresh()
end

function InventoryUI:detailFor(row)
    local selected = row.entry
    self.selected = selected
    local name = row.name or itemName(selected.itemID, selected.key)
    return {
        title = name .. " ×" .. selected.qty,
        subtitle = "",
        lines = detailLines(selected),
        buttons = {
            { text = selected.reserved and addon.L.INVENTORY_UNRESERVE or addon.L.INVENTORY_RESERVE,
                onClick = function() reserve(self) end, enabled = true },
            { text = selected.watched and addon.L.INVENTORY_UNWATCH or addon.L.INVENTORY_WATCH,
                onClick = function() watch(self) end, enabled = true },
        },
    }
end

function InventoryUI:refresh()
    if inCombat() or not visible() or not self.page then return false end
    if addon.Main and addon.Main.activeTab ~= nil and addon.Main.activeTab ~= "inventory" then return false end
    GoldPilotDB = GoldPilotDB or {}
    local db = GoldPilotDB
    local key = addon.AuctionHouse.houseKey()
    local scope
    if not self.account then scope = currentCharacter() end
    local built = addon.Refresh.cached("inventory", tostring(key) .. ":" .. tostring(scope),
        self.refreshCause or "manual", function() return addon.Inventory.build(db, key, scope, now()) end)
    self.refreshCause = nil
    local sections, byKey = {}, {}
    for _, definition in ipairs(SECTIONS) do
        local section = { key = definition.key, title = addon.L[definition.title], rows = {} }
        sections[#sections + 1] = section
        byKey[definition.key] = section
    end
    local shown = {}
    for _, row in ipairs(built.rows) do
        if (not self.hideReserved or not row.reserved) and (not self.onlyWatched or row.watched) then
            local formatted = formatRow(row)
            if matches(formatted.name, self.filter) then
                shown[#shown + 1] = row
                local nativeRow = {
                    key = row.key,
                    title = formatted.title,
                    subtitle = formatted.subtitle,
                    meta = formatted.meta,
                    metaColor = formatted.metaColor,
                    color = formatted.color,
                    icon = formatted.icon,
                    name = formatted.name,
                    entry = row,
                    detail = function(selectedRow) return self:detailFor(selectedRow) end,
                }
                local section = byKey[sectionKey(row)]
                section.rows[#section.rows + 1] = nativeRow
            end
        end
    end
    local activeSections = {}
    for _, section in ipairs(sections) do
        if #section.rows > 0 then
            section.count = #section.rows
            activeSections[#activeSections + 1] = section
        end
    end
    self.page._inventoryRows = shown
    if #shown == 0 then self.selected = nil end
    local message = (#built.rows == 0 and next(db.prices or {}) == nil) and addon.L.INVENTORY_EMPTY_PRICES or addon.L.INVENTORY_EMPTY
    self.widgets.list:SetModel({ sections = activeSections, empty = { title = message } })
    self.widgets.metrics:setItems({
        { label = addon.L.INVENTORY_BEST, value = addon.Theme.money(built.totals.valueBest), color = { 0.5, 0.88, 0.54 } },
        { label = addon.L.INVENTORY_VENDOR_TOTAL, value = addon.Theme.money(built.totals.valueVendor) },
        { label = addon.L.INVENTORY_WITHOUT_PRICE, value = tostring(built.totals.withoutPrice) },
        { label = addon.L.INVENTORY_STALE, value = tostring(built.totals.stale) },
    })
    self.hideCheckbox:SetChecked(self.hideReserved)
    self.watchedCheckbox:SetChecked(self.onlyWatched)
    return true
end

function InventoryUI:build(page)
    if self.page == page and page._inventoryBuilt then return self:refresh() end
    self.page, page._inventoryBuilt = page, true
    page._inventoryRows = {}
    self.widgets = { metrics = addon.Widgets.metrics(page, {}) }
    addon.Widgets.placeMetrics(page, self.widgets.metrics)
    self.scopeButton = addon.Widgets.selector(page, 150)
    self.scopeButton:SetPoint("TOPLEFT", page, "TOPLEFT", 16, -100)
    self.scopeButton:SetOptions(
        function()
            return {
                { value = false, label = addon.L.INVENTORY_SCOPE_CHARACTER },
                { value = true, label = addon.L.INVENTORY_SCOPE_ACCOUNT },
            }
        end,
        function(value) return (self.account == true) == value end,
        function(value)
            if inCombat() then return end
            self.account = value == true
            self:refresh()
        end)
    self.hideCheckbox = addon.Widgets.checkbox(page, addon.L.INVENTORY_HIDE_RESERVED, self.hideReserved, function(value)
        if not inCombat() then self.hideReserved = value; self:refresh() end
    end)
    self.hideCheckbox:SetSize(24, 24)
    if self.hideCheckbox.label and self.hideCheckbox.label.SetFont then
        self.hideCheckbox.label:SetFont((STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"), 12, "")
    end
    self.hideCheckbox:SetPoint("TOPLEFT", page, "TOPLEFT", 176, -100)
    self.watchedCheckbox = addon.Widgets.checkbox(page, addon.L.INVENTORY_ONLY_WATCHED, self.onlyWatched, function(value)
        if not inCombat() then self.onlyWatched = value; self:refresh() end
    end)
    self.watchedCheckbox:SetSize(24, 24)
    if self.watchedCheckbox.label and self.watchedCheckbox.label.SetFont then
        self.watchedCheckbox.label:SetFont((STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"), 12, "")
    end
    self.watchedCheckbox:SetPoint("TOPLEFT", page, "TOPLEFT", 356, -100)
    self.filterBox = addon.Widgets.searchBox(page, 200, addon.L.INVENTORY_FILTER, function(value)
        if inCombat() then return end
        self.filter = value or ""
        self:refresh()
    end)
    self.filterBox:SetPoint("TOPRIGHT", page, "TOPRIGHT", -16, -100)
    self.filterClear = self.filterBox.clearButton
    self.list = addon.NativeList.New(page, { top = LIST_TOP, card = "inventory" })
    if not self.list then return false end
    self.widgets.list = self.list
    self.widgets.detail = self.list.detail
    local detailButtons = self.list.detail.buttons
    self.reserveButton, self.watchButton = detailButtons[1], detailButtons[2]
    self.reserveButton.helpTitle, self.watchButton.helpTitle = addon.L.INVENTORY_RESERVE, addon.L.INVENTORY_WATCH
    buttonHelp(self.reserveButton, addon.L.INVENTORY_RESERVE_HELP)
    buttonHelp(self.watchButton, addon.L.INVENTORY_WATCH_HELP)
    return self:refresh()
end

addon.Main:registerTab("inventory", function(page) InventoryUI:build(page) end)

addon.Modules:register("inventory-ui", {
    onEnable = function()
        local function refresh(event)
            addon.Refresh.invalidate("inventory")
            InventoryUI.refreshCause = event
            if visible() then addon.Refresh.schedule("inventory", event, function() InventoryUI:refresh() end) end
        end
        for _, event in ipairs({ "BAG_UPDATE_DELAYED", "GOLDPILOT_ITEMS_LOADED", "GOLDPILOT_PRICES_RECORDED",
            "GOLDPILOT_SETTING_CHANGED",
            "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED", "AUCTION_HOUSE_CLOSED" }) do
            addon.Events:subscribe("inventory-ui", event, function() refresh(event) end)
        end
    end,
})

return InventoryUI
