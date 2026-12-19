local addonName, addon = ...
_G.GoldPilot = addon
addon.name = addonName
addon.version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")) or (GetAddOnMetadata and GetAddOnMetadata(addonName, "Version")) or "desconocida"

-- Importes escritos a mano: «2g50s10c», «75s», «30c», «1o» o un número suelto en cobres.
local function parseMoney(text)
    text = string.lower(text or "")
    if string.match(text, "^%d+$") then return tonumber(text) end
    -- Todo el texto tiene que ser importes válidos: «-5g» o «2g50x» no valen.
    local total, position = 0, 1
    while true do
        local _, stop, amount, unit = string.find(text, "^%s*(%d+)%s*([gsco])", position)
        if not stop then break end
        local factor = (unit == "g" or unit == "o") and 10000 or unit == "s" and 100 or 1
        total, position = total + tonumber(amount) * factor, stop + 1
    end
    if position == 1 or string.find(text, "%S", position) then return nil end
    return total
end
addon.parseMoney = parseMoney

local function describe(definition, value)
    if definition.format == "percent" then return tostring(value) .. " %" end
    if definition.format == "duration" then
        if addon.DepositRates then return addon.DepositRates.label(value) end
        return tostring(value)
    end
    if definition.type == "number" then return addon.Theme.money(value) end
    return value == true and addon.L.SETTINGS_ON or addon.L.SETTINGS_OFF
end

local function findDefinition(key)
    local wanted = string.lower(key or "")
    for _, definition in ipairs(addon.Settings.definitions) do
        if string.lower(definition.key) == wanted then return definition end
    end
end

local function sessionValues(session)
    local ok, current = addon.Compat.call("time")
    current = ok and tonumber(current) or 0
    local active = addon.Sessions.active(session, current)
    local value = addon.Sessions.value(GoldPilotDB or {}, addon.AuctionHouse.houseKey(),
        { coin = session.coin, items = session.items }, current, addon.ItemData.auctionable)
    return math.floor(active / 60), value.total, addon.Sessions.rate(value.total, active) or 0
end

-- Órdenes que escriben en GoldPilotDB: en modo seguro no hacen nada.
local SAFE_BLOCKED = { set = true, watch = true, seguir = true, lista = true, list = true,
    session = true, sesion = true, route = true, ruta = true }

local function command(input)
    local subcommand = string.match(input or "", "^%s*(%S*)") or ""
    subcommand = string.lower(subcommand)
    if addon.safeMode and SAFE_BLOCKED[subcommand] then
        addon.Log:error("Modo seguro: la actualización de los datos guardados falló y GoldPilot no los modifica. Usa /gpilot diag.")
        return
    end
    if subcommand == "" or subcommand == "window" then
        if addon.Main then addon.Main:toggle() end
        return
    elseif subcommand == "help" then
        addon.Log:info(addon.L.HELP)
        return
    elseif subcommand == "set" then
        local key, argument = string.match(input or "", "^%s*%S+%s*(%S*)%s*(%S*)")
        if not key or key == "" then
            addon.Log:info(addon.L.SETTINGS_LIST_HEADER)
            for _, section in ipairs(addon.Settings.sections()) do
                for _, definition in ipairs(addon.Settings.list(section)) do
                    addon.Log:info(string.format(addon.L.SETTINGS_LINE, definition.key,
                        describe(definition, addon.Settings.get(definition.key)), addon.L[definition.label]))
                end
            end
            return
        end
        local definition = findDefinition(key)
        if not definition then
            addon.Log:info(string.format(addon.L.SETTINGS_UNKNOWN, key))
            return
        end
        local value
        if definition.type == "number" then
            if definition.format == "percent" then
                value = tonumber((string.gsub(argument or "", "[%%%s]", "")))
            elseif definition.format == "duration" then
                value = tonumber(argument)
            else
                value = parseMoney(argument)
            end
        else
            local text = string.lower(argument or "")
            if text == "on" or text == "true" or text == "1" then value = true
            elseif text == "off" or text == "false" or text == "0" then value = false end
        end
        if value == nil or not addon.Settings.set(definition.key, value) then
            addon.Log:info(string.format(addon.L.SETTINGS_INVALID, key))
            return
        end
        addon.Log:info(string.format(addon.L.SETTINGS_CHANGED, definition.key,
            describe(definition, addon.Settings.get(definition.key))))
        return
    elseif subcommand == "ledger" or subcommand == "libro" then
        local ok, now = addon.Compat.call("time")
        if not ok or not tonumber(now) then now = 0 end
        local summary = addon.Ledger.summary(GoldPilotDB or {}, now - 30 * 86400)
        local balance = summary.balance < 0 and "-" .. addon.Theme.money(math.abs(summary.balance)) or addon.Theme.money(summary.balance)
        addon.Log:info(string.format(addon.L.LEDGER_SUMMARY, summary.sales,
            addon.Theme.money(summary.gross), addon.Theme.money(summary.deposit), addon.Theme.money(summary.cut),
            addon.Theme.money(summary.net), summary.purchases, addon.Theme.money(summary.spent),
            summary.returns, balance))
        return
    elseif subcommand == "ganancias" or subcommand == "profit" then
        local auction = _G.AuctionHouseFrame
        if addon.ProfitUI and auction and auction:IsShown() and addon.ProfitUI:attach()
            and addon.ProfitUI.tab then
            addon.Tabs.select(addon.ProfitUI.DISPLAY_MODE)
            return
        end
        if addon.Main then
            addon.Main:show()
            if addon.Main.selectTab then addon.Main.selectTab("profit") end
        end
        return
    end
    if subcommand == "diag" then
        local action = string.match(input or "", "^%s*%S+%s*(%S*)")
        action = string.lower(action or "")
        if action == "ah" then
            addon.Diag:toggleAuction()
        elseif action == "recetas" or action == "recipes" then
            addon.Diag:recipes()
        elseif action == "ofertas" or action == "deals" then
            addon.Diag:deals()
        elseif action == "vendedor" or action == "merchant" then
            addon.Diag:merchant()
        elseif action == "fabricar" or action == "craft" then
            addon.Diag:craft()
        elseif action == "bolsas" or action == "bags" then
            addon.Diag:bags()
        else
            addon.Diag:run()
        end
        return
    end
    if subcommand == "scan" or subcommand == "escanear" then
        if addon.Scanner then addon.Scanner:command() else addon.Log:info(addon.L.SCAN_UNSUPPORTED) end
        return
    end
    if subcommand == "watch" or subcommand == "seguir" then
        local argument = string.match(input or "", "^%s*%S+%s+(.-)%s*$") or ""
        local itemID = tonumber(string.match(argument, "item:(%d+)")) or tonumber(argument)
        if not itemID then
            addon.Log:info(addon.L.WATCH_USAGE)
        elseif itemID <= 0 or itemID ~= math.floor(itemID) then
            addon.Log:info(addon.L.WATCH_USAGE)
        else
            GoldPilotDB = GoldPilotDB or {}
            GoldPilotDB.watch = GoldPilotDB.watch or {}
            local nowWatched = not GoldPilotDB.watch[itemID]
            GoldPilotDB.watch[itemID] = nowWatched or nil
            addon.Log:info(string.format(nowWatched and addon.L.WATCH_ON or addon.L.WATCH_OFF, argument))
            if addon.InventoryUI and addon.InventoryUI.refresh then addon.InventoryUI:refresh() end
        end
    elseif subcommand == "negra" or subcommand == "blacklist" then
        if addon.BlacklistUI then addon.BlacklistUI:open() end
    elseif subcommand == "lista" or subcommand == "list" then
        local rest = string.match(input or "", "^%s*%S+%s*(.-)%s*$") or ""
        local itemID = tonumber(string.match(rest, "item:(%d+)"))
        local priceText, qtyText
        if itemID then
            local tokens = {}
            for token in string.gmatch(rest, "%S+") do tokens[#tokens + 1] = token end
            priceText, qtyText = tokens[#tokens - 1], tokens[#tokens]
        else
            local id, price, qty = string.match(rest, "^(%d+)%s+(%S+)%s+(%S+)")
            itemID, priceText, qtyText = tonumber(id), price, qty
        end
        if itemID then
            local max, qty = addon.parseMoney(priceText), tonumber(qtyText)
            if not addon.Shopping.set(itemID, max, qty) then
                addon.Log:info(addon.L.SHOP_INVALID)
                return
            end
            local entry = addon.Shopping.get(itemID)
            addon.Log:info(string.format(addon.L.SHOP_SAVED, addon.Vendor.meta(itemID).name,
                addon.Theme.money(entry.max), entry.qty))
            return
        end
        local auction = _G.AuctionHouseFrame
        if addon.ShoppingUI and auction and auction:IsShown() then
            addon.ShoppingUI:attach()
            addon.Tabs.select(addon.ShoppingUI.DISPLAY_MODE)
            return
        end
        local list = addon.Shopping.list()
        if #list == 0 then
            addon.Log:info(addon.L.SHOP_EMPTY)
            return
        end
        for _, entry in ipairs(list) do
            addon.Log:info(string.format("%s: %s %s; %s %d", entry.name, addon.L.SHOP_TIP_MAX,
                addon.Theme.money(entry.max) .. addon.L.PER_UNIT, addon.L.SHOP_TIP_WANTED, entry.wanted))
        end
        return
    elseif subcommand == "version" then
        addon.Log:info(string.format(addon.L.VERSION, addon.version))
    elseif subcommand == "minimap" then
        if addon.Minimap then addon.Minimap:toggle() end
    elseif subcommand == "bags" or subcommand == "bolsas" then
        local nowOk, now = pcall(time)
        if not nowOk or not tonumber(now) then now = 0 end
        local houseKey = addon.AuctionHouse.houseKey()
        local db = GoldPilotDB or {}
        local cut = db.houses and db.houses[houseKey] and db.houses[houseKey].cut
        local bags, bound = addon.Bags:scan()
        local values = addon.Advisor.bagsValue(bags, function(itemKey)
            local value = addon.Valuation.value(db, houseKey, itemKey, now)
            return {
                vendorPrice = value.vendor and value.vendor.price,
                ahPrice = value.ref and value.ref.price,
                class = value.ref and value.ref.class,
                cut = cut,
            }
        end, bound)
        addon.Log:info(string.format(addon.L.BAGS_SUMMARY, addon.Theme.money(values.vendor),
            addon.Theme.money(values.auction), addon.Theme.money(values.best), values.withoutPrice))
    elseif subcommand == "session" or subcommand == "sesion" then
        local argument = string.lower(string.match(input or "", "^%s*%S+%s+(%S*)") or "")
        if argument == "end" or argument == "fin" then
            local had = GoldPilotCharDB and GoldPilotCharDB.session
            local ok, current = addon.Compat.call("time")
            local saved = addon.Loot:finish(ok and tonumber(current) or 0)
            if not saved then addon.Log:info(had and addon.L.SESSION_SHORT or addon.L.SESSION_NONE) end
        else
            local session = GoldPilotCharDB and GoldPilotCharDB.session
            if session then
                local minutes, total, rate = sessionValues(session)
                addon.Log:info(string.format(addon.L.SESSION_CURRENT, minutes,
                    addon.Theme.money(total), addon.Theme.money(rate)))
            else
                addon.Log:info(addon.L.SESSION_NONE)
            end
        end
    elseif subcommand == "hud" then
        if addon.SessionHUD then
            addon.SessionHUD:toggle()
            addon.Log:info(addon.SessionHUD:enabled() and addon.L.HUD_ON or addon.L.HUD_OFF)
        end
    elseif subcommand == "route" or subcommand == "ruta" then
        if not addon.RouteMap then return end
        local status = addon.RouteMap:status()
        GoldPilotDB = GoldPilotDB or {}
        GoldPilotDB.diag = GoldPilotDB.diag or {}
        local saved = {}
        for key, value in pairs(status) do
            local kind = type(value)
            if kind == "boolean" or kind == "number" or kind == "string" then saved[key] = value end
        end
        if type(status.rect) == "table" then
            saved.rect = table.concat({ tostring(status.rect[1]), tostring(status.rect[2]),
                tostring(status.rect[3]), tostring(status.rect[4]) }, ",")
        end
        GoldPilotDB.diag.route = saved
        addon.Log:info(string.format(addon.L.ROUTE_STATUS,
            tostring(status.available), tostring(status.frame), tostring(status.shown), tostring(status.level),
            tostring(status.mapID), tostring(status.planMap), tostring(status.stops), tostring(status.width),
            tostring(status.height), tostring(status.scale), tostring(status.combat), tostring(saved.rect),
            tostring(addon.RouteMap.lastError)))
    else
        addon.Log:info(addon.L.HELP)
    end
end

SLASH_GOLDPILOT1 = "/goldpilot"
SLASH_GOLDPILOT2 = "/gpilot"
SlashCmdList.GOLDPILOT = command

-- La ventana de subasta tiene sus propios marcos: las pestañas se añaden en cuanto exista,
-- aunque se cargue después que GoldPilot (al abrir la subasta por primera vez).
local AH_UI = "Blizzard_AuctionHouseUI"

addon.Events:subscribe("core", "ADDON_LOADED", function(name)
    if name == AH_UI then
        addon.Events:send("GOLDPILOT_AH_UI_LOADED")
        return
    end
    if name ~= addonName then return end
    GoldPilotDB = GoldPilotDB or {}
    GoldPilotCharDB = GoldPilotCharDB or {}
    if not addon.Migrations:run(GoldPilotDB) then addon.safeMode = true end
    addon.loaded = true
end)
addon.Events:subscribe("core", "PLAYER_LOGIN", function()
    addon.Modules:enableAll()
    local ok, loaded = addon.Compat.call("C_AddOns.IsAddOnLoaded", AH_UI)
    if not ok then ok, loaded = addon.Compat.call("IsAddOnLoaded", AH_UI) end
    if ok and loaded then addon.Events:send("GOLDPILOT_AH_UI_LOADED") end
end)
