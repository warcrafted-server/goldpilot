local _, addon = ...

addon.Widgets = {}
local Widgets = addon.Widgets

-- Paleta de la ventana de profesiones del juego: fondos marrones y bordes de bronce, sin azul.
local BACKGROUND = { 0.10, 0.07, 0.04, 0.92 }
local BORDER = { 0.62, 0.50, 0.30, 1 }
local BORDER_DIM = { 0.45, 0.35, 0.22, 1 }
local RULE = { 0.52, 0.40, 0.24, 0.8 }
local ROW_SELECTED = { 0.60, 0.45, 0.15, 0.35 }
local PANEL_BG = { 0.07, 0.05, 0.03, 0.80 }
local PANEL_BORDER = { 0.62, 0.50, 0.32, 1 }
local ROW_COLOR = { 0.89, 0.86, 0.84 }

local function inCombat()
    return InCombatLockdown and InCombatLockdown()
end

local function frame(kind, name, parent, template)
    if template then
        local ok, result = pcall(CreateFrame, kind, name, parent, template)
        if ok and result then return result end
    end
    return CreateFrame(kind, name, parent)
end

local function solidBackground(object, color)
    if not object.CreateTexture then return end
    local fill = object:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(unpack(color))
    object.solidFill = fill
end

local function applyGradient(tex, orientation, topOrLeft, bottomOrRight)
    if not tex or not tex.SetColorTexture then return end
    local minC, maxC = topOrLeft, bottomOrRight
    if orientation == "VERTICAL" then minC, maxC = bottomOrRight, topOrLeft end
    if tex.SetGradient and type(CreateColor) == "function" then
        tex:SetColorTexture(1, 1, 1, 1)
        pcall(tex.SetGradient, tex, orientation, CreateColor(unpack(minC)), CreateColor(unpack(maxC)))
    elseif tex.SetGradientAlpha then
        tex:SetColorTexture(1, 1, 1, 1)
        pcall(tex.SetGradientAlpha, tex, orientation,
            minC[1], minC[2], minC[3], minC[4] or 1,
            maxC[1], maxC[2], maxC[3], maxC[4] or 1)
    else
        tex:SetColorTexture(unpack(topOrLeft))
    end
end

local function addBorder4(frame, color, layer)
    color = color or BORDER_DIM
    local border = { color = color }
    local function edge(first, second, axis)
        local tex = frame:CreateTexture(nil, layer or "BORDER")
        tex:SetPoint(first, frame, first, 0, 0)
        tex:SetPoint(second, frame, second, 0, 0)
        if axis == "height" then
            if tex.SetHeight then tex:SetHeight(1) end
        elseif tex.SetWidth then
            tex:SetWidth(1)
        end
        tex:SetColorTexture(unpack(color))
        return tex
    end
    border.top = edge("TOPLEFT", "TOPRIGHT", "height")
    border.bottom = edge("BOTTOMLEFT", "BOTTOMRIGHT", "height")
    border.left = edge("TOPLEFT", "BOTTOMLEFT", "width")
    border.right = edge("TOPRIGHT", "BOTTOMRIGHT", "width")
    border[1], border[2], border[3], border[4] = border.top, border.bottom, border.left, border.right
    function border:setColor(newColor, g, b, a)
        local value = type(newColor) == "table" and newColor or { newColor, g, b, a }
        self.color = value
        for index = 1, 4 do self[index]:SetColorTexture(unpack(value)) end
    end
    border.SetColor = border.setColor
    return border
end

Widgets.frame = frame

function Widgets.truncate(value, maxCharacters)
    local valueString = tostring(value or "?")
    maxCharacters = math.max(1, tonumber(maxCharacters) or 1)
    local starts, index = {}, 1
    while index <= #valueString do
        starts[#starts + 1] = index
        local byte = string.byte(valueString, index)
        if byte < 0x80 then index = index + 1
        elseif byte < 0xE0 then index = index + 2
        elseif byte < 0xF0 then index = index + 3
        else index = index + 4 end
    end
    if #starts <= maxCharacters then return valueString end
    local prefixCount = math.max(0, maxCharacters - 1)
    local finish = prefixCount > 0 and starts[prefixCount + 1] - 1 or 0
    return string.sub(valueString, 1, finish) .. "…"
end

-- Recorta el borde gris que traen los iconos del juego.
local function cropIcon(texture)
    if texture.SetTexCoord then texture:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
end

local function hasAtlas(name)
    if type(name) ~= "string" then return false end
    if type(C_Texture) ~= "table" or type(C_Texture.GetAtlasInfo) ~= "function" then return false end
    local ok, info = pcall(C_Texture.GetAtlasInfo, name)
    return ok and info ~= nil
end

local function setAtlas(texture, name, useSize)
    if not hasAtlas(name) or type(texture.SetAtlas) ~= "function" then return false end
    local ok = pcall(texture.SetAtlas, texture, name, useSize)
    return ok
end

local function hoverGlow(button, atlas)
    local glow = button:CreateTexture(nil, "HIGHLIGHT")
    glow:SetAllPoints()
    if atlas and setAtlas(glow, atlas) then return glow end
    glow:SetColorTexture(1, 0.82, 0.2, 0.08)
    return glow
end

local function selectionBand(button)
    local band = button:CreateTexture(nil, "ARTWORK")
    band:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
    band:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
    if band.SetWidth then band:SetWidth(3) end
    band:SetColorTexture(0.9, 0.72, 0.29, 1)
    return band
end

local LIST_BG_ATLAS = "Professions-background-summarylist"
local ROW_HOVER_ATLAS = "Professions_Recipe_Hover"
local ROW_ACTIVE_ATLAS = "Professions_Recipe_Active"
-- Marco interior de los paneles: esquinas de 6 px y bordes de 3 px.
local INNER = {
    { "UI-Frame-InnerTopLeft", "TOPLEFT" }, { "UI-Frame-InnerTopRight", "TOPRIGHT" },
    { "UI-Frame-InnerBotLeftCorner", "BOTTOMLEFT" }, { "UI-Frame-InnerBotRight", "BOTTOMRIGHT" },
}

local function innerFrame(panel)
    local corners, created = {}, {}
    local function newTexture()
        local texture = panel:CreateTexture(nil, "BORDER")
        created[#created + 1] = texture
        return texture
    end
    local function discard()
        for _, texture in ipairs(created) do
            if texture.Hide then texture:Hide() end
        end
    end
    for _, piece in ipairs(INNER) do
        local texture = newTexture()
        if not setAtlas(texture, piece[1], true) then
            discard()
            return false
        end
        texture:SetPoint(piece[2], panel, piece[2], 0, 0)
        corners[piece[2]] = texture
    end
    local function edge(atlas, a, ap, b, bp)
        local texture = newTexture()
        if not setAtlas(texture, atlas, true) then
            texture:Hide()
            return
        end
        texture:SetPoint(ap[1], corners[a], ap[2], 0, 0)
        texture:SetPoint(bp[1], corners[b], bp[2], 0, 0)
    end
    edge("_UI-Frame-InnerTopTile", "TOPLEFT", { "TOPLEFT", "TOPRIGHT" }, "TOPRIGHT", { "TOPRIGHT", "TOPLEFT" })
    edge("_UI-Frame-InnerBotTile", "BOTTOMLEFT", { "BOTTOMLEFT", "BOTTOMRIGHT" }, "BOTTOMRIGHT", { "BOTTOMRIGHT", "BOTTOMLEFT" })
    edge("!UI-Frame-InnerLeftTile", "TOPLEFT", { "TOPLEFT", "BOTTOMLEFT" }, "BOTTOMLEFT", { "BOTTOMLEFT", "TOPLEFT" })
    edge("!UI-Frame-InnerRightTile", "TOPRIGHT", { "TOPRIGHT", "BOTTOMRIGHT" }, "BOTTOMRIGHT", { "BOTTOMRIGHT", "TOPRIGHT" })
    return true
end

local function backdrop(object, color)
    if type(object.CreateTexture) == "function" and hasAtlas(LIST_BG_ATLAS) then
        local fill = object:CreateTexture(nil, "BACKGROUND")
        if setAtlas(fill, LIST_BG_ATLAS) then
            if innerFrame(object) then
                fill:SetPoint("TOPLEFT", object, "TOPLEFT", 2, -2)
                fill:SetPoint("BOTTOMRIGHT", object, "BOTTOMRIGHT", -2, 2)
                object.atlasBackground = fill
                return
            end
        end
        if fill.Hide then fill:Hide() end
    end
    color = color or PANEL_BG
    solidBackground(object, { color[1], color[2], color[3], color[4] or 1 })
    if object.SetBackdrop then
        pcall(object.SetBackdrop, object, {
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
    end
    if object.SetBackdropColor then pcall(object.SetBackdropColor, object, unpack(color)) end
    if object.SetBackdropBorderColor then pcall(object.SetBackdropBorderColor, object, unpack(PANEL_BORDER)) end
end

local TEXT_COLOR = ROW_COLOR

local function text(parent, value, size, color, fontObject)
    local label = parent:CreateFontString(nil, "OVERLAY", fontObject or "GameFontNormal")
    if not fontObject or type(_G[fontObject]) ~= "table" then
        if label.SetFont then label:SetFont((STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"), size or 12, "") end
    end
    if label.SetTextColor then label:SetTextColor(unpack(color or ROW_COLOR)) end
    label:SetText(value or "")
    return label
end

-- Marco nativo con retrato; si el cliente no tiene la plantilla, marco propio con título y cierre.
function Widgets.window(name, title, width, height)
    local root = frame("Frame", name, UIParent, "PortraitFrameTemplate")
    local native = root.SetPortraitToAsset ~= nil or root.PortraitContainer ~= nil
    root:SetSize(width, height)
    root:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    root:SetFrameStrata("HIGH")
    root:SetMovable(true)
    root:EnableMouse(true)
    root:SetClampedToScreen(true)
    root:RegisterForDrag("LeftButton")
    root:SetScript("OnDragStart", function(self) if not inCombat() then self:StartMoving() end end)
    root:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    root.native = native

    if native then
        if root.SetTitle then pcall(root.SetTitle, root, title) end
        if root.SetPortraitToAsset then pcall(root.SetPortraitToAsset, root, addon.Theme.iconPath()) end
        local painted = addon.Skin and addon.Skin.Background and addon.Skin.Background(root)
        local fill
        if painted then
            fill = root.goldpilotBackground
        else
            solidBackground(root, BACKGROUND)
            fill = root.solidFill
        end
        -- El relleno no debe asomar por fuera del marco.
        if fill and fill.ClearAllPoints then
            fill:ClearAllPoints()
            fill:SetPoint("TOPLEFT", root, "TOPLEFT", 3, -22)
            fill:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", -3, 3)
        end
        root.closeButton = root.CloseButton
    else
        backdrop(root)
        local heading = text(root, title, 14, { 0.9, 0.72, 0.29 })
        heading:SetPoint("TOPLEFT", root, "TOPLEFT", 16, -8)
        root.title = heading
    end
    if not root.closeButton then
        local close = frame("Button", nil, root, "UIPanelCloseButton")
        close:SetSize(24, 24)
        close:SetPoint("TOPRIGHT", root, "TOPRIGHT", -4, -4)
        root.closeButton = close
    end
    root.closeButton:SetScript("OnClick", function() root:Hide() end)
    return root
end

-- Pestañas laterales, en columna a la derecha de la ventana, con las mismas piezas que las de la ficha del
-- personaje (55x60 y los atlas common-sidetab), como las de AllRounder y AllLearn. El nombre va en su tooltip.
local TAB_WIDTH, TAB_HEIGHT = 55, 60
do
    -- Medidas propias del atlas: estirarlo emborrona el filete del borde.
    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("common-sidetab")
    if info and (info.width or 0) > 0 and (info.height or 0) > 0 then TAB_WIDTH, TAB_HEIGHT = info.width, info.height end
end
local TAB_STEP = TAB_HEIGHT - 3
-- Icono dentro del filete, como en las pestañas del juego.
local TAB_ICON = math.floor(TAB_WIDTH * 0.66 + 0.5)

-- La máscara del juego recorta el icono con el bisel de la pestaña.
local function sideTabMask(tab, icon)
    if not (tab.CreateMaskTexture and icon.AddMaskTexture and C_Texture and C_Texture.GetAtlasInfo
        and C_Texture.GetAtlasInfo("common-sidetab-mask")) then return end
    local mask = tab:CreateMaskTexture()
    mask:SetAllPoints(tab)
    mask:SetAtlas("common-sidetab-mask")
    icon:AddMaskTexture(mask)
end
local TAB_ICONS = {
    now = "Interface\\Icons\\INV_Misc_PocketWatch_01", inventory = "Interface\\Icons\\INV_Misc_Bag_08",
    trading = "Interface\\Icons\\INV_Misc_Coin_01", zones = "Interface\\Icons\\INV_Misc_Map_01",
    profit = "Interface\\Icons\\INV_Misc_Note_01", craft = "Interface\\Icons\\Trade_BlackSmithing",
    settings = "Interface\\Icons\\INV_Misc_Gear_01",
}
local TAB_FALLBACK = "Interface\\Icons\\INV_Misc_QuestionMark"

local function atlasTexture(parent, layer, atlas)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetSize(TAB_WIDTH, TAB_HEIGHT)
    texture:SetPoint("CENTER", parent, "CENTER", 0, 0)
    if texture.SetAtlas then pcall(texture.SetAtlas, texture, atlas) end
    texture.atlasName = atlas
    return texture
end

function Widgets.tabButton(bar, name, label)
    local button = frame("Button", nil, bar)
    button.name, button.label = name, label
    button:SetSize(TAB_WIDTH, TAB_HEIGHT)
    button:SetPoint("TOPLEFT", bar.owner, "TOPRIGHT", -4, -40 - #bar.buttons * TAB_STEP)
    button.background = atlasTexture(button, "BACKGROUND", "common-sidetab")
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(TAB_ICON, TAB_ICON)
    button.icon:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.icon:SetTexture(TAB_ICONS[name] or TAB_FALLBACK)
    if button.icon.SetTexCoord then button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
    sideTabMask(button, button.icon)
    button.selectedTexture = atlasTexture(button, "OVERLAY", "common-sidetab-selected")
    button.selectedTexture:Hide()
    local highlight = atlasTexture(button, "HIGHLIGHT", "common-sidetab-hover")
    if highlight.SetBlendMode then highlight:SetBlendMode("ADD") end
    button:SetScript("OnEnter", function(self)
        if not GameTooltip or inCombat() then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.label or "", 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return button
end

function Widgets.tabs(parent, onChange)
    local bar = frame("Frame", nil, parent)
    bar:SetAllPoints(parent)
    bar.owner = parent
    bar.buttons, bar.selected = {}, nil
    function bar:mark(name)
        self.selected = name
        for _, button in ipairs(self.buttons) do
            if button.name == name then button.selectedTexture:Show() else button.selectedTexture:Hide() end
        end
    end
    function bar:select(name)
        if inCombat() then return false end
        self:mark(name)
        if onChange then onChange(name) end
    end
    function bar:add(name, label)
        local button = Widgets.tabButton(self, name, label)
        button:SetScript("OnClick", function() bar:select(name) end)
        self.buttons[#self.buttons + 1] = button
        if self.selected then self:mark(self.selected) end
        return button
    end
    return bar
end

-- Mismo marco que panel, reutilizable sobre objetos ya creados.
function Widgets.stylePanel(object, color)
    backdrop(object, color)
    return object
end

-- Recuadro oscuro con borde bronce, por detrás de los controles de la página.
function Widgets.panel(parent, level)
    local panel = frame("Frame", nil, parent, "BackdropTemplate")
    if panel.SetFrameLevel and level then panel:SetFrameLevel(math.max(0, level)) end
    backdrop(panel, { 0.05, 0.035, 0.02, 1 })
    return panel
end

function Widgets.sidePanel(parent, title, width)
    if inCombat() or not parent then return nil end
    local panel = frame("Frame", nil, parent, "BackdropTemplate")
    panel:SetSize(width, 100)
    panel:SetFrameStrata("DIALOG")
    backdrop(panel, { 0.05, 0.035, 0.02, 0.97 })
    panel.icon = panel:CreateTexture(nil, "ARTWORK")
    panel.icon:SetSize(16, 16)
    panel.icon:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -8)
    panel.icon:SetTexture(addon.Theme.iconPath())
    panel.title = text(panel, title, 12, { 0.9, 0.72, 0.29 })
    panel.title:SetPoint("LEFT", panel.icon, "RIGHT", 6, 0)
    panel.separator = panel:CreateTexture(nil, "ARTWORK")
    panel.separator:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -30)
    panel.separator:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -30)
    panel.separator:SetHeight(1)
    panel.separator:SetColorTexture(unpack(RULE))
    panel.contentTop = 36
    return panel
end

-- Selector de vista o filtro: oscuro y con flecha, para no confundirlo con un botón de acción.
function Widgets.selector(parent, width)
    local button = frame("Button", nil, parent)
    button:SetSize(width, 24)
    local border = button:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    border:SetColorTexture(unpack(BORDER_DIM))
    local fill = button:CreateTexture(nil, "BORDER")
    fill:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
    fill:SetColorTexture(0.05, 0.035, 0.02, 1)
    local arrow = button:CreateTexture(nil, "ARTWORK")
    arrow:SetSize(14, 14)
    arrow:SetPoint("RIGHT", button, "RIGHT", -5, 0)
    arrow:SetTexture("Interface/ChatFrame/ChatFrameExpandArrow")
    hoverGlow(button)
    if button.SetNormalFontObject then button:SetNormalFontObject("GameFontNormal") end
    function button:Choose(value)
        if inCombat() then return end
        if type(self.onSelect) == "function" then self.onSelect(value) end
    end
    function button:SetOptions(getOptions, isSelected, onSelect)
        self.getOptions, self.isSelected, self.onSelect = getOptions, isSelected, onSelect
        self:SetScript("OnClick", function(selector)
            if inCombat() then return end
            local options = type(selector.getOptions) == "function" and selector.getOptions()
                or selector.getOptions or {}
            if #options == 0 then return end
            local index = 0
            for position, option in ipairs(options) do
                if type(selector.isSelected) == "function" and selector.isSelected(option.value) then
                    index = position
                    break
                end
            end
            local nextOption = options[index % #options + 1]
            if nextOption then selector:Choose(nextOption.value) end
        end)
        return self
    end
    return button
end

-- Sub-pestaña plana: sin plantilla ni flecha, con línea dorada que marca la activa.
function Widgets.subTab(parent, width, label)
    local button = frame("Button", nil, parent)
    button:SetSize(width or 96, 24)
    local border = button:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    border:SetColorTexture(unpack(BORDER_DIM))
    local fill = button:CreateTexture(nil, "BORDER")
    fill:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
    fill:SetColorTexture(0.05, 0.035, 0.02, 1)
    button.fill = fill
    local line = button:CreateTexture(nil, "ARTWORK")
    line:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
    line:SetHeight(2)
    line:SetColorTexture(0.9, 0.72, 0.29, 1)
    line:Hide()
    button.line = line
    hoverGlow(button)
    button.caption = label or ""
    button.value = button.caption
    button.label = text(button, button.caption, 12)
    button.label:SetPoint("CENTER", button, "CENTER", 0, 0)
    function button:setActive(active)
        self.active = active == true
        if active then
            self.line:Show()
            self.fill:SetColorTexture(0.26, 0.18, 0.09, 1)
            self.label:SetText("|cffffd100" .. self.caption .. "|r")
        else
            self.line:Hide()
            self.fill:SetColorTexture(0.05, 0.035, 0.02, 1)
            self.label:SetText(self.caption)
        end
    end
    button:setActive(false)
    return button
end

function Widgets.list(parent, onSelect, width)
    width = width or 320
    -- Las filas de la lista de recetas del juego; sin sus atlas se queda el aspecto propio.
    local nativeRows = hasAtlas(ROW_HOVER_ATLAS) and hasAtlas(ROW_ACTIVE_ATLAS)
    local scroll = frame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, -84)
    scroll:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 16, 16)
    scroll:SetWidth(width)
    local content = frame("Frame", nil, scroll)
    content:SetSize(width - 4, 1)
    scroll:SetScrollChild(content)
    scroll.rows, scroll.data, scroll.selected, scroll.onSelect = {}, {}, nil, onSelect
    local offset = 0
    local function viewportHeight()
        local height = scroll.GetHeight and tonumber(scroll:GetHeight()) or 0
        if not height or height <= 0 then height = 360 end
        return height
    end
    local function visibleCount()
        return math.max(1, math.ceil(viewportHeight() / 28) + 1)
    end
    local function hookScript(object, script, handler)
        if object.HookScript then object:HookScript(script, handler)
        elseif object.SetScript then object:SetScript(script, handler) end
    end
    local render
    local function createRow(index)
        local row = frame("Button", nil, content)
        row:SetSize(width - 4, 28)
        row.text = text(row, "", 12, nil, nativeRows and "GameFontHighlight_NoShadow" or nil)
        row.rightText = text(row, "", 11)
        row.rightText:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        row.tagBg = row:CreateTexture(nil, "BORDER")
        if row.tagBg.SetSize then row.tagBg:SetSize(24, 16) end
        row.tagBg:SetPoint("RIGHT", row.rightText, "LEFT", -6, 0)
        row.tagBg:Hide()
        row.tag = text(row, "", 10, { 0.83, 0.83, 0.83 })
        if row.tag.SetJustifyH then row.tag:SetJustifyH("RIGHT") end
        row.tag:SetPoint("RIGHT", row.tagBg, "RIGHT", -4, 0)
        row.tag:Hide()
        if row.text.SetJustifyH then row.text:SetJustifyH("LEFT") end
        if row.text.SetWordWrap then row.text:SetWordWrap(false) end
        row.background = row:CreateTexture(nil, "BACKGROUND")
        row.background:SetAllPoints()
        row.divider = row:CreateTexture(nil, "BORDER")
        row.divider:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
        row.divider:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
        if row.divider.SetHeight then row.divider:SetHeight(1) end
        if nativeRows then
            row.divider:Hide()
        else
            row.divider:SetColorTexture(unpack(RULE))
        end
        row.iconBorder = row:CreateTexture(nil, "BORDER")
        if row.iconBorder.SetSize then row.iconBorder:SetSize(22, 22) end
        row.iconBorder:SetPoint("LEFT", row, "LEFT", 7, 0)
        row.iconBorder:SetColorTexture(unpack(BORDER_DIM))
        row.iconBorder:Hide()
        row.band = selectionBand(row)
        if nativeRows then row.band:Hide() end
        row.highlight = hoverGlow(row, nativeRows and ROW_HOVER_ATLAS or nil)
        row:SetScript("OnClick", function(self)
            if inCombat() then return end
            scroll.selected = self.data.key or self.dataIndex
            if scroll.onSelect then scroll.onSelect(self.data) end
            render()
        end)
        scroll.rows[index] = row
        return row
    end
    render = function()
        local start = math.floor(offset / 28) + 1
        local count = math.min(math.max(0, #scroll.data - start + 1), visibleCount())
        for index = 1, count do
            local dataIndex = start + index - 1
            local row, data = scroll.rows[index] or createRow(index), scroll.data[dataIndex]
            row.data, row.dataIndex = data, dataIndex
            row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(dataIndex - 1) * 28)
            local badge = data.class and addon.Theme and addon.Theme.badge(data.class) or ""
            row.text:SetText((data.header and "|cffffd100" or "") .. badge .. (data.text or "") .. (data.header and "|r" or ""))
            row.rightText:SetText(data.right or "")
            -- Las filas se reciclan: sin color propio hay que volver al de partida.
            if row.text.SetTextColor then row.text:SetTextColor(unpack(data.color or TEXT_COLOR)) end
            if row.rightText.SetTextColor then row.rightText:SetTextColor(unpack(data.rightColor or TEXT_COLOR)) end
            if row.text.ClearAllPoints then row.text:ClearAllPoints() end
            row.text:SetPoint("LEFT", row, "LEFT", data.icon and 34 or 10, 0)
            if data.tag and data.tag ~= "" then
                local tagText = tostring(data.tag)
                row.tag:SetText(tagText)
                if row.tag.SetTextColor then row.tag:SetTextColor(unpack(data.tagColor or TEXT_COLOR)) end
                local tagWidth = math.max(16, #tagText * 7 + 10)
                if row.tagBg.ClearAllPoints then row.tagBg:ClearAllPoints() end
                row.tagBg:SetPoint("RIGHT", row.rightText, "LEFT", -6, 0)
                if row.tagBg.SetSize then row.tagBg:SetSize(tagWidth, 16) end
                if data.tagBg then
                    row.tagBg:SetColorTexture(unpack(data.tagBg))
                    row.tagBg:Show()
                    if row.tag.ClearAllPoints then row.tag:ClearAllPoints() end
                    row.tag:SetPoint("RIGHT", row.tagBg, "RIGHT", -4, 0)
                    row.tag:Show()
                    row.text:SetPoint("RIGHT", row.tagBg, "LEFT", -6, 0)
                else
                    row.tagBg:Hide()
                    if row.tag.ClearAllPoints then row.tag:ClearAllPoints() end
                    row.tag:SetPoint("RIGHT", row.rightText, "LEFT", -6, 0)
                    row.tag:Show()
                    row.text:SetPoint("RIGHT", row.tag, "LEFT", -6, 0)
                end
            else
                row.tag:Hide()
                row.tagBg:Hide()
                row.text:SetPoint("RIGHT", row.rightText, "LEFT", -8, 0)
            end
            if data.icon then
                row.icon = row.icon or row:CreateTexture(nil, "ARTWORK")
                row.icon:SetSize(20, 20)
                row.icon:SetPoint("LEFT", row, "LEFT", 8, 0)
                cropIcon(row.icon)
                row.icon:SetTexture(data.icon)
                row.icon:Show()
                row.iconBorder:Show()
            else
                if row.icon then row.icon:Hide() end
                row.iconBorder:Hide()
            end
            if scroll.selected ~= nil and (data.key or dataIndex) == scroll.selected then
                if nativeRows then
                    setAtlas(row.background, ROW_ACTIVE_ATLAS)
                    row.background:Show()
                    row.band:Hide()
                else
                    applyGradient(row.background, "HORIZONTAL", ROW_SELECTED, ROW_SELECTED)
                    row.band:SetColorTexture(0.9, 0.72, 0.29, 1)
                    row.band:Show()
                end
            else
                local shade = dataIndex % 2 == 0 and 0.105 or 0.13
                local plain = { shade, shade * 0.78, shade * 0.55, 0.8 }
                applyGradient(row.background, "HORIZONTAL", plain, plain)
                if nativeRows then
                    row.band:Hide()
                elseif data.accent then
                    row.band:SetColorTexture(unpack(data.accent))
                    row.band:Show()
                else
                    row.band:Hide()
                end
            end
            row:Show()
        end
        for index = count + 1, #scroll.rows do scroll.rows[index]:Hide() end
    end
    local function clampOffset()
        local limit = math.max(0, #(scroll.data or {}) * 28 - viewportHeight())
        if offset > limit then
            offset = limit
            if scroll.SetVerticalScroll then scroll:SetVerticalScroll(limit) end
            local bar = scroll.ScrollBar
            if bar and bar.SetValue then bar:SetValue(limit) end
        end
    end
    function scroll:setRows(rows)
        if inCombat() then return false end
        self.data = rows or {}
        local height = #self.data * 28
        content:SetHeight(math.max(1, height))
        local bar = self.ScrollBar
        if bar and bar.Show then
            if height > viewportHeight() then bar:Show() else bar:Hide() end
        end
        -- Refrescar no debe perder la posición; si la lista se acorta, se ajusta al nuevo final.
        clampOffset()
        render()
    end
    hookScript(scroll, "OnVerticalScroll", function(_, value)
        offset = math.max(0, tonumber(value) or 0)
        render()
    end)
    hookScript(scroll, "OnSizeChanged", function()
        local bar = scroll.ScrollBar
        if bar and bar.Show then
            if #(scroll.data or {}) * 28 > viewportHeight() then bar:Show() else bar:Hide() end
        end
        clampOffset()
        render()
    end)
    return scroll
end

-- Ancho real del texto ya puesto; nil si el cliente aún no lo sabe.
local function stringWidth(label)
    local value = label.GetStringWidth and label:GetStringWidth() or 0
    return value > 0 and value or nil
end

local DETAIL_BOX_STYLES = {
    dark = { fill = { 0.05, 0.035, 0.02, 0.95 }, border = { 0.45, 0.35, 0.22, 0.9 } },
    green = { fill = { 0.10, 0.22, 0.12, 0.92 }, border = { 0.24, 0.52, 0.28, 0.95 } },
    gold = { fill = { 0.26, 0.19, 0.08, 0.92 }, border = { 0.62, 0.47, 0.22, 0.95 } },
}

local function detailLineHeight(label, line, value, width)
    local measured = label and label.GetHeight and tonumber(label:GetHeight()) or 0
    if measured and measured > 0 then return measured end
    local size = line and line.size or 12
    local textValue = tostring(value or "")
    local usable = math.max(20, width - 8)
    local rows = math.max(1, math.ceil(#textValue * size * 0.55 / usable))
    return rows * (size + 2) + 2
end

function Widgets.detail(parent)
    local panel = frame("Frame", nil, parent, "BackdropTemplate")
    panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 352, -84)
    panel:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -16, 16)
    backdrop(panel, { 0.05, 0.035, 0.02, 0.95 })
    local scroll = frame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -24, 6)
    local content = frame("Frame", nil, scroll)
    content:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, 0)
    content:SetSize(300, 1)
    scroll:SetScrollChild(content)
    panel.scroll = scroll
    panel.content = content
    panel.lines, panel.boxes, panel.labels, panel.values = {}, {}, {}, {}

    local function viewportHeight()
        local height = scroll.GetHeight and tonumber(scroll:GetHeight()) or 0
        if not height or height <= 0 then height = 200 end
        return height
    end
    local function maxScroll()
        return math.max(0, (scroll.contentHeight or 0) - viewportHeight())
    end
    local function applyScrollOffset(value)
        local offset = math.max(0, math.min(maxScroll(), tonumber(value) or 0))
        scroll.verticalScroll = offset
        scroll.scrollOffset = offset
        if scroll.SetVerticalScroll then scroll:SetVerticalScroll(offset) end
        local bar = scroll.ScrollBar
        if bar and bar.SetValue then bar:SetValue(offset) end
        return offset
    end
    local function updateScrollBar()
        local bar = scroll.ScrollBar
        local overflow = (scroll.contentHeight or 0) > viewportHeight()
        if bar then
            if overflow then
                if bar.Show then bar:Show() end
            elseif bar.Hide then
                bar:Hide()
            end
        end
        scroll.maxScroll = maxScroll()
        if (scroll.verticalScroll or 0) > scroll.maxScroll then applyScrollOffset(scroll.maxScroll) end
    end
    local function wheel(_, delta)
        return applyScrollOffset((scroll.verticalScroll or 0) - (tonumber(delta) or 0) * 36)
    end
    if scroll.EnableMouseWheel then scroll:EnableMouseWheel(true) end
    scroll:SetScript("OnMouseWheel", wheel)
    if panel.EnableMouseWheel then panel:EnableMouseWheel(true) end
    panel:SetScript("OnMouseWheel", wheel)
    if scroll.HookScript then scroll:HookScript("OnSizeChanged", updateScrollBar) end

    local function createBox()
        local fill = content:CreateTexture(nil, "BACKGROUND")
        local box = { fill = fill, bg = fill, hidden = true, visible = false }
        local border = { color = { 0.45, 0.35, 0.22, 0.9 } }
        local function edge(first, second, axis)
            local tex = content:CreateTexture(nil, "BORDER")
            tex:SetPoint(first, fill, first, 0, 0)
            tex:SetPoint(second, fill, second, 0, 0)
            if axis == "height" then
                if tex.SetHeight then tex:SetHeight(1) end
            elseif tex.SetWidth then
                tex:SetWidth(1)
            end
            tex:SetColorTexture(unpack(border.color))
            return tex
        end
        border.top = edge("TOPLEFT", "TOPRIGHT", "height")
        border.bottom = edge("BOTTOMLEFT", "BOTTOMRIGHT", "height")
        border.left = edge("TOPLEFT", "BOTTOMLEFT", "width")
        border.right = edge("TOPRIGHT", "BOTTOMRIGHT", "width")
        function border:setColor(value)
            self.color = value
            self.top:SetColorTexture(unpack(value))
            self.bottom:SetColorTexture(unpack(value))
            self.left:SetColorTexture(unpack(value))
            self.right:SetColorTexture(unpack(value))
        end
        border.SetColor = border.setColor
        box.border = border
        function box:Show()
            self.hidden, self.visible = false, true
            fill:Show()
            border.top:Show()
            border.bottom:Show()
            border.left:Show()
            border.right:Show()
        end
        function box:Hide()
            self.hidden, self.visible = true, false
            fill:Hide()
            border.top:Hide()
            border.bottom:Hide()
            border.left:Hide()
            border.right:Hide()
        end
        box:Hide()
        return box
    end

    function panel:setLines(lines)
        if inCombat() then return false end
        lines = lines or {}
        self.labels, self.values, self.boxes = self.labels or {}, self.values or {}, self.boxes or {}
        for _, label in ipairs(self.labels) do label:Hide() end
        for _, label in pairs(self.values) do label:Hide() end
        for _, box in ipairs(self.boxes) do box:Hide() end
        self.lines = {}
        local width = self.contentWidth or 300
        if content.SetWidth then content:SetWidth(width + 12) end
        local contentHeight = 6
        for i, value in ipairs(lines) do
            local line = type(value) == "table" and value or { text = value }
            local label = self.labels[i]
            if not label then
                label = text(content, "", 12)
                if label.SetJustifyH then label:SetJustifyH("LEFT") end
                self.labels[i] = label
            end
            if label.SetFont then label:SetFont((STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"), line.size or 12, "") end
            if label.SetWidth then label:SetWidth(line.right and width * 0.62 or width) end
            if label.ClearAllPoints then label:ClearAllPoints() end
            local gap = line.gap or 4
            if i > 1 then
                contentHeight = contentHeight + gap
                label:SetPoint("TOPLEFT", self.labels[i - 1], "BOTTOMLEFT", 0, -gap)
            else
                label:SetPoint("TOPLEFT", content, "TOPLEFT", 6, -6)
            end
            label:SetText(line.text or "")
            if label.SetTextColor then label:SetTextColor(unpack(line.color or ROW_COLOR)) end
            label:Show()
            local height = detailLineHeight(label, line, line.text, width)
            if line.right then
                local right = self.values[i]
                if not right then
                    right = text(content, "", 12)
                    if right.SetJustifyH then right:SetJustifyH("RIGHT") end
                    self.values[i] = right
                end
                if right.SetFont then right:SetFont((STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"), line.size or 12, "") end
                if right.ClearAllPoints then right:ClearAllPoints() end
                right:SetPoint("TOPRIGHT", label, "TOPLEFT", width, 0)
                right:SetText(line.right)
                local used = stringWidth(right)
                if used and label.SetWidth then label:SetWidth(math.max(width * 0.4, width - used - 8)) end
                if right.SetTextColor then right:SetTextColor(unpack(line.rightColor or { 1, 1, 1 })) end
                right:Show()
                local rightHeight = detailLineHeight(right, line, line.right, width * 0.4)
                if rightHeight > height then height = rightHeight end
            end
            contentHeight = contentHeight + height
            local style = line.box and (DETAIL_BOX_STYLES[line.box] or DETAIL_BOX_STYLES.dark) or nil
            local box = self.boxes[i]
            if style then
                if not box then
                    box = createBox()
                    self.boxes[i] = box
                end
                box.fill:SetColorTexture(unpack(style.fill))
                box.color = style.fill
                box.border:setColor(style.border)
                if box.fill.ClearAllPoints then box.fill:ClearAllPoints() end
                box.fill:SetPoint("TOPLEFT", label, "TOPLEFT", -5, 4)
                box.fill:SetPoint("BOTTOMRIGHT", label, "BOTTOMLEFT", width + 5, -4)
                box:Show()
            elseif box then
                box:Hide()
            end
            self.lines[i] = label
        end
        local totalHeight = math.max(1, contentHeight + 8)
        if content.SetHeight then content:SetHeight(totalHeight) end
        scroll.contentHeight = totalHeight
        scroll.verticalScroll = 0
        scroll.scrollOffset = 0
        if scroll.SetVerticalScroll then scroll:SetVerticalScroll(0) end
        local bar = scroll.ScrollBar
        if bar and bar.SetValue then bar:SetValue(0) end
        updateScrollBar()
        return true
    end
    return panel
end

function Widgets.cards(parent, onSelect, width)
    width = width or 420
    local panel = frame("Frame", nil, parent)
    panel:SetSize(width, 6 * 60 - 4)
    panel.items, panel.onSelect = {}, onSelect
    local function makeCard(index)
        local button = frame("Button", nil, panel)
        button:SetSize(width, 56)
        button.fill = button:CreateTexture(nil, "BACKGROUND")
        button.fill:SetAllPoints()
        button.border = addBorder4(button, BORDER_DIM, "BORDER")
        button.iconBorder = button:CreateTexture(nil, "BORDER")
        if button.iconBorder.SetSize then button.iconBorder:SetSize(34, 34) end
        button.iconBorder:SetPoint("LEFT", button, "LEFT", 9, 0)
        button.iconBorder:SetColorTexture(unpack(BORDER_DIM))
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetSize(32, 32)
        button.icon:SetPoint("LEFT", button, "LEFT", 10, 0)
        cropIcon(button.icon)
        hoverGlow(button)
        button.title = text(button, "", 13, { 0.83, 0.83, 0.83 })
        button.reason = text(button, "", 11, { 0.57, 0.57, 0.57 })
        button.amount = text(button, "", 13)
        button.confidence = text(button, "", 10, { 0.57, 0.57, 0.57 })
        button.confBg = button:CreateTexture(nil, "BORDER")
        button.confBg:SetColorTexture(0.16, 0.11, 0.06, 0.78)
        button.confBg:Hide()
        button.band = button:CreateTexture(nil, "OVERLAY")
        button.band:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
        button.band:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
        if button.band.SetWidth then button.band:SetWidth(3) end
        panel.items[index] = button
        button:SetScript("OnClick", function(self)
            if inCombat() then return end
            panel.selectedKey = self.data.key
            panel:setCards(panel.data)
            if panel.onSelect then panel.onSelect(self.data) end
        end)
        return button
    end
    function panel:setCards(list)
        if inCombat() then return false end
        self.data = list or {}
        for i = 1, math.min(#self.data, 6) do
            local data = self.data[i]
            local button = self.items[i] or makeCard(i)
            button:SetSize(width, 56)
            if button.ClearAllPoints then button:ClearAllPoints() end
            button:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -(i - 1) * 60)
            button.data = data
            local selected = data.key == self.selectedKey
            if selected then
                applyGradient(button.fill, "VERTICAL",
                    { 0.26, 0.18, 0.09, 0.95 }, { 0.16, 0.11, 0.06, 0.9 })
                button.border:setColor(BORDER)
            else
                applyGradient(button.fill, "VERTICAL",
                    { 0.10, 0.07, 0.04, 0.88 }, { 0.05, 0.035, 0.02, 0.85 })
                button.border:setColor(BORDER_DIM)
            end
            button.band:SetColorTexture(unpack(data.accent or { 0.6, 0.6, 0.6 }))
            button.icon:SetTexture(data.icon or "")
            button.title:SetText(data.title or "")
            button.reason:SetText(data.reason or "")
            button.amount:SetText(data.right or "")
            if button.amount.SetTextColor then button.amount:SetTextColor(unpack(data.rightColor or { 1, 1, 1 })) end
            local confidenceText = data.confidence or ""
            button.confidence:SetText(confidenceText)
            if button.confidence.SetTextColor then
                button.confidence:SetTextColor(unpack(data.confidenceColor or { 0.57, 0.57, 0.57 }))
            end
            if confidenceText ~= "" then
                local confidenceWidth = stringWidth(button.confidence) or (#confidenceText * 6 + 6)
                if button.confBg.ClearAllPoints then button.confBg:ClearAllPoints() end
                button.confBg:SetPoint("RIGHT", button.confidence, "RIGHT", 4, 0)
                if button.confBg.SetSize then button.confBg:SetSize(confidenceWidth + 10, 16) end
                button.confBg:Show()
            else
                button.confBg:Hide()
            end
            local textWidth = math.max(40, width - 52 - 120)
            for _, label in ipairs({ button.title, button.reason }) do
                if label.ClearAllPoints then label:ClearAllPoints() end
                label:SetPoint("TOPLEFT", button, "TOPLEFT", 52, label == button.title and -8 or -31)
                local used = stringWidth(label == button.title and button.amount or button.confidence)
                if label.SetWidth then label:SetWidth(used and math.max(40, width - 72 - used) or textWidth) end
                if label.SetJustifyH then label:SetJustifyH("LEFT") end
            end
            if button.amount.ClearAllPoints then button.amount:ClearAllPoints() end
            button.amount:SetPoint("TOPRIGHT", button, "TOPRIGHT", -10, -10)
            if button.confidence.ClearAllPoints then button.confidence:ClearAllPoints() end
            button.confidence:SetPoint("TOPRIGHT", button, "TOPRIGHT", -10, -31)
            if button.reason.SetWordWrap then button.reason:SetWordWrap(false) end
            if button.title.SetWordWrap then button.title:SetWordWrap(false) end
            button:Show()
        end
        for i = math.min(#self.data, 6) + 1, #self.items do self.items[i]:Hide() end
        return true
    end
    return panel
end

local function headerText(parent, value, font)
    local N = addon.Native
    if N and type(N.Text) == "function" then
        local label = N.Text(parent, font)
        label:SetText(value or "")
        return label
    end
    return text(parent, value, 12, nil, font)
end

-- Cabeceras de resumen al estilo del juego: valor y etiqueta con las letras de las cabeceras nativas,
-- sin tarjeta, degradado ni línea dorada.
function Widgets.metrics(parent, values)
    local strip = frame("Frame", nil, parent)
    strip:SetFrameLevel((parent.GetFrameLevel and parent:GetFrameLevel() or 0) + 1)
    strip:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 16, 16)
    strip:SetSize(664, 50)
    strip.panel = addon.Native and addon.Native.Panel(strip, "list")
    if strip.panel then
        strip.panel:SetPoint("TOPLEFT", strip, "TOPLEFT", -6, 0)
        strip.panel:SetPoint("BOTTOMRIGHT", strip, "BOTTOMRIGHT", 6, 0)
        if strip.panel.SetFrameLevel then strip.panel:SetFrameLevel(math.max(0, strip:GetFrameLevel() - 1)) end
    end
    strip.dividers = {}
    strip.items = {}
    local function card(index)
        local item = frame("Frame", nil, strip)
        item.value = headerText(item, "", "GameFontHighlight")
        item.value:SetPoint("TOP", item, "TOP", 0, -8)
        if item.value.SetJustifyH then item.value:SetJustifyH("CENTER") end
        item.label = headerText(item, "", "GameFontNormalSmall")
        item.label:SetPoint("BOTTOM", item, "BOTTOM", 0, 7)
        if item.label.SetJustifyH then item.label:SetJustifyH("CENTER") end
        strip.items[index] = item
        return item
    end
    function strip:setItems(items)
        if inCombat() then return false end
        items = items or {}
        local total = self.contentWidth or 664
        local width = total / math.max(1, #items)
        for i, data in ipairs(items) do
            local item = self.items[i] or card(i)
            item:SetSize(width, 50)
            item:ClearAllPoints()
            item:SetPoint("TOPLEFT", self, "TOPLEFT", (i - 1) * width, 0)
            item.value:SetText(data.value or "")
            item.label:SetText(data.label or "")
            if item.value.SetTextColor then item.value:SetTextColor(unpack(data.color or { 1, 1, 1 })) end
            item:Show()
        end
        for i = #items + 1, #self.items do self.items[i]:Hide() end
        for i = 1, #items - 1 do
            local divider = self.dividers[i]
            if not divider then
                divider = self:CreateTexture(nil, "ARTWORK")
                divider:SetWidth(1)
                divider:SetColorTexture(0.35, 0.29, 0.20, 0.8)
                self.dividers[i] = divider
            end
            divider:ClearAllPoints()
            divider:SetPoint("TOPLEFT", self, "TOPLEFT", i * width, -7)
            divider:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", i * width, 7)
            divider:Show()
        end
        for i = math.max(1, #items), #self.dividers do self.dividers[i]:Hide() end
        return true
    end
    strip:setItems(values)
    return strip
end

Widgets.METRICS_X, Widgets.METRICS_Y, Widgets.METRICS_HEIGHT = 14, -40, 50

function Widgets.placeMetrics(parent, strip)
    strip:ClearAllPoints()
    strip:SetPoint("TOPLEFT", parent, "TOPLEFT", Widgets.METRICS_X, Widgets.METRICS_Y)
    strip:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -Widgets.METRICS_X, Widgets.METRICS_Y)
    strip:SetHeight(Widgets.METRICS_HEIGHT)
    strip.contentWidth = math.max(300, (parent:GetWidth() or 900) - Widgets.METRICS_X * 2)
    return strip
end

function Widgets.checkbox(parent, label, checked, callback)
    local box = frame("CheckButton", nil, parent, "UICheckButtonTemplate")
    box:SetSize(28, 28)
    box:SetChecked(checked == true)
    local caption = text(box, label, 13)
    caption:SetPoint("LEFT", box, "RIGHT", 6, 0)
    box.label = caption
    box:SetScript("OnClick", function(self)
        local value
        if self.GetChecked then value = self:GetChecked() else value = not self.checked end
        self.checked = value
        if callback then callback(value == true) end
    end)
    return box
end

function Widgets.smallCheckbox(parent, label, checked, callback)
    local box = Widgets.checkbox(parent, label, checked, callback)
    box:SetSize(22, 22)
    if box.label and box.label.SetFont then box.label:SetFont((STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"), 10, "") end
    return box
end

-- Deslizador por pasos: su valor es el índice dentro de la lista, no el importe.
function Widgets.slider(parent, steps, onChange)
    local slider = frame("Slider", nil, parent, "OptionsSliderTemplate")
    slider:SetSize(200, 16)
    slider:SetMinMaxValues(1, math.max(1, #steps))
    if slider.SetValueStep then slider:SetValueStep(1) end
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    slider.steps = steps
    -- La plantilla rotula Low/High/Text con el nombre del marco; aquí el texto va en la fila.
    for _, part in ipairs({ slider.Text, slider.Low, slider.High }) do
        if part and part.Hide then part:Hide() end
    end
    slider:SetScript("OnValueChanged", function(self, value)
        if self.syncing then return end
        if onChange then onChange(value) end
    end)
    return slider
end

function Widgets.editBox(parent, width, height)
    local box = frame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width or 72, height or 20)
    box:SetAutoFocus(false)
    return box
end

-- Caja de busqueda del Boceto 1: fondo oscuro, borde que se enciende al enfocar y limpieza rapida.
function Widgets.searchBox(parent, width, placeholder, onChange)
    local edit = frame("EditBox", nil, parent, "SearchBoxTemplate")
    if edit and edit.Instructions then
        local box = edit
        box:SetSize(width or 190, 20)
        if box.SetHeight then box:SetHeight(20) end
        if box.SetAutoFocus then box:SetAutoFocus(false) end
        if box.Instructions.SetText then box.Instructions:SetText(placeholder or "") end
        box.placeholder = box.Instructions
        box.hint = box.Instructions
        if box.ClearButton then
            box.clear = box.ClearButton
            box.clearButton = box.ClearButton
        end
        box.edit = box
        box.editBox = box
        local focused = false
        local changeCount = 0
        local hasPlaceholder = (placeholder or "") ~= ""
        local function refreshPlaceholder()
            if not box.Instructions then return end
            local empty = (box:GetText() or "") == ""
            local hasFocus = focused or (box.HasFocus and box:HasFocus()) == true
            if empty and not hasFocus and hasPlaceholder then
                if box.Instructions.Show then box.Instructions:Show() end
            elseif box.Instructions.Hide then
                box.Instructions:Hide()
            end
        end
        box.updateVisual = refreshPlaceholder
        local function notify(self)
            changeCount = changeCount + 1
            self.changeCount = changeCount
            refreshPlaceholder()
            if onChange then onChange(self:GetText() or "") end
        end
        local function hook(script, handler)
            if box.HookScript then box:HookScript(script, handler)
            elseif box.SetScript then box:SetScript(script, handler) end
        end
        hook("OnTextChanged", function(self)
            notify(self)
        end)
        hook("OnEditFocusGained", function()
            focused = true
            refreshPlaceholder()
        end)
        hook("OnEditFocusLost", function()
            focused = false
            refreshPlaceholder()
        end)
        hook("OnEscapePressed", function(self)
            if self.ClearFocus then self:ClearFocus() end
            focused = false
            if (self:GetText() or "") ~= "" then
                local before = changeCount
                self:SetText("")
                if changeCount == before then
                    notify(self)
                else
                    refreshPlaceholder()
                end
            else
                refreshPlaceholder()
            end
        end)
        refreshPlaceholder()
        return box
    end
    local box = frame("EditBox", nil, parent)
    box:SetSize(width or 190, 24)
    box:SetAutoFocus(false)
    if box.SetFont then box:SetFont((STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"), 12, "") end
    if box.SetTextColor then box:SetTextColor(0.83, 0.83, 0.83) end
    if box.SetTextInsets then pcall(box.SetTextInsets, box, 8, 4, 8, 4) end
    box.fill = box:CreateTexture(nil, "BACKGROUND")
    box.fill:SetAllPoints()
    box.fill:SetColorTexture(0.05, 0.035, 0.02, 0.98)
    box.background = box.fill
    local bronze = BORDER_DIM
    local gold = { 0.83, 0.65, 0.29, 1 }
    local border = addBorder4(box, bronze, "BORDER")
    box.border = border
    local hint = text(box, placeholder or "", 12, { 0.46, 0.46, 0.46, 0.9 })
    hint:SetPoint("LEFT", box, "LEFT", 8, 0)
    if hint.SetWordWrap then hint:SetWordWrap(false) end
    box.placeholder = hint
    box.hint = hint
    local clear = frame("Button", nil, box)
    clear:SetSize(18, 18)
    clear:SetPoint("RIGHT", box, "RIGHT", -4, 0)
    if clear.SetNormalFontObject then clear:SetNormalFontObject("GameFontNormalSmall") end
    if clear.SetFont then clear:SetFont((STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"), 11, "") end
    clear:SetText("x")
    clear:Hide()
    box.clear = clear
    box.clearButton = clear
    box.edit = box
    box.editBox = box
    local focused = false
    local changeCount = 0
    local function updateVisual()
        local value = box:GetText() or ""
        local empty = value == ""
        local hasFocus = focused or (box.HasFocus and box:HasFocus()) == true
        local hasPlaceholder = (placeholder or "") ~= ""
        if empty and not hasFocus and hasPlaceholder then
            if hint.Show then hint:Show() end
        elseif hint.Hide then
            hint:Hide()
        end
        if empty then clear:Hide() else clear:Show() end
    end
    box.updateVisual = updateVisual
    local function notify(self)
        changeCount = changeCount + 1
        self.changeCount = changeCount
        updateVisual()
        if onChange then onChange(self:GetText() or "") end
    end
    box:SetScript("OnTextChanged", function(self)
        notify(self)
    end)
    box:SetScript("OnEditFocusGained", function()
        focused = true
        border:setColor(gold)
        updateVisual()
    end)
    box:SetScript("OnEditFocusLost", function()
        focused = false
        border:setColor(bronze)
        updateVisual()
    end)
    box:SetScript("OnEscapePressed", function(self)
        if self.ClearFocus then self:ClearFocus() end
        focused = false
        border:setColor(bronze)
        if (self:GetText() or "") ~= "" then
            local before = changeCount
            self:SetText("")
            if changeCount == before then
                notify(self)
            else
                updateVisual()
            end
        else
            updateVisual()
        end
    end)
    clear:SetScript("OnClick", function()
        if inCombat() then return end
        local before = changeCount
        box:SetText("")
        if changeCount == before then
            notify(box)
        else
            updateVisual()
        end
    end)
    updateVisual()
    return box
end

-- Boton secundario calido del Boceto 1, con estado deshabilitado atenuado.
function Widgets.goldButton(parent, width, height, label)
    local button = frame("Button", nil, parent)
    button:SetSize(width or 120, height or 24)
    button.fill = button:CreateTexture(nil, "BACKGROUND")
    button.fill:SetAllPoints()
    applyGradient(button.fill, "VERTICAL",
        { 0.26, 0.18, 0.09, 1 }, { 0.16, 0.11, 0.06, 1 })
    local bronze = BORDER
    button.border = addBorder4(button, bronze, "BORDER")
    hoverGlow(button)
    if button.SetNormalFontObject then button:SetNormalFontObject("GameFontNormal") end
    local caption = text(button, label or "", 12, { 0.96, 0.84, 0.48 })
    caption:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.label = caption
    button.caption = caption
    button.text = caption
    local goldColor = { 0.96, 0.84, 0.48 }
    local dimColor = { 0.5, 0.5, 0.5, 0.85 }
    local dimBorder = { 0.45, 0.35, 0.22, 0.8 }
    local nativeSetEnabled = button.SetEnabled
    local function paint()
        if caption.SetTextColor then caption:SetTextColor(unpack(button.disabled and dimColor or goldColor)) end
        if button.border and button.border.setColor then
            button.border:setColor(button.disabled and dimBorder or bronze)
        end
        if button.SetAlpha then button:SetAlpha(button.disabled and 0.55 or 1) end
    end
    function button:SetText(value)
        value = value or ""
        self.value = value
        if caption.SetText then caption:SetText(value) end
        return self
    end
    function button:GetText()
        return caption.value or self.value or ""
    end
    function button:SetEnabled(enabled)
        enabled = enabled ~= false
        self.disabled = not enabled
        self.enabled = enabled
        if nativeSetEnabled then pcall(nativeSetEnabled, self, enabled) end
        paint()
    end
    function button:Enable() self:SetEnabled(true) end
    function button:Disable() self:SetEnabled(false) end
    function button:IsEnabled() return not self.disabled end
    button.disabled = false
    button:SetText(label or "")
    paint()
    return button
end

local WHEEL_STEP = 40

-- Crea el primer tipo de marco que acepte el cliente, probando las plantillas opcionales en orden.
function Widgets.TryCreateFrame(kind, name, parent, templates)
    if type(CreateFrame) ~= "function" then return nil end
    if type(templates) == "string" then templates = { templates } end
    local candidates = {}
    for _, template in ipairs(templates or {}) do candidates[#candidates + 1] = template end
    candidates[#candidates + 1] = false
    for _, template in ipairs(candidates) do
        local ok, created
        if template then ok, created = pcall(CreateFrame, kind, name, parent, template)
        else ok, created = pcall(CreateFrame, kind, name, parent) end
        if ok and created then
            created.goldpilotTemplate = template or nil
            return created
        end
    end
    return nil
end

-- Marco desplazable con rueda, barra nativa si el cliente la trae y ancho sincronizado con el contenido.
function Widgets.CreateScroll(parent)
    local scroll
    local scrollBar
    if ScrollUtil and ScrollUtil.InitScrollFrameWithScrollBar then
        scroll = CreateFrame("ScrollFrame", nil, parent)
        -- MinimalScrollBar es una plantilla de EventFrame; creada como Slider se dibuja rota.
        local okBar, bar = pcall(CreateFrame, "EventFrame", nil, parent, "MinimalScrollBar")
        if okBar and bar then
            scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
            scroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -18, 0)
            bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 6, -2)
            bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 6, 2)
            scroll.ownsLayout = true
            local okInit = pcall(ScrollUtil.InitScrollFrameWithScrollBar, scroll, bar)
            if okInit then
                scrollBar = bar
            else
                scroll = nil
            end
        else
            scroll = nil
        end
    end
    if not scroll then
        local okPanel, panel = pcall(CreateFrame, "ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
        if okPanel and panel then
            scroll = panel
            -- La barra de esta plantilla cuelga fuera, a la derecha del marco.
            scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
            scroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -24, 0)
        else
            scroll = CreateFrame("ScrollFrame", nil, parent)
            scroll:SetAllPoints(parent)
        end
    end

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)
    scroll.content = content
    scroll.scrollBar = scrollBar

    scroll._lastScroll = 0
    scroll:SetScript("OnMouseWheel", function(self, delta)
        if inCombat() then
            return
        end
        local current = self:GetVerticalScroll() or 0
        local range = self:GetVerticalScrollRange() or 0
        local value = current - delta * WHEEL_STEP
        if value < 0 then
            value = 0
        elseif value > range then
            value = range
        end
        self._lastScroll = value
        self:SetVerticalScroll(value)
        if value ~= current and type(self.onScroll) == "function" then
            self.onScroll(value - current)
        end
    end)

    if scroll.HookScript then
        pcall(scroll.HookScript, scroll, "OnVerticalScroll", function(self, offset)
            local previous = self._lastScroll or 0
            local current = tonumber(offset) or 0
            self._lastScroll = current
            if self._suppressScrollNotify then
                return
            end
            local diff = current - previous
            if diff ~= 0 and type(self.onScroll) == "function" then
                self.onScroll(diff)
            end
        end)
    end

    scroll:SetScript("OnSizeChanged", function(self, width)
        if inCombat() then
            return
        end
        if width and width > 0 then
            local contentWidth = width
            if self.templateScrollBar then
                contentWidth = math.max(1, width - 20)
            end
            content:SetWidth(contentWidth)
        end
        if self.onResize then
            self.onResize(width)
        end
    end)

    function scroll:ResetScroll()
        self._suppressScrollNotify = true
        self._lastScroll = 0
        self:SetVerticalScroll(0)
        self._suppressScrollNotify = false
    end

    function scroll:SetContentHeight(height)
        if inCombat() then
            return
        end
        content:SetHeight(math.max(1, height))
        local range = self:GetVerticalScrollRange() or 0
        if (self:GetVerticalScroll() or 0) > range then
            self._suppressScrollNotify = true
            self._lastScroll = range
            self:SetVerticalScroll(range)
            self._suppressScrollNotify = false
        end
        if self.UpdateScrollChildRect then
            pcall(self.UpdateScrollChildRect, self)
        end
    end

    function scroll:SyncWidth(fallback)
        local width = self:GetWidth() or 0
        if width <= 0 then
            width = fallback or 1
        end
        if self.templateScrollBar then
            width = math.max(1, width - 20)
        end
        if not inCombat() then
            content:SetWidth(width)
        end
        return width
    end

    return scroll
end

-- Estado vacío centrado con icono, título, explicación y pista.
function Widgets.CreateEmptyState(parent)
    local created = Widgets.TryCreateFrame("Frame", nil, parent)
    if not created then return nil end
    local N = addon.Native
    local function label(font, r, g, b)
        local text
        if N and type(N.Text) == "function" then
            text = N.Text(created, font)
        else
            text = created:CreateFontString(nil, "OVERLAY", font)
        end
        if text.SetTextColor then text:SetTextColor(r, g, b) end
        return text
    end
    created.title = label("GameFontNormalLarge", 1, 0.82, 0)
    created.body = label("GameFontHighlight", 0.89, 0.86, 0.84)
    created.hint = label("GameFontNormalSmall", 0.6, 0.6, 0.6)
    if created.title then
        created.title:SetPoint("CENTER", created, "CENTER", 0, 72)
        created.title:SetWidth(560)
        created.title:SetJustifyH("CENTER")
    end
    if created.body then
        created.body:SetPoint("TOP", created.title, "BOTTOM", 0, -14)
        created.body:SetWidth(560)
        created.body:SetJustifyH("CENTER")
        if created.body.SetSpacing then created.body:SetSpacing(3) end
    end
    if created.hint then
        created.hint:SetPoint("TOP", created.body, "BOTTOM", 0, -16)
        created.hint:SetWidth(560)
        created.hint:SetJustifyH("CENTER")
    end
    created.icon = created:CreateTexture(nil, "ARTWORK")
    local iconPath = addon.Theme and addon.Theme.iconPath and addon.Theme.iconPath() or "Interface\\AddOns\\GoldPilot\\Media\\Icon"
    created.icon:SetTexture(iconPath)
    created.icon:SetSize(48, 48)
    created.icon:SetPoint("BOTTOM", created.title, "TOP", 0, 16)
    function created:SetData(title, body, hint)
        if self.title then self.title:SetText(title or "") end
        if self.body then self.body:SetText(body or "") end
        if self.hint then self.hint:SetText(hint or "") end
    end
    return created
end

return Widgets
