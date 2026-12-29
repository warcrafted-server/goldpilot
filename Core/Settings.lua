local _, addon = ...

-- Cada ajuste se define una sola vez; de aquí salen las opciones del juego (UI/Options.lua), /gpilot set y sus valores por defecto.
local Settings = { definitions = {}, byKey = {}, sectionList = {}, sectionOrder = {} }
addon.Settings = Settings

local function saved()
    return GoldPilotDB and GoldPilotDB.settings
end

local function readNested(root, key)
    local current = root
    for part in string.gmatch(key, "[^%.]+") do
        if type(current) ~= "table" then return nil end
        current = current[part]
    end
    return current
end

local function writeNested(root, key, value)
    local parts = {}
    for part in string.gmatch(key, "[^%.]+") do parts[#parts + 1] = part end
    if #parts == 0 then return false end
    local current = root
    for index = 1, #parts - 1 do
        local part = parts[index]
        if type(current[part]) ~= "table" then current[part] = {} end
        current = current[part]
    end
    current[parts[#parts]] = value
    return true
end

local function minimapSettings()
    GoldPilotDB = GoldPilotDB or {}
    GoldPilotDB.settings = GoldPilotDB.settings or {}
    GoldPilotDB.settings.minimap = GoldPilotDB.settings.minimap or {}
    return GoldPilotDB.settings.minimap
end

-- Si Uniframe guarda el icono, su opción y esta son la misma. nil: no lo guarda y manda la de aquí.
local function sharedMinimap(show)
    local ask = type(_G.Uniframe) == "table" and _G.Uniframe.MinimapButton
    if type(ask) ~= "function" or not (addon.Minimap and addon.Minimap.button) then return nil end
    return ask(addon.Minimap.button, show)
end

function Settings.define(definition)
    if type(definition) ~= "table" or type(definition.key) ~= "string" or definition.key == "" then return nil end
    if definition.type ~= "toggle" and definition.type ~= "number" then return nil end
    if Settings.byKey[definition.key] then return Settings.byKey[definition.key] end
    local section = definition.section or "general"
    local entry = {
        key = definition.key,
        type = definition.type,
        default = definition.type == "number" and (tonumber(definition.default) or 0) or definition.default == true,
        min = tonumber(definition.min),
        max = tonumber(definition.max),
        steps = definition.steps,
        choices = definition.choices,
        format = definition.format, -- "money" (cobres) o "percent"
        section = section,
        label = definition.label or definition.key,
        order = tonumber(definition.order) or 0,
        get = definition.get,
        set = definition.set,
        apply = definition.apply,
        index = #Settings.definitions + 1,
    }
    Settings.definitions[#Settings.definitions + 1] = entry
    Settings.byKey[entry.key] = entry
    if not Settings.sectionList[section] then
        Settings.sectionList[section] = true
        Settings.sectionOrder[#Settings.sectionOrder + 1] = section
    end
    return entry
end

function Settings.get(key)
    local definition = Settings.byKey[key]
    if not definition then return nil end
    if definition.get then return definition.get() end
    local root = saved()
    local value = root and readNested(root, key)
    if value == nil then return definition.default end
    return value
end

function Settings.set(key, value)
    local definition = Settings.byKey[key]
    if not definition then return false, "unknown" end
    if definition.type == "toggle" and type(value) ~= "boolean" then return false, "type" end
    if definition.type == "number" then
        value = tonumber(value)
        if not value then return false, "type" end
        value = math.floor(value + 0.5)
        if definition.min and value < definition.min then value = definition.min end
        if definition.max and value > definition.max then value = definition.max end
    end
    GoldPilotDB = GoldPilotDB or {}
    GoldPilotDB.settings = GoldPilotDB.settings or {}
    if definition.set then
        definition.set(value)
    elseif not writeNested(GoldPilotDB.settings, key, value) then
        return false, "key"
    end
    if definition.apply then
        local ok, err = pcall(definition.apply, value)
        if not ok then addon.Log:error("ajuste " .. key .. ": " .. tostring(err)) end
    end
    addon.Events:send("GOLDPILOT_SETTING_CHANGED", key, value)
    return true
end

function Settings.list(section)
    local result = {}
    for _, definition in ipairs(Settings.definitions) do
        if section == nil or definition.section == section then result[#result + 1] = definition end
    end
    table.sort(result, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.index < b.index
    end)
    return result
end

function Settings.sections()
    local result = {}
    for index, section in ipairs(Settings.sectionOrder) do result[index] = section end
    return result
end

Settings.define{
    key = "minimap", type = "toggle", default = true, section = "general", label = "SETTING_MINIMAP", order = 1,
    -- Se guarda al revés por compatibilidad con el botón del minimapa.
    get = function()
        local shared = sharedMinimap()
        if shared ~= nil then return shared end
        local root = saved()
        local minimap = type(root) == "table" and root.minimap
        return not (type(minimap) == "table" and minimap.hidden == true)
    end,
    set = function(value)
        if sharedMinimap(value) ~= nil then return end
        minimapSettings().hidden = not value
        if addon.Minimap and addon.Minimap.setVisible then addon.Minimap:setVisible(value) end
    end,
}

if addon.Updates then
    addon.L.SETTING_UPDATES, addon.L.SETTING_UPDATES_TIP = addon.Updates.Option()
    Settings.define{
        key = "updates", type = "toggle", default = true, section = "general", label = "SETTING_UPDATES", order = 1.5,
        get = addon.Updates.IsEnabled, set = addon.Updates.SetEnabled,
    }
end

Settings.define{
    key = "tooltip", type = "toggle", default = true, section = "general", label = "SETTING_TOOLTIP", order = 2,
}

Settings.define{
    key = "mobLoot", type = "toggle", default = true, section = "general", label = "SETTING_MOB_LOOT", order = 2.5,
}

Settings.define{
    key = "sellAssist", type = "toggle", default = true, section = "general", label = "SETTING_SELL_ASSIST", order = 3,
    apply = function(value)
        if not value and addon.SellAssist then addon.SellAssist:hide() end
    end,
}

Settings.define{
    key = "myAuctions", type = "toggle", default = true, section = "general", label = "SETTING_MY_AUCTIONS", order = 4,
    apply = function(value)
        if not value and addon.MyAuctions then addon.MyAuctions:hide() end
        if value and addon.MyAuctions then addon.MyAuctions:start() end
    end,
}

Settings.define{
    key = "hud", type = "toggle", default = true, section = "gathering", label = "SETTING_HUD", order = 2,
    apply = function(value)
        if addon.SessionHUD and addon.SessionHUD.setEnabled then addon.SessionHUD:setEnabled(value) end
    end,
}

Settings.define{
    key = "routeWaypoint", type = "toggle", default = true, section = "gathering", label = "SETTING_WAYPOINT", order = 3,
    apply = function(value)
        if addon.RouteFollow and addon.RouteFollow.setWaypoint then addon.RouteFollow:setWaypoint(value) end
    end,
}

Settings.define{
    key = "trail", type = "toggle", default = true, section = "gathering", label = "SETTING_TRAIL", order = 4,
    apply = function()
        if addon.TrailRecorder then addon.TrailRecorder:wake() end
    end,
}

Settings.define{
    key = "tooltipFields.vendor", type = "toggle", default = true, section = "fields", label = "SETTING_FIELD_VENDOR", order = 1,
}

Settings.define{
    key = "tooltipFields.last", type = "toggle", default = true, section = "fields", label = "SETTING_FIELD_LAST", order = 2,
}

Settings.define{
    key = "tooltipFields.median", type = "toggle", default = true, section = "fields", label = "SETTING_FIELD_MEDIAN", order = 3,
}

Settings.define{
    key = "tooltipFields.advice", type = "toggle", default = true, section = "fields", label = "SETTING_FIELD_ADVICE", order = 4,
}

Settings.define{
    key = "appPrices", type = "toggle", default = true, section = "prices", label = "SETTING_APP_PRICES", order = 1,
}

Settings.define{
    key = "sniper", type = "toggle", default = true, section = "auction", label = "SETTING_SNIPER", order = 1,
}

Settings.define{
    key = "fullScan", type = "toggle", default = true, section = "auction", label = "SETTING_FULLSCAN", order = 2,
}

Settings.define{
    key = "continuous", type = "toggle", default = true, section = "auction", label = "SETTING_CONTINUOUS", order = 3,
}

-- Ganancia mínima en cobres de la compra que hace el botón; el deslizador va por estos pasos
-- porque los beneficios útiles abarcan varios órdenes de magnitud.
Settings.define{
    key = "minProfit", type = "number", default = 50, min = 1, max = 100000, format = "money",
    steps = { 1, 5, 10, 25, 50, 100, 250, 500, 1000, 2500, 5000, 10000, 25000, 50000, 100000 },
    section = "auction", label = "SETTING_MINPROFIT", order = 4,
}

-- Margen mínimo por unidad (% bajo el precio de vendedor): limita el oro arriesgado por
-- cobre ganado, que es lo que se pierde si el mercader no acepta el objeto.
Settings.define{
    key = "minMargin", type = "number", default = 10, min = 0, max = 50, format = "percent",
    steps = { 0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30, 32, 34, 36, 38, 40, 42, 44, 46, 48, 50 },
    section = "auction", label = "SETTING_MINMARGIN", order = 5,
}

Settings.define{
    key = "maxUntested", type = "number", default = 10000, min = 0, max = 1000000, format = "money",
    steps = { 0, 1000, 2500, 5000, 10000, 25000, 50000, 100000, 250000, 500000, 1000000 },
    section = "auction", label = "SETTING_MAXUNTESTED", order = 6,
}

Settings.define{
    key = "affordable", type = "toggle", default = true, section = "auction", label = "SETTING_AFFORDABLE", order = 7,
}

Settings.define{
    key = "sound", type = "toggle", default = true, section = "auction", label = "SETTING_SOUND", order = 8,
}

Settings.define{
    key = "ahMove", type = "toggle", default = true, section = "auction", label = "SETTING_AHMOVE", order = 9,
}

Settings.define{
    key = "auctionDuration", type = "number", default = 1, min = 1, max = 3, choices = { 1, 2, 3 },
    format = "duration", section = "auction", label = "SETTING_AUCTION_DURATION", order = 10,
}

Settings.define{
    key = "openBagsOnAuction", type = "toggle", default = true, section = "auction",
    label = "SETTING_OPEN_BAGS_ON_AUCTION", order = 11,
}

Settings.define{
    key = "bagMarks", type = "toggle", default = true, section = "auction", label = "SETTING_BAG_MARKS", order = 12,
}
