local _, addon = ...

addon.SessionHUD = {}
local HUD = addon.SessionHUD

local MIN_WIDTH, HEIGHT, INTERVAL = 90, 40, 5
-- Dentro de la barra secundaria de Uniframe: una sola línea.
local DOCKED_HEIGHT = 20

local function inCombat()
    return InCombatLockdown and InCombatLockdown()
end

local function now()
    local ok, value = addon.Compat.call("time")
    return ok and tonumber(value) or 0
end

local function settings()
    GoldPilotDB = GoldPilotDB or {}
    GoldPilotDB.settings = GoldPilotDB.settings or {}
    return GoldPilotDB.settings
end

local function enabled()
    return settings().hud ~= false
end

-- Fuentes de Blizzard tal cual: así el cuadro se lee como un tooltip del juego.
local function text(parent, fontObject)
    local label = parent:CreateFontString(nil, "OVERLAY", fontObject or "GameFontHighlight")
    if label.SetJustifyH then label:SetJustifyH("LEFT") end
    if label.SetWordWrap then label:SetWordWrap(false) end
    label:SetText("")
    return label
end

local function tooltip(frame)
    if not GameTooltip then return end
    GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
    GameTooltip:AddLine(addon.L.HUD_TITLE, 1, 0.82, 0.2)
    if HUD.docked and HUD.value then
        GameTooltip:AddLine(string.format(addon.L.HUD_TOTAL, addon.Theme.money(HUD.value.total),
            math.floor((HUD.active or 0) / 60)), 1, 1, 1)
    end
    local rows = HUD.value and HUD.value.rows or {}
    local shown = 0
    for _, row in ipairs(rows) do
        if shown >= 5 then break end
        if row.kind ~= "none" then
            local name = addon.InventoryUI.itemName(row.itemID, row.key)
            GameTooltip:AddLine(string.format("%s ×%d", name, row.qty) .. "  "
                .. addon.Theme.money(row.value), 1, 1, 1)
            shown = shown + 1
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(addon.L.HUD_COIN .. ": " .. addon.Theme.money(HUD.value and HUD.value.coin or 0), 1, 1, 1)
    if HUD.value and (HUD.value.unpriced or 0) > 0 then
        GameTooltip:AddLine(string.format(addon.L.HUD_UNPRICED, HUD.value.unpriced), 0.6, 0.6, 0.6)
    end
    GameTooltip:AddLine(addon.L.HUD_NOTE, 0.78, 0.72, 0.55, true)
    GameTooltip:AddLine(addon.L.HUD_HIDE_HINT, 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

local function hideTooltip(frame)
    if not GameTooltip then return end
    if GameTooltip.IsOwned and not GameTooltip:IsOwned(frame) then return end
    GameTooltip:Hide()
end

local function build()
    if HUD.frame or inCombat() then return HUD.frame end
    GoldPilotCharDB = GoldPilotCharDB or {}
    GoldPilotCharDB.hud = GoldPilotCharDB.hud or {}
    local saved = GoldPilotCharDB.hud
    local frame = addon.Widgets.frame("Frame", nil, UIParent, "BackdropTemplate")
    HUD.frame = frame
    frame:SetSize(MIN_WIDTH, HEIGHT)
    frame:SetPoint("CENTER", UIParent, "CENTER", tonumber(saved.x) or 0, tonumber(saved.y) or -220)
    frame:SetFrameStrata("MEDIUM")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        if not inCombat() then self:StartMoving() end
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        local centerX, centerY = UIParent:GetCenter()
        if x and y and centerX and centerY then saved.x, saved.y = x - centerX, y - centerY end
    end)
    frame:SetScript("OnEnter", function(self) tooltip(self) end)
    frame:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    -- El mismo fondo y borde que los tooltips del juego.
    if frame.SetBackdrop then
        frame:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        if frame.SetBackdropColor then frame:SetBackdropColor(0.09, 0.09, 0.19, 0.85) end
        if frame.SetBackdropBorderColor then frame:SetBackdropBorderColor(0.6, 0.6, 0.6, 1) end
    end

    frame.rateText = text(frame, "GameFontNormal")
    frame.rateText:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -7)
    frame.totalText = text(frame, "GameFontHighlightSmall")
    frame.totalText:SetPoint("TOPLEFT", frame.rateText, "BOTTOMLEFT", 0, -3)
    frame.noteText = text(frame, "GameFontDisableSmall")
    frame.noteText:SetPoint("TOPLEFT", frame.totalText, "BOTTOMLEFT", 0, -2)

    -- Sin aspa: clic derecho lo oculta (vuelve con /gpilot hud o en Ajustes > Iconos).
    frame:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and not inCombat() then HUD:setEnabled(false) end
    end)
    local subBar = _G.Uniframe and _G.Uniframe.SubBar
    HUD.docked = subBar and subBar:Attach("goldpilot-hud", frame, { order = 10 }) == true or false
    if HUD.docked then
        frame.rateText:ClearAllPoints()
        frame.rateText:SetPoint("LEFT", frame, "LEFT", 4, 0)
        frame.totalText:Hide()
    end
    return frame
end

-- «3 oro 62 plata/h · 1 min»: el cobre no aporta y lo ganado va en el tooltip.
local function dockedText(total, active, paused)
    local rate = addon.L.HUD_MEASURING
    if active >= 60 then
        local value = addon.Sessions.rate(total, active) or 0
        if value >= 100 then value = math.floor(value / 100) * 100 end
        rate = string.format(addon.L.HUD_RATE, addon.Theme.money(value))
    end
    if paused then return string.format(addon.L.HUD_TOTAL_PAUSED, rate, addon.L.HUD_PAUSED) end
    if active < 60 then return rate end
    return string.format(addon.L.HUD_TOTAL, rate, math.floor(active / 60))
end

function HUD:enabled()
    return enabled()
end

function HUD:schedule()
    if self.timer then return end
    if not self.frame or (self.frame.IsShown and not self.frame:IsShown()) then return end
    self.timer = true
    addon.Compat.call("C_Timer.After", INTERVAL, function()
        HUD.timer = false
        HUD:refresh()
    end)
end

function HUD:refresh()
    if inCombat() then self.pending = true; return false end
    self.pending = false
    local dbSettings = settings()
    GoldPilotCharDB = GoldPilotCharDB or {}
    local session = GoldPilotCharDB.session
    local current = now()
    if dbSettings.hud == false or not session or addon.Sessions.expired(session, current) then
        if self.frame and self.frame.IsShown and self.frame:IsShown() then
            hideTooltip(self.frame)
            self.frame:Hide()
        end
        return false
    end
    local frame = build()
    if not frame then return false end
    local active = addon.Sessions.active(session, current)
    local value = addon.Sessions.value(GoldPilotDB, addon.AuctionHouse.houseKey(),
        { coin = session.coin, items = session.items }, current, addon.ItemData.auctionable)
    self.value, self.active = value, active
    if active < 60 then
        frame.rateText:SetText(addon.L.HUD_MEASURING)
    else
        frame.rateText:SetText(string.format(addon.L.HUD_RATE,
            addon.Theme.money(addon.Sessions.rate(value.total, active) or 0)))
    end
    local paused = current - (tonumber(session.last) or current) > addon.Sessions.defaults.idle
    if paused then
        frame.totalText:SetText(string.format(addon.L.HUD_TOTAL_PAUSED, addon.Theme.money(value.total),
            addon.L.HUD_PAUSED))
    else
        frame.totalText:SetText(string.format(addon.L.HUD_TOTAL, addon.Theme.money(value.total),
            math.floor(active / 60)))
    end
    if self.docked then
        frame.rateText:SetText(dockedText(value.total, active, paused))
        local width = frame.rateText.GetStringWidth and frame.rateText:GetStringWidth() or MIN_WIDTH
        frame:SetSize(math.ceil(width) + 8, DOCKED_HEIGHT)
        frame:Show()
        self:schedule()
        return true
    end
    -- Los objetos sin precio solo se cuentan en el tooltip: el cuadro queda de dos líneas.
    frame.noteText:SetText("")
    frame.noteText:Hide()
    -- El ancho sigue al texto: con uno fijo, las cantidades grandes salían cortadas.
    local width = MIN_WIDTH
    for _, label in ipairs({ frame.rateText, frame.totalText }) do
        if label.GetStringWidth then width = math.max(width, math.ceil(label:GetStringWidth() or 0) + 20) end
    end
    frame:SetSize(width, HEIGHT)
    frame:Show()
    self:schedule()
    return true
end

function HUD:setEnabled(value)
    local wanted = value == true
    local settingsApi = addon.Settings
    local hasSetting = false
    if settingsApi and type(settingsApi.set) == "function" then
        if type(settingsApi.byKey) == "table" then hasSetting = settingsApi.byKey.hud ~= nil
        elseif type(settingsApi.get) == "function" then hasSetting = settingsApi.get("hud") ~= nil
        else hasSetting = true end
    end
    local current = hasSetting and type(settingsApi.get) == "function" and settingsApi.get("hud") or nil
    local dbSettings = settings()
    dbSettings.hud = wanted
    if hasSetting and not self.settingHud and current ~= wanted then
        self.settingHud = true
        pcall(settingsApi.set, "hud", wanted)
        self.settingHud = nil
    end
    if wanted then
        self:refresh()
    elseif inCombat() then
        self.pending = true
    elseif self.frame and self.frame.IsShown and self.frame:IsShown() then
        hideTooltip(self.frame)
        self.frame:Hide()
    end
    return wanted
end

function HUD:toggle()
    return self:setEnabled(not enabled())
end

local function report(session)
    local current = now()
    local value = addon.Sessions.value(GoldPilotDB or {}, addon.AuctionHouse.houseKey(),
        { coin = session.coin, items = session.items }, current, addon.ItemData.auctionable)
    local active = tonumber(session.active) or 0
    local rate = addon.Sessions.rate(value.total, active) or 0
    addon.Log:info(string.format(addon.L.SESSION_SUMMARY, math.floor(active / 60),
        addon.Theme.money(value.total), addon.Theme.money(rate)))
    if value.unpriced > 0 then
        addon.Log:info(string.format(addon.L.SESSION_UNPRICED, value.unpriced))
    end
end

addon.Modules:register("session-hud", {
    onEnable = function()
        addon.Events:subscribe("session-hud", "PLAYER_REGEN_ENABLED", function()
            if HUD.pending or HUD.frame then HUD:refresh() end
        end)
        addon.Loot.onLoot = function() HUD:refresh() end
        addon.Loot.onFinish = function(session, saved)
            if saved then report(session) end
            HUD:refresh()
        end
        HUD:refresh()
        local subBar = _G.Uniframe and _G.Uniframe.SubBar
        if subBar then
            subBar:DefineToggle("goldpilot-hud", "Oro por hora de la recolección (sale durante una sesión)",
                function() return enabled() end,
                function(value) HUD:setEnabled(value == true); return true end)
        end
    end,
})

return HUD
