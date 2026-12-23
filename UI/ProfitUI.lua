local _, addon = ...

-- Pestaña «GP Ganancias»: informe del negocio a partir del registro de addon.Profit
-- (Engine/Ledger.lua y UI/Ledger.lua de AHBot): por periodo, por objeto y por semanas o
-- meses. Solo lee el registro; no arranca la vigilancia ni consultas en vivo. Se usa en la
-- subasta y, con el mismo constructor, en la ventana /gpilot.
local ProfitUI = { period = "today", group = "items", DISPLAY_MODE = { "GoldPilotProfitContent" } }
addon.ProfitUI = ProfitUI

local L = addon.L
local ROW_HEIGHT, TOP_ROWS, BOTTOM_SPACE = 22, 126, 32
local NAME_MIN = 120
local GROUPS = { "items", "weeks", "months" }
local MONTHS = 13
local DASH = "—"
local DIM_COLOR = { 0.42, 0.42, 0.44 }
local STOCK_COLOR = { 0.9, 0.72, 0.29 }
local LOST_COLOR = { 1, 0.3, 0.3 }

-- Columnas numéricas, de derecha a izquierda; las de prioridad 2 se ocultan si no caben.
local COLUMNS = {
    { key = "profit", label = "PROFIT_COL_PROFIT", width = 96, priority = 1 },
    { key = "revenue", label = "PROFIT_COL_REVENUE", width = 90, priority = 2 },
    { key = "sold", label = "PROFIT_COL_SOLD", width = 62, priority = 1 },
    { key = "spent", label = "PROFIT_COL_SPENT", width = 90, priority = 2 },
    { key = "bought", label = "PROFIT_COL_BOUGHT", width = 72, priority = 1 },
    { key = "lost", label = "PROFIT_COL_LOST", width = 80, priority = 1 },
    { key = "stock", label = "PROFIT_COL_STOCK", width = 74, priority = 2 },
}

-- De izquierda a derecha, en el orden en que se dibujan.
local PERIODS = {
    { value = "today", label = "PROFIT_PERIOD_TODAY" },
    { value = "week", label = "PROFIT_PERIOD_WEEK" },
    { value = "month", label = "PROFIT_PERIOD_MONTH" },
    { value = "d7", label = "PROFIT_PERIOD_7" },
    { value = "d30", label = "PROFIT_PERIOD_30" },
}

local function combat()
    return InCombatLockdown and InCombatLockdown()
end

local function money(value) return addon.Profit.money(value or 0) end

local function periodLabel(period)
    for _, entry in ipairs(PERIODS) do
        if entry.value == period then return L[entry.label] end
    end
    return L.PROFIT_PERIOD_TODAY
end

local function groupLabel(group)
    if group == "weeks" then return L.PROFIT_GROUP_WEEKS end
    if group == "months" then return L.PROFIT_GROUP_MONTHS end
    return L.PROFIT_GROUP_ITEMS
end

local function fontString(parent, template, justify)
    local text = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    text:SetWordWrap(false)
    if justify then text:SetJustifyH(justify) end
    return text
end

-- Calcula qué columnas caben y su posición (desplazamiento desde la derecha).
local function layout(width)
    local positions, x = {}, 8
    for _, column in ipairs(COLUMNS) do
        local fits = width - (x + column.width) >= NAME_MIN + 30
        if column.priority == 1 or fits then
            positions[column.key] = x
            x = x + column.width + 6
        end
    end
    return positions, x
end

local function placeColumns(parent, texts, positions, nameRight, y, height)
    for _, column in ipairs(COLUMNS) do
        local text = texts[column.key]
        local x = positions[column.key]
        text:ClearAllPoints()
        if x then
            text:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -x, y)
            text:SetSize(column.width, height)
            text:Show()
        else
            text:Hide()
        end
    end
    texts.name:ClearAllPoints()
    texts.name:SetPoint("TOPLEFT", parent, "TOPLEFT", 28, y)
    texts.name:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -nameRight, y)
    texts.name:SetHeight(height)
end

local function showTooltip(row)
    local entry = row.entry
    if not entry then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    local ok = entry.itemID ~= nil and pcall(GameTooltip.SetItemByID, GameTooltip, entry.itemID)
    if not ok then GameTooltip:SetText(entry.name or entry.label or "?") end
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine(L.PROFIT_COL_BOUGHT, tostring(entry.bought or 0), 0.4, 0.9, 0.4, 1, 1, 1)
    GameTooltip:AddDoubleLine(L.PROFIT_COL_SOLD, tostring(entry.sold or 0), 0.4, 0.9, 0.4, 1, 1, 1)
    GameTooltip:AddDoubleLine(L.PROFIT_COL_STOCK, tostring(entry.stock or 0), 0.6, 0.6, 0.6, 1, 1, 1)
    GameTooltip:AddDoubleLine(L.PROFIT_COL_LOST, money(entry.lost), 1, 0.4, 0.4, 1, 1, 1)
    GameTooltip:Show()
end

local function createRow(content, index)
    local row = CreateFrame("Button", nil, content)
    row:SetHeight(ROW_HEIGHT)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 8, -(TOP_ROWS + (index - 1) * ROW_HEIGHT))
    row:SetPoint("RIGHT", content, "RIGHT", -8, 0)
    if index % 2 == 0 then
        local stripe = row:CreateTexture(nil, "BACKGROUND")
        stripe:SetAllPoints()
        stripe:SetColorTexture(0.13, 0.13, 0.23, 0.45)
    end
    row:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight", "ADD")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", row, "LEFT", 4, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.texts = { name = fontString(row, "GameFontHighlight", "LEFT") }
    for _, column in ipairs(COLUMNS) do row.texts[column.key] = fontString(row, "GameFontHighlightSmall", "RIGHT") end
    row:RegisterForClicks("RightButtonUp")
    row:SetScript("OnClick", function(self, button)
        local itemID = self.entry and self.entry.itemID
        if itemID and addon.BlacklistUI.isAddClick(button) then addon.BlacklistUI.addFromClick(itemID) end
    end)
    row:SetScript("OnEnter", showTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function visibleRows(content)
    return math.max(1, math.floor((content:GetHeight() - TOP_ROWS - BOTTOM_SPACE) / ROW_HEIGHT))
end

local function updateScroll(content, total, count, offset)
    local track, thumb = content.scrollTrack, content.scrollThumb
    if not track or not thumb then return end
    if total <= count then
        track:Hide()
        thumb:Hide()
        return
    end
    local trackHeight = math.max(1, count * ROW_HEIGHT)
    local thumbHeight = math.max(12, math.floor(trackHeight * count / total + 0.5))
    if thumbHeight > trackHeight then thumbHeight = trackHeight end
    local maxOffset = math.max(1, total - count)
    local travel = math.max(0, trackHeight - thumbHeight)
    local y = math.floor(travel * (offset / maxOffset) + 0.5)
    if track.ClearAllPoints then track:ClearAllPoints() end
    track:SetPoint("TOPRIGHT", content, "TOPRIGHT", -2, -TOP_ROWS)
    track:SetSize(4, trackHeight)
    track:Show()
    if thumb.ClearAllPoints then thumb:ClearAllPoints() end
    thumb:SetPoint("TOPRIGHT", content, "TOPRIGHT", -2, -(TOP_ROWS + y))
    thumb:SetSize(4, thumbHeight)
    thumb:Show()
end

-- Verde si se gana, rojo si se pierde.
local function paintProfit(text, value)
    text:SetText(money(value))
    if value > 0 then text:SetTextColor(0.2, 0.9, 0.2)
    elseif value < 0 then text:SetTextColor(1, 0.3, 0.3)
    else text:SetTextColor(0.85, 0.85, 0.85) end
end

local function touch()
    if ProfitUI.frame then ProfitUI.frame.dirty = true end
    if ProfitUI.mainFrame then ProfitUI.mainFrame.dirty = true end
end

local function buildContent(parent, name)
    local content = CreateFrame("Frame", name, parent)
    content.passive = true -- no arranca la vigilancia (Tabs.anyShown)
    content.dirty = true
    content.offset = 0
    content.rows = {}
    content:Hide()
    local ok, inset = pcall(CreateFrame, "Frame", nil, content, "InsetFrameTemplate")
    if ok and inset then
        inset:SetAllPoints()
        inset:SetFrameLevel(content:GetFrameLevel())
    else
        local fill = content:CreateTexture(nil, "BACKGROUND")
        fill:SetAllPoints()
        fill:SetColorTexture(0, 0, 0, 0.45)
    end

    content.metrics = addon.Widgets.metrics(content, {})
    content.metrics:ClearAllPoints()
    content.metrics:SetPoint("TOPLEFT", content, "TOPLEFT", 12, -8)

    -- Los cuatro totales van en las tarjetas KPI; el resumen completo queda oculto.
    content.status = fontString(content, "GameFontNormal", "LEFT")
    content.status:SetPoint("TOPLEFT", content, "TOPLEFT", 12, -10)
    content.status:SetPoint("RIGHT", content, "RIGHT", -12, 0)
    content.status:SetHeight(14)
    content.status:Hide()

    content.pending = fontString(content, "GameFontHighlightSmall", "LEFT")
    content.pending:SetPoint("TOPLEFT", content, "TOPLEFT", 12, -92)
    content.pending:SetPoint("RIGHT", content, "RIGHT", -12, 0)
    content.pending:SetHeight(12)
    content.pending:SetTextColor(0.61, 0.61, 0.61)

    content.periodButtons = {}
    local previous
    for _, period in ipairs(PERIODS) do
        local label = L[period.label]
        local width = math.max(58, math.min(116, string.len(label or "") * 7 + 22))
        local button = addon.Widgets.subTab(content, width, label)
        if previous then button:SetPoint("LEFT", previous, "RIGHT", 4, 0)
        else button:SetPoint("TOPLEFT", content, "TOPLEFT", 12, -64) end
        button:SetScript("OnClick", function()
            if combat() then return end
            ProfitUI.period = period.value
            if ProfitUI.frame then ProfitUI.frame.offset = 0 end
            if ProfitUI.mainFrame then ProfitUI.mainFrame.offset = 0 end
            touch()
        end)
        content.periodButtons[#content.periodButtons + 1] = { period = period.value, button = button }
        previous = button
    end

    content.groupButton = addon.Widgets.selector(content, 118)
    content.groupButton:SetPoint("TOPRIGHT", content, "TOPRIGHT", -8, -64)
    content.groupButton:SetText(groupLabel(ProfitUI.group))
    content.groupButton:SetOptions(
        function()
            local options = {}
            for _, value in ipairs(GROUPS) do
                options[#options + 1] = { value = value, label = groupLabel(value) }
            end
            return options
        end,
        function(value) return ProfitUI.group == value end,
        function(value)
            if combat() then return end
            ProfitUI.group = value
            if ProfitUI.frame then ProfitUI.frame.offset = 0 end
            if ProfitUI.mainFrame then ProfitUI.mainFrame.offset = 0 end
            touch()
        end)
    content.blacklistButton = addon.BlacklistUI.button(content)
    content.blacklistButton:SetPoint("RIGHT", content.groupButton, "LEFT", -6, 0)

    -- Cabecera con los mismos anclajes que las filas, para que las columnas coincidan.
    local header = CreateFrame("Frame", nil, content)
    header:SetHeight(18)
    header:SetPoint("TOPLEFT", content, "TOPLEFT", 8, -(TOP_ROWS - 18))
    header:SetPoint("RIGHT", content, "RIGHT", -8, 0)
    local headerFill = header:CreateTexture(nil, "BACKGROUND")
    headerFill:SetAllPoints()
    headerFill:SetColorTexture(0.06, 0.06, 0.12, 0.85)
    local headerLine = header:CreateTexture(nil, "ARTWORK")
    headerLine:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
    headerLine:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
    headerLine:SetHeight(1)
    headerLine:SetColorTexture(0.36, 0.36, 0.38, 0.8)
    content.header = header
    content.headers = { name = fontString(header, "GameFontNormalSmall", "LEFT") }
    content.headers.name:SetText(L.COL_ITEM)
    for _, column in ipairs(COLUMNS) do
        content.headers[column.key] = fontString(header, "GameFontNormalSmall", "RIGHT")
        content.headers[column.key]:SetText(L[column.label])
    end

    content.empty = fontString(content, "GameFontDisable", "CENTER")
    content.empty:SetPoint("TOP", content, "TOP", 0, -(TOP_ROWS + 20))
    content.empty:SetText(L.PROFIT_EMPTY)
    content.hint = fontString(content, "GameFontDisableSmall", "LEFT")
    content.hint:SetWordWrap(true)
    content.hint:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 12, 6)
    content.hint:SetPoint("RIGHT", content, "RIGHT", -150, 0)
    content.hint:SetHeight(24)
    content.page = fontString(content, "GameFontHighlightSmall", "RIGHT")
    content.page:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -12, 10)

    content.scrollTrack = content:CreateTexture(nil, "OVERLAY")
    content.scrollTrack:SetColorTexture(0.06, 0.06, 0.12, 0.85)
    content.scrollTrack:Hide()
    content.scrollThumb = content:CreateTexture(nil, "OVERLAY")
    content.scrollThumb:SetColorTexture(0.45, 0.45, 0.45, 0.95)
    content.scrollThumb:Hide()

    content:EnableMouseWheel(true)
    content:SetScript("OnMouseWheel", function(_, delta)
        if combat() then return end
        content.offset = math.max(0, content.offset - (tonumber(delta) or 0) * 3)
        content.dirty = true
        ProfitUI:render(content)
    end)
    local elapsed = 0
    content:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if (content.dirty and elapsed >= 0.2) or elapsed >= 1 then
            elapsed = 0
            ProfitUI:render(content)
        end
    end)
    content:SetScript("OnSizeChanged", function() content.dirty = true end)
    content:SetScript("OnShow", function() content.dirty = true end)
    return content
end

-- Filas de la tabla según el agrupado, y los totales del periodo elegido.
function ProfitUI:list()
    local summary = addon.Profit.period(self.period)
    if self.group == "weeks" then return addon.Profit.weeks(MONTHS), summary end
    if self.group == "months" then return addon.Profit.months(MONTHS), summary end
    return addon.Profit.byItemRange(summary.from, summary.to), summary
end

function ProfitUI:render(content)
    content = content or self.frame
    if not content or combat() or not content:IsShown() then return false end
    content.dirty = false
    local list, summary = self:list()
    local count = visibleRows(content)
    content.offset = math.max(0, math.min(content.offset, #list - count))

    local roi = summary.roi and (summary.roi .. " %") or L.PROFIT_ROI_NONE
    content.status:SetText(string.format(L.PROFIT_STATUS, periodLabel(self.period),
        money(summary.spent), money(summary.revenue), money(summary.profit), roi))
    local units, value, cost = addon.Profit.pending()
    content.pending:SetText(string.format(L.PROFIT_TOTALS, money(summary.lost), summary.failed,
        units, money(cost), money(value)))

    content.metrics.contentWidth = math.max(300, (content:GetWidth() or 700) - 24)
    local profitColor = summary.profit > 0 and { 0.35, 0.9, 0.4 }
        or summary.profit < 0 and { 0.9, 0.45, 0.35 } or nil
    content.metrics:setItems({
        { value = money(summary.spent), label = L.PROFIT_COL_SPENT },
        { value = money(summary.revenue), label = L.PROFIT_COL_REVENUE },
        { value = money(summary.profit), label = L.PROFIT_COL_PROFIT, color = profitColor },
        { value = roi, label = periodLabel(self.period) },
    })

    for _, entry in ipairs(content.periodButtons) do
        entry.button:setActive(self.period == entry.period)
    end
    content.groupButton:SetText(groupLabel(self.group))

    local positions, nameRight = layout(content:GetWidth() - 16)
    placeColumns(content.header, content.headers, positions, nameRight, 0, 18)

    for i = 1, math.max(count, #content.rows) do
        local row = content.rows[i]
        if i <= count and not row then row = createRow(content, i); content.rows[i] = row end
        local entry = i <= count and list[content.offset + i] or nil
        if row and entry then
            row.entry = entry
            placeColumns(row, row.texts, positions, nameRight, 0, ROW_HEIGHT)
            if entry.icon then
                row.icon:SetTexture(entry.icon)
                row.icon:SetShown(true)
            else
                row.icon:SetShown(false)
            end
            row.texts.name:SetText(entry.name or entry.label or "?")
            local color = entry.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[entry.quality]
            if color then
                row.texts.name:SetTextColor(color.r, color.g, color.b)
            else
                row.texts.name:SetTextColor(1, 1, 1)
            end
            row.texts.bought:SetText(tostring(entry.bought or 0))
            row.texts.spent:SetText(money(entry.spent))
            row.texts.sold:SetText(tostring(entry.sold or 0))
            row.texts.revenue:SetText(money(entry.revenue))
            paintProfit(row.texts.profit, entry.profit or 0)
            local lost = tonumber(entry.lost) or 0
            if lost > 0 then
                row.texts.lost:SetText(money(lost))
                row.texts.lost:SetTextColor(unpack(LOST_COLOR))
            else
                row.texts.lost:SetText(DASH)
                row.texts.lost:SetTextColor(unpack(DIM_COLOR))
            end
            local stock = tonumber(entry.stock) or 0
            if stock > 0 then
                row.texts.stock:SetText(tostring(stock))
                row.texts.stock:SetTextColor(unpack(STOCK_COLOR))
            else
                row.texts.stock:SetText(DASH)
                row.texts.stock:SetTextColor(unpack(DIM_COLOR))
            end
            row:Show()
        elseif row then
            row.entry = nil
            row:Hide()
        end
    end

    content.empty:SetShown(#list == 0)
    if #list > count then
        local page = string.format(L.PROFIT_PAGE, content.offset + 1,
            math.min(#list, content.offset + count), #list)
        content.page:SetText((string.gsub(page, "%s*%([^()]*%)%s*$", "")))
    else
        content.page:SetText("")
    end
    content.hint:SetText(L.PROFIT_HINT)
    updateScroll(content, #list, count, content.offset)
    return true
end

-- Pestaña de la subasta. Nada se crea en combate: si toca, se hará al salir.
function ProfitUI:attach()
    if self.frame then return true end
    if combat() then return false end
    local auction = _G.AuctionHouseFrame
    if not auction then return false end
    local content = buildContent(auction, "GoldPilotProfitContentFrame")
    self.frame = content
    self.tab = addon.Tabs.add(auction, "GoldPilotProfitTab", self.DISPLAY_MODE, content,
        L.TAB_AH_PROFIT, L.PROFIT_WINDOW_TITLE)
    if not self.tab then
        content:Hide()
        addon.Log:warning(L.PROFIT_TAB_FAILED)
    elseif type(addon.Tabs.applyEnabled) == "function" then
        -- La pestaña puede nacer con la subasta ya abierta: respeta el ajuste «enabled».
        addon.Tabs.applyEnabled()
    end
    return true
end

-- La misma vista como página de la ventana /gpilot.
function ProfitUI:buildPage(page)
    if combat() then return false end
    if not self.mainFrame or self.mainFrame:GetParent() ~= page then
        self.mainFrame = buildContent(page)
        -- Por debajo del logo de la ventana, que tapa la esquina superior izquierda.
        self.mainFrame:SetPoint("TOPLEFT", page, "TOPLEFT", 12, -36)
        self.mainFrame:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -12, 8)
    end
    self.mainFrame:Show()
    self.mainFrame.dirty = true
    return self:render(self.mainFrame)
end

addon.Modules:register("profitui", {
    onEnable = function()
        addon.Main:registerTab("profit", function(page) ProfitUI:buildPage(page) end, L.TAB_PROFIT)
        addon.Events:subscribe("profitui", "GOLDPILOT_PROFIT_CHANGED", touch)
        -- La pestaña se añade en el fotograma siguiente: así no se toca la barra de pestañas
        -- de Blizzard dentro de su propio evento de apertura.
        addon.Events:subscribe("profitui", "GOLDPILOT_AH_UI_LOADED", function()
            addon.Timer.after(0, function() ProfitUI:attach() end, "profitui-attach")
        end)
        addon.Events:subscribe("profitui", "GOLDPILOT_AH_OPENED", function()
            addon.Timer.after(0, function()
                ProfitUI:attach()
                touch()
            end, "profitui-attach")
        end)
        -- Lo que no se pudo crear en combate se crea y dibuja al salir.
        addon.Events:subscribe("profitui", "PLAYER_REGEN_ENABLED", function()
            ProfitUI:attach()
            touch()
            ProfitUI:render()
            if ProfitUI.mainFrame then ProfitUI:render(ProfitUI.mainFrame) end
        end)
    end,
})

return ProfitUI
