local _, addon = ...

-- Ventana de la subasta que se arrastra con el ratón y vuelve donde se dejó. Blizzard la
-- coloca de nuevo cada vez que reordena sus paneles: tras cada reordenación se repone la
-- posición guardada (por personaje).
local AuctionMove = { owner = "auction-move" }
addon.AuctionMove = AuctionMove

local function enabled() return addon.Settings.get("ahMove") ~= false end

local function inCombat()
    local ok, value = addon.Compat.call("InCombatLockdown")
    return ok and value == true
end

local function saved()
    return type(GoldPilotCharDB) == "table" and type(GoldPilotCharDB.ahWindow) == "table" and GoldPilotCharDB.ahWindow or nil
end

function AuctionMove.apply()
    local frame = _G.AuctionHouseFrame
    local position = saved()
    if not frame or not position or not enabled() or inCombat() then return false end
    local x, y = tonumber(position.x), tonumber(position.y)
    if not x or not y then return false end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    return true
end

local function onDragStart(frame)
    if not enabled() or inCombat() then return end
    frame:StartMoving()
    AuctionMove.moving = true
end

local function onDragStop(frame)
    if not AuctionMove.moving then return end
    AuctionMove.moving = false
    frame:StopMovingOrSizing()
    local x, y = frame:GetLeft(), frame:GetTop()
    if x and y then
        GoldPilotCharDB = GoldPilotCharDB or {}
        GoldPilotCharDB.ahWindow = { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
    end
end

function AuctionMove.setup()
    if AuctionMove.hooked then return true end
    local frame = _G.AuctionHouseFrame
    if not frame or inCombat() then return false end
    AuctionMove.hooked = true
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    -- HookScript: los manejadores de Blizzard, si los hay, siguen funcionando.
    frame:HookScript("OnDragStart", onDragStart)
    frame:HookScript("OnDragStop", onDragStop)
    frame:HookScript("OnShow", function() addon.Timer.after(0, AuctionMove.apply, AuctionMove.owner) end)
    if type(UpdateUIPanelPositions) == "function" then
        hooksecurefunc("UpdateUIPanelPositions", function()
            if frame:IsShown() and not AuctionMove.moving then AuctionMove.apply() end
        end)
    end
    return true
end

-- Al desactivar el ajuste se olvida la posición: Blizzard la vuelve a colocar en su sitio.
local function reset()
    if GoldPilotCharDB then GoldPilotCharDB.ahWindow = nil end
    local frame = _G.AuctionHouseFrame
    if frame and frame:IsShown() and not inCombat() and type(UpdateUIPanelPositions) == "function" then
        pcall(UpdateUIPanelPositions, frame)
    end
end

addon.Modules:register("auction-move", {
    onEnable = function()
        addon.Events:subscribe("auction-move", "GOLDPILOT_AH_UI_LOADED", function() AuctionMove.setup() end)
        addon.Events:subscribe("auction-move", "AUCTION_HOUSE_SHOW", function()
            AuctionMove.setup()
            AuctionMove.apply()
        end)
        addon.Events:subscribe("auction-move", "PLAYER_REGEN_ENABLED", function() AuctionMove.setup() end)
        addon.Events:subscribe("auction-move", "GOLDPILOT_SETTING_CHANGED", function(key)
            if key == "ahMove" and not enabled() then reset() end
        end)
    end,
})

return AuctionMove
