local _, addon = ...

local BagMarks = { MARK_TEXTURE = "Interface\\MoneyFrame\\UI-GoldIcon", owner = "bag-marks" }
addon.BagMarks = BagMarks

local MARK_SIZE = 14
local PASS_DELAY = 0.3
local UPDATE_METHODS = { "Update", "TryUpdate", "UpdateItems", "Refresh" }
local GLOBAL_UPDATES = { "ContainerFrame_Update" }

local marks = setmetatable({}, { __mode = "k" })
local hookedFrames = setmetatable({}, { __mode = "k" })
local hookedGlobals = {}
local auctionOpen = false
local passPending = false

local function inCombat()
    return InCombatLockdown and InCombatLockdown()
end

local function currentCharacter()
    local ok, name = addon.Compat.call("UnitName", "player")
    return ok and type(name) == "string" and name or "unknown"
end

local function now()
    local ok, value = addon.Compat.call("time")
    return ok and tonumber(value) or 0
end

local function call(object, method, ...)
    if not object or type(object[method]) ~= "function" then return nil end
    local ok, value = pcall(object[method], object, ...)
    if ok then return value end
end

local function hideMark(button)
    local mark = marks[button]
    if mark and mark.Hide then mark:Hide() end
end

local function showMark(button)
    local mark = marks[button]
    if not mark then
        if type(button.CreateTexture) ~= "function" then return end
        local ok, texture = pcall(button.CreateTexture, button, nil, "OVERLAY")
        if not ok or not texture then return end
        mark = texture
        if mark.SetTexture then mark:SetTexture(BagMarks.MARK_TEXTURE) end
        if mark.SetSize then mark:SetSize(MARK_SIZE, MARK_SIZE)
        else
            if mark.SetWidth then mark:SetWidth(MARK_SIZE) end
            if mark.SetHeight then mark:SetHeight(MARK_SIZE) end
        end
        if mark.SetPoint then mark:SetPoint("TOPRIGHT", button, "TOPRIGHT", 0, 0) end
        marks[button] = mark
        button.goldPilotMark = mark
    end
    if mark.Show then mark:Show() else mark.hidden = false end
end

-- Claves (key e itemID) de las filas que de verdad conviene subastar.
function BagMarks.worth(rows)
    local result = {}
    for _, row in ipairs(rows or {}) do
        if type(row) == "table" and row.action == "auction" and (tonumber(row.qtyAuction) or 0) > 0 then
            if row.key ~= nil then result[row.key] = true end
            if row.itemID ~= nil then result[row.itemID] = true end
        end
    end
    return result
end

function BagMarks.clear()
    for _, mark in pairs(marks) do
        if mark.Hide then mark:Hide() end
    end
end

local function playerFrames()
    local frames = {}
    local count = tonumber(_G.NUM_CONTAINER_FRAMES) or 5
    for index = 1, count do
        local frame = _G["ContainerFrame" .. index]
        if type(frame) == "table" then frames[#frames + 1] = frame end
    end
    local combined = _G.ContainerFrameCombinedBags
    if type(combined) == "table" then frames[#frames + 1] = combined end
    return frames
end

local function frameShown(frame)
    if type(frame.IsShown) ~= "function" then return true end
    local ok, value = pcall(frame.IsShown, frame)
    return not (ok and value == false)
end

local function visitButtons(frame, visit)
    local enumerate = frame.EnumerateValidItems
    if type(enumerate) == "function" then
        local ok, first, state, control = pcall(enumerate, frame)
        if ok and type(first) == "function" then
            local looped = pcall(function()
                for value, second, third in first, state, control do
                    if type(value) == "table" then visit(value, second, third)
                    elseif type(second) == "table" then visit(second) end
                end
            end)
            if looped then return end
        elseif ok and type(first) == "table" then
            for _, button in ipairs(first) do
                if type(button) == "table" then visit(button) end
            end
            return
        end
    end
    local name = frame.name or call(frame, "GetName")
    if type(name) ~= "string" then return end
    local maxSlots = tonumber(_G.MAX_CONTAINER_ITEMS) or 40
    for slot = 1, maxSlots do
        local button = _G[name .. "Item" .. slot]
        if type(button) == "table" then visit(button) end
    end
end

local function updateButton(button, fallbackBag, fallbackSlot, worth)
    local bag = call(button, "GetBagID")
    if bag == nil then bag = fallbackBag end
    local slot = call(button, "GetID")
    if slot == nil then slot = fallbackSlot end
    bag, slot = tonumber(bag), tonumber(slot)
    if not bag or not slot then return end
    if type(button.IsShown) == "function" then
        local ok, visible = pcall(button.IsShown, button)
        if ok and visible == false then hideMark(button); return end
    end
    local ok, info = addon.Compat.call("C_Container.GetContainerItemInfo", bag, slot)
    local itemID = ok and type(info) == "table" and tonumber(info.itemID) or nil
    if not itemID then hideMark(button); return end
    local key = info.hyperlink and addon.ItemKey.fromLink(info.hyperlink, addon.ItemKey.isGear(itemID)) or nil
    key = key or itemID
    if worth[key] then showMark(button) else hideMark(button) end
end

function BagMarks.mark()
    if inCombat() then return false end
    if addon.Settings.get("bagMarks") == false then BagMarks.clear(); return false end
    local db = GoldPilotDB or {}
    local built = addon.Inventory.build(db, addon.AuctionHouse.houseKey(), currentCharacter(), now())
    local worth = BagMarks.worth(built.rows)
    for _, frame in ipairs(playerFrames()) do
        if frameShown(frame) then
            visitButtons(frame, function(button, bag, slot) updateButton(button, bag, slot, worth) end)
        end
    end
    return true
end

local function requestPass()
    if inCombat() or not auctionOpen then return false end
    if addon.Settings.get("bagMarks") == false then return false end
    if passPending then return false end
    passPending = true
    addon.Timer.after(PASS_DELAY, function()
        passPending = false
        if inCombat() or not auctionOpen then return end
        BagMarks.mark()
    end, BagMarks.owner)
    return true
end

BagMarks.request = requestPass

local function hookFrame(frame)
    if type(frame) ~= "table" or hookedFrames[frame] then return end
    hookedFrames[frame] = true
    if type(hooksecurefunc) == "function" then
        for _, method in ipairs(UPDATE_METHODS) do
            if type(frame[method]) == "function" then
                pcall(hooksecurefunc, frame, method, function() requestPass() end)
            end
        end
    end
    if type(frame.HookScript) == "function" then
        pcall(frame.HookScript, frame, "OnShow", function() requestPass() end)
    end
end

local function hookFrames()
    for _, frame in ipairs(playerFrames()) do hookFrame(frame) end
    if type(hooksecurefunc) == "function" then
        for _, name in ipairs(GLOBAL_UPDATES) do
            if not hookedGlobals[name] and type(_G[name]) == "function" then
                if pcall(hooksecurefunc, name, function() requestPass() end) then hookedGlobals[name] = true end
            end
        end
    end
end

addon.Modules:register("bag-marks", {
    onEnable = function()
        hookFrames()
        addon.Events:subscribe("bag-marks", "AUCTION_HOUSE_SHOW", function()
            if inCombat() then return end
            auctionOpen = true
            hookFrames()
            if addon.Settings.get("openBagsOnAuction") ~= false then
                local openBags = _G.OpenAllBags
                if type(openBags) == "function" then pcall(openBags) end
            end
            BagMarks.mark()
            requestPass()
        end)
        addon.Events:subscribe("bag-marks", "AUCTION_HOUSE_CLOSED", function()
            if inCombat() then return end
            auctionOpen = false
            passPending = false
            addon.Timer.cancelAll(BagMarks.owner)
            BagMarks.clear()
        end)
        addon.Events:subscribe("bag-marks", "BAG_UPDATE_DELAYED", function()
            if inCombat() then return end
            requestPass()
        end)
        addon.Events:subscribe("bag-marks", "GOLDPILOT_PRICES_RECORDED", function()
            if inCombat() then return end
            requestPass()
        end)
        addon.Events:subscribe("bag-marks", "GOLDPILOT_SETTING_CHANGED", function(key, value)
            if key ~= "bagMarks" or inCombat() then return end
            if value then
                if auctionOpen then requestPass() end
            else
                BagMarks.clear()
            end
        end)
        addon.Events:subscribe("bag-marks", "PLAYER_REGEN_ENABLED", function()
            if auctionOpen then requestPass() end
        end)
    end,
})

return BagMarks
