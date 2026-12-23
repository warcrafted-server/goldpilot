local _, addon = ...

-- Pestaña «GP Ganancias»: informe del negocio a partir del registro de addon.Profit
-- (Engine/Ledger.lua y UI/Ledger.lua de AHBot): por periodo, por objeto y por semanas o
-- meses. Solo lee el registro; no arranca la vigilancia ni consultas en vivo. Se usa en la
-- subasta y, con el mismo constructor, en la ventana /gpilot.
local ProfitUI = { period = "today", group = "items", DISPLAY_MODE = { "GoldPilotProfitContent" } }
addon.ProfitUI = ProfitUI

local L = addon.L
local ROW_HEIGHT, TOP_ROWS, BOTTOM_SPACE = 22, 130, 32
local NAME_MIN = 120
local GROUPS = { "items", "weeks", "months" }
local MONTHS = 13
local DASH = "—"
local DIM_COLOR = { 0.42, 0.42, 0.44 }
local STOCK_COLOR = { 0.9, 0.72, 0.29 }
local LOST_COLOR = { 1, 0.3, 0.3 }
local requestedItemNames = {}

-- Columnas numéricas, de derecha a izquierda; las de prioridad 2 se ocultan si no caben.
local COLUMNS = {
    { key = "profit", label = "PROFIT_COL_PROFIT", width = 108, priority = 1 },
    { key = "revenue", label = "PROFIT_COL_REVENUE", width = 104, priority = 2 },
    { key = "sold", label = "PROFIT_COL_SOLD", width = 76, priority = 1 },
    { key = "spent", label = "PROFIT_COL_SPENT", width = 104, priority = 2 },
    { key = "bought", label = "PROFIT_COL_BOUGHT", width = 86, priority = 1 },
    { key = "lost", label = "PROFIT_COL_LOST", width = 96, priority = 1 },
    { key = "stock", label = "PROFIT_COL_STOCK", width = 82, priority = 2 },
}

local function displayName(entry)
    local name = entry.name or entry.label or "?"
    local unresolved = tostring(name):match("^#(%d+)$")
    local itemID = tonumber(entry.itemID or unresolved)
    if not unresolved or not itemID then return name end
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if type(getInfo) == "function" then
        local ok, loaded = pcall(getInfo, itemID)
        if ok and type(loaded) == "string" and loaded ~= "" then return loaded end
    end
    if not requestedItemNames[itemID] then
        requestedItemNames[itemID] = true
        local request = C_Item and C_Item.RequestLoadItemDataByID
        if type(request) == "function" then pcall(request, itemID)
        elseif type(RequestLoadItemDataByID) == "function" then pcall(RequestLoadItemDataByID, itemID) end
    end
    return name
end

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
    local row = addon.AuctionSkin.Row(content)
    row:SetHeight(ROW_HEIGHT)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 8, -(TOP_ROWS + (index - 1) * ROW_HEIGHT))
    row:SetPoint("RIGHT", content, "RIGHT", -8, 0)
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
    local bar = content.scrollBar
    if not bar then return end
    if total <= count then
        bar:Hide()
        return
    end
    local trackHeight = math.max(24, count * ROW_HEIGHT)
    bar:ClearAllPoints()
    bar:SetPoint("TOPRIGHT", content, "TOPRIGHT", -2, -TOP_ROWS)
    bar:SetSize(8, trackHeight)
    bar:SetRange(total, count)
    bar:SetValue(offset, true)
    bar:Show()
end

-- Verde si se gana, rojo si se pierde.
local function paintProfit(text, value)
    text:SetText(money(value))
    if value > 0 then text:SetTextColor(0.2, 0.9, 0.2)
    elseif value < 0 then text:SetTextColor(1, 0.3, 0.3)
    else text:SetTextColor(0.85, 0.85, 0.85) end
end

local function touch()
    addon.Refresh.invalidate("profit")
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
    local native = name == nil
    local panel = native and addon.Native.Panel(content, "detail") or addon.AuctionSkin.Panel(content)
    content.panel = panel
    content.panel:SetAllPoints(content)
    if native then
        content.panel:SetCard("plain")
        content.panel:SetFrameLevel(content:GetFrameLevel())
    end

    -- Franja con el fondo de las listas nativas para que las cifras no floten sobre el vacío.
    content.metricsBand = native and addon.Native.Panel(content, "detail") or addon.AuctionSkin.Panel(content)
    if native then
        content.metricsBand:SetCard("plain")
        content.metricsBand:SetFrameLevel(content:GetFrameLevel())
    end
    content.metricsBand:SetPoint("TOPLEFT", content, "TOPLEFT", 6, -4)
    content.metricsBand:SetPoint("TOPRIGHT", content, "TOPRIGHT", -6, -4)
    content.metricsBand:SetHeight(54)
    content.metrics = addon.Widgets.metrics(content, {})
    content.metrics:ClearAllPoints()
    content.metrics:SetPoint("TOPLEFT", content, "TOPLEFT", 12, -8)
    content.metrics:SetPoint("TOPRIGHT", content, "TOPRIGHT", -12, -8)
    -- Las cifras ya traen su recuadro: otro debajo, desplazado, se ve como recuadros apilados.
    if content.metrics.panel then content.metricsBand:Hide() end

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

    content.periodButton = addon.Widgets.selector(content, 132)
    content.periodButton:SetPoint("TOPLEFT", content, "TOPLEFT", 12, -64)
    content.periodButton:SetOptions(
        function()
            local options = {}
            for _, period in ipairs(PERIODS) do
                options[#options + 1] = { value = period.value, label = L[period.label] }
            end
            return options
        end,
        function(value) return ProfitUI.period == value end,
        function(value)
            if combat() then return end
            ProfitUI.period = value
            if ProfitUI.frame then ProfitUI.frame.offset = 0 end
            if ProfitUI.mainFrame then ProfitUI.mainFrame.offset = 0 end
            touch()
        end)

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
    local headerColumns = { { key = "name", label = L.COL_ITEM, width = 150, justify = "LEFT" } }
    for _, column in ipairs(COLUMNS) do
        headerColumns[#headerColumns + 1] = { key = column.key, label = L[column.label], width = column.width,
            justify = "RIGHT" }
    end
    local header = addon.AuctionSkin.Header(content, headerColumns)
    header:SetPoint("TOPLEFT", content, "TOPLEFT", 8, -(TOP_ROWS - 22))
    header:SetPoint("RIGHT", content, "RIGHT", -8, 0)
    content.header = header
    content.inset = addon.AuctionSkin.ListInset(content.panel, header, BOTTOM_SPACE - 2)
    content.headers = { name = header.name.label }
    for _, column in ipairs(COLUMNS) do content.headers[column.key] = header[column.key].label end

    content.empty = addon.AuctionSkin.EmptyText(content, L.PROFIT_EMPTY)
    content.empty:SetPoint("TOP", content, "TOP", 0, -(TOP_ROWS + 20))
    content.empty:SetText(L.PROFIT_EMPTY)
    content.hint = fontString(content, "GameFontDisableSmall", "LEFT")
    content.hint:SetWordWrap(true)
    content.hint:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 12, 6)
    content.hint:SetPoint("RIGHT", content, "RIGHT", -150, 0)
    content.hint:SetHeight(24)
    content.page = fontString(content, "GameFontHighlightSmall", "RIGHT")
    content.page:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -12, 10)

    content.scrollBar = addon.AuctionSkin.ScrollBar(content)
    content.scrollTrack, content.scrollThumb = content.scrollBar.track, content.scrollBar.thumb
    content.scrollBar.onValueChanged = function(value)
        if combat() then return end
        content.offset = value
        content.dirty = true
        ProfitUI:render(content)
    end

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
    local key = tostring(self.period) .. ":" .. tostring(self.group)
    local result = addon.Refresh.cached("profit", key, "profit", function()
        local summary = addon.Profit.period(self.period)
        local list
        if self.group == "weeks" then list = addon.Profit.weeks(MONTHS)
        elseif self.group == "months" then list = addon.Profit.months(MONTHS)
        else list = addon.Profit.byItemRange(summary.from, summary.to) end
        return { list = list, summary = summary }
    end)
    return result.list, result.summary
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

    content.periodButton:SetText(periodLabel(self.period))
    content.groupButton:SetText(groupLabel(self.group))

    local positions, nameRight = layout(content:GetWidth() - 16)
    for key, text in pairs(content.headers) do
        local button = text:GetParent()
        local x = positions[key]
        if key == "name" then
            button:ClearAllPoints()
            button:SetPoint("LEFT", content.header, "LEFT", 0, 0)
            button:SetWidth(math.max(NAME_MIN + 28, content.header:GetWidth() - nameRight + 3))
            button:Show()
        elseif x then
            button:ClearAllPoints()
            -- Cabeceras pegadas y a todo el ancho: cada una cubre su columna más la separación, y la
            -- primera por la derecha llega hasta el borde.
            local width = 1
            for _, column in ipairs(COLUMNS) do if column.key == key then width = column.width + 6 end end
            local first = x == 8
            button:SetPoint("RIGHT", content.header, "RIGHT", first and 0 or -(x - 3), 0)
            button:SetWidth(first and width + x - 3 or width)
            button:Show()
        else
            button:Hide()
        end
    end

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
            row.texts.name:SetText(displayName(entry))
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
        self.mainFrame:SetPoint("TOPLEFT", page, "TOPLEFT", 2, -36)
        self.mainFrame:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -2, 8)
    end
    self.mainFrame:Show()
    self.mainFrame.dirty = true
    return self:render(self.mainFrame)
end

addon.Modules:register("profitui", {
    onEnable = function()
        addon.Main:registerTab("profit", function(page) ProfitUI:buildPage(page) end, L.TAB_PROFIT)
        addon.Events:subscribe("profitui", "GOLDPILOT_PROFIT_CHANGED", touch)
        addon.Events:subscribe("profitui", "GOLDPILOT_ITEMS_LOADED", touch)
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
