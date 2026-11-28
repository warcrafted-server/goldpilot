local _, addon = ...

local View = {}
addon.ShoppingView = View

local GREEN, RED, GRAY = { 0.4, 0.9, 0.4 }, { 1, 0.3, 0.25 }, { 0.65, 0.65, 0.65 }

local function label(parent, width, justify)
    local text = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetFont("Fonts/FRIZQT__.TTF", 10, "")
    text:SetWordWrap(false)
    if width then text:SetWidth(width) end
    if justify then text:SetJustifyH(justify) end
    return text
end

local function money(value)
    return value and addon.Theme.money(value) or addon.L.SHOP_NO_DATA
end

function View.render(panel, y, openItem)
    local db, house = GoldPilotDB or {}, addon.AuctionHouse.houseKey()
    local entries = addon.Shopping.list(db)
    local now = time()
    for _, entry in ipairs(entries) do
        local live = addon.LiveCheck.get(entry.itemID, now)
        entry.live = live
        if live and live.min then
            entry.result = { state = live.min <= entry.max and "buy" or "wait", price = live.min, source = "live", t = live.t }
        elseif live and live.gone then
            entry.result = { state = "wait", source = "live", gone = true, t = live.t }
        else entry.result = addon.Shopping.check(db, house, entry, now) end
    end
    table.sort(entries, function(a, b)
        local aBuy = a.result.state == "buy"
        local bBuy = b.result.state == "buy"
        if aBuy ~= bBuy then return aBuy end
        return a.itemID < b.itemID
    end)
    panel.shopping = panel.shopping or { rows = {} }
    panel.shopping.liveIDs = {}
    for index = 1, math.min(10, #entries) do panel.shopping.liveIDs[#panel.shopping.liveIDs + 1] = entries[index].itemID end
    -- Los widgets se reutilizan: se ocultan todos y solo se vuelve a mostrar lo que toca.
    View.hide(panel)
    local view = panel.shopping
    view.now = view.now or label(panel, 78, "RIGHT")
    view.max = view.max or label(panel, 74, "RIGHT")
    view.now:ClearAllPoints(); view.now:SetPoint("TOPRIGHT", panel, "TOPLEFT", 238, -y)
    view.max:ClearAllPoints(); view.max:SetPoint("TOPRIGHT", panel, "TOPLEFT", 316, -y)
    view.now:SetText(addon.L.SHOP_COL_NOW); view.max:SetText(addon.L.SHOP_COL_MAX)
    view.now:SetTextColor(unpack(GRAY)); view.max:SetTextColor(unpack(GRAY))
    if #entries > 0 then view.now:Show(); view.max:Show(); y = y + 18 end
    if #entries == 0 then
        view.empty = view.empty or label(panel, 380)
        view.empty:ClearAllPoints(); view.empty:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -y)
        view.empty:SetWordWrap(true); view.empty:SetText(addon.L.SHOP_EMPTY); view.empty:Show()
        y = y + 38
    else
        if view.empty then view.empty:Hide() end
        for index = 1, 10 do
            local entry = entries[index]
            local row = view.rows[index]
            if entry then
                if not row then
                    row = { name = label(panel, 150, "LEFT"), now = label(panel, 78, "RIGHT"), max = label(panel, 74, "RIGHT") }
                    row.button = addon.Widgets.frame("Button", nil, panel)
                    row.remove = addon.Widgets.frame("Button", nil, panel, "UIPanelButtonTemplate")
                    row.remove:SetSize(22, 18); row.remove:SetText("X")
                    row.remove:SetScript("OnClick", function(self) addon.Shopping.remove(GoldPilotDB, self.itemID); addon.DealsUI:refresh() end)
                    view.rows[index] = row
                end
                local name = addon.DealsUI.itemName(entry.itemID)
                local result = entry.result
                local rowY = -y
                row.name:ClearAllPoints(); row.name:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, rowY)
                row.name:SetText(addon.Widgets.truncate(name or ("#" .. entry.itemID), 22)); row.name:Show()
                row.now:ClearAllPoints(); row.now:SetPoint("TOPRIGHT", panel, "TOPLEFT", 238, rowY)
                row.now:SetText(result.gone and addon.L.SHOP_NONE_NOW or result.state == "unknown" and addon.L.SHOP_NO_DATA or (money(result.price) .. (result.source == "app" and " *" or "")))
                row.now:SetTextColor(unpack(result.state == "buy" and GREEN or result.state == "wait" and RED or GRAY)); row.now:Show()
                row.max:ClearAllPoints(); row.max:SetPoint("TOPRIGHT", panel, "TOPLEFT", 316, rowY)
                row.max:SetText(money(entry.max)); row.max:SetTextColor(unpack(GRAY)); row.max:Show()
                row.remove:ClearAllPoints(); row.remove:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -6, rowY + 3)
                row.remove.itemID = entry.itemID; row.remove:Show()
                row.button:ClearAllPoints(); row.button:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, rowY + 2)
                row.button:SetSize(350, 20); row.button:SetScript("OnClick", function() openItem({ itemID = entry.itemID }, 0) end); row.button:Show()
                y = y + 20
            elseif row then
                row.name:Hide(); row.now:Hide(); row.max:Hide(); row.button:Hide(); row.remove:Hide()
            end
        end
        if #entries > 10 then
            view.more = view.more or label(panel)
            view.more:ClearAllPoints(); view.more:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -y)
            view.more:SetText(string.format(addon.L.SHOP_MORE, #entries - 10)); view.more:Show(); y = y + 18
        elseif view.more then view.more:Hide() end
        local oldestApp
        for index = 1, math.min(10, #entries) do
            local result = entries[index].result
            if result.source == "app" and result.state ~= "unknown" then
                oldestApp = math.min(oldestApp or result.t, result.t)
            end
        end
        if oldestApp then
            view.appLegend = view.appLegend or label(panel, 380)
            view.appLegend:ClearAllPoints(); view.appLegend:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -y)
            view.appLegend:SetText(string.format(addon.L.SHOP_APP_LEGEND, addon.Theme.age(now - oldestApp)))
            view.appLegend:SetTextColor(unpack(GRAY)); view.appLegend:Show(); y = y + 16
        elseif view.appLegend then view.appLegend:Hide() end
    end
    return y
end

function View.hide(panel)
    local view = panel.shopping
    if not view then return end
    if view.now then view.now:Hide() end
    if view.max then view.max:Hide() end
    if view.empty then view.empty:Hide() end
    if view.more then view.more:Hide() end
    if view.appLegend then view.appLegend:Hide() end
    for _, row in ipairs(view.rows) do
        row.name:Hide(); row.now:Hide(); row.max:Hide(); row.button:Hide(); row.remove:Hide()
    end
end

return View
