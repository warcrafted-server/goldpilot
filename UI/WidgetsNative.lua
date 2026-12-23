local _, addon = ...

-- Sustituye al selector propio cuando el cliente trae el desplegable nativo. Mantiene la API que
-- usan las pestañas (SetText, GetText y SetOptions con su menú de opciones).
local Widgets = addon.Widgets
local baseSelector = Widgets.selector
local TEMPLATE = "WowStyle1DropdownTemplate"

local function inCombat()
    return InCombatLockdown and InCombatLockdown()
end

local function tryCreateFrame(kind, name, parent, template)
    if type(CreateFrame) ~= "function" then return nil end
    local ok, frame
    if template then ok, frame = pcall(CreateFrame, kind, name, parent, template)
    else ok, frame = pcall(CreateFrame, kind, name, parent) end
    if ok and frame then
        frame.goldpilotTemplate = template or nil
        return frame
    end
    return nil
end

local function createNativeSelector(parent, width)
    if type(MenuUtil) ~= "table" then return nil end
    local button = tryCreateFrame("DropdownButton", nil, parent, TEMPLATE)
    if not button or button.goldpilotTemplate ~= TEMPLATE or type(button.SetupMenu) ~= "function" then
        if button and type(button.Hide) == "function" then pcall(button.Hide, button) end
        return nil
    end
    width = tonumber(width) or 150
    if type(button.SetSize) == "function" then
        pcall(button.SetSize, button, width, 24)
    else
        if type(button.SetWidth) == "function" then pcall(button.SetWidth, button, width) end
        if type(button.SetHeight) == "function" then pcall(button.SetHeight, button, 24) end
    end
    button.width = width
    button.text = ""
    function button:SetText(value)
        value = value == nil and "" or tostring(value)
        self.text = value
        if type(self.OverrideText) == "function" then
            pcall(self.OverrideText, self, value)
        elseif type(self.SetDefaultText) == "function" then
            pcall(self.SetDefaultText, self, value)
        elseif self.Text and type(self.Text.SetText) == "function" then
            self.Text:SetText(value)
        end
        return self
    end
    function button:GetText()
        return self.text or ""
    end
    function button:Choose(value)
        if inCombat() then return end
        if type(self.onSelect) == "function" then self.onSelect(value) end
        if type(self.GenerateMenu) == "function" then pcall(self.GenerateMenu, self) end
    end
    function button:SetOptions(getOptions, isSelected, onSelect)
        self.getOptions, self.isSelected, self.onSelect = getOptions, isSelected, onSelect
        self:SetupMenu(function(_, root)
            local options = type(getOptions) == "function" and getOptions() or getOptions or {}
            for _, option in ipairs(options) do
                local value = option.value
                local label = option.label
                if label == nil then label = tostring(value == nil and "" or value) end
                root:CreateRadio(label,
                    function()
                        return type(isSelected) == "function" and isSelected(value) == true
                    end,
                    function()
                        if not inCombat() then self:Choose(value) end
                    end)
            end
        end)
        return self
    end
    return button
end

Widgets.selector = function(parent, width)
    local native = createNativeSelector(parent, width)
    if native then return native end
    return baseSelector(parent, width)
end

addon.WidgetsNative = {
    TEMPLATE = TEMPLATE,
    selector = createNativeSelector,
}
