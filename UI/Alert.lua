local _, addon = ...

-- Aviso propio de ganga nueva, arriba en el centro de la pantalla. No usa el marco de avisos
-- de banda del juego porque otros addons lo ocupan u ocultan. Clic: abre la pestaña del aviso.
local Alert = {}
addon.Alert = Alert

local SHOW, FADE = 6, 1.5

local function build()
    if Alert.frame then return Alert.frame end
    local frame = addon.Widgets.frame('Button', 'GoldPilotAlertFrame', UIParent, 'BackdropTemplate')
    frame:SetSize(620, 56)
    frame:SetPoint("TOP", UIParent, "TOP", 0, -140)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:Hide()

    addon.Widgets.stylePanel(frame, { 0.05, 0.035, 0.02, 0.94 })
    local line = frame:CreateTexture(nil, "BORDER")
    line:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 3, 3)
    line:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
    line:SetHeight(2)
    line:SetColorTexture(1, 0.82, 0, 0.9)

    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetSize(40, 40)
    frame.icon:SetPoint("LEFT", frame, "LEFT", 10, 0)
    frame.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    frame.title:SetPoint("TOPLEFT", frame.icon, "TOPRIGHT", 10, -2)
    frame.title:SetPoint("RIGHT", frame, "RIGHT", -10, 0)
    frame.title:SetJustifyH("LEFT")
    frame.title:SetWordWrap(false)
    frame.text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.text:SetPoint("BOTTOMLEFT", frame.icon, "BOTTOMRIGHT", 10, 2)
    frame.text:SetPoint("RIGHT", frame, "RIGHT", -10, 0)
    frame.text:SetJustifyH("LEFT")
    frame.text:SetWordWrap(false)

    frame:SetScript("OnClick", function(self)
        self:Hide()
        addon.Tabs.select(self.mode or (addon.Sniper and addon.Sniper.DISPLAY_MODE))
    end)
    frame:SetScript("OnUpdate", function(self)
        local age = GetTime() - (self.shownAt or 0)
        if age > SHOW + FADE then self:Hide()
        elseif age > SHOW then self:SetAlpha(1 - (age - SHOW) / FADE)
        else self:SetAlpha(1) end
    end)
    Alert.frame = frame
    return frame
end

-- mode: pestaña a la que lleva el clic (por defecto, la de gangas).
function Alert:show(title, text, icon, mode)
    local frame = build()
    frame.mode = mode
    frame.title:SetText(title)
    frame.text:SetText(text)
    frame.icon:SetTexture(icon or addon.Theme.iconPath())
    frame.shownAt = GetTime()
    frame:SetAlpha(1)
    frame:Show()
end

return Alert
