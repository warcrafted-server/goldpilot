local _, addon = ...
local L = addon.L

-- Ajustes, en las opciones del juego (Esc → Opciones → AddOns). Salen de Core/Settings.lua, en este orden de apartados.
addon.Coming = {
    es = { "Rutas para subir nivel", "Valor en PocketBank", "Subasta neutral completa" },
    en = { "Leveling routes", "Value in PocketBank", "Full neutral auctions" },
}

local Options = {}
addon.Options = Options
local SECTIONS = { "general", "auction", "fields", "gathering", "prices" }
local category

local function tip(definition)
    local key = definition.label .. "_TIP"
    local text = L[key]
    if text == "[" .. key .. "]" or text == L[definition.label] then return nil end
    return text
end

local function valueText(definition, value)
    if definition.format == "money" then return value == 0 and "0" or addon.Theme.money(value) end
    if definition.format == "duration" then return addon.DepositRates.label(value) end
    return value .. " %"
end

local function rateTip(choice)
    local percent = addon.DepositRates.percent(addon.DepositRates.rate(choice))
    return percent and string.format(L.SETTING_DEPOSIT_RATE, percent) or L.SETTING_DEPOSIT_RATE_NONE
end

-- Los importes van por pasos; un valor guardado que no esté entre ellos se ofrece también, para no perderlo.
local function choices(definition)
    local container = Settings.CreateControlTextContainer()
    local values, current, known = {}, addon.Settings.get(definition.key), false
    for _, value in ipairs(definition.steps or definition.choices) do
        values[#values + 1] = value
        if value == current then known = true end
    end
    if not known then
        values[#values + 1] = current
        table.sort(values)
    end
    for _, value in ipairs(values) do
        container:Add(value, valueText(definition, value), definition.format == "duration" and rateTip(value) or nil)
    end
    return container:GetData()
end

-- Los precios del programa solo existen si se ha instalado: sin él, ni su apartado.
local function marketTip()
    local house = addon.Market.house(addon.AuctionHouse.houseKey())
    return house and addon.Theme.age(math.max(0, time() - house.t)) or L.MARKET_EXPIRED
end

local function openWindow()
    if SettingsPanel and SettingsPanel:IsShown() then SettingsPanel:Close(true) end
    addon.Main:show()
end

local function register()
    local panel, layout = Settings.RegisterVerticalLayoutCategory("GoldPilot")
    local function button(...) layout:AddInitializer(CreateSettingsButtonInitializer(...)) end
    local function add(definition)
        local toggle = definition.type == "toggle"
        local setting = Settings.RegisterProxySetting(panel, "GoldPilot_" .. definition.key,
            toggle and "boolean" or "number", L[definition.label], definition.default,
            function() return addon.Settings.get(definition.key) end,
            -- El cliente llama al que guarda con (valor) o con (ajuste, valor).
            function(first, value)
                if value == nil then value = first end
                addon.Settings.set(definition.key, value)
            end)
        if toggle then
            Settings.CreateCheckbox(panel, setting, tip(definition))
        else
            Settings.CreateDropdown(panel, setting, function() return choices(definition) end, tip(definition))
        end
    end
    button(L.OPT_ABOUT, L.OPT_OPEN, function() addon.OpenWeb("GoldPilot", "goldpilot") end, nil, true)
    button(L.OPT_WINDOW, L.OPT_OPEN, openWindow, nil, true)
    for _, section in ipairs(SECTIONS) do
        if section ~= "prices" or type(_G.GoldPilotMarket) == "table" then
            if section ~= "general" then
                layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L["SETTING_" .. string.upper(section)]))
            end
            for _, definition in ipairs(addon.Settings.list(section)) do add(definition) end
            if section == "prices" then
                button(L.MARKET_PRICES_LABEL, L.MARKET_RELOAD, addon.Market.reload, marketTip(), true)
            end
        end
    end
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L.OPT_HELP))
    button(L.OPT_DIAG, L.OPT_DIAG_BUTTON, function() addon.Diag:run() end, L.OPT_DIAG_TIP, true)
    Settings.RegisterAddOnCategory(panel)
    category = panel
end

-- El juego no deja abrir sus opciones en combate.
function Options.Open()
    if InCombatLockdown() then
        addon.Log:info(L.COMBAT_BLOCKED)
        return false
    end
    Settings.OpenToCategory(category:GetID())
    return true
end

addon.Modules:register("options", { safe = true, onEnable = register })
