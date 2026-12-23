local ADDON, addon = ...

-- Piezas con el aspecto de las ventanas del juego: fondo y borde de tooltip, cabeceras y filas del
-- registro de misiones, barra con el borde de la de habilidades y huecos de objeto con su calidad.
local N = {}
addon.Native = N
local Theme = addon.Theme

-- Marrón oscuro y borde de bronce, como los paneles de la ventana de profesiones.
local PANEL_BG = { 0.07, 0.05, 0.03, 0.80 }
local PANEL_BORDER = { 0.62, 0.50, 0.32, 1 }
local QUALITY = {
    [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 },
    [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 },
}
-- Medidas y piezas de la lista de recetas del juego (volcado de su ventana de profesiones).
-- Algo más que los 21 px de la lista del juego: con icono y estado la fila necesita más aire.
N.ROW_HEIGHT = 22
N.HEADER_HEIGHT = 25
N.ROW_COLOR = { 0.89, 0.86, 0.84 }
local ATLAS = {
    listBg = "Professions-background-summarylist",
    page = "Profession-Background-Template2",
    insideFrame = "common-insideframe",
    header = "common-button-list-collapseExpand",
    minus = "common-button-list-minus",
    plus = "common-button-list-plus",
    rowActive = "Professions_Recipe_Active",
    rowHover = "Professions_Recipe_Hover",
}
-- Marco interior de los paneles: esquinas de 6 px y bordes de 3 px.
local INNER = {
    { "UI-Frame-InnerTopLeft", "TOPLEFT" }, { "UI-Frame-InnerTopRight", "TOPRIGHT" },
    { "UI-Frame-InnerBotLeftCorner", "BOTTOMLEFT" }, { "UI-Frame-InnerBotRight", "BOTTOMRIGHT" },
}
-- El tono claro de la ficha es el de la ilustración del oficio, no el de la página. Sin oficio se usa
-- su parte de arriba, que es pergamino liso sin dibujo.
local PLAIN_CARD = "Profession-background-card-leatherworking"
local PLAIN_SHARE = 0.4
-- Fondos propios (Media/Cards) para las fichas sin oficio; se generan con tools/arte_fondos.py.
local CARD_FILES = { now = true, inventory = true, trading = true, zones = true, craft = true, plain = true }
local CARD_RATIO = 360 / 484
local VIGNETTE_ALPHA = 0.45
-- Medido en capturas: la ilustración de oficio queda en ~(23,13,3) y los fondos propios en ~(40,25,12).
-- Una copia aditiva con estos factores la sube a ese tono (un tinte solo puede oscurecer).
-- Los fondos propios salieron algo claros: se atenúan con CARD_FILE_TINT.
local CARD_ATLAS_GLOW = { 0.75, 0.92, 1 }
local CARD_FILE_TINT = 0.85
local PAGE_ATLAS = "Profession-Background-Template2"
local PAGE_CARD_FROM = 0.48
N.CARD_FILES = CARD_FILES

local function cardPath(key)
    return "Interface\\AddOns\\" .. ADDON .. "\\Media\\Cards\\" .. key
end

-- Coordenadas que llenan el panel conservando la proporción (ancho/alto del dibujo); el motivo está
-- abajo, así que se ancla abajo. 'region' es la parte de la textura que ocupa el dibujo (atlas).
local function coverCoords(width, height, ratio, region)
    width, height, ratio = tonumber(width) or 0, tonumber(height) or 0, tonumber(ratio) or CARD_RATIO
    local l, r, t, b = 0, 1, 0, 1
    if width > 0 and height > 0 and ratio > 0 then
        if width / height > ratio then
            t = 1 - ratio * height / width
        else
            local share = width / (height * ratio)
            l, r = 0.5 - share / 2, 0.5 + share / 2
        end
    end
    if region then
        local rl, rr, rt, rb = region[1], region[2], region[3], region[4]
        return rl + (rr - rl) * l, rl + (rr - rl) * r, rt + (rb - rt) * t, rt + (rb - rt) * b
    end
    return l, r, t, b
end
N.CoverCoords = coverCoords

local function hasAtlas(name)
    if type(C_Texture) ~= "table" or type(C_Texture.GetAtlasInfo) ~= "function" then return false end
    local ok, info = pcall(C_Texture.GetAtlasInfo, name)
    return ok and info ~= nil
end
N.HasAtlas = hasAtlas

local function setAtlas(texture, name, useSize)
    if not hasAtlas(name) then return false end
    texture:SetAtlas(name, useSize)
    return true
end

-- En este cliente, SetTexCoord después de SetAtlas no recorta sobre el archivo y el dibujo sale
-- desplazado. Para recortar un atlas se pinta su archivo y se usan las coordenadas absolutas que da
-- GetAtlasInfo. Devuelve esa información o nil (entonces el llamante usa el atlas entero, sin recorte).
local function atlasAsFile(texture, name)
    if not hasAtlas(name) then return nil end
    local ok, info = pcall(C_Texture.GetAtlasInfo, name)
    if not (ok and type(info) == "table" and info.leftTexCoord and info.rightTexCoord) then return nil end
    local file = info.file or info.filename
    if not file then
        texture:SetAtlas(name)
        if type(texture.GetTexture) == "function" then
            local okFile, value = pcall(texture.GetTexture, texture)
            if okFile then file = value end
        end
    end
    if not file then return nil end
    texture:SetTexture(file)
    return info
end

local function fontOr(name, fallback)
    return (type(_G[name]) == "table" and name) or fallback
end

local function inCombat()
    if type(addon.InCombat) == "function" and addon.InCombat() then return true end
    if type(InCombatLockdown) ~= "function" then return false end
    local ok, value = pcall(InCombatLockdown)
    return ok and value == true
end

local function create(kind, parent, template)
    if template then
        local ok, frame = pcall(CreateFrame, kind, nil, parent, template)
        if ok and frame then return frame end
    end
    return CreateFrame(kind, nil, parent)
end

function N.Text(parent, font, layer)
    local text = parent:CreateFontString(nil, layer or "OVERLAY", font or "GameFontHighlight")
    text:SetJustifyH("LEFT")
    return text
end

local function segmentsText(segments)
    if Theme and type(Theme.SegmentsText) == "function" then return Theme.SegmentsText(segments) end
    local parts = {}
    for _, segment in ipairs(segments or {}) do parts[#parts + 1] = tostring(segment.text or "") end
    return table.concat(parts)
end

local function innerFrame(panel)
    local corners = {}
    for _, piece in ipairs(INNER) do
        local texture = panel:CreateTexture(nil, "BORDER")
        if not setAtlas(texture, piece[1], true) then return false end
        texture:SetPoint(piece[2], panel, piece[2], 0, 0)
        corners[piece[2]] = texture
    end
    local function edge(atlas, a, ap, b, bp)
        local texture = panel:CreateTexture(nil, "BORDER")
        if not setAtlas(texture, atlas, true) then return end
        texture:SetPoint(ap[1], corners[a], ap[2], 0, 0)
        texture:SetPoint(bp[1], corners[b], bp[2], 0, 0)
    end
    edge("_UI-Frame-InnerTopTile", "TOPLEFT", { "TOPLEFT", "TOPRIGHT" }, "TOPRIGHT", { "TOPRIGHT", "TOPLEFT" })
    edge("_UI-Frame-InnerBotTile", "BOTTOMLEFT", { "BOTTOMLEFT", "BOTTOMRIGHT" }, "BOTTOMRIGHT", { "BOTTOMRIGHT", "BOTTOMLEFT" })
    edge("!UI-Frame-InnerLeftTile", "TOPLEFT", { "TOPLEFT", "BOTTOMLEFT" }, "BOTTOMLEFT", { "BOTTOMLEFT", "TOPLEFT" })
    edge("!UI-Frame-InnerRightTile", "TOPRIGHT", { "TOPRIGHT", "BOTTOMRIGHT" }, "BOTTOMRIGHT", { "BOTTOMRIGHT", "TOPRIGHT" })
    return true
end

-- kind: "list" (fondo de la lista de recetas) o "detail" (la ficha: pergamino claro de la ilustración, viñeteado
-- y, con SetCard, la ilustración del oficio). Sin esos atlas, fondo y borde de tooltip en marrón.
function N.Panel(parent, kind)
    local panel = create("Frame", parent, "BackdropTemplate")
    local bg = panel:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", panel, "TOPLEFT", 2, -2)
    bg:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -2, 2)
    local painted
    if kind == "detail" then
        local info = atlasAsFile(bg, PLAIN_CARD)
        if info then
            local bottom = info.topTexCoord + (info.bottomTexCoord - info.topTexCoord) * PLAIN_SHARE
            panel.pageCoords = { info.leftTexCoord, info.rightTexCoord, info.topTexCoord, bottom }
            bg:SetTexCoord(unpack(panel.pageCoords))
            painted = true
        else
            painted = setAtlas(bg, PLAIN_CARD)
        end
        if painted then
            local vignette = panel:CreateTexture(nil, "BORDER", nil, -1)
            -- En el juego la ficha mide como la ilustración; aquí es más ancha y el viñeteado entero la apaga.
            if setAtlas(vignette, ATLAS.insideFrame) then vignette:SetAllPoints(bg); vignette:SetAlpha(VIGNETTE_ALPHA) end
        end
    elseif kind == "list" then
        painted = setAtlas(bg, ATLAS.listBg)
    end
    panel.bg = bg
    if painted and innerFrame(panel) then
        -- Ilustración del oficio como fondo de la ficha, igual que en la ventana de profesiones.
        -- Sin oficio vuelve a la parte de la página que corresponde a la ficha.
        local art, glow, page
        if kind == "detail" then
            -- Las ilustraciones de oficio son semitransparentes: van sobre la página clara del juego
            -- (Profession-Background-Template2, su parte derecha) para que no se pierdan en el fondo oscuro.
            page = panel:CreateTexture(nil, "BACKGROUND", nil, -2)
            page:SetAllPoints(bg)
            local info = atlasAsFile(page, PAGE_ATLAS)
            if info then
                local left = info.leftTexCoord + (info.rightTexCoord - info.leftTexCoord) * PAGE_CARD_FROM
                page:SetTexCoord(left, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord)
                page:Hide()
            elseif setAtlas(page, PAGE_ATLAS) then
                page:Hide()
            else
                page = nil
            end
            art = panel:CreateTexture(nil, "BACKGROUND", nil, 0)
            art:SetAllPoints(bg)
            art:Hide()
            glow = panel:CreateTexture(nil, "BACKGROUND", nil, 1)
            glow:SetAllPoints(bg)
            if glow.SetBlendMode then glow:SetBlendMode("ADD") end
            if glow.SetVertexColor then glow:SetVertexColor(unpack(CARD_ATLAS_GLOW)) end
            glow:Hide()
            panel.art, panel.glow, panel.page = art, glow, page
        end
        -- Antes de mostrarse el panel puede medir 0: se recalcula al cambiar de tamaño y al mostrarse.
        local function fitFile(self, width, height)
            -- Medidas del panel y no de bg: bg se oculta cuando hay ilustración de oficio.
            width = (tonumber(width) or self:GetWidth() or 0) - 4
            height = (tonumber(height) or self:GetHeight() or 0) - 4
            if self.cardFile then
                self.bg:SetTexCoord(coverCoords(width, height))
            elseif self.cardRegion and art and width > 0 and height > 0 then
                -- Cubre toda la ficha como los fondos propios: la ilustración se amplía y se recorta por
                -- arriba, porque el motivo (la mesa, el yunque…) está abajo.
                local l, r, t, b = coverCoords(width, height, self.cardRatio, self.cardRegion)
                art:SetTexCoord(l, r, t, b)
                if glow then glow:SetTexCoord(l, r, t, b) end
            end
        end
        if panel.HookScript then
            panel:HookScript("OnSizeChanged", fitFile)
            panel:HookScript("OnShow", function(self) fitFile(self) end)
        end
        function panel:SetCard(atlas)
            if self.card == atlas then return end
            self.card = atlas
            self.cardFile, self.cardRatio, self.cardRegion = nil, nil, nil
            if art then art:Hide() end
            if glow then glow:Hide() end
            if page then page:Hide() end
            self.bg:Show()
            if self.bg.SetVertexColor then self.bg:SetVertexColor(1, 1, 1) end
            if atlas and CARD_FILES[atlas] then
                self.bg:SetTexture(cardPath(atlas))
                if self.bg.SetVertexColor then self.bg:SetVertexColor(CARD_FILE_TINT, CARD_FILE_TINT, CARD_FILE_TINT) end
                self.cardFile = atlas
                fitFile(self)
                return
            end
            local info = atlas and art and page and atlasAsFile(art, atlas)
            if info and (tonumber(info.height) or 0) > 0 then
                self.cardRatio = info.width / info.height
                self.cardRegion = { info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord }
                self.bg:Hide()
                page:Show()
                art:Show()
                if glow and atlasAsFile(glow, atlas) then glow:Show() end
                fitFile(self)
            elseif kind == "detail" and not (self.pageCoords and atlasAsFile(self.bg, PLAIN_CARD)) then
                self.bg:SetAtlas(PLAIN_CARD)
            elseif kind == "detail" then
                self.bg:SetTexCoord(unpack(self.pageCoords))
            end
        end
        return panel
    end
    bg:Hide()
    function panel:SetCard(atlas) self.card = atlas end
    if panel.SetBackdrop then
        pcall(panel.SetBackdrop, panel, {
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        if panel.SetBackdropColor then panel:SetBackdropColor(unpack(PANEL_BG)) end
        if panel.SetBackdropBorderColor then panel:SetBackdropBorderColor(unpack(PANEL_BORDER)) end
    end
    return panel
end

-- Color de dificultad de las misiones para un nivel (gris, verde, amarillo, naranja, rojo).
function N.DifficultyColor(level)
    level = tonumber(level)
    if level and type(GetQuestDifficultyColor) == "function" then
        local ok, color = pcall(GetQuestDifficultyColor, level)
        if ok and type(color) == "table" and color.r then return color.r, color.g, color.b end
    end
    return 1, 0.82, 0
end

function N.ProgressBar(parent, width, height)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetSize(width or 260, height or 14)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(0.0, 0.55, 0.1)
    bar:SetMinMaxValues(0, 1)
    local background = bar:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(bar)
    background:SetColorTexture(0, 0, 0, 0.5)
    local border = bar:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-Skills-BarBorder")
    border:SetPoint("TOPLEFT", bar, "TOPLEFT", -5, 9)
    border:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 5, -9)
    bar.text = N.Text(bar, "GameFontHighlightSmall")
    bar.text:SetPoint("CENTER", bar, "CENTER", 0, 0)
    bar.text:SetJustifyH("CENTER")
    return bar
end

-- Cabecera plegable como las zonas del registro de misiones.
function N.Header(parent, onClick)
    local header = CreateFrame("Button", nil, parent)
    local native = hasAtlas(ATLAS.header)
    header:SetHeight(native and N.HEADER_HEIGHT or N.ROW_HEIGHT)
    if native then
        -- Barra de categoría de la lista de recetas, con su «−»/«+» a la derecha.
        local bar = header:CreateTexture(nil, "ARTWORK")
        bar:SetAtlas(ATLAS.header)
        bar:SetAllPoints(header)
        -- HIGHLIGHT se pinta encima del texto: en modo aditivo solo lo ilumina.
        local glow = header:CreateTexture(nil, "HIGHLIGHT")
        glow:SetAtlas(ATLAS.header)
        glow:SetAllPoints(header)
        if glow.SetBlendMode then glow:SetBlendMode("ADD") end
        glow:SetAlpha(0.35)
        header.toggle = header:CreateTexture(nil, "OVERLAY")
        header.toggle:SetPoint("RIGHT", header, "RIGHT", -9, 0)
        header.label = N.Text(header, fontOr("Game15Font_Shadow", "GameFontNormalLarge"))
        header.label:SetPoint("LEFT", header, "LEFT", 8, 0)
        header.count = N.Text(header, "GameFontNormalSmall")
        header.count:SetPoint("RIGHT", header.toggle, "LEFT", -8, 0)
        header.label:SetPoint("RIGHT", header.count, "LEFT", -6, 0)
        header.label:SetJustifyH("LEFT")
        if header.label.SetWordWrap then header.label:SetWordWrap(false) end
    else
        header.toggle = header:CreateTexture(nil, "ARTWORK")
        header.toggle:SetSize(14, 14)
        header.toggle:SetPoint("LEFT", header, "LEFT", 2, 0)
        local highlight = header:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetTexture("Interface\\Buttons\\UI-PlusButton-Hilight")
        highlight:SetBlendMode("ADD")
        highlight:SetAllPoints(header.toggle)
        header.label = N.Text(header, "GameFontNormal")
        header.label:SetPoint("LEFT", header.toggle, "RIGHT", 4, 0)
        header.count = N.Text(header, "GameFontNormalSmall")
        header.count:SetPoint("RIGHT", header, "RIGHT", -4, 0)
    end
    header.count:SetJustifyH("RIGHT")
    function header:SetData(label, count, collapsed)
        self.label:SetText(label or "")
        self.count:SetText(count and tostring(count) or "")
        if native then
            if not collapsed then
                if not setAtlas(self.toggle, ATLAS.minus, true) then
                    self.toggle:SetTexture("Interface\\Buttons\\UI-MinusButton-Up")
                    self.toggle:SetSize(14, 14)
                end
            elseif not setAtlas(self.toggle, ATLAS.plus, true) then
                self.toggle:SetTexture("Interface\\Buttons\\UI-PlusButton-Up")
                self.toggle:SetSize(14, 14)
            end
        else
            self.toggle:SetTexture(collapsed and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
        end
    end
    header:SetScript("OnClick", function(self) if onClick and not inCombat() then onClick(self) end end)
    return header
end

-- Fila del registro de misiones: icono pequeño, texto con color y un dato a la derecha.
function N.Row(parent, onClick)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(N.ROW_HEIGHT)
    row:RegisterForClicks("LeftButtonUp")
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    row.selectedTexture = row:CreateTexture(nil, "BACKGROUND")
    row.selectedTexture:SetAllPoints(row)
    highlight:SetAllPoints(row)
    -- Resaltado y selección de las recetas del juego; si faltan, los del registro de misiones.
    if not setAtlas(highlight, ATLAS.rowHover) then
        highlight:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        highlight:SetBlendMode("ADD")
    end
    if not setAtlas(row.selectedTexture, ATLAS.rowActive) then
        row.selectedTexture:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        row.selectedTexture:SetBlendMode("ADD")
    end
    row.selectedTexture:Hide()
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(14, 14)
    row.icon:SetPoint("LEFT", row, "LEFT", 20, 0)
    row.meta = N.Text(row, "GameFontHighlightSmall")
    row.meta:SetPoint("RIGHT", row, "RIGHT", -24, 0)
    row.meta:SetJustifyH("RIGHT")
    row.warning = N.Text(row, "GameFontHighlightSmall")
    row.warning:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.warning:SetTextColor(N.ROW_COLOR[1], N.ROW_COLOR[2], N.ROW_COLOR[3])
    row.marker = row:CreateTexture(nil, "ARTWORK")
    row.marker:SetSize(14, 14)
    row.marker:SetPoint("RIGHT", row.meta, "LEFT", -5, 0)
    row.marker:Hide()
    row.label = N.Text(row, fontOr("GameFontHighlight_NoShadow", "GameFontHighlight"))
    row.label:SetPoint("LEFT", row.icon, "RIGHT", 5, 0)
    row.label:SetPoint("RIGHT", row.marker, "LEFT", -5, 0)
    if row.label.SetWordWrap then row.label:SetWordWrap(false) end
    function row:SetSelected(value)
        if value then self.selectedTexture:Show() else self.selectedTexture:Hide() end
    end
    row:SetScript("OnClick", function(self) if onClick and not inCombat() then onClick(self) end end)
    return row
end

local function itemQuality(itemID)
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if type(getInfo) ~= "function" then return nil end
    local ok, _, _, quality = pcall(getInfo, itemID)
    return ok and quality or nil
end

local function itemIcon(itemID)
    local getIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    if type(getIcon) ~= "function" then return nil end
    local ok, icon = pcall(getIcon, itemID)
    return ok and icon or nil
end

function N.ItemIcon(itemID) return itemIcon(itemID) end
function N.QualityColor(itemID) return QUALITY[itemQuality(itemID) or -1] end

function N.SpellIcon(spellID)
    local getTexture = (C_Spell and C_Spell.GetSpellTexture) or GetSpellTexture
    if type(getTexture) ~= "function" or not spellID then return nil end
    local ok, icon = pcall(getTexture, spellID)
    return ok and icon or nil
end

-- Hueco de objeto: icono con borde de su calidad y tooltip del juego; Mayús+clic lo enlaza en el chat.
function N.ItemSlot(parent, size)
    local slot = CreateFrame("Button", nil, parent)
    slot:SetSize(size or 30, size or 30)
    slot.icon = slot:CreateTexture(nil, "ARTWORK")
    slot.icon:SetAllPoints(slot)
    slot.border = slot:CreateTexture(nil, "OVERLAY")
    slot.border:SetTexture("Interface\\Common\\WhiteIconFrame")
    slot.border:SetAllPoints(slot)
    local highlight = slot:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    highlight:SetBlendMode("ADD")
    highlight:SetAllPoints(slot)
    function slot:SetItem(itemID)
        self.itemID = tonumber(itemID)
        self.icon:SetTexture(self.itemID and itemIcon(self.itemID) or "Interface\\Icons\\INV_Misc_QuestionMark")
        local color = QUALITY[itemQuality(self.itemID) or -1]
        if color then
            if self.border.SetVertexColor then self.border:SetVertexColor(color[1], color[2], color[3]) end
            self.border:Show()
        else
            self.border:Hide()
        end
    end
    slot:SetScript("OnEnter", function(self)
        if not self.itemID or not GameTooltip or inCombat() then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        pcall(GameTooltip.SetItemByID, GameTooltip, self.itemID)
        GameTooltip:Show()
    end)
    slot:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    slot:SetScript("OnClick", function(self)
        if not self.itemID or type(IsModifiedClick) ~= "function" or not IsModifiedClick("CHATLINK") then return end
        local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        local ok, _, link = pcall(getInfo, self.itemID)
        if ok and link and type(ChatEdit_InsertLink) == "function" then ChatEdit_InsertLink(link) end
    end)
    return slot
end

function N.Button(parent, label, width, onClick)
    local button = create("Button", parent, "UIPanelButtonTemplate")
    button:SetSize(width or 140, 22)
    button:SetText(label or "")
    button:SetScript("OnClick", function(self) if onClick and not inCombat() then onClick(self) end end)
    return button
end

-- Línea del detalle: icono, texto, un dato a la derecha y una segunda línea opcional. Con hechizo u objeto
-- enseña su tooltip del juego al pasar el ratón; si no, el texto completo y su pista. Puede ser pulsable
-- (onClick), llevar un botón a la derecha (button = { text, onClick }) y sangrarse (indent, en píxeles).
local ENTRY_HEIGHT, ENTRY_HEIGHT_SUB = 20, 32
-- Línea con ranura grande, como los componentes de la ventana de profesiones (icono de 39 en el juego).
local SLOT_ICON, ENTRY_HEIGHT_SLOT = 36, 42
function N.Entry(parent)
    local entry = CreateFrame("Button", nil, parent)
    entry:SetHeight(ENTRY_HEIGHT)
    if entry.RegisterForClicks then entry:RegisterForClicks("LeftButtonUp") end
    local highlight = entry:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    highlight:SetBlendMode("ADD")
    highlight:SetAllPoints(entry)
    entry.icon = entry:CreateTexture(nil, "ARTWORK")
    entry.icon:SetSize(16, 16)
    entry.icon:SetPoint("TOPLEFT", entry, "TOPLEFT", 2, -2)
    entry.slotBg = entry:CreateTexture(nil, "BACKGROUND")
    entry.slotBg:SetAllPoints(entry.icon)
    entry.slotFrame = entry:CreateTexture(nil, "OVERLAY")
    entry.slotFrame:SetPoint("TOPLEFT", entry.icon, "TOPLEFT", -1, 1)
    entry.slotFrame:SetPoint("BOTTOMRIGHT", entry.icon, "BOTTOMRIGHT", 1, -1)
    entry.hasSlot = setAtlas(entry.slotFrame, "Professions-Slot-Frame") ~= false
        and setAtlas(entry.slotBg, "Professions-Slot-bg") ~= false
    entry.slotBg:Hide(); entry.slotFrame:Hide()
    entry.action = N.Button(entry, "", 80, function()
        local data = entry.data
        if data and data.button and data.button.onClick then data.button.onClick() end
    end)
    entry.action:SetHeight(18)
    entry.action:SetPoint("TOPRIGHT", entry, "TOPRIGHT", -2, -1)
    entry.action:Hide()
    entry.meta = N.Text(entry, "GameFontHighlightSmall")
    entry.meta:SetPoint("TOPRIGHT", entry, "TOPRIGHT", -4, -4)
    entry.meta:SetJustifyH("RIGHT")
    entry.label = N.Text(entry, fontOr("GameFontHighlight_NoShadow", "GameFontHighlight"))
    entry.label:SetPoint("TOPLEFT", entry.icon, "TOPRIGHT", 6, -1)
    entry.label:SetPoint("RIGHT", entry.meta, "LEFT", -6, 0)
    if entry.label.SetWordWrap then entry.label:SetWordWrap(false) end
    entry.sub = N.Text(entry, "GameFontHighlightSmall")
    entry.sub:SetPoint("TOPLEFT", entry.label, "BOTTOMLEFT", 0, -2)
    entry.sub:SetPoint("RIGHT", entry, "RIGHT", -4, 0)
    if entry.sub.SetWordWrap then entry.sub:SetWordWrap(false) end
    -- data = { icon, text, segments, meta, sub, color, metaColor, subColor, dim, spell, item, indent, hint, onClick, button }
    function entry:SetData(data)
        self.data = data
        local indent = tonumber(data.indent) or 0
        local slot = data.slot == true and data.icon ~= nil
        self.icon:SetSize(slot and SLOT_ICON or 16, slot and SLOT_ICON or 16)
        if slot and self.hasSlot then self.slotBg:Show(); self.slotFrame:Show()
        else self.slotBg:Hide(); self.slotFrame:Hide() end
        self.label:ClearAllPoints()
        self.label:SetPoint("RIGHT", self.meta, "LEFT", -6, 0)
        if data.icon then
            self.icon:SetTexture(data.icon); self.icon:Show()
            if self.icon.SetDesaturated then self.icon:SetDesaturated(data.dim == true) end
            -- En ranura se recorta el borde oscuro del icono, que si no se ve dentro del marco.
            if slot then self.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) else self.icon:SetTexCoord(0, 1, 0, 1) end
            self.icon:SetPoint("TOPLEFT", self, "TOPLEFT", 2 + indent, slot and -3 or -2)
            if slot then self.label:SetPoint("LEFT", self.icon, "RIGHT", 10, 0)
            else self.label:SetPoint("TOPLEFT", self.icon, "TOPRIGHT", 6, -1) end
        else
            self.icon:Hide()
            self.label:SetPoint("TOPLEFT", self, "TOPLEFT", 4 + indent, -3)
        end
        local c = data.color or (data.dim and { 0.5, 0.5, 0.5 }) or N.ROW_COLOR
        local labelText = data.text or ""
        if type(data.segments) == "table" and #data.segments > 0 then
            labelText = segmentsText(data.segments)
        end
        self.label:SetText(labelText)
        self.label:SetTextColor(c[1], c[2], c[3])
        self.meta:ClearAllPoints()
        if data.button then
            self.action:SetText(data.button.text or "")
            local width = self.action.GetTextWidth and self.action:GetTextWidth() or 0
            self.action:SetWidth(math.max(70, (tonumber(width) or 0) + 24))
            self.action:Show()
            self.meta:SetPoint("RIGHT", self.action, "LEFT", -6, 0)
        else
            self.action:Hide()
            self.meta:SetPoint("TOPRIGHT", self, "TOPRIGHT", -4, -4)
        end
        local m = data.metaColor or (data.dim and { 0.5, 0.5, 0.5 }) or { 1, 0.82, 0 }
        self.meta:SetText(data.meta or "")
        self.meta:SetTextColor(m[1], m[2], m[3])
        local sc = data.subColor or { 0.6, 0.6, 0.6 }
        self.sub:SetText(data.sub or "")
        self.sub:SetTextColor(sc[1], sc[2], sc[3])
        if data.sub then self.sub:Show() else self.sub:Hide() end
        local height = (slot and ENTRY_HEIGHT_SLOT) or (data.sub and ENTRY_HEIGHT_SUB) or ENTRY_HEIGHT
        self:SetHeight(height)
        return height
    end
    entry:SetScript("OnClick", function(self)
        local data = self.data
        if data and data.onClick and not inCombat() then data.onClick() end
    end)
    entry:SetScript("OnEnter", function(self)
        local data = self.data
        if not data or not GameTooltip or inCombat() then return end
        if data.spell or data.item then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if data.spell then pcall(GameTooltip.SetSpellByID, GameTooltip, data.spell)
            else pcall(GameTooltip.SetItemByID, GameTooltip, data.item) end
            GameTooltip:Show()
        elseif data.hint or data.onClick then
            -- El texto puede quedar cortado: el tooltip lo da entero con la pista de qué hace el clic.
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(data.text or "", 1, 1, 1, 1, true)
            if data.hint then GameTooltip:AddLine(data.hint, 0.6, 0.6, 0.6, true) end
            GameTooltip:Show()
        end
    end)
    entry:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return entry
end

-- Párrafo que se ajusta al ancho; devuelve su alto para apilar lo siguiente.
function N.Paragraph(parent, font)
    local text = N.Text(parent, font or "GameFontHighlight")
    if text.SetWordWrap then text:SetWordWrap(true) end
    if text.SetSpacing then text:SetSpacing(2) end
    function text:SetData(value, color, width)
        self:SetWidth(width or 300)
        self:SetText(value or "")
        local c = color or N.ROW_COLOR
        self:SetTextColor(c[1], c[2], c[3])
        local height = self.GetStringHeight and self:GetStringHeight() or 0
        return math.max(14, height)
    end
    return text
end
