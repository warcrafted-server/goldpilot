local _, addon = ...

-- Pestaña «GP Compras» de la subasta: la lista de la compra con el precio máximo por unidad y
-- las unidades que faltan. La compra la hace Sniper desde el mismo botón, con su seguro de
-- precio; aquí solo se edita la lista.
local ShoppingUI = { rows = {}, offset = 0, dirty = true, filter = "", DISPLAY_MODE = { "GoldPilotShoppingContent" } }
addon.ShoppingUI = ShoppingUI

local L = addon.L
local ROW_HEIGHT, TOP_ROWS, BOTTOM_SPACE = 22, 136, 30
local DIALOG_NAME = "GoldPilotShoppingDialog"

local function inCombat() return InCombatLockdown and InCombatLockdown() end

local function money(value) return addon.Theme.money(value or 0) end

-- Importe en el formato que se escribe en el diálogo («1g2s50c»), legible y que parseMoney entiende.
local function moneyText(copper)
    copper = math.floor(tonumber(copper) or 0)
    local gold, silver, rest = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local text = ""
    if gold > 0 then text = text .. gold .. "g" end
    if silver > 0 then text = text .. silver .. "s" end
    if rest > 0 or text == "" then text = text .. rest .. "c" end
    return text
end

-- Columnas numéricas, de derecha a izquierda; las de prioridad 2 se ocultan si no caben.
local COLUMNS = {
    { key = "cost", label = "SHOP_COL_COST", width = 96, priority = 2 },
    { key = "min", label = "SHOP_COL_MIN", width = 90, priority = 2 },
    { key = "max", label = "SHOP_COL_MAX", width = 90, priority = 1 },
    { key = "wanted", label = "SHOP_COL_WANTED", width = 56, priority = 1 },
}
local BUY_WIDTH, NAME_MIN = 116, 150

local function fontString(parent, template, justify)
    local text = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    text:SetWordWrap(false)
    if justify then text:SetJustifyH(justify) end
    return text
end

-- Calcula qué columnas caben y su posición (desplazamiento desde la derecha).
local function layout(width)
    local positions, x = {}, BUY_WIDTH + 8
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
    if not pcall(GameTooltip.SetItemByID, GameTooltip, entry.itemID) then GameTooltip:SetText(entry.name or "?") end
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine(L.SHOP_TIP_MAX, money(entry.max) .. L.PER_UNIT, 0.4, 0.8, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine(L.SHOP_TIP_WANTED, tostring(entry.wanted), 0.4, 0.9, 0.4, 1, 1, 1)
    GameTooltip:AddDoubleLine(L.SHOP_TIP_BOUGHT, tostring(entry.bought), 0.6, 0.6, 0.6, 1, 1, 1)
    GameTooltip:AddLine(L.SHOP_TIP_EDIT, 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

local function createRow(content, index)
    local row = CreateFrame("Button", nil, content)
    row.index = index
    row:SetHeight(ROW_HEIGHT)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 8, -(TOP_ROWS + (index - 1) * ROW_HEIGHT))
    row:SetPoint("RIGHT", content, "RIGHT", -8, 0)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.bg:SetColorTexture(0.16, 0.11, 0.06, 0.45)
    row.bg:Hide()
    row.band = row:CreateTexture(nil, "ARTWORK")
    row.band:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.band:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    if row.band.SetWidth then row.band:SetWidth(3) end
    row.band:SetColorTexture(0.30, 0.85, 0.40, 1)
    row.band:Hide()
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 0.82, 0.2, 0.08)
    row.hover = hover
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", row, "LEFT", 4, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.texts = { name = fontString(row, "GameFontHighlight", "LEFT") }
    for _, column in ipairs(COLUMNS) do row.texts[column.key] = fontString(row, "GameFontHighlightSmall", "RIGHT") end
    row.buy = addon.Widgets.frame("Button", nil, row, "UIPanelButtonTemplate")
    row.buy:SetSize(BUY_WIDTH - 6, 20)
    row.buy:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    row.buy:SetScript("OnClick", function(self) addon.Sniper:buy(self:GetParent().entry, IsShiftKeyDown()) end)
    row.stateText = fontString(row, "GameFontHighlightSmall", "RIGHT")
    row.stateText:SetSize(BUY_WIDTH - 6, 20)
    row.stateText:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    row.stateText:Hide()
    row:SetScript("OnClick", function(self, button)
        if not self.entry then return end
        if addon.BlacklistUI.isAddClick(button) then addon.BlacklistUI.addFromClick(self.entry.itemID)
        elseif button == "RightButton" then ShoppingUI:open(self.entry.itemID) end
    end)
    row:SetScript("OnEnter", showTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.buy:SetScript("OnEnter", function(self) showTooltip(self:GetParent()) end)
    row.buy:SetScript("OnLeave", function() GameTooltip:Hide() end)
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
    local trackHeight = math.max(1, (content:GetHeight() or 0) - TOP_ROWS - BOTTOM_SPACE)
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

-- ---------------------------------------------------------------------------
-- Diálogo para añadir o editar un objeto de la lista
-- ---------------------------------------------------------------------------

local function editBox(parent, name, width)
    local ok, box = pcall(CreateFrame, "EditBox", name, parent, "InputBoxTemplate")
    if not ok or not box then
        box = CreateFrame("EditBox", name, parent)
        local fill = box:CreateTexture(nil, "BACKGROUND")
        fill:SetAllPoints()
        fill:SetColorTexture(0, 0, 0, 0.6)
        if GameFontHighlight then pcall(box.SetFontObject, box, GameFontHighlight) end
        pcall(box.SetTextInsets, box, 4, 4, 0, 0)
    end
    box:SetSize(width, 20)
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return box
end

local function updatePreview(frame)
    local value = addon.parseMoney(frame.price:GetText())
    if value then
        frame.preview:SetText(money(value) .. L.PER_UNIT)
        frame.preview:SetTextColor(1, 1, 1)
    else
        frame.preview:SetText(L.SHOP_BAD_PRICE)
        frame.preview:SetTextColor(1, 0.3, 0.3)
    end
end

local function saveEntry()
    local frame = ShoppingUI.dialog
    if not frame or not frame.itemID then return end
    local price, qty = addon.parseMoney(frame.price:GetText()), tonumber(frame.qty:GetText())
    if not addon.Shopping.set(frame.itemID, price, qty) then
        frame.error:SetText(L.SHOP_INVALID)
        return
    end
    local entry = addon.Shopping.get(frame.itemID)
    frame:Hide()
    addon.Log:info(string.format(L.SHOP_SAVED, addon.Vendor.meta(frame.itemID).name,
        money(entry and entry.max), entry and entry.qty or 0))
end

local function removeEntry()
    local frame = ShoppingUI.dialog
    if not frame or not frame.itemID then return end
    local name = addon.Vendor.meta(frame.itemID).name
    addon.Shopping.remove(frame.itemID)
    frame:Hide()
    addon.Log:info(string.format(L.SHOP_REMOVED, name))
end

local function buildDialog()
    if ShoppingUI.dialog then return ShoppingUI.dialog end
    local frame = addon.Widgets.frame("Frame", DIALOG_NAME, UIParent, "BackdropTemplate")
    frame:SetSize(340, 170)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    frame:Hide()

    addon.Widgets.stylePanel(frame, { 0.05, 0.035, 0.02, 0.96 })

    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetSize(32, 32)
    frame.icon:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -14)
    frame.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    frame.name = fontString(frame, "GameFontNormal", "LEFT")
    frame.name:SetPoint("TOPLEFT", frame.icon, "TOPRIGHT", 10, -2)
    frame.name:SetPoint("RIGHT", frame, "RIGHT", -14, 0)
    frame.name:SetHeight(24)

    local priceLabel = fontString(frame, "GameFontNormalSmall", "LEFT")
    priceLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -52)
    priceLabel:SetText(L.SHOP_PRICE)

    frame.price = editBox(frame, "GoldPilotShoppingPrice", 140)
    frame.price:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -66)
    frame.price:SetScript("OnTextChanged", function() updatePreview(frame) end)
    frame.price:SetScript("OnEnterPressed", function(self) self:ClearFocus(); saveEntry() end)

    frame.preview = fontString(frame, "GameFontHighlightSmall", "LEFT")
    frame.preview:SetPoint("TOPLEFT", frame, "TOPLEFT", 160, -70)
    frame.preview:SetPoint("RIGHT", frame, "RIGHT", -14, 0)
    frame.preview:SetHeight(20)

    local qtyLabel = fontString(frame, "GameFontNormalSmall", "LEFT")
    qtyLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -94)
    qtyLabel:SetText(L.SHOP_QTY)

    frame.qty = editBox(frame, "GoldPilotShoppingQty", 70)
    frame.qty:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -108)
    frame.qty:SetNumeric(true)
    frame.qty:SetScript("OnEnterPressed", function(self) self:ClearFocus(); saveEntry() end)

    frame.error = fontString(frame, "GameFontHighlightSmall", "LEFT")
    frame.error:SetPoint("TOPLEFT", frame, "TOPLEFT", 92, -110)
    frame.error:SetPoint("RIGHT", frame, "RIGHT", -14, 0)
    frame.error:SetHeight(30)
    frame.error:SetTextColor(1, 0.3, 0.3)

    frame.cancel = addon.Widgets.frame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.cancel:SetSize(90, 20)
    frame.cancel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 10)
    frame.cancel:SetText(L.SHOP_CANCEL)
    frame.cancel:SetScript("OnClick", function() frame:Hide() end)

    frame.save = addon.Widgets.frame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.save:SetSize(90, 20)
    frame.save:SetPoint("RIGHT", frame.cancel, "LEFT", -6, 0)
    frame.save:SetText(L.SHOP_SAVE)
    frame.save:SetScript("OnClick", saveEntry)

    frame.remove = addon.Widgets.frame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.remove:SetSize(90, 20)
    frame.remove:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 10)
    frame.remove:SetText(L.SHOP_REMOVE)
    frame.remove:SetScript("OnClick", removeEntry)

    if type(UISpecialFrames) ~= "table" then UISpecialFrames = {} end
    local listed = false
    for _, name in ipairs(UISpecialFrames) do if name == DIALOG_NAME then listed = true end end
    if not listed then
        if type(tinsert) == "function" then tinsert(UISpecialFrames, DIALOG_NAME)
        else table.insert(UISpecialFrames, DIALOG_NAME) end
    end
    ShoppingUI.dialog = frame
    return frame
end

function ShoppingUI:open(itemID)
    itemID = tonumber(itemID)
    if not itemID or itemID < 1 then return end
    if inCombat() then
        self.pending = itemID
        addon.Log:info(L.SHOP_COMBAT_LATER)
        return
    end
    -- Si aún no está cargado, se pide; el nombre se refresca al reabrir el diálogo.
    addon.Vendor.price(itemID)
    local frame = buildDialog()
    frame.itemID = itemID
    local meta = addon.Vendor.meta(itemID)
    frame.icon:SetTexture(meta.icon)
    frame.icon:SetShown(meta.icon ~= nil)
    frame.name:SetText(meta.name or ("#" .. itemID))
    frame.error:SetText("")
    local entry = addon.Shopping.get(itemID)
    frame.remove:SetShown(entry ~= nil)
    if entry then
        frame.price:SetText(moneyText(entry.max))
        frame.qty:SetText(tostring(entry.qty))
    else
        local list = addon.Scanner.house().byItem[itemID]
        local price = list and addon.Deals.minPrice(list) or addon.Vendor.price(itemID)
        frame.price:SetText(price and price > 0 and moneyText(price) or "")
        frame.qty:SetText("1")
    end
    updatePreview(frame)
    frame:Show()
end

-- ---------------------------------------------------------------------------
-- Pestaña
-- ---------------------------------------------------------------------------

function ShoppingUI:render()
    local content = self.frame
    if not content or not content:IsShown() then return end
    self.dirty = false
    local source = addon.Shopping.list()
    local filterText = content.filterBox and content.filterBox:GetText() or self.filter
    local needle = string.lower(tostring(filterText or ""):match("^%s*(.-)%s*$"))
    local list = {}
    for _, entry in ipairs(source) do
        local name = string.lower(tostring(entry.name or ""))
        if needle == "" or string.find(name, needle, 1, true) then list[#list + 1] = entry end
    end
    local count = visibleRows(content)
    self.offset = math.max(0, math.min(self.offset, #list - count))

    local offered, budget = 0, 0
    for _, entry in ipairs(source) do
        if entry.buyQty > 0 then offered = offered + 1 end
        budget = budget + (entry.wanted or 0) * (entry.max or 0)
    end
    local contentWidth = content:GetWidth()
    if contentWidth and contentWidth > 1 then
        content.metrics.contentWidth = math.max(180, contentWidth - 24)
    end
    content.metrics:setItems({
        { value = tostring(#source), label = L.COL_ITEM, color = { 0.83, 0.83, 0.83 } },
        { value = tostring(offered), label = L.SHOP_TIP_WANTED,
            color = offered > 0 and { 0.4, 0.9, 0.4 } or { 0.49, 0.49, 0.49 } },
        { value = money(budget), label = L.SHOP_COL_COST, color = { 0.9, 0.72, 0.29 } },
    })
    content.status:SetText(string.format(L.SHOP_STATUS, #source, offered))

    local positions, nameRight = layout(content:GetWidth() - 16)
    placeColumns(content.header, content.headers, positions, nameRight, 0, 16)

    local ids = {}
    for i = 1, math.max(count, #self.rows) do
        local row = self.rows[i]
        if i <= count and not row then row = createRow(content, i); self.rows[i] = row end
        local entry = i <= count and list[self.offset + i] or nil
        if row and entry then
            row.entry = entry
            placeColumns(row, row.texts, positions, nameRight, 0, ROW_HEIGHT)
            row.icon:SetTexture(entry.icon)
            row.icon:SetShown(entry.icon ~= nil)
            row.texts.name:SetText(entry.name)
            local color = entry.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[entry.quality]
            if color then row.texts.name:SetTextColor(color.r, color.g, color.b)
            else row.texts.name:SetTextColor(1, 1, 1) end
            row.texts.wanted:SetText(tostring(entry.wanted))
            row.texts.max:SetText(money(entry.max))
            row.texts.min:SetText(entry.min and money(entry.min) or "—")
            row.texts.cost:SetText(entry.buyQty > 0 and money(entry.buyCost) or "")
            if entry.buyQty > 0 then
                row.bg:SetColorTexture(0.09, 0.16, 0.10, 0.55)
                row.bg:Show()
                row.band:Show()
                row.buy:Show()
                row.stateText:Hide()
                local label, clickable = addon.Sniper.buyLabel(entry)
                row.buy:SetText(label)
                row.buy:SetEnabled(clickable)
            elseif entry.wanted == 0 then
                row.band:Hide()
                if row.index % 2 == 0 then
                    row.bg:SetColorTexture(0.16, 0.11, 0.06, 0.45)
                    row.bg:Show()
                else
                    row.bg:Hide()
                end
                row.buy:Show()
                row.stateText:Hide()
                row.buy:SetText(L.SHOP_DONE)
                row.buy:SetEnabled(false)
            else
                row.band:Hide()
                if row.index % 2 == 0 then
                    row.bg:SetColorTexture(0.16, 0.11, 0.06, 0.45)
                    row.bg:Show()
                else
                    row.bg:Hide()
                end
                row.buy:Hide()
                row.buy:SetEnabled(false)
                row.stateText:Show()
                if entry.min then
                    row.stateText:SetText("> max")
                    row.stateText:SetTextColor(0.9, 0.52, 0.45)
                else
                    row.stateText:SetText("—")
                    row.stateText:SetTextColor(0.49, 0.49, 0.49)
                end
            end
            row:Show()
            if entry.wanted > 0 then ids[#ids + 1] = entry.itemID end
        elseif row then
            row.entry = nil
            row:Hide()
        end
    end

    content.empty:SetShown(#list == 0)
    if #list > count then
        content.page:SetText(string.format(L.SHOP_PAGE, self.offset + 1, math.min(#list, self.offset + count), #list))
    else
        content.page:SetText("")
    end
    content.hint:SetText(L.SHOP_HINT)
    updateScroll(content, #list, count, self.offset)

    -- Comprueba en vivo, por orden, los objetos a la vista a los que les faltan unidades.
    addon.Scanner:watch(ids)
end

local function pickCursor()
    local kind, itemID
    if type(GetCursorInfo) == "function" then kind, itemID = GetCursorInfo() end
    itemID = tonumber(itemID)
    if kind == "item" and itemID then
        if type(ClearCursor) == "function" then ClearCursor() end
        ShoppingUI:open(itemID)
    else
        addon.Log:info(L.SHOP_ADD_HELP)
    end
end

local function buildContent(auction)
    local content = CreateFrame("Frame", "GoldPilotShoppingContentFrame", auction)
    content:Hide()
    local ok, inset = pcall(CreateFrame, "Frame", nil, content, "InsetFrameTemplate")
    if ok and inset then
        inset:SetAllPoints()
        inset:SetFrameLevel(content:GetFrameLevel())
        local fill = inset:CreateTexture(nil, "BACKGROUND")
        fill:SetAllPoints()
        fill:SetColorTexture(0.05, 0.035, 0.02, 0.85)
        content.background = fill
    else
        local fill = content:CreateTexture(nil, "BACKGROUND")
        fill:SetAllPoints()
        fill:SetColorTexture(0.05, 0.035, 0.02, 0.85)
        content.background = fill
    end

    content.metrics = addon.Widgets.metrics(content, {})
    content.metrics:ClearAllPoints()
    content.metrics:SetPoint("TOPLEFT", content, "TOPLEFT", 12, -8)

    content.status = fontString(content, "GameFontNormal", "LEFT")
    content.status:SetPoint("TOPLEFT", content, "TOPLEFT", 12, -66)
    content.status:SetPoint("RIGHT", content, "RIGHT", -236, 0)

    content.addButton = addon.Widgets.frame("Button", nil, content, "UIPanelButtonTemplate")
    content.addButton:SetSize(110, 22)
    content.addButton:SetPoint("TOPRIGHT", content, "TOPRIGHT", -8, -62)
    content.addButton:SetText(L.SHOP_ADD)
    content.addButton:SetScript("OnClick", pickCursor)
    content.addButton:SetScript("OnReceiveDrag", pickCursor)
    content.blacklistButton = addon.BlacklistUI.button(content)
    content.blacklistButton:SetPoint("RIGHT", content.addButton, "LEFT", -6, 0)

    content.filterBox = CreateFrame("EditBox", nil, content, "InputBoxTemplate")
    content.filterBox:SetSize(170, 18)
    content.filterBox:SetPoint("TOPLEFT", content, "TOPLEFT", 12, -90)
    content.filterBox:SetAutoFocus(false)
    content.filterHint = fontString(content, "GameFontDisableSmall", "LEFT")
    content.filterHint:SetPoint("LEFT", content.filterBox, "LEFT", 8, 0)
    content.filterHint:SetText(L.INVENTORY_FILTER)
    content.filterClear = addon.Widgets.frame("Button", nil, content.filterBox)
    content.filterClear:SetSize(16, 16)
    content.filterClear:SetPoint("RIGHT", content.filterBox, "RIGHT", -4, 0)
    if content.filterClear.SetNormalFontObject then content.filterClear:SetNormalFontObject("GameFontNormalSmall") end
    content.filterClear:SetText("x")
    content.filterBox.clearButton = content.filterClear
    local function updateFilterHint()
        local box = content.filterBox
        local empty = (box:GetText() or "") == ""
        local focused = box.HasFocus and box:HasFocus()
        content.filterHint:SetShown(empty and not focused)
        content.filterClear:SetShown(not empty)
    end
    content.filterBox:SetScript("OnTextChanged", function(box)
        ShoppingUI.filter = box:GetText() or ""
        updateFilterHint()
        ShoppingUI.offset = 0
        ShoppingUI.dirty = true
        ShoppingUI:render()
    end)
    content.filterBox:SetScript("OnEditFocusGained", function() content.filterHint:Hide() end)
    content.filterBox:SetScript("OnEditFocusLost", updateFilterHint)
    content.filterBox:SetScript("OnEscapePressed", function(box)
        box:SetText("")
        if box.ClearFocus then box:ClearFocus() end
    end)
    content.filterBox:SetScript("OnEnterPressed", function(box) if box.ClearFocus then box:ClearFocus() end end)
    content.filterClear:SetScript("OnClick", function()
        content.filterBox:SetText("")
        ShoppingUI.filter = ""
        updateFilterHint()
        ShoppingUI.offset = 0
        ShoppingUI.dirty = true
        ShoppingUI:render()
    end)
    updateFilterHint()

    -- Cabecera con los mismos anclajes que las filas, para que las columnas coincidan.
    local header = CreateFrame("Frame", nil, content)
    header:SetHeight(16)
    header:SetPoint("TOPLEFT", content, "TOPLEFT", 8, -114)
    header:SetPoint("RIGHT", content, "RIGHT", -8, 0)
    local headerFill = header:CreateTexture(nil, "BACKGROUND")
    headerFill:SetAllPoints()
    headerFill:SetColorTexture(0.16, 0.11, 0.06, 0.95)
    local headerLine = header:CreateTexture(nil, "ARTWORK")
    headerLine:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
    headerLine:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
    headerLine:SetHeight(1)
    headerLine:SetColorTexture(0.52, 0.40, 0.24, 0.8)
    header.background = headerFill
    header.line = headerLine
    content.header = header
    content.headers = { name = fontString(header, "GameFontNormalSmall", "LEFT") }
    content.headers.name:SetText(L.COL_ITEM)
    for _, column in ipairs(COLUMNS) do
        content.headers[column.key] = fontString(header, "GameFontNormalSmall", "RIGHT")
        content.headers[column.key]:SetText(L[column.label])
    end

    content.empty = fontString(content, "GameFontDisable", "CENTER")
    content.empty:SetPoint("TOP", content, "TOP", 0, -(TOP_ROWS + 20))
    content.empty:SetText(L.SHOP_EMPTY)
    content.hint = fontString(content, "GameFontDisableSmall", "LEFT")
    content.hint:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 12, 10)
    content.hint:SetPoint("RIGHT", content, "RIGHT", -150, 0)
    content.page = fontString(content, "GameFontHighlightSmall", "RIGHT")
    content.page:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -12, 10)

    content.scrollTrack = content:CreateTexture(nil, "OVERLAY")
    content.scrollTrack:SetColorTexture(0.05, 0.035, 0.02, 0.85)
    content.scrollTrack:Hide()
    content.scrollThumb = content:CreateTexture(nil, "OVERLAY")
    content.scrollThumb:SetColorTexture(0.45, 0.35, 0.22, 0.95)
    content.scrollThumb:Hide()

    content:EnableMouseWheel(true)
    content:SetScript("OnMouseWheel", function(_, delta)
        ShoppingUI.offset = math.max(0, ShoppingUI.offset - (tonumber(delta) or 0) * 3)
        ShoppingUI.dirty = true
        ShoppingUI:render()
    end)
    local elapsed = 0
    content:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if (ShoppingUI.dirty and elapsed >= 0.2) or elapsed >= 1 then
            elapsed = 0
            ShoppingUI:render()
        end
    end)
    content:SetScript("OnSizeChanged", function() ShoppingUI.dirty = true end)
    content:SetScript("OnShow", function()
        ShoppingUI.dirty = true
        if addon.Sweep then addon.Sweep:start() end
    end)
    -- Fuera de la vista no se gasta el límite de consultas ni se pisa la lista de Comprar.
    content:SetScript("OnHide", function()
        addon.Scanner:stopLive()
        if addon.Sweep then addon.Sweep:stop() end
    end)
    return content
end

-- Desde la pestaña Comprar de Blizzard: un botón «+ Lista» junto a «Atrás» en las fichas de
-- commodity y de equipo, y Mayús+clic derecho sobre un resultado de la búsqueda (el clic
-- derecho de esas filas solo llega al menú de favoritos, que se engancha).
local function addAuctionHooks(auction)
    local function addButton(buyFrame, getItemID)
        if type(buyFrame) ~= "table" or not buyFrame.BackButton then return end
        local button = addon.Widgets.frame("Button", nil, buyFrame, "UIPanelButtonTemplate")
        button:SetSize(110, 22)
        button:SetPoint("LEFT", buyFrame.BackButton, "RIGHT", 6, 0)
        button:SetText(L.SHOP_ADD_FROM_AH)
        button:SetScript("OnClick", function()
            local ok, itemID = pcall(getItemID)
            if ok and tonumber(itemID) then ShoppingUI:open(itemID) end
        end)
    end
    addButton(auction.CommoditiesBuyFrame, function() return auction.CommoditiesBuyFrame:GetItemID() end)
    addButton(auction.ItemBuyFrame, function()
        local key = auction.ItemBuyFrame.itemKey
        return type(key) == "table" and key.itemID
    end)
    if type(AuctionHouseFavoriteContextMenu) == "function" then
        hooksecurefunc("AuctionHouseFavoriteContextMenu", function(_, itemKey)
            if IsAltKeyDown() and type(itemKey) == "table" and tonumber(itemKey.itemID) then
                ShoppingUI:open(itemKey.itemID)
            end
        end)
    end
end

function ShoppingUI:attach()
    if self.frame then return true end
    local auction = _G.AuctionHouseFrame
    if not auction then return false end
    local hooked, err = pcall(addAuctionHooks, auction)
    if not hooked then addon.Log:error("compras: " .. tostring(err)) end
    local content = buildContent(auction)
    self.frame = content
    self.tab = addon.Tabs.add(auction, "GoldPilotShoppingTab", self.DISPLAY_MODE, content, L.TAB_AH_SHOPPING, L.SHOP_WINDOW_TITLE)
    if not self.tab then
        content:Hide()
        addon.Log:warning(L.SHOP_TAB_FAILED)
    elseif type(addon.Tabs.applyEnabled) == "function" then
        -- La pestaña puede nacer con la subasta ya abierta: respeta el ajuste «sniper».
        addon.Tabs.applyEnabled()
    end
    return true
end

-- ---------------------------------------------------------------------------
-- Alt+clic derecho sobre un objeto: abre el diálogo para añadirlo a la lista. No es Mayús
-- (comprar varias en el vendedor, separar montones) ni Ctrl (lista negra, UI/Blacklist.lua).
-- ---------------------------------------------------------------------------

local function onModifiedItemClick(link)
    pcall(function()
        if type(link) ~= "string" then return end
        if type(IsAltKeyDown) ~= "function" or not IsAltKeyDown() then return end
        if type(GetMouseButtonClicked) ~= "function" or GetMouseButtonClicked() ~= "RightButton" then return end
        local itemID = tonumber(string.match(link, "item:(%d+)"))
        if itemID then ShoppingUI:open(itemID) end
    end)
end

addon.Modules:register("shoppingui", {
    onEnable = function()
        if type(hooksecurefunc) == "function" and type(HandleModifiedItemClick) == "function" then
            hooksecurefunc("HandleModifiedItemClick", onModifiedItemClick)
        end
        local function touch() ShoppingUI.dirty = true end
        for _, event in ipairs({ "GOLDPILOT_LIVE_PRICE", "GOLDPILOT_ITEM_KIND", "PLAYER_MONEY" }) do
            addon.Events:subscribe("shoppingui", event, touch)
        end
        addon.Events:subscribe("shoppingui", "GOLDPILOT_SETTING_CHANGED", touch)
        addon.Events:subscribe("shoppingui", "GOLDPILOT_SHOPPING_CHANGED", touch)
        addon.Events:subscribe("shoppingui", "PLAYER_REGEN_ENABLED", function()
            local itemID = ShoppingUI.pending
            if itemID then
                ShoppingUI.pending = nil
                ShoppingUI:open(itemID)
            end
        end)
    end,
})

return ShoppingUI
