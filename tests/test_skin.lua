return {
    ["skin del juego: fondo, marco, ilustracion y ranura con respaldo"] = function(addon, mock)
        local Skin = addon.Skin
        local originalTexture, originalNineSlice = C_Texture, NineSliceUtil

        -- Sin la API de atlas el cliente conserva su fondo liso.
        C_Texture = nil
        local plain = CreateFrame("Frame", nil, UIParent)
        assert(Skin.Frame(plain) == false and Skin.Background(plain) == false)

        C_Texture = {
            GetAtlasInfo = function(name)
                if name:find("alchemy", 1, true) then return nil end
                return { width = 400, height = 200, leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 1 }
            end,
        }
        local frame = CreateFrame("Frame", nil, UIParent)
        frame:SetWidth(360)
        assert(Skin.Frame(frame) == true)
        assert(frame.goldpilotSkin.background.texCoord[2] == 0.4, "el fondo usa solo la parte izquierda del atlas")
        assert(Skin.Frame(frame) == true, "no se vuelve a pintar")

        -- La profesión puede venir del dock o, si no, de la receta abierta.
        Skin.Card(frame, nil, 165)
        local card = frame.goldpilotSkin.card
        assert(card and card.atlasName == "Profession-background-card-leatherworking" and card:IsShown())
        assert(card.height == card.width / 2, "la ilustración conserva su proporción")
        Skin.Card(frame, 171)
        assert(not frame.goldpilotSkin.card:IsShown(), "sin atlas del oficio no se muestra ilustración")
        Skin.Card(frame, nil, nil)
        assert(not frame.goldpilotSkin.card:IsShown())

        -- La pestaña plegada no lleva marco: su fondo no se recorta.
        local tab = CreateFrame("Button", nil, UIParent)
        assert(Skin.Background(tab) == true)

        -- Los iconos de material van dentro del marco de ranura del juego.
        local icon = CreateFrame("Frame", nil, UIParent)
        assert(Skin.SlotFrame(icon) == true and icon.goldpilotSlot.atlas == "Professions-Slot-Frame")

        -- Con la plantilla NineSlice del juego el marco usa sus desplazamientos y el fondo apenas se mete.
        local applied
        NineSliceUtil = { ApplyLayoutByName = function(target, layout) applied = { frame = target, layout = layout } end }
        local nine = CreateFrame("Frame", nil, UIParent)
        nine:SetWidth(360)
        assert(Skin.Frame(nine) == true and nine.goldpilotSkin.method == "nineslice")
        assert(applied and applied.layout == "ButtonFrameTemplateNoPortrait" and applied.frame == nine.goldpilotSkin.border)
        NineSliceUtil = { ApplyLayoutByName = function() error("sin plantilla") end }
        local fallback = CreateFrame("Frame", nil, UIParent)
        assert(Skin.Frame(fallback) == true and fallback.goldpilotSkin.method == "manual", "si la plantilla falla, piezas sueltas")

        -- Paneles: con los atlas del juego usan su fondo y marco interior; si no, tooltip marrón y borde bronce.
        C_Texture = nil
        local parent = CreateFrame("Frame", nil, UIParent)
        local panel = addon.Widgets.panel(parent)
        assert(panel.backdrop and panel.backdropColor[1] == 0.05 and panel.backdropBorderColor[1] == 0.62)
        assert(panel.solidFill and panel.solidFill.color[1] == 0.05)
        C_Texture = {
            GetAtlasInfo = function(name)
                return { width = 400, height = 200, leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 1 }
            end,
        }
        local atlasPanel = addon.Widgets.panel(parent)
        assert(atlasPanel.atlasBackground and atlasPanel.atlasBackground.atlas == "Professions-background-summarylist")
        assert(atlasPanel.backdrop == nil and atlasPanel.solidFill == nil, "con atlas no queda el borde de tooltip")

        C_Texture, NineSliceUtil = originalTexture, originalNineSlice
    end,
}
