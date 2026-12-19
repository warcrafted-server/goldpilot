local _, addon = ...

-- Barra de progreso del escaneo en la franja inferior de la ventana de subasta, a la
-- derecha del oro: visible en cualquier pestaña. Clic con el escaneo disponible: escanea.
local ScanBar = {}
addon.ScanBar = ScanBar

local L = addon.L
local COOLDOWN = 15 * 60
local COLORS = {
    waiting = { 0.3, 0.6, 1 },
    processing = { 0.85, 0.62, 0.18 },
    analyzing = { 0.3, 0.85, 0.3 },
    cooldown = { 0.42, 0.34, 0.22 },
    idle = { 0.85, 0.68, 0.2 },
}

local function number(value)
    value = math.floor(tonumber(value) or 0)
    if type(BreakUpLargeNumbers) == "function" then return BreakUpLargeNumbers(value) end
    local text = tostring(value)
    while true do
        local replaced, count = string.gsub(text, "^(%d+)(%d%d%d)", "%1.%2")
        text = replaced
        if count == 0 then return text end
    end
end

local function clock(seconds)
    seconds = math.max(0, math.floor(seconds))
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

-- Estado actual: fase, valor 0-1 y texto.
local function describe()
    local scanner = addon.Scanner
    local state, extra = scanner:state()
    local t = time()
    if state == "waiting" then
        local waited = t - (scanner.waitingSince or t)
        local pulse = (GetTime and GetTime() or t) % 2
        local text = string.format(L.BAR_WAITING, clock(waited))
        if addon.Sweep and addon.Sweep:watching() then
            text = text .. " · " .. string.format(L.BAR_SWEEP, addon.Sweep.round, number(addon.Sweep.checked), addon.Sweep.rate or 0)
        end
        return "waiting", pulse < 1 and pulse or 2 - pulse, text
    end
    if state == "processing" and extra and extra.total > 0 then
        return "processing", extra.done / extra.total, string.format(L.BAR_READING,
            math.floor(extra.done / extra.total * 100), number(extra.done), number(extra.total))
    end
    local analyzing = addon.Deals.analyzing
    if analyzing and analyzing.total > 0 then
        return "analyzing", analyzing.done / analyzing.total, string.format(L.BAR_ANALYZING,
            math.floor(analyzing.done / analyzing.total * 100), number(analyzing.done), number(analyzing.total))
    end
    local house = scanner.house()
    local count = scanner.lastCount or (GoldPilotDB and GoldPilotDB.scan and GoldPilotDB.scan.count)
    local deals = #addon.Deals.list()
    local summary
    if house.t > 0 then
        summary = string.format(L.BAR_SUMMARY, deals, addon.Theme.age(t - house.t))
        if count then summary = string.format(L.BAR_COUNT, number(count)) .. " · " .. summary end
    else
        summary = L.BAR_NODATA
    end
    if addon.Sweep and addon.Sweep:watching() then
        summary = summary .. " · " .. string.format(L.BAR_SWEEP, addon.Sweep.round, number(addon.Sweep.checked), addon.Sweep.rate or 0)
    end
    if state == "cooldown" then
        return "cooldown", 1 - math.min(1, extra / COOLDOWN), summary .. " · " .. string.format(L.BAR_NEXT, clock(extra))
    end
    return "idle", 1, summary .. " · " .. L.BAR_READY
end

function ScanBar:attach()
    if self.frame then return end
    local auction = _G.AuctionHouseFrame
    if not auction then return end

    local ok, frame = pcall(CreateFrame, "Button", "GoldPilotScanBar", auction, "ThinGoldEdgeTemplate")
    if not ok or not frame then frame = CreateFrame("Button", "GoldPilotScanBar", auction) end
    frame:SetHeight(22)
    local money = auction.MoneyFrameBorder
    if money then
        frame:SetPoint("LEFT", money, "RIGHT", 8, 0)
        frame:SetPoint("RIGHT", auction, "BOTTOMRIGHT", -10, 17)
    else
        frame:SetPoint("BOTTOMLEFT", auction, "BOTTOMLEFT", 190, 6)
        frame:SetPoint("BOTTOMRIGHT", auction, "BOTTOMRIGHT", -10, 6)
    end

    local background = frame:CreateTexture(nil, "BACKGROUND")
    background:SetPoint("TOPLEFT", 3, -3)
    background:SetPoint("BOTTOMRIGHT", -3, 3)
    background:SetColorTexture(0.06, 0.045, 0.03, 0.92)
    frame.background = background

    local bar = CreateFrame("StatusBar", nil, frame)
    bar:SetPoint("TOPLEFT", 3, -3)
    bar:SetPoint("BOTTOMRIGHT", -3, 3)
    bar:SetStatusBarTexture("Interface/TargetingFrame/UI-StatusBar")
    bar:SetMinMaxValues(0, 1)
    frame.bar = bar

    local spark = bar:CreateTexture(nil, "OVERLAY")
    spark:SetTexture("Interface/CastingBar/UI-CastingBar-Spark")
    spark:SetBlendMode("ADD")
    spark:SetSize(16, 28)
    frame.spark = spark

    local text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", 6, 0)
    text:SetPoint("RIGHT", -6, 0)
    text:SetWordWrap(false)
    frame.text = text

    frame:RegisterForClicks("LeftButtonUp")
    frame:SetScript("OnClick", function()
        if addon.Scanner:state() == "idle" then addon.Scanner:command() end
    end)
    frame:SetScript("OnEnter", function(button)
        GameTooltip:SetOwner(button, "ANCHOR_TOP")
        GameTooltip:SetText(L.TAB_TITLE, 1, 0.82, 0)
        GameTooltip:AddLine(button.text:GetText(), 1, 1, 1, true)
        if addon.Scanner:state() == "idle" then GameTooltip:AddLine(L.BAR_CLICK, 0.6, 0.6, 0.6) end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local elapsed = 1
    frame:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        -- En reposo solo cambian el reloj y la antigüedad: 0,05 s únicamente con progreso animado.
        local interval = ScanBar.animating and 0.05 or 1
        if elapsed < interval then return end
        elapsed = 0
        ScanBar:update()
    end)
    self.frame = frame
    if type(auction.SetDisplayMode) == "function" then
        hooksecurefunc(auction, "SetDisplayMode", function() ScanBar:applyEnabled() end)
    end
    self:applyEnabled()
end

function ScanBar:update()
    local frame = self.frame
    if not frame then return end
    local phase, value, label = describe()
    self.animating = phase == "waiting" or phase == "processing" or phase == "analyzing"
    local color = COLORS[phase]
    frame.bar:SetStatusBarColor(color[1], color[2], color[3])
    frame.bar:SetValue(value)
    frame.text:SetText(label)
    local width = frame.bar:GetWidth()
    if (phase == "processing" or phase == "analyzing" or phase == "waiting") and width and width > 0 then
        frame.spark:ClearAllPoints()
        frame.spark:SetPoint("CENTER", frame.bar, "LEFT", width * value, 0)
        frame.spark:Show()
    else
        frame.spark:Hide()
    end
end

-- Solo donde la franja inferior está libre: la lista de Comprar y nuestras pestañas.
-- En las fichas de compra y en Vender, Blizzard pone ahí sus botones.
local function stripFree(auction)
    local mode = auction.displayMode
    local modes = AuctionHouseFrameDisplayMode
    if mode == nil or addon.Tabs.isOurs(mode) then return true end
    return modes ~= nil and (mode == modes.Buy or mode == modes.WoWTokenBuy)
end

function ScanBar:applyEnabled()
    local auction = _G.AuctionHouseFrame
    if self.frame and auction then
        self.frame:SetShown(addon.Settings.get("sniper") ~= false and stripFree(auction))
    end
end

addon.Modules:register("scanbar", { onEnable = function()
    addon.Events:subscribe("scanbar", "GOLDPILOT_AH_UI_LOADED", function() ScanBar:attach() end)
    addon.Events:subscribe("scanbar", "GOLDPILOT_AH_OPENED", function() ScanBar:attach() end)
    addon.Events:subscribe("scanbar", "GOLDPILOT_SETTING_CHANGED", function(key)
        if key == "sniper" then ScanBar:applyEnabled() end
    end)
end })

return ScanBar
