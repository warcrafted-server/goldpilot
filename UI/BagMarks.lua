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
    local background = button and button.goldPilotMarkBg
    if background and background.Hide then background:Hide() end
end

local function showMark(button)
    local mark = marks[button]
    if not mark then
        if type(button.CreateTexture) ~= "function" then return end
        local okBg, background = pcall(button.CreateTexture, button, nil, "ARTWORK")
        if not okBg or not background then return end
        if background.SetSize then background:SetSize(16, 16)
        else
            if background.SetWidth then background:SetWidth(16) end
            if background.SetHeight then background:SetHeight(16) end
        end
        if background.SetColorTexture then background:SetColorTexture(0.06, 0.04, 0.02, 0.78) end
        local ok, texture = pcall(button.CreateTexture, button, nil, "OVERLAY")
        if not ok or not texture then
            if background.Hide then background:Hide() end
            return
        end
        mark = texture
        if mark.SetTexture then mark:SetTexture(BagMarks.MARK_TEXTURE) end
        if mark.SetSize then mark:SetSize(MARK_SIZE, MARK_SIZE)
        else
            if mark.SetWidth then mark:SetWidth(MARK_SIZE) end
            if mark.SetHeight then mark:SetHeight(MARK_SIZE) end
        end
        if mark.SetPoint then mark:SetPoint("TOPRIGHT", button, "TOPRIGHT", 0, 0) end
        if background.SetPoint then background:SetPoint("CENTER", mark, "CENTER", 0, 0) end
        marks[button] = mark
        button.goldPilotMark = mark
        button.goldPilotMarkBg = background
    end
    local background = button.goldPilotMarkBg
    if background and background.Show then background:Show() elseif background then background.hidden = false end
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
    for button, mark in pairs(marks) do
        if mark.Hide then mark:Hide() end
        local background = button.goldPilotMarkBg
        if background and background.Hide then background:Hide() end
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

local function visitButtons(frame, visit, details)
    local enumerate = frame.EnumerateValidItems
    if type(enumerate) == "function" then
        local ok, first, state, control = pcall(enumerate, frame)
        if details then
            if ok then details.enumerateTipo = type(first)
            else details.errorLlamada = tostring(first) end
        end
        if ok and type(first) == "function" then
            local firstPair = false
            local looped, loopError = pcall(function()
                for value, second, third in first, state, control do
                    if details and not firstPair then
                        firstPair = true
                        details.enumeratePar = { type(value), type(second) }
                    end
                    if type(value) == "table" then
                        if details then details.botonesEnumerate = (details.botonesEnumerate or 0) + 1 end
                        visit(value, second, third)
                    elseif type(second) == "table" then
                        if details then details.botonesEnumerate = (details.botonesEnumerate or 0) + 1 end
                        visit(second)
                    end
                end
            end)
            if details and not looped then details.errorIteracion = tostring(loopError) end
            if looped then return end
        elseif ok and type(first) == "table" then
            for _, button in ipairs(first) do
                if type(button) == "table" then
                    if details then details.botonesEnumerate = (details.botonesEnumerate or 0) + 1 end
                    visit(button)
                end
            end
            return
        end
    end
    local name = frame.name or call(frame, "GetName")
    if type(name) ~= "string" then return end
    local maxSlots = tonumber(_G.MAX_CONTAINER_ITEMS) or 40
    for slot = 1, maxSlots do
        local button = _G[name .. "Item" .. slot]
        if type(button) == "table" then
            if details then details.botonesNombre = (details.botonesNombre or 0) + 1 end
            visit(button)
        end
    end
end

local function itemKey(info, itemID)
    local key = info.hyperlink and addon.ItemKey.fromLink(info.hyperlink, addon.ItemKey.isGear(itemID)) or nil
    return key or itemID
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
    local key = itemKey(info, itemID)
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

-- Diagnóstico de la pasada de las monedas: mismos pasos que mark(), con volcado de lo que ve.
function BagMarks.debug()
    local report = { marcos = {}, worthEjemplos = {} }
    local function failure(target, key, message)
        target.errores = target.errores or {}
        target.errores[key] = message
    end
    local function readMethod(object, name)
        if type(object) ~= "table" or type(object[name]) ~= "function" then return nil, nil end
        local ok, value = pcall(object[name], object)
        if ok then return value, nil end
        return nil, tostring(value)
    end
    local function recordField(entry, key, fn)
        local ok, value = pcall(fn)
        if ok then entry[key] = value else failure(entry, key, tostring(value)) end
    end

    report.auctionOpen = auctionOpen == true
    local okCombat, fighting = pcall(inCombat)
    if okCombat then report.inCombat = fighting == true else
        report.inCombat = false
        report.errores = { inCombat = tostring(fighting) }
    end
    local function setting(key, field)
        local ok, value = pcall(function() return addon.Settings.get(key) end)
        if ok then report[field] = value else failure(report, field, tostring(value)) end
    end
    setting("openBagsOnAuction", "openBagsOnAuction")
    setting("bagMarks", "bagMarks")

    local worth = {}
    local okInventory, inventoryError = pcall(function()
        local db = GoldPilotDB or {}
        local built = addon.Inventory.build(db, addon.AuctionHouse.houseKey(), currentCharacter(), now())
        local rows = type(built) == "table" and type(built.rows) == "table" and built.rows or {}
        local rowCount = 0
        for _ in pairs(rows) do rowCount = rowCount + 1 end
        report.filas = rowCount
        local worthOK, worthValue = pcall(BagMarks.worth, rows)
        if worthOK then worth = worthValue or {} else failure(report, "worth", tostring(worthValue)) end
        local keyCount, examples = 0, 0
        for key in pairs(worth) do keyCount = keyCount + 1 end
        report.worth = keyCount
        for _, row in ipairs(rows) do
            if type(row) == "table" and row.action == "auction" and examples < 15 then
                examples = examples + 1
                local example = {}
                example.clave = row.key
                example.itemID = row.itemID
                example.action = row.action
                example.qtyAuction = row.qtyAuction
                report.worthEjemplos[examples] = example
            end
        end
    end)
    if not okInventory then failure(report, "inventario", tostring(inventoryError)) end

    local candidates = {}
    local okCandidates, candidateError = pcall(function()
        local count = tonumber(_G.NUM_CONTAINER_FRAMES) or 5
        for index = 1, count do
            local name = "ContainerFrame" .. index
            candidates[#candidates + 1] = { nombre = name, frame = _G[name] }
        end
        candidates[#candidates + 1] = { nombre = "ContainerFrameCombinedBags", frame = _G.ContainerFrameCombinedBags }
    end)
    if not okCandidates then failure(report, "marcos", tostring(candidateError)) end

    local canMark = not report.inCombat and report.bagMarks ~= false
    local function inspectButton(button, fallbackBag, fallbackSlot, apply)
        local entry = {}
        local okName, name = pcall(function()
            local value = button.name
            if type(value) ~= "string" then value = call(button, "GetName") end
            return value
        end)
        if okName then entry.nombre = name else failure(entry, "nombre", tostring(name)) end

        local bag, bagError = readMethod(button, "GetBagID")
        entry.bag = bag
        if bagError then failure(entry, "bag", bagError) end
        entry.bagReserva = fallbackBag
        local bagValue = bag
        if bagValue == nil then bagValue = fallbackBag end
        recordField(entry, "bagEfectivo", function() return tonumber(bagValue) end)

        local slot, slotError = readMethod(button, "GetID")
        entry.slot = slot
        if slotError then failure(entry, "slot", slotError) end
        entry.slotReserva = fallbackSlot
        local slotValue = slot
        if slotValue == nil then slotValue = fallbackSlot end
        recordField(entry, "slotEfectivo", function() return tonumber(slotValue) end)

        local info
        if entry.bagEfectivo and entry.slotEfectivo then
            local okCall, callOK, value = pcall(addon.Compat.call, "C_Container.GetContainerItemInfo",
                entry.bagEfectivo, entry.slotEfectivo)
            if not okCall then failure(entry, "info", tostring(callOK))
            elseif not callOK then failure(entry, "info", tostring(value))
            else info = value end
        end
        recordField(entry, "itemID", function()
            return type(info) == "table" and tonumber(info.itemID) or nil
        end)
        recordField(entry, "hyperlink", function()
            return type(info) == "table" and info.hyperlink or nil
        end)
        if entry.itemID ~= nil then
            local okKey, key = pcall(itemKey, type(info) == "table" and info or {}, entry.itemID)
            if okKey then entry.clave = key else failure(entry, "clave", tostring(key)) end
        end
        entry.enWorth = entry.clave ~= nil and worth[entry.clave] == true or false

        if apply then
            local okUpdate, updateError = pcall(updateButton, button, fallbackBag, fallbackSlot, worth)
            if not okUpdate then failure(entry, "actualizar", tostring(updateError)) end
        end
        local mark = marks[button]
        if mark == nil then mark = button.goldPilotMark end
        entry.marca = mark ~= nil
        if mark ~= nil then
            local shown, shownError = readMethod(mark, "IsShown")
            if shown == nil and shownError == nil and mark.hidden ~= nil then shown = not mark.hidden end
            entry.marcaMostrada = shown
            if shownError then failure(entry, "marcaMostrada", shownError) end
            local visible, visibleError = readMethod(mark, "IsVisible")
            if visible == nil and visibleError == nil and mark.hidden ~= nil then visible = not mark.hidden end
            entry.marcaVisible = visible
            if visibleError then failure(entry, "marcaVisible", visibleError) end
        end
        return entry
    end

    local function inspectFrame(candidate)
        local entry = { nombre = candidate.nombre, existe = type(candidate.frame) == "table" }
        report.marcos[#report.marcos + 1] = entry
        if not entry.existe then return end
        local frame = candidate.frame
        local okFrame, frameError = pcall(function()
            local shown, shownError = readMethod(frame, "IsShown")
            entry.isShown = shown
            if shownError then failure(entry, "IsShown", shownError) end
            local visible, visibleError = readMethod(frame, "IsVisible")
            entry.isVisible = visible
            if visibleError then failure(entry, "IsVisible", visibleError) end
            entry.seMuestra = frameShown(frame)
            entry.enumerateValidItems = type(frame.EnumerateValidItems) == "function"
            entry.botones = {}
            entry.botonesEnumerate = 0
            entry.botonesNombre = 0
            local apply = canMark and entry.seMuestra
            local okVisit, visitError = pcall(visitButtons, frame, function(button, bag, slot)
                local buttonEntry = inspectButton(button, bag, slot, apply)
                if buttonEntry.marca and buttonEntry.marcaMostrada == true and buttonEntry.marcaVisible ~= false then
                    entry.monedasMostradas = (entry.monedasMostradas or 0) + 1
                end
                if #entry.botones < 25 then entry.botones[#entry.botones + 1] = buttonEntry end
            end, entry)
            if not okVisit then failure(entry, "visitar", tostring(visitError)) end
            entry.botonesVisitados = (entry.botonesEnumerate or 0) + (entry.botonesNombre or 0)
        end)
        if not okFrame then failure(entry, "marco", tostring(frameError)) end
    end
    for _, candidate in ipairs(candidates) do
        local okFrame, frameError = pcall(inspectFrame, candidate)
        if not okFrame then failure(report, "marco:" .. tostring(candidate.nombre), tostring(frameError)) end
    end
    return report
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
