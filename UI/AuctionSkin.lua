local _, addon = ...

local Skin = {}
addon.AuctionSkin = Skin

local N = addon.Native
local INNER = {
    { "UI-Frame-InnerTopLeft", "TOPLEFT" }, { "UI-Frame-InnerTopRight", "TOPRIGHT" },
    { "UI-Frame-InnerBotLeftCorner", "BOTTOMLEFT" }, { "UI-Frame-InnerBotRight", "BOTTOMRIGHT" },
}
local EDGES = {
    { "_UI-Frame-InnerTopTile", "TOPLEFT", "TOPRIGHT", "TOPLEFT", "TOPRIGHT", 0, 0 },
    { "_UI-Frame-InnerBotTile", "BOTTOMLEFT", "BOTTOMRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT", 0, 0 },
    { "!UI-Frame-InnerLeftTile", "TOPLEFT", "BOTTOMLEFT", "TOPLEFT", "BOTTOMLEFT", 0, 0 },
    { "!UI-Frame-InnerRightTile", "TOPRIGHT", "BOTTOMRIGHT", "TOPRIGHT", "BOTTOMRIGHT", 0, 0 },
}

local function atlas(texture, name, fallback)
    if N and N.HasAtlas and N.HasAtlas(name) then
        texture:SetAtlas(name)
    else
        texture:SetColorTexture(unpack(fallback or { 0.06, 0.06, 0.06, 1 }))
    end
end

local function frame(kind, parent, template)
    local ok, result = pcall(CreateFrame, kind, nil, parent, template)
    if ok and result then return result end
    return CreateFrame(kind, nil, parent)
end

function Skin.Panel(parent)
    local panel = CreateFrame("Frame", nil, parent)
    -- Al nivel del padre y no uno por encima: así los botones y desplegables que se crean después
    -- (a nivel padre+1) dibujan su caja sobre el fondo y no debajo.
    if panel.SetFrameLevel and parent.GetFrameLevel then panel:SetFrameLevel(parent:GetFrameLevel()) end
    local background = panel:CreateTexture(nil, "ARTWORK")
    background:SetAllPoints(panel)
    atlas(background, "auctionhouse-background-index")
    panel.background = background
    panel.nineSlice = {}
    for _, piece in ipairs(INNER) do
        local texture = panel:CreateTexture(nil, "BORDER")
        texture:SetSize(6, 6)
        texture:SetPoint(piece[2], panel, piece[2])
        atlas(texture, piece[1])
        panel.nineSlice[#panel.nineSlice + 1] = texture
    end
    for _, piece in ipairs(EDGES) do
        local texture = panel:CreateTexture(nil, "BORDER")
        if piece[1] == "_UI-Frame-InnerTopTile" or piece[1] == "_UI-Frame-InnerBotTile" then
            texture:SetHeight(3)
        else
            texture:SetWidth(3)
        end
        texture:SetPoint(piece[2], panel, piece[4], piece[6], piece[7])
        texture:SetPoint(piece[3], panel, piece[5], piece[6], piece[7])
        atlas(texture, piece[1])
        panel.nineSlice[#panel.nineSlice + 1] = texture
    end
    return panel
end

-- Marrón de la ventana de la subasta, sobre el que van las cabeceras.
local WINDOW = { 43 / 255, 36 / 255, 33 / 255, 1 }

-- Recuadro de la lista bajo las cabeceras, como en la subasta: franja marrón, y debajo fondo oscuro
-- con el borde hundido. Se pinta en ARTWORK sobre 'panel' para quedar bajo los textos (OVERLAY).
function Skin.ListInset(panel, header, bottom)
    local band = panel:CreateTexture(nil, "ARTWORK", nil, 1)
    band:SetColorTexture(unpack(WINDOW))
    band:SetPoint("TOPLEFT", header, "TOPLEFT", -6, 4)
    band:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 6, -1)
    local body = panel:CreateTexture(nil, "ARTWORK", nil, 2)
    atlas(body, "auctionhouse-background-index")
    body:SetPoint("TOPLEFT", header, "BOTTOMLEFT", -2, -1)
    body:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -1, bottom)
    local inset = { band = band, body = body, border = {} }
    for _, piece in ipairs(INNER) do
        local texture = panel:CreateTexture(nil, "ARTWORK", nil, 4)
        texture:SetSize(6, 6)
        texture:SetPoint(piece[2], body, piece[2])
        atlas(texture, piece[1])
        inset.border[#inset.border + 1] = texture
    end
    for _, piece in ipairs(EDGES) do
        local texture = panel:CreateTexture(nil, "ARTWORK", nil, 3)
        if piece[1] == "_UI-Frame-InnerTopTile" or piece[1] == "_UI-Frame-InnerBotTile" then
            texture:SetHeight(3)
        else
            texture:SetWidth(3)
        end
        texture:SetPoint(piece[2], body, piece[4])
        texture:SetPoint(piece[3], body, piece[5])
        atlas(texture, piece[1])
        inset.border[#inset.border + 1] = texture
    end
    return inset
end

function Skin.Header(parent, columns)
    local header = CreateFrame("Frame", nil, parent)
    header:SetHeight(19)
    header.buttons = {}
    -- El relleno de las pestañas es translúcido y en la subasta se apoya en el marrón de la ventana;
    -- sin este fondo, sobre la lista salen negras.
    header.backing = header:CreateTexture(nil, "BACKGROUND")
    header.backing:SetColorTexture(unpack(WINDOW))
    header.backing:SetAllPoints(header)
    local previous
    for index, column in ipairs(columns or {}) do
        local button = frame("Button", header)
        button:SetHeight(19)
        if column.width then button:SetWidth(column.width) end
        if column.point then
            button:SetPoint(unpack(column.point))
        elseif previous then
            button:SetPoint("LEFT", previous, "RIGHT", 0, 0)
        else
            button:SetPoint("LEFT", header, "LEFT", 0, 0)
        end
        -- La textura trae las tres piezas en una misma imagen: sin recorte salen corchetes. Con 19 de
        -- alto solo se usa su parte superior (19/32), como en las columnas de la casa de subastas:
        -- pestaña redondeada arriba y abierta por abajo.
        for _, piece in ipairs({ { "LEFT", 5, 0, 0.078125 }, { "RIGHT", 4, 0.90625, 0.96875 },
            { "CENTER", 5, 0.078125, 0.90625 } }) do
            local texture = button:CreateTexture(nil, "BACKGROUND")
            texture:SetTexture(131139)
            texture:SetTexCoord(piece[3], piece[4], 0, 0.59375)
            if piece[1] == "CENTER" then
                texture:SetPoint("TOPLEFT", button, "TOPLEFT", 5, 0)
                texture:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 0)
            else
                texture:SetWidth(piece[2])
                -- El borde derecho sale 2 px para caer sobre el izquierdo de la siguiente: una sola línea.
                texture:SetPoint(piece[1], button, piece[1], piece[1] == "RIGHT" and 2 or 0, 0)
                texture:SetHeight(19)
            end
        end
        local highlight = button:CreateTexture(nil, "HIGHLIGHT")
        -- Un aclarado neutro: la textura de resalte de las pestañas pinta una franja azul sobre el rótulo.
        highlight:SetColorTexture(1, 1, 1, 0.07)
        highlight:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
        highlight:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 0)
        button.label = button:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        button.label:SetText(column.label or "")
        -- Los rótulos van a la izquierda aunque la columna sea de cifras, como en Blizzard.
        button.label:SetJustifyH("LEFT")
        button.label:SetPoint("LEFT", button, "LEFT", 8, 0)
        if button.label.SetWordWrap then button.label:SetWordWrap(false) end
        button.label:SetPoint("RIGHT", button, "RIGHT", -16, 0)
        button.sortArrow = button:CreateTexture(nil, "OVERLAY")
        if N and N.HasAtlas and N.HasAtlas("auctionhouse-ui-sortarrow") then
            button.sortArrow:SetAtlas("auctionhouse-ui-sortarrow")
        else
            button.sortArrow:SetColorTexture(0.06, 0.06, 0.06, 1)
        end
        button.sortArrow:SetSize(9, 9)
        local labelWidth = button.label.GetStringWidth and tonumber(button.label:GetStringWidth()) or 0
        button.sortArrow:SetPoint("LEFT", button.label, "LEFT", labelWidth + 3, 0)
        button.sortArrow:Hide()
        if column.order == "asc" or column.order == "desc" then
            button.sortArrow:Show()
            if column.order == "desc" and button.sortArrow.SetRotation then
                button.sortArrow:SetRotation(math.pi)
            end
        end
        if column.onClick then button:SetScript("OnClick", function() column.onClick(column.key) end) end
        button.column = column
        header.buttons[index] = button
        if column.key then header[column.key] = button end
        previous = button
    end
    return header
end

function Skin.Row(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(21)
    row.selection = row:CreateTexture(nil, "OVERLAY")
    atlas(row.selection, "auctionhouse-ui-row-select")
    row.selection:SetAllPoints(row)
    row.selection:Hide()
    row.highlight = row:CreateTexture(nil, "HIGHLIGHT")
    atlas(row.highlight, "auctionhouse-ui-row-highlight")
    row.highlight:SetAllPoints(row)
    row:SetHighlightTexture(row.highlight, "ADD")
    return row
end

function Skin.ScrollBar(parent)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetWidth(8)
    bar.track = bar:CreateTexture(nil, "ARTWORK")
    bar.track:SetAllPoints(bar)
    atlas(bar.track, "!minimal-scrollbar-track-middle")
    bar.trackTop = bar:CreateTexture(nil, "ARTWORK")
    bar.trackTop:SetSize(8, 8)
    bar.trackTop:SetPoint("TOP", bar, "TOP")
    atlas(bar.trackTop, "minimal-scrollbar-track-top")
    bar.trackBottom = bar:CreateTexture(nil, "ARTWORK")
    bar.trackBottom:SetSize(8, 8)
    bar.trackBottom:SetPoint("BOTTOM", bar, "BOTTOM")
    atlas(bar.trackBottom, "minimal-scrollbar-track-bottom")
    bar.thumb = bar:CreateTexture(nil, "OVERLAY")
    bar.thumb:SetSize(8, 24)
    bar.thumb:SetColorTexture(0.55, 0.55, 0.55, 0.95)
    bar.thumb:SetPoint("TOP", bar, "TOP", 0, -11)
    bar.arrows = {}
    for index, config in ipairs({ { "minimal-scrollbar-arrow-top", "TOP", -1 },
        { "minimal-scrollbar-arrow-bottom", "BOTTOM", 1 } }) do
        local arrow = CreateFrame("Button", nil, bar)
        arrow:SetSize(17, 11)
        arrow:SetPoint(config[2], bar, config[2])
        local texture = arrow:CreateTexture(nil, "BACKGROUND")
        texture:SetAllPoints(arrow)
        atlas(texture, config[1])
        bar.arrows[index] = arrow
        arrow:SetScript("OnClick", function() bar:SetValue(bar:GetValue() + config[3]) end)
    end
    function bar:SetRange(total, visible)
        self.range = math.max(0, (tonumber(total) or 0) - (tonumber(visible) or 0))
        self.visible = tonumber(visible) or 0
        self.total = tonumber(total) or 0
    end
    function bar:SetValue(value, silent)
        local previous = self.value or 0
        self.value = math.max(0, math.min(self.range or 0, tonumber(value) or 0))
        local height = self:GetHeight()
        local thumbHeight = self.total and self.total > 0
            and math.max(12, math.floor(height * self.visible / self.total + 0.5)) or height
        thumbHeight = math.min(height, thumbHeight)
        local travel = math.max(0, height - thumbHeight)
        local offset = (self.range or 0) > 0 and travel * self.value / self.range or 0
        self.thumb:ClearAllPoints()
        self.thumb:SetPoint("TOP", self, "TOP", 0, -offset)
        self.thumb:SetSize(8, thumbHeight)
        if not silent and previous ~= self.value and type(self.onValueChanged) == "function" then
            self.onValueChanged(self.value)
        end
    end
    function bar:GetValue() return self.value or 0 end
    return bar
end

function Skin.Button(parent, label, width, onClick)
    local button = frame("Button", parent, "UIPanelButtonTemplate")
    button:SetSize(width or 110, 22)
    button:SetText(label or "")
    if onClick then button:SetScript("OnClick", onClick) end
    return button
end

function Skin.EmptyText(parent, text)
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetText(text or "")
    label:SetTextColor(1, 0.82, 0)
    label:SetJustifyH("CENTER")
    return label
end
