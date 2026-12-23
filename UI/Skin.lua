local _, addon = ...

-- Aspecto de la ventana de profesiones del juego: fondo, marco metálico y la ilustración del oficio,
-- con los mismos atlas que usa Blizzard (leídos de su ventana con /al uidump).
local Skin = {}
addon.Skin = Skin

local BACKGROUND = "Profession-Background-Template2"
local CORNERS = {
    TOPLEFT = "UI-Frame-Metal-CornerTopLeft", TOPRIGHT = "UI-Frame-Metal-CornerTopRight",
    BOTTOMLEFT = "UI-Frame-Metal-CornerBottomLeft", BOTTOMRIGHT = "UI-Frame-Metal-CornerBottomRight",
}
local CARD_ALPHA = 1
-- Ranura de los componentes de la ventana de profesiones: el icono va dentro y el marco lo rebasa.
local SLOT_FRAME = "Professions-Slot-Frame"
-- En el juego el marco mide 40 px sobre un icono de 39: apenas lo rebasa.
local SLOT_OUTSET = 1
local SLOT_BG = "Professions-Slot-bg"
-- Altura del pie del panel (botones y filete): la ilustración queda justo encima.
local CARD_BOTTOM = 64
local CARDS = {
    [164] = "blacksmithing", [165] = "leatherworking", [171] = "alchemy", [185] = "cooking",
    [186] = "mining", [197] = "tailoring", [202] = "engineering", [333] = "enchanting",
    [356] = "fishing", [393] = "skinning", [182] = "herbalism", [129] = "firstaid",
}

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

local function atlasTexture(frame, layer, name, useSize, subLevel)
    if not hasAtlas(name) then return nil end
    local texture = frame:CreateTexture(nil, layer, nil, subLevel)
    if not setAtlas(texture, name, useSize) then
        if texture.Hide then texture:Hide() end
        return nil
    end
    return texture
end

-- Fondo y marco metálico del juego sobre un marco ya creado. Devuelve false si el cliente no
-- tiene esos atlas: el llamante se queda con su fondo liso.
-- El atlas de fondo es el de dos columnas de la ventana original y trae una franja oscura en el centro:
-- se usa solo la parte izquierda, que es lisa, estirada sobre todo el marco.
local BACKGROUND_SHARE = 0.4
-- Margen del fondo bajo el marco metálico. Con la plantilla del juego el metal va desplazado hacia
-- fuera y basta el margen de Blizzard; con las piezas sueltas hay que meterlo más.
local BACKGROUND_INSET = 2
local MANUAL_INSET = 10
-- Plantilla del juego del marco metálico sin retrato (la de ButtonFrameTemplateNoPortrait).
local NINE_SLICE_LAYOUT = "ButtonFrameTemplateNoPortrait"

local function cropLeft(texture)
    if type(C_Texture) ~= "table" or type(C_Texture.GetAtlasInfo) ~= "function" then return end
    local ok, info = pcall(C_Texture.GetAtlasInfo, BACKGROUND)
    if not (ok and type(info) == "table" and info.leftTexCoord and info.rightTexCoord) then return end
    local right = info.leftTexCoord + (info.rightTexCoord - info.leftTexCoord) * BACKGROUND_SHARE
    texture:SetTexCoord(info.leftTexCoord, right, info.topTexCoord, info.bottomTexCoord)
end

local function paintBackground(frame, inset)
    inset = inset or BACKGROUND_INSET
    local background = atlasTexture(frame, "BACKGROUND", BACKGROUND)
    if not background then return nil end
    cropLeft(background)
    background:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -inset)
    background:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, inset)
    return background
end

-- Solo el fondo, para piezas pequeñas como la pestaña plegada.
function Skin.Background(frame)
    if not frame or type(frame.CreateTexture) ~= "function" then return false end
    local background = paintBackground(frame, 0)
    if not background then return false end
    frame.goldpilotBackground = background
    return true
end

-- Marco con la plantilla NineSlice del juego: trae los desplazamientos exactos de cada pieza, que
-- van hacia fuera del rectángulo porque el filo del metal está en el lado interior de la textura.
local function nineSliceBorder(frame)
    local util = _G.NineSliceUtil
    if type(util) ~= "table" or type(util.ApplyLayoutByName) ~= "function" then return nil end
    local layouts = _G.NineSliceLayouts
    if type(layouts) == "table" and layouts[NINE_SLICE_LAYOUT] == nil then return nil end
    local ok, border = pcall(CreateFrame, "Frame", nil, frame, "NineSlicePanelTemplate")
    if not (ok and border) then ok, border = pcall(CreateFrame, "Frame", nil, frame) end
    if not (ok and border) then return nil end
    border:SetAllPoints(frame)
    if border.SetFrameLevel and frame.GetFrameLevel then border:SetFrameLevel(frame:GetFrameLevel()) end
    if not pcall(util.ApplyLayoutByName, border, NINE_SLICE_LAYOUT) then
        border:Hide()
        return nil
    end
    return border
end

-- Respaldo con las piezas sueltas, encadenadas de esquina a esquina.
local function manualBorder(frame)
    local corners = {}
    for point, name in pairs(CORNERS) do
        local corner = atlasTexture(frame, "BORDER", name, true, 1)
        if corner then
            corner:SetPoint(point, frame, point, 0, 0)
            corners[point] = corner
        end
    end
    local function edge(atlas, from, fromPoint, to, toPoint)
        local a, b = corners[from], corners[to]
        if not (a and b) then return end
        local texture = atlasTexture(frame, "BORDER", atlas, true, 0)
        if not texture then return end
        texture:ClearAllPoints()
        texture:SetPoint(fromPoint[1], a, fromPoint[2], 0, 0)
        texture:SetPoint(toPoint[1], b, toPoint[2], 0, 0)
    end
    edge("_UI-Frame-Metal-EdgeTop", "TOPLEFT", { "TOPLEFT", "TOPRIGHT" }, "TOPRIGHT", { "TOPRIGHT", "TOPLEFT" })
    edge("_UI-Frame-Metal-EdgeBottom", "BOTTOMLEFT", { "BOTTOMLEFT", "BOTTOMRIGHT" }, "BOTTOMRIGHT", { "BOTTOMRIGHT", "BOTTOMLEFT" })
    edge("!UI-Frame-Metal-EdgeLeft", "TOPLEFT", { "TOPLEFT", "BOTTOMLEFT" }, "BOTTOMLEFT", { "BOTTOMLEFT", "TOPLEFT" })
    edge("!UI-Frame-Metal-EdgeRight", "TOPRIGHT", { "TOPRIGHT", "BOTTOMRIGHT" }, "BOTTOMRIGHT", { "BOTTOMRIGHT", "TOPRIGHT" })
end

function Skin.Frame(frame)
    if not frame or type(frame.CreateTexture) ~= "function" then return false end
    if frame.goldpilotSkin then return true end
    if not hasAtlas(BACKGROUND) then return false end
    local border = nineSliceBorder(frame)
    local background = paintBackground(frame, border and BACKGROUND_INSET or MANUAL_INSET)
    frame.goldpilotSkin = { background = background, border = border, method = border and "nineslice" or "manual" }
    if not border then manualBorder(frame) end
    return true
end

-- Atlas de la ilustración de un oficio, o nil si el cliente no la tiene.
function Skin.CardAtlas(profession)
    local suffix = CARDS[profession]
    if not suffix then return nil end
    for _, candidate in ipairs({ "Profession-background-card-" .. suffix, "Profession-overview-card-generic-" .. suffix }) do
        if hasAtlas(candidate) then return candidate end
    end
    return nil
end

-- Ilustración propia del oficio (la mesa de peletería, el botiquín…) al pie del marco.
function Skin.Card(frame, profession, fallbackProfession)
    if not (frame and frame.goldpilotSkin) then return end
    local card = frame.goldpilotSkin.card
    local suffix = CARDS[profession] or CARDS[fallbackProfession]
    local name
    if suffix then
        for _, candidate in ipairs({ "Profession-background-card-" .. suffix, "Profession-overview-card-generic-" .. suffix }) do
            if hasAtlas(candidate) then name = candidate; break end
        end
    end
    if not name then
        if card then card:Hide() end
        return
    end
    if not card then
        card = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
        card:SetAlpha(CARD_ALPHA)
        frame.goldpilotSkin.card = card
    end
    -- Proporción del atlas para que no se deforme ni se corte, y por encima del pie con los botones.
    local ratio = 1
    if type(C_Texture) == "table" and type(C_Texture.GetAtlasInfo) == "function" then
        local ok, info = pcall(C_Texture.GetAtlasInfo, name)
        if ok and type(info) == "table" and info.width and info.height and info.width > 0 then
            ratio = info.height / info.width
        end
    end
    local width = math.max(1, (frame:GetWidth() or 0) - 2 * MANUAL_INSET)
    card:ClearAllPoints()
    card:SetPoint("BOTTOM", frame, "BOTTOM", 0, CARD_BOTTOM)
    if not setAtlas(card, name) then
        card:Hide()
        return
    end
    card:SetSize(width, width * ratio)
    card:SetAlpha(CARD_ALPHA)
    card.atlasName = name
    card:Show()
end

-- Marco de ranura del juego alrededor de un icono. Devuelve false si el cliente no lo tiene.
function Skin.SlotFrame(frame)
    if not frame or type(frame.CreateTexture) ~= "function" then return false end
    if frame.goldpilotSlot then return true end
    local slot = atlasTexture(frame, "OVERLAY", SLOT_FRAME)
    if not slot then return false end
    slot:SetPoint("TOPLEFT", frame, "TOPLEFT", -SLOT_OUTSET, SLOT_OUTSET)
    slot:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", SLOT_OUTSET, -SLOT_OUTSET)
    local back = atlasTexture(frame, "BACKGROUND", SLOT_BG)
    if back then back:SetAllPoints(frame) end
    frame.goldpilotSlot = slot
    return true
end

-- Botón de cerrar del juego (la X de la esquina del marco), o nil si el cliente no tiene su plantilla.
function Skin.CloseButton(parent, onClick)
    local ok, button = pcall(CreateFrame, "Button", nil, parent, "UIPanelCloseButton")
    if not (ok and button) then return nil end
    button:SetScript("OnClick", onClick)
    return button
end
