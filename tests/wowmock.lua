local mock = { events = {}, output = {}, timers = {}, frames = {}, items = {} }
_G.GoldPilotMainFrame = nil
WorldMapFrame = nil
UISpecialFrames = {}
function CreateFrame(kind, name, parent, template)
    if template and mock.missingTemplates and mock.missingTemplates[template] then error("unknown template") end
    local frame = { kind = kind, name = name, parent = parent, template = template }
    if name then _G[name] = frame end
    mock.frames[#mock.frames + 1] = frame
    function frame:RegisterEvent(event) mock.events[event] = self end
    function frame:UnregisterEvent(event) mock.events[event] = nil end
    function frame:SetScript(script, fn) self.handler = fn; self.scripts = self.scripts or {}; self.scripts[script] = fn end
    function frame:SetSize(w, h) self.width, self.height = w, h end
    function frame:SetPoint(...) self.point = { ... }; self.points = self.points or {}; self.points[#self.points + 1] = self.point; local point = self.point; self.x, self.y = point[4], point[5] end
    function frame:ClearAllPoints() self.point, self.points = nil, {} end
    function frame:SetAllPoints() end
    function frame:SetFrameStrata(value) self.frameStrata = value end
    function frame:SetFrameLevel(value) self.level = value end
    function frame:GetFrameLevel() return self.level or 0 end
    function frame:SetMovable() end
    function frame:EnableMouse() end
    function frame:RegisterForDrag() end
    function frame:SetClampedToScreen() end
    function frame:IsShown() return not self.hidden end
    function frame:SetShown(value) if value then self.hidden = false else self.hidden = true end end
    function frame:IsVisible() return not self.hidden end
    function frame:SetAlpha(value) self.alpha = value end
    function frame:GetAlpha() return self.alpha or 1 end
    function frame:GetParent() return self.parent end
    function frame:GetScript(script) return self.scripts and self.scripts[script] end
    function frame:EnableMouseWheel() end
    function frame:RegisterForClicks(...) self.registeredClicks = { ... } end
    function frame:SetStatusBarTexture(value) self.statusBarTexture = value end
    function frame:SetStatusBarColor(r, g, b) self.statusBarColor = { r, g, b } end
    function frame:SetID(value) self.id = value end
    function frame:GetID() return self.id end
    function frame:SetWidth(w) self.width = w end
    function frame:SetHeight(h) self.height = h end
    function frame:GetHeight() return self.height or 360 end
    function frame:GetWidth() return self.width or 1 end
    function frame:SetScrollChild(child) self.scrollChild = child end
    function frame:GetVerticalScroll() return self.verticalScroll or 0 end
    function frame:SetVerticalScroll(value) self.verticalScroll = value end
    function frame:GetVerticalScrollRange() return self.verticalScrollRange or 0 end
    function frame:UpdateScrollChildRect() end
    function frame:SetText(value) self.value = value end
    function frame:SetEnabled(value) self.enabled = value end
    function frame:Enable() self.enabled = true; self.disabled = false end
    function frame:Disable() self.enabled = false; self.disabled = true end
    function frame:SetNumeric(value) self.numeric = value end
    function frame:SetAutoFocus(value) self.autoFocus = value end
    function frame:SetFocus() self.focused = true end
    function frame:ClearFocus() self.focused = false end
    function frame:GetText() return self.value end
    function frame:SetChecked(value) self.checked = value == true end
    function frame:GetChecked() return self.checked end
    function frame:SetMinMaxValues(min, max) self.minValue, self.maxValue = min, max end
    function frame:SetValueStep(value) self.valueStep = value end
    function frame:SetValue(value)
        self.value = value
        local handler = self.scripts and self.scripts.OnValueChanged
        if handler then handler(self, value) end
    end
    function frame:GetValue() return self.value end
    function frame:HasFocus() return self.focused == true end
    function frame:SetHighlightTexture(value) self.highlight = value end
    function frame:LockHighlight() self.lockedHighlight = true end
    function frame:UnlockHighlight() self.lockedHighlight = false end
    function frame:SetBackdrop(value) self.backdrop = value end
    function frame:SetBackdropColor(...) self.backdropColor = { ... } end
    function frame:SetBackdropBorderColor(...) self.backdropBorderColor = { ... } end
    function frame:StartMoving() self.moving = true end
    function frame:StopMovingOrSizing() self.moving = false end
    function frame:Hide() self.hidden = true end
    function frame:Show() self.hidden = false end
    function frame:CreateTexture()
        local texture = {}
        function texture:SetAllPoints() end
        function texture:SetTexture(value) self.texture = value end
        function texture:SetAtlas(atlas, useSize) self.atlas, self.useSize = atlas, useSize end
        function texture:IsShown() return not self.hidden end
        function texture:SetSize(w, h) self.width, self.height = w, h end
        function texture:SetWidth(value) self.width = value end
        function texture:SetHeight(value) self.height = value end
        function texture:SetPoint(...) self.point = { ... } end
        function texture:SetAllPoints() end
        function texture:SetColorTexture(...) self.color = { ... } end
        function texture:SetTexCoord(...) self.texCoord = { ... } end
        function texture:ClearAllPoints() self.point = nil end
        function texture:SetAlpha(value) self.alpha = value end
        function texture:SetBlendMode(value) self.blendMode = value end
        function texture:SetDesaturated(value) self.desaturated = value end
        function texture:SetVertexColor(...) self.vertexColor = { ... } end
        function texture:SetShown(value) self.hidden = not value end
        function texture:Show() self.hidden = false end
        function texture:Hide() self.hidden = true end
        return texture
    end
    function frame:CreateLine()
        local line = {}
        function line:SetColorTexture(...) self.color = { ... } end
        function line:SetThickness(value) self.thickness = value end
        function line:SetStartPoint(...) self.start = { ... } end
        function line:SetEndPoint(...) self.finish = { ... } end
        function line:Show() self.hidden = false end
        function line:Hide() self.hidden = true end
        return line
    end
    function frame:CreateFontString()
        local font = {}
        font.parent = self
        function font:GetParent() return self.parent end
        function font:SetFont(...) self.font = { ... } end
        function font:SetTextColor(...) self.color = { ... } end
        function font:SetText(value) self.value = value end
        function font:SetWordWrap(value) self.wordWrap = value end
        function font:SetWidth(value) self.width = value end
        function font:SetHeight(value) self.height = value end
        function font:SetSize(w, h) self.width, self.height = w, h end
        function font:SetJustifyH(value) self.justify = value end
        function font:SetJustifyV(value) self.justifyV = value end
        function font:SetFontObject(value) self.fontObject = value end
        function font:SetSpacing(value) self.spacing = value end
        function font:GetText() return self.value end
        function font:SetPoint(...) self.point = { ... } end
        function font:ClearAllPoints() self.point = nil end
        function font:SetTextColor(...) self.color = { ... } end
        function font:SetShown(value) self.hidden = not value end
        function font:Hide() self.hidden = true end
        function font:Show() self.hidden = false end
        return font
    end
    function frame:GetCenter() return self.x or 0, self.y or 0 end
    function frame:GetLeft() return self.left end
    function frame:GetTop() return self.top end
    function frame:HookScript(script, fn)
        local previous = self.scripts and self.scripts[script]
        self:SetScript(script, previous and function(...) previous(...); fn(...) end or fn)
    end
    return frame
end
UIParent = CreateFrame("Frame", "UIParent")
UISpecialFrames = {}
function print(...) mock.output[#mock.output + 1] = table.concat({ ... }, " ") end
function GetLocale() return "enUS" end
local function itemInfo(itemID)
    itemID = tonumber(itemID)
    local item = itemID and mock.items[itemID] or nil
    if not item then return nil end
    local name = item.name or ("Item " .. itemID)
    return name, "item:" .. itemID, 1, 1, 1, "class", "subclass", item.stack or 1,
        "", 123, item.sell, nil, nil, item.bind or 0
end
C_Item = {
    GetItemInfoInstant = function(itemID)
        itemID = tonumber(itemID)
        local item = itemID and mock.items[itemID] or nil
        return itemID, "class", "subclass", "", 123, item and item.class or 7, item and item.subclass or nil
    end,
    GetItemInfo = itemInfo,
    RequestLoadItemDataByID = function() end,
}
function GetItemInfo(itemID) return itemInfo(itemID) end
function GetItemInfoInstant(itemID)
    local item = mock.items[tonumber(itemID)]
    itemID = tonumber(itemID)
    return itemID, "class", "subclass", "", 123, item and item.class or 7, item and item.subclass or nil
end
function InCombatLockdown() return mock.combat == true end
function time() return 200000 end
function date(format, value) return os.date(format, value) end
function UnitName() return "Player" end
Minimap = { GetShape = function() return "ROUND" end, GetCenter = function() return 0, 0 end }
GameTooltip = { SetOwner = function() end, AddLine = function() end, AddDoubleLine = function() end,
    Show = function() end, Hide = function() end }
function GetTime() return 100 end
function IsShiftKeyDown() return false end
function hooksecurefunc(target, name, callback)
    if type(target) == "string" then target, name, callback = _G, target, name end
    local original = target[name]
    target[name] = function(...)
        local count, results = select("#", ...), { original(...) }
        callback(...)
        return unpack(results, 1, count)
    end
end
function PanelTemplates_SetNumTabs(frame, count) frame.numTabs = count end
function PanelTemplates_TabResize() end
AuctionHouseFrameDisplayMode = { Buy = { "BrowseResultsFrame" }, Sell = { "SellFrame" } }
-- La ventana de subasta no existe hasta que se abre: se crea en las pruebas que la necesitan.
function mock.auctionHouseFrame()
    local auction = CreateFrame("Frame", nil, UIParent)
    auction.Tabs = {
        CreateFrame("Button", nil, auction), CreateFrame("Button", nil, auction), CreateFrame("Button", nil, auction),
    }
    auction.tabsForDisplayMode = { [AuctionHouseFrameDisplayMode.Buy] = 1 }
    auction.BrowseResultsFrame = CreateFrame("Frame", nil, auction)
    auction.MoneyFrameBorder = CreateFrame("Frame", nil, auction)
    function auction:SetDisplayMode(mode)
        if self.displayMode == mode then return end
        self.displayMode = mode
        for _, modes in pairs(AuctionHouseFrameDisplayMode) do
            for _, key in ipairs(modes) do
                local child = self[key]
                if child then child:Hide() end
            end
        end
        for _, key in ipairs(mode) do
            local child = self[key]
            if child then child:Show() end
        end
    end
    function auction:SelectBrowseResult(result) self.selected = result end
    return auction
end
SlashCmdList = {}
C_Timer = { After = function(_, fn) mock.timers[#mock.timers + 1] = fn end }
mock.loot = {}
mock.fishing = false
mock.mapID, mock.mapX, mock.mapY = 1, 0.5, 0.5
function mock.enableLoot()
    function GetNumLootItems() return #mock.loot end
    function GetLootSlotLink(slot)
        local entry = mock.loot[slot]
        return entry and entry.link or nil
    end
    function GetLootSourceInfo(slot)
        local entry = mock.loot[slot]
        if not entry then return nil end
        local values = {}
        for _, source in ipairs(entry.sources or {}) do
            values[#values + 1] = source.guid
            values[#values + 1] = source.qty
        end
        return unpack(values)
    end
    function IsFishingLoot() return mock.fishing == true end
    C_Map = {
        GetBestMapForUnit = function() return mock.mapID end,
        GetPlayerMapPosition = function()
            local x, y = mock.mapX, mock.mapY
            if mock.mapFields then return { x = x, y = y } end
            return { GetXY = function() return x, y end }
        end,
    }
end
-- Opciones del juego: guarda cada ajuste y cada botón para usarlos desde las pruebas.
mock.settings, mock.buttons, mock.headers = {}, {}, {}
Settings = {
    RegisterVerticalLayoutCategory = function()
        return { GetID = function() return 1 end },
            { AddInitializer = function() end }
    end,
    RegisterProxySetting = function(_, name, kind, label, default, get, set)
        local setting = { name = name, kind = kind, label = label, default = default, get = get, set = set }
        mock.settings[string.gsub(name, "^GoldPilot_", "")] = setting
        return setting
    end,
    CreateCheckbox = function(_, setting, tip) setting.control, setting.tip = "checkbox", tip end,
    CreateDropdown = function(_, setting, options, tip)
        setting.control, setting.options, setting.tip = "dropdown", options, tip
    end,
    CreateControlTextContainer = function()
        local data = {}
        return {
            Add = function(_, value, label, tip) data[#data + 1] = { value = value, label = label, tip = tip } end,
            GetData = function() return data end,
        }
    end,
    RegisterAddOnCategory = function() mock.optionsRegistered = true end,
    OpenToCategory = function() mock.optionsOpen = true end,
}
function CreateSettingsButtonInitializer(label, text, click, tip)
    mock.buttons[label] = { text = text, click = click, tip = tip }
end
function CreateSettingsListSectionHeaderInitializer(text) mock.headers[#mock.headers + 1] = text end

function mock.fire(event, ...)
    if mock.events[event] then mock.events[event].handler(nil, event, ...) end
end
function mock.flushTimers()
    local timers = mock.timers; mock.timers = {}
    for _, fn in ipairs(timers) do fn() end
end
return mock
