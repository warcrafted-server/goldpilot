local _, addon = ...

local DealsUI = { owner = "deals", cacheTime = 0, active = false }
addon.DealsUI = DealsUI

local WIDTH, ROW_HEIGHT, MAX_REQUESTS = 400, 20, 50
local ROTATION_WIDTH = 466
local GREEN, GOLD, PALE, GRAY, RED = { 0.4, 0.9, 0.4 }, { 0.9, 0.72, 0.29 }, { 0.92, 0.82, 0.55 }, { 0.65, 0.65, 0.65 }, { 1, 0.3, 0.25 }

local function call(object, method, ...)
    if not object or type(object[method]) ~= "function" then return nil end
    local ok, value = pcall(object[method], object, ...)
    if ok then return value end
end
local function shown(object) return object and call(object, "IsShown") == true end
local function inCombat() return InCombatLockdown and InCombatLockdown() end
local function api(path, ...) local ok, a = addon.Compat.call(path, ...); if ok then return a end; return nil end

local function label(parent, width, justify)
    local text = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetFont("Fonts/FRIZQT__.TTF", 10, "")
    text:SetWordWrap(false)
    if width then text:SetWidth(width) end
    if justify then text:SetJustifyH(justify) end
    return text
end

local render

-- Las columnas no admiten oro, plata y cobre a la vez: se quita la fracción que no cambia la decisión.
-- El precio se redondea hacia arriba y el resto hacia abajo, para no prometer de más.
local function money(copper, up)
    local value = tonumber(copper) or 0
    local step = value >= 1000000 and 10000 or value >= 10000 and 100 or 1
    value = (up and math.ceil(value / step) or math.floor(value / step)) * step
    return addon.Theme.money(value)
end

-- Existencias de un objeto simple en todos los personajes: la clave de las bolsas y del banco es su id.
local function ownedCount(db, itemID)
    local total = 0
    for _, char in pairs(db.chars or {}) do
        for _, inventory in ipairs({ char.bags or {}, char.bank or {} }) do
            total = total + (tonumber(inventory[itemID]) or 0)
        end
    end
    return total
end

local function createPanel(parent)
    if DealsUI.frame or not parent or inCombat() then return DealsUI.frame end
    local panel = addon.Widgets.sidePanel(parent, addon.L.DEALS_TITLE, WIDTH)
    if not panel then return nil end
    panel.age = label(panel)
    panel.age:SetTextColor(unpack(GRAY))
    panel.age:SetWidth(190)
    panel.marketAge = label(panel, 145, "RIGHT"); panel.marketAge:SetTextColor(unpack(GRAY))
    panel.marketReload = addon.Widgets.frame("Button", nil, panel, "UIPanelButtonTemplate")
    panel.marketReload:SetSize(130, 22); panel.marketReload:SetText(addon.L.MARKET_RELOAD)
    panel.marketReload:SetScript("OnClick", function() addon.Market.reload() end)
    panel.viewDeals = addon.Widgets.frame("Button", nil, panel, "UIPanelButtonTemplate")
    panel.viewList = addon.Widgets.frame("Button", nil, panel, "UIPanelButtonTemplate")
    panel.viewDeals:SetSize(92, 22); panel.viewList:SetSize(92, 22)
    panel.viewDeals:SetText(addon.L.DEALS_VIEW_DEALS); panel.viewList:SetText(addon.L.DEALS_VIEW_LIST)
    panel.viewDeals:SetScript("OnClick", function() GoldPilotCharDB = GoldPilotCharDB or {}; GoldPilotCharDB.dealsView = "deals"; render() end)
    panel.viewList:SetScript("OnClick", function() GoldPilotCharDB = GoldPilotCharDB or {}; GoldPilotCharDB.dealsView = "list"; render() end)
    panel.checkbox = addon.Widgets.smallCheckbox(panel, addon.L.DEALS_SMALL, addon.Settings.get("dealsSmall"), function(value)
        addon.Settings.set("dealsSmall", value)
    end)
    panel.affordableCheckbox = addon.Widgets.smallCheckbox(panel, addon.L.DEALS_AFFORDABLE, addon.Settings.get("dealsAffordable"), function(value)
        addon.Settings.set("dealsAffordable", value)
    end)
    panel.live = label(panel, WIDTH - 16)
    panel.live:SetWordWrap(true)
    panel.sections = {}
    for _, kind in ipairs({ "resale", "vendor" }) do
        local section = { kind = kind, rows = {} }
        section.title = label(panel)
        section.title:SetTextColor(unpack(GOLD))
        section.columns = { label(panel, 74, "RIGHT"), label(panel, 74, "RIGHT"), label(panel, 78, "RIGHT") }
        section.rotationColumn = label(panel, 62, "RIGHT")
        section.empty = label(panel)
        section.empty:SetTextColor(unpack(GRAY))
        for i = 1, 6 do
            local row = { name = label(panel, 150, "LEFT"), price = label(panel, 74, "RIGHT"), max = label(panel, 74, "RIGHT"), profit = label(panel, 78, "RIGHT"), rotation = label(panel, 62, "RIGHT") }
            row.button = addon.Widgets.frame("Button", nil, panel)
            row.button:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
            section.rows[i] = row
        end
        panel.sections[kind] = section
    end
    panel.stale = label(panel)
    panel.stale:SetTextColor(unpack(GRAY))
    panel.hint = label(panel, WIDTH - 16)
    panel.hint:SetWordWrap(true)
    panel.hint:SetTextColor(unpack(GRAY))
    panel.appLegend = label(panel, WIDTH - 16)
    panel.appLegend:SetWordWrap(true); panel.appLegend:SetTextColor(unpack(GRAY))
    panel.liveLegend = label(panel, WIDTH - 16)
    panel.liveLegend:SetWordWrap(true); panel.liveLegend:SetTextColor(unpack(GRAY))
    panel.rotationLine = label(panel, ROTATION_WIDTH - 16, "LEFT")
    panel.capLine = label(panel, WIDTH - 16, "LEFT"); panel.capLine:SetTextColor(unpack(GRAY))
    panel.itemActivityLine = label(panel, WIDTH - 16, "LEFT"); panel.itemActivityLine:SetTextColor(unpack(GRAY))
    panel.itemMarketLine = label(panel, WIDTH - 16, "LEFT"); panel.itemMarketLine:SetTextColor(unpack(GRAY))
    panel.shoppingRows = {}
    panel:Hide(); DealsUI.frame = panel
    return panel
end

local function buyVisible(auction)
    if not shown(auction) or shown(auction.AuctionsFrame) or shown(auction.CommoditiesSellFrame) or shown(auction.ItemSellFrame) then return false end
    return shown(auction.BrowseResultsFrame) or shown(auction.CommoditiesBuyFrame) or shown(auction.ItemBuyFrame)
end

-- Pedir el precio de vendedor de un objeto sin cargar lanza una consulta al servidor: con miles a la vez
-- puede cortar la conexión, así que se piden pocos en cada cálculo.
local NO_BUDGET = { left = 0 }

-- La comprobación de caché se resuelve una vez por cálculo: con miles de ids, preguntarla con Compat en cada uno es lento.
local function cacheCheck()
    local item = type(_G.C_Item) == "table" and _G.C_Item or nil
    local isCached = item and item.IsItemDataCachedByID
    return type(isCached) == "function" and isCached or false
end

local function vendorPrice(id, budget, isCached)
    local db = GoldPilotDB
    local stored = type(db) == "table" and type(db.vendorPrices) == "table" and tonumber(db.vendorPrices[id])
    if stored then return stored end
    if isCached == nil then isCached = cacheCheck() end
    if isCached and not isCached(id) then
        if budget.left > 0 then
            budget.left = budget.left - 1
            addon.Compat.call("C_Item.RequestLoadItemDataByID", id)
        end
        return nil
    end
    local vendor = addon.Valuation.vendor(id)
    if vendor then return vendor.price end
    -- Datos cargados sin precio de vendedor: el objeto no se vende y no se vuelve a pedir.
    if isCached then return 0 end
    local ok, name = addon.Compat.call("C_Item.GetItemInfo", id)
    if not ok then ok, name = addon.Compat.call("GetItemInfo", id) end
    if ok and name then return 0 end
end

local function vendorMinProfit()
    return addon.Settings.get("dealsSmall") and 1 or addon.Deals.defaults.vendorMinProfit
end

local function marketCandidates(marketHouse, houseKey, minProfit)
    local cache = DealsUI.marketCandidates
    if cache and cache.houseKey == houseKey and cache.t == marketHouse.t and cache.items == marketHouse.items
        and cache.minProfit == minProfit then
        return cache
    end
    local list, rows, pending = {}, {}, {}
    for key in pairs(marketHouse.items or {}) do
        -- Las variantes de equipo no se pueden abrir por su id: solo entran objetos simples.
        local value = type(key) == "number" and addon.Market.get(houseKey, key)
        if value and tonumber(value.min) then
            local itemID = tonumber(key) or key
            pending[#pending + 1] = itemID
            if (tonumber(value.d7) or 0) > 0 and (tonumber(value.qty) or 0) >= addon.Deals.defaults.minQty
                and tonumber(value.min) <= tonumber(value.d7) * addon.Deals.defaults.discount then
                local row = { itemID = itemID, min = value.min, p50 = value.p50, qty = value.qty,
                    d7 = value.d7, t = marketHouse.t, source = "app" }
                list[#list + 1] = row
                rows[itemID] = row
            end
        end
    end
    cache = { houseKey = houseKey, t = marketHouse.t, items = marketHouse.items, list = list,
        rows = rows, pending = pending, requested = {}, vendor = {}, minProfit = minProfit }
    DealsUI.marketCandidates = cache
    return cache
end

-- Los precios de vendedor se descubren poco a poco: los que aún no se conocen quedan para el siguiente cálculo.
-- Se recorren todos los pendientes porque los que ya están guardados o en caché no cuestan peticiones.
local function resolveVendorCandidates(cache, budget, isCached)
    local minProfit = cache.minProfit
    local kept = {}
    for _, id in ipairs(cache.pending) do
        local vendor
        if cache.requested[id] then
            vendor = vendorPrice(id, NO_BUDGET, isCached)
        elseif isCached or budget.left > 0 then
            -- Sin comprobación de caché solo se mira lo pedido: saber si hay datos exige pedirlos.
            local left = budget.left
            vendor = vendorPrice(id, budget, isCached)
            if budget.left < left then cache.requested[id] = true end
        end
        if vendor == nil then
            kept[#kept + 1] = id
        else
            local row = cache.rows[id]
            if row then row.vendor = vendor end
            local value = addon.Market.get(cache.houseKey, id)
            if value and tonumber(value.min) and tonumber(value.min) <= vendor - minProfit and not row then
                cache.vendor[#cache.vendor + 1] = { itemID = id, min = value.min, p50 = value.p50,
                    qty = value.qty, d7 = value.d7, t = cache.t, source = "app", vendor = vendor }
            end
        end
    end
    cache.pending = kept
end

local function compute(now)
    local db, houseKey = GoldPilotDB or {}, addon.AuctionHouse.houseKey()
    local house = db.prices and db.prices[houseKey] or {}
    local items, latest, fresh, own = {}, nil, false, {}
    local budget, isCached = { left = MAX_REQUESTS }, cacheCheck()
    for key in pairs(house) do
        if type(key) == "number" then
            local price = addon.Prices.get(db, houseKey, key)
            if price and price.t and now - price.t <= addon.Deals.defaults.maxAge then
                fresh = true
                latest = math.max(latest or 0, price.t)
                local history = addon.Prices.history(db, houseKey, key)
                items[#items + 1] = { itemID = key, min = price.min, p50 = price.p50, qty = price.qty,
                    t = price.t, history = history.daily, vendor = vendorPrice(key, budget, isCached) }
                own[key] = true
            end
        end
    end
    local marketHouse = addon.Settings.get("appPrices") ~= false and addon.Market.house(houseKey) or nil
    if marketHouse and marketHouse.t and now - marketHouse.t <= 7200 then
        local cache = marketCandidates(marketHouse, houseKey, vendorMinProfit())
        resolveVendorCandidates(cache, budget, isCached)
        for _, item in ipairs(cache.list) do
            if not own[item.itemID] then items[#items + 1] = item end
        end
        for _, item in ipairs(cache.vendor) do
            if not own[item.itemID] then items[#items + 1] = item end
        end
    end
    local moneyOK, money = addon.Compat.call("GetMoney")
    if addon.Settings.get("dealsAffordable") and moneyOK and tonumber(money) then
        local affordable = {}
        for _, item in ipairs(items) do
            if item.min <= tonumber(money) then affordable[#affordable + 1] = item end
        end
        items = affordable
    end
    for _, item in ipairs(items) do if item.source == "app" then fresh = true; break end end
    return addon.Deals.find(items, { now = now, small = addon.Settings.get("dealsSmall"), limit = 15 }), latest, fresh
end

local function itemName(id)
    local ok, key = addon.Compat.call("C_AuctionHouse.MakeItemKey", id)
    if not ok or not key then return nil, nil end
    local info = api("C_AuctionHouse.GetItemKeyInfo", key)
    if type(info) == "table" and type(info.itemName) == "string" then return info.itemName, key end
    addon.Compat.call("C_Item.RequestLoadItemDataByID", id)
    return nil, key
end
DealsUI.itemName = itemName

local OPEN_OWNER, OPEN_RETRIES = "deals-open", 12

-- SelectBrowseResult solo enseña la ficha del objeto: los precios hay que pedirlos aparte.
local function requestPrices(key, attempt)
    local ok, ready = addon.Compat.call("C_AuctionHouse.IsThrottledMessageSystemReady")
    if ok and ready == false and attempt < OPEN_RETRIES then
        addon.Timer.after(0.25, function() requestPrices(key, attempt + 1) end, OPEN_OWNER)
        return
    end
    addon.Compat.call("C_AuctionHouse.SendSearchQuery", key, {}, false)
end

local function searchByName(auction, name)
    local bar = auction.SearchBar
    if not (name and bar and bar.SearchBox and type(bar.SearchBox.SetText) == "function") then return end
    pcall(bar.SearchBox.SetText, bar.SearchBox, name)
    local button = bar.SearchButton
    if not (button and type(button.Click) == "function" and pcall(button.Click, button)) then
        addon.Log:info(addon.L.DEALS_SEARCH)
    end
end

local function openItem(row, attempt)
    if inCombat() then return end
    local auction = _G and _G.AuctionHouseFrame
    if not shown(auction) then return end
    local name, key = itemName(row.itemID)
    -- Sin los datos del objeto cargados no se puede abrir ni buscar: se espera a que lleguen.
    if not name then
        if attempt < OPEN_RETRIES then
            addon.Timer.after(0.25, function() openItem(row, attempt + 1) end, OPEN_OWNER)
        end
        return
    end
    DealsUI.opened = { deal = row, key = key, itemID = row.itemID, wasVisible = false }
    DealsUI.activeItem = row.itemID
    if type(auction.SelectBrowseResult) == "function"
        and pcall(auction.SelectBrowseResult, auction, { itemKey = key }) then
        requestPrices(key, 0)
    else
        searchByName(auction, name)
    end
end

local function setPoint(widget, x, y)
    widget:ClearAllPoints()
    widget:SetPoint("TOPLEFT", DealsUI.frame, "TOPLEFT", x, y)
end

render = function()
    if inCombat() then return end
    local auction = _G and _G.AuctionHouseFrame
    local panel = createPanel(auction)
    local opened = DealsUI.opened
    local buysVisible = shown(auction and auction.CommoditiesBuyFrame) or shown(auction and auction.ItemBuyFrame)
    if opened and buysVisible then opened.wasVisible = true end
    if opened and opened.wasVisible and not buysVisible then DealsUI.opened, DealsUI.live, opened = nil, nil, nil end
    if not panel or not buyVisible(auction) or addon.Settings.get("deals") == false then
        if DealsUI.frame then DealsUI.frame:Hide() end
        DealsUI.active = false
        return
    end
    local rows = DealsUI.results or { resale = {}, vendor = {} }
    local now = time()
    GoldPilotCharDB = GoldPilotCharDB or {}
    if GoldPilotCharDB.dealsView ~= "list" and GoldPilotCharDB.dealsView ~= "deals" then GoldPilotCharDB.dealsView = "deals" end
    local view = GoldPilotCharDB.dealsView
    local houseKey = addon.AuctionHouse.houseKey()
    local rotationAvailable = addon.Settings.get("appPrices") ~= false and addon.Market.house(houseKey) ~= nil
    local appHouse = addon.Market.house(houseKey)
    panel:SetWidth(rotationAvailable and ROTATION_WIDTH or WIDTH)
    panel.age:SetText(DealsUI.latest and string.format(addon.L.DEALS_AGE, addon.Theme.age(math.max(0, now - DealsUI.latest))) or "")
    panel.age:ClearAllPoints(); panel.age:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -panel.contentTop); panel.age:Show()
    panel.marketAge:Hide(); panel.marketReload:Hide()
    if rotationAvailable then
        local marketAge = addon.Market.age(houseKey, now)
        if marketAge then
            panel.marketAge:ClearAllPoints(); panel.marketAge:SetPoint("TOPRIGHT", panel, "TOPLEFT", ROTATION_WIDTH - 8, -panel.contentTop)
            panel.marketAge:SetText(string.format(addon.L.DEALS_MARKET_AGE, addon.Theme.age(marketAge))); panel.marketAge:Show()
            panel.marketReload:ClearAllPoints(); panel.marketReload:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -(panel.contentTop + 18)); panel.marketReload:Show()
        end
    end
    local y = panel.contentTop + 18
    panel.viewDeals:ClearAllPoints(); panel.viewDeals:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -y)
    panel.viewList:ClearAllPoints(); panel.viewList:SetPoint("TOPLEFT", panel.viewDeals, "TOPRIGHT", 4, 0)
    -- La vista activa queda resaltada como un botón pulsado.
    for name, button in pairs({ deals = panel.viewDeals, list = panel.viewList }) do
        local method = view == name and button.LockHighlight or button.UnlockHighlight
        if method then method(button) end
    end
    panel.viewDeals:Show(); panel.viewList:Show(); y = y + 26
    if view == "list" then
        panel.checkbox:Hide(); panel.checkbox.label:Hide(); panel.affordableCheckbox:Hide(); panel.affordableCheckbox.label:Hide()
    else
        panel.checkbox:ClearAllPoints(); panel.checkbox:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -y)
        if panel.checkbox.SetChecked then panel.checkbox:SetChecked(addon.Settings.get("dealsSmall")) end
        panel.checkbox:Show(); panel.checkbox.label:Show()
        y = y + 22
        panel.affordableCheckbox:ClearAllPoints(); panel.affordableCheckbox:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, -y)
        if panel.affordableCheckbox.SetChecked then panel.affordableCheckbox:SetChecked(addon.Settings.get("dealsAffordable")) end
        panel.affordableCheckbox:Show(); panel.affordableCheckbox.label:Show()
        y = y + 28
    end
    if DealsUI.live then
        panel.live:ClearAllPoints(); panel.live:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -y)
        panel.live:SetText(DealsUI.live.text); panel.live:SetTextColor(unpack(DealsUI.live.color)); panel.live:Show()
        y = y + (DealsUI.live.height or 32)
    else panel.live:Hide() end
    if view == "list" then
        for _, section in pairs(panel.sections) do
            section.title:Hide(); for _, col in ipairs(section.columns) do col:Hide() end
            section.empty:Hide(); section.rotationColumn:Hide(); for _, row in ipairs(section.rows) do row.name:Hide(); row.price:Hide(); row.max:Hide(); row.profit:Hide(); row.rotation:Hide(); row.button:Hide() end
        end
        panel.stale:Hide(); panel.hint:Hide(); panel.appLegend:Hide(); panel.liveLegend:Hide()
        y = addon.ShoppingView.render(panel, y, openItem)
        addon.LiveCheck.watch(panel.shopping and panel.shopping.liveIDs or {})
    else
        addon.ShoppingView.hide(panel)
    end
    if view ~= "list" and not DealsUI.fresh then
        addon.LiveCheck.watch({})
        for _, section in pairs(panel.sections) do
            section.title:Hide(); for _, col in ipairs(section.columns) do col:Hide() end
            section.empty:Hide(); section.rotationColumn:Hide(); for _, row in ipairs(section.rows) do row.name:Hide(); row.price:Hide(); row.max:Hide(); row.profit:Hide(); row.rotation:Hide(); row.button:Hide() end
        end
        panel.stale:ClearAllPoints(); panel.stale:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -y)
        panel.stale:SetText(addon.L.DEALS_STALE); panel.stale:Show(); y = y + 24
        panel.hint:Hide(); panel.appLegend:Hide(); panel.liveLegend:Hide()
    elseif view ~= "list" then
        panel.stale:Hide()
        local visibleIDs, unchecked = {}, false
        local visibleLists = {}
        for _, kind in ipairs({ "resale", "vendor" }) do
            local list = {}
            for _, original in ipairs(rows[kind] or {}) do
                local deal = {}
                for key, value in pairs(original) do deal[key] = value end
                local live = addon.LiveCheck.get(deal.itemID, now)
                local check = live and live.min and addon.Deals.check(deal, live.min, live.next)
                if not (live and (live.gone or (check and not check.good))) then
                    if check and check.good then deal.min, deal.profit, deal.live = live.min, check.gain, true
                    end
                    -- El vendedor compra sin límite; en reventa se topa con lo que se vende en unos días.
                    local cap
                    if kind == "resale" then
                        local market = addon.Market.get(houseKey, deal.itemID)
                        if market and market.t and now - market.t <= addon.Valuation.maxAge then
                            cap = addon.Deals.buyCap(market.rate, market.cover, ownedCount(GoldPilotDB or {}, deal.itemID))
                        end
                    end
                    if cap ~= 0 then
                        if cap then deal.cap = cap end
                        list[#list + 1] = deal
                    end
                end
            end
            for index = #list, 7, -1 do table.remove(list, index) end
            for _, deal in ipairs(list) do
                if not deal.live then unchecked = true end
                visibleIDs[#visibleIDs + 1] = deal.itemID
            end
            visibleLists[kind] = list
        end
        for _, kind in ipairs({ "resale", "vendor" }) do
            local section, list = panel.sections[kind], visibleLists[kind]
            section.title:SetText(kind == "resale" and addon.L.DEALS_SECTION_RESALE or addon.L.DEALS_SECTION_VENDOR)
            section.title:ClearAllPoints(); section.title:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -y); section.title:Show(); y = y + 16
            for index, key in ipairs({ "price", "max", "profit" }) do
                section.columns[index]:SetText(index == 1 and addon.L.DEALS_COL_PRICE or index == 2 and addon.L.DEALS_COL_MAX or addon.L.DEALS_COL_PROFIT)
                section.columns[index]:ClearAllPoints(); section.columns[index]:SetPoint("TOPRIGHT", panel, "TOPLEFT", ({ 238, 312, 392 })[index], -y)
                section.columns[index]:SetTextColor(unpack(GRAY)); section.columns[index]:Show()
            end
            section.rotationColumn:ClearAllPoints()
            if rotationAvailable then
                section.rotationColumn:SetText(addon.L.DEALS_COL_ROTATION)
                section.rotationColumn:SetPoint("TOPRIGHT", panel, "TOPLEFT", 458, -y)
                section.rotationColumn:SetTextColor(unpack(GRAY)); section.rotationColumn:Show()
            else section.rotationColumn:Hide() end
            y = y + 16
            if #list == 0 then
                section.empty:ClearAllPoints(); section.empty:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -y)
                section.empty:SetText(addon.L.DEALS_NONE); section.empty:Show(); y = y + ROW_HEIGHT
                for _, row in ipairs(section.rows) do row.name:Hide(); row.price:Hide(); row.max:Hide(); row.profit:Hide(); row.rotation:Hide(); row.button:Hide() end
            else
                section.empty:Hide()
                for i, widgets in ipairs(section.rows) do
                    local deal = list[i]
                    if deal then
                        local name = itemName(deal.itemID)
                        local rowY = -y
                        local color = deal.live and nil or GRAY
                        setPoint(widgets.name, 8, rowY); widgets.name:SetText(addon.Widgets.truncate(name or "...", 22)); widgets.name:SetTextColor(unpack(color or (deal.source == "app" and { 0.55, 0.75, 1 } or PALE))); widgets.name:Show()
                        setPoint(widgets.price, 160, rowY); widgets.price:SetText(money(deal.min, true)); widgets.price:SetTextColor(unpack(color or PALE)); widgets.price:Show()
                        setPoint(widgets.max, 238, rowY); widgets.max:SetText(money(deal.maxPay)); widgets.max:SetTextColor(unpack(color or PALE)); widgets.max:Show()
                        setPoint(widgets.profit, 316, rowY); widgets.profit:SetText(money(deal.profit)); widgets.profit:SetTextColor(unpack(color or (kind == "resale" and GREEN or GOLD))); widgets.profit:Show()
                        if rotationAvailable then
                            local market = addon.Market.get(houseKey, deal.itemID)
                            local state = market and market.t and now - market.t <= addon.Valuation.maxAge
                                and addon.Deals.rotation(market.rate, market.cover) or "unknown"
                            local texts = { high = addon.L.DEALS_ROTATION_HIGH, medium = addon.L.DEALS_ROTATION_MEDIUM,
                                low = addon.L.DEALS_ROTATION_LOW, none = addon.L.DEALS_ROTATION_NONE, unknown = addon.L.DEALS_ROTATION_UNKNOWN }
                            local colors = { high = GREEN, medium = GOLD, low = RED, none = RED, unknown = GRAY }
                            local text = kind == "resale" and deal.cap and string.format(addon.L.DEALS_CAP, deal.cap) or texts[state]
                            widgets.rotation:ClearAllPoints(); setPoint(widgets.rotation, 396, rowY)
                            widgets.rotation:SetText(text); widgets.rotation:SetTextColor(unpack(deal.live and colors[state] or GRAY)); widgets.rotation:Show()
                        else widgets.rotation:Hide() end
                        widgets.button:ClearAllPoints(); widgets.button:SetPoint("TOPLEFT", panel, "TOPLEFT", 4, rowY + 2); widgets.button:SetSize(panel:GetWidth() - 8, ROW_HEIGHT)
                        widgets.button:SetScript("OnClick", function() addon.Timer.cancelAll(OPEN_OWNER); DealsUI.opened, DealsUI.live = nil, nil; openItem(deal, 0) end); widgets.button:Show()
                        y = y + ROW_HEIGHT
                    else widgets.name:Hide(); widgets.price:Hide(); widgets.max:Hide(); widgets.profit:Hide(); widgets.rotation:Hide(); widgets.button:Hide() end
                end
            end
            y = y + 4
        end
        panel.hint:ClearAllPoints(); panel.hint:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -y)
        -- Con un objeto abierto el recuadro ya es alto: la nota deja sitio al formulario de la lista.
        if DealsUI.activeItem then panel.hint:Hide(); panel.appLegend:Hide(); panel.liveLegend:Hide()
        else
            panel.hint:SetText(addon.L.DEALS_HINT); panel.hint:Show(); y = y + 32
            if unchecked then
                panel.liveLegend:ClearAllPoints(); panel.liveLegend:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -y)
                panel.liveLegend:SetText(addon.L.DEALS_UNCHECKED); panel.liveLegend:Show(); y = y + 28
            else panel.liveLegend:Hide() end
            local hasApp = false
            for _, kind in ipairs({ "resale", "vendor" }) do
                for _, deal in ipairs(rows[kind] or {}) do if deal.source == "app" then hasApp = true end end
            end
            if hasApp and appHouse and appHouse.t then
                panel.appLegend:ClearAllPoints(); panel.appLegend:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -y)
                panel.appLegend:SetText(string.format(addon.L.DEALS_APP_LEGEND, addon.Theme.age(now - appHouse.t)))
                panel.appLegend:Show(); y = y + 28
            else panel.appLegend:Hide() end
        end
        addon.LiveCheck.watch(visibleIDs)
    end
    local active = DealsUI.activeItem
    if not active or not rotationAvailable then panel.rotationLine:Hide(); panel.capLine:Hide() end
    if not active then panel.itemActivityLine:Hide(); panel.itemMarketLine:Hide(); panel.capLine:Hide() end
    if active then
        local name = itemName(active)
        local entry = addon.Shopping.get(GoldPilotDB or {}, active)
        local valuation = addon.Valuation.value(GoldPilotDB or {}, addon.AuctionHouse.houseKey(), active, now)
        local initial = entry and entry.max or (valuation.ref and valuation.ref.price)
            or (DealsUI.activePriceItem == active and DealsUI.currentPrice) or 0
        local editor = panel.editor or { boxes = {} }; panel.editor = editor
        if editor.itemID ~= active then editor.itemID = active; editor.dirty = false end
        local title = editor.title or label(panel, WIDTH - 16, "LEFT"); editor.title = title
        title:ClearAllPoints(); title:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -y); title:SetText(name or ("#" .. active)); title:Show(); y = y + 18
        if rotationAvailable then
            local market = addon.Market.get(houseKey, active)
            local cover = market and market.cover or 0
            local line
            if not market or not market.t or now - market.t > addon.Valuation.maxAge or addon.Deals.rotation(market.rate, market.cover) == "unknown" then
                line = string.format(addon.L.DEALS_ROTATION_LINE_UNKNOWN, cover)
            elseif market.rate == 0 then
                line = string.format(addon.L.DEALS_ROTATION_LINE_NONE, cover)
            else
                local rate = market.rate >= 10 and string.format("%.0f", market.rate) or string.format("%.1f", market.rate)
                line = string.format(addon.L.DEALS_ROTATION_LINE_RATE, rate, cover)
            end
            panel.rotationLine:ClearAllPoints(); panel.rotationLine:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -y)
            panel.rotationLine:SetText(line); panel.rotationLine:Show(); y = y + 14
        end
        local cap, capRate, capOwned
        if rotationAvailable then
            local isResale = false
            for _, deal in ipairs((DealsUI.results or {}).resale or {}) do
                if deal.itemID == active then isResale = true; break end
            end
            local market = addon.Market.get(houseKey, active)
            if isResale and market and market.t and now - market.t <= addon.Valuation.maxAge then
                capOwned = ownedCount(GoldPilotDB or {}, active)
                cap = addon.Deals.buyCap(market.rate, market.cover, capOwned)
                if cap == 0 then cap = nil else capRate = market.rate end
            end
        end
        if cap then
            local rate = capRate >= 10 and string.format("%.0f", capRate) or string.format("%.1f", capRate)
            panel.capLine:ClearAllPoints(); panel.capLine:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -y)
            panel.capLine:SetText(string.format(addon.L.DEALS_CAP_LINE, cap, rate, capOwned))
            panel.capLine:Show(); y = y + 14
        else panel.capLine:Hide() end
        local db = GoldPilotDB or {}
        local activity = addon.Ledger.itemActivity(db, active, name, now - 30 * 86400)
        if activity.sold + activity.returned > 0 then
            panel.itemActivityLine:ClearAllPoints(); panel.itemActivityLine:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -y)
            panel.itemActivityLine:SetText(string.format(addon.L.DEALS_ITEM_ACTIVITY, activity.sold, activity.returned))
            panel.itemActivityLine:Show(); y = y + 14
        else panel.itemActivityLine:Hide() end
        local observed = addon.Prices.get(db, houseKey, active)
        if observed and (tonumber(observed.qty) or 0) > 0 then
            panel.itemMarketLine:ClearAllPoints(); panel.itemMarketLine:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -y)
            panel.itemMarketLine:SetText(string.format(addon.L.DEALS_ITEM_MARKET, observed.qty,
                addon.Theme.age(math.max(0, now - (tonumber(observed.t) or now)))))
            panel.itemMarketLine:Show(); y = y + 14
        else panel.itemMarketLine:Hide() end
        local fields = { { key = "gold", divisor = 10000, cap = 999999, label = addon.L.SHOP_G },
            { key = "silver", divisor = 100, cap = 99, label = addon.L.SHOP_S }, { key = "copper", divisor = 1, cap = 99, label = addon.L.SHOP_C } }
        editor.filling = true
        for i, field in ipairs(fields) do
            local box = editor.boxes[i]
            if not box then
                box = addon.Widgets.frame("EditBox", nil, panel, "InputBoxTemplate")
                box:SetSize(48, 20); box:SetNumeric(true); box:SetAutoFocus(false)
                box:SetScript("OnTextChanged", function(_, userInput) if userInput ~= false and not editor.filling then editor.dirty = true end end)
                box:SetScript("OnEnterPressed", function() DealsUI:saveEditor() end)
                box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
                editor.boxes[i] = box
            end
            local caption = editor.labels and editor.labels[i]
            if not caption then editor.labels = editor.labels or {}; caption = label(panel, 12); editor.labels[i] = caption end
            caption:ClearAllPoints(); caption:SetPoint("TOPLEFT", panel, "TOPLEFT", 10 + (i - 1) * 80, -y - 5); caption:SetText(field.label); caption:Show()
            box:ClearAllPoints(); box:SetPoint("TOPLEFT", panel, "TOPLEFT", 30 + (i - 1) * 80, -y)
            if not editor.dirty then
                local amount = math.floor(initial or 0)
                local value = i == 1 and math.floor(amount / 10000) or i == 2 and math.floor(amount / 100) % 100 or amount % 100
                box:SetText(tostring(math.min(value, field.cap)))
            end
            box:Show()
        end
        editor.filling = false
        y = y + 24
        local action = editor.action or addon.Widgets.frame("Button", nil, panel, "UIPanelButtonTemplate"); editor.action = action
        action:SetSize(150, 22); action:ClearAllPoints(); action:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -y)
        action:SetText(entry and addon.L.SHOP_UPDATE or addon.L.SHOP_ADD)
        action:SetScript("OnClick", function() DealsUI:saveEditor() end); action:Show()
        if entry then
            local remove = editor.remove or addon.Widgets.frame("Button", nil, panel, "UIPanelButtonTemplate"); editor.remove = remove
            remove:SetSize(90, 22); remove:ClearAllPoints(); remove:SetPoint("LEFT", action, "RIGHT", 6, 0)
            remove:SetText(addon.L.SHOP_REMOVE); remove:SetScript("OnClick", function()
                addon.Shopping.remove(GoldPilotDB, active); editor.dirty = false; DealsUI:refresh()
            end); remove:Show()
        elseif editor.remove then editor.remove:Hide() end
        y = y + 26
    elseif panel.editor then
        if panel.editor.title then panel.editor.title:Hide() end
        for _, box in ipairs(panel.editor.boxes) do box:Hide() end
        for _, caption in ipairs(panel.editor.labels or {}) do caption:Hide() end
        if panel.editor.action then panel.editor.action:Hide() end
        if panel.editor.remove then panel.editor.remove:Hide() end
    end
    panel:SetHeight(y + 8)
    panel:ClearAllPoints(); panel:SetPoint("TOPLEFT", auction, "TOPRIGHT", 4, -30); panel:Show()
    DealsUI.active = true
end

function DealsUI:saveEditor()
    local editor = self.frame and self.frame.editor
    if not editor or not editor.itemID then return false end
    local gold, silver, copper = tonumber(editor.boxes[1]:GetText()) or 0, tonumber(editor.boxes[2]:GetText()) or 0, tonumber(editor.boxes[3]:GetText()) or 0
    local amount = math.min(999999, gold) * 10000 + math.min(99, silver) * 100 + math.min(99, copper)
    GoldPilotDB = GoldPilotDB or {}
    if not addon.Shopping.add(GoldPilotDB, editor.itemID, amount) then return false end
    editor.dirty = false; self:refresh(); return true
end

local function alertShopping(liveItemID)
    DealsUI.alerted = DealsUI.alerted or {}
    DealsUI.alertCount = DealsUI.alertCount or 0
    local now = time()
    for _, entry in ipairs(addon.Shopping.list(GoldPilotDB or {})) do
        if DealsUI.alertCount >= 5 then break end
        if not DealsUI.alerted[entry.itemID] then
            local live = liveItemID == entry.itemID and addon.LiveCheck.get(entry.itemID, now)
            local result
            if live then
                if live.min then result = { state = live.min <= entry.max and "buy" or "wait", price = live.min, source = "live", t = live.t } end
            else result = addon.Shopping.check(GoldPilotDB or {}, addon.AuctionHouse.houseKey(), entry, now) end
            if result and result.state == "buy" then
                local name = itemName(entry.itemID) or ("#" .. entry.itemID)
                local message
                if result.source == "app" then
                    message = string.format(addon.L.SHOP_ALERT_APP, name, money(result.price, true), addon.Theme.age(now - result.t), money(entry.max))
                else
                    message = string.format(addon.L.SHOP_ALERT, name, money(result.price, true), money(entry.max))
                end
                addon.Log:info(message)
                DealsUI.alerted[entry.itemID] = true; DealsUI.alertCount = DealsUI.alertCount + 1
            end
        end
    end
end

local function queueShoppingPrices()
    DealsUI.alerted, DealsUI.alertCount = {}, 0
    local now, house, count = time(), addon.AuctionHouse.houseKey(), 0
    for _, entry in ipairs(addon.Shopping.list(GoldPilotDB or {})) do
        local price = addon.Prices.get(GoldPilotDB or {}, house, entry.itemID)
        if not price or not price.t or now - price.t > 3600 then
            count = count + 1
            if count <= 20 then addon.AuctionHouse:enqueue(entry.itemID, true) end
        end
    end
    alertShopping()
end

local function recalculate()
    DealsUI.results, DealsUI.latest, DealsUI.fresh = compute(time())
    DealsUI.cacheTime = time()
    render()
end

local function updateLive(eventID, eventKey, isCommodity)
    local incoming = type(eventID) == "table" and eventID.itemID or eventID
    if incoming == nil and type(eventKey) == "table" then incoming = eventKey.itemID end
    local auction = _G and _G.AuctionHouseFrame
    if tonumber(incoming) and not ((addon.LiveCheck.pending == tonumber(incoming) or addon.LiveCheck.completed == tonumber(incoming)) and not DealsUI.opened)
        and (shown(auction and auction.CommoditiesBuyFrame) or shown(auction and auction.ItemBuyFrame)) then
        DealsUI.activeItem, DealsUI.activeWasVisible = tonumber(incoming), true
        local current = addon.LiveCheck.read(tonumber(incoming), isCommodity, eventKey)
        DealsUI.activePriceItem, DealsUI.currentPrice = tonumber(incoming), current
        render()
    end
    local opened = DealsUI.opened
    if not opened then return end
    local eventItemID = type(eventID) == "table" and eventID.itemID or eventID
    if eventItemID == nil and type(eventKey) == "table" then eventItemID = eventKey.itemID end
    if tonumber(eventItemID) ~= tonumber(opened.itemID) then return end
    local current, nextPrice = addon.LiveCheck.read(opened.itemID, isCommodity, opened.key)
    local name = itemName(opened.itemID) or "..."
    if current then
        local result = addon.Deals.check(opened.deal, current, nextPrice)
        local text
        if result.good then
            text = string.format(addon.L.DEALS_LIVE_GOOD, name, money(current, true), money(result.gain))
        elseif result.rival then
            text = string.format(addon.L.DEALS_LIVE_RIVAL, name, money(result.rival, true))
        else
            text = string.format(addon.L.DEALS_LIVE_BAD, name, money(current, true))
        end
        DealsUI.live = { text = text, color = result.good and GREEN or RED, height = 32 }
    else
        DealsUI.live = { text = string.format(addon.L.DEALS_LIVE_GONE, name), color = RED, height = 32 }
    end
    render()
end

local function poll()
    if inCombat() then return true end
    local auction = _G and _G.AuctionHouseFrame
    local opened = DealsUI.opened
    local buysVisible = shown(auction and auction.CommoditiesBuyFrame) or shown(auction and auction.ItemBuyFrame)
    if opened and buysVisible then opened.wasVisible = true end
    if opened and opened.wasVisible and not buysVisible then DealsUI.opened, DealsUI.live = nil, nil end
    local clearedActive = not buysVisible and DealsUI.activeItem ~= nil
    if clearedActive then DealsUI.activeItem, DealsUI.activeWasVisible, DealsUI.activePriceItem, DealsUI.currentPrice = nil, nil, nil, nil end
    if addon.Settings.get("deals") == false or not buyVisible(auction) then
        if DealsUI.frame then DealsUI.frame:Hide() end
        DealsUI.active = false
        return true
    end
    if clearedActive then render()
    elseif not DealsUI.active then
        if time() - DealsUI.cacheTime > 60 then recalculate() else render() end
    end
    return true
end

function DealsUI:start()
    if not self.timer then self.timer = addon.Timer.every(0.5, poll, self.owner) end
end
function DealsUI:refresh()
    self.cacheTime = 0
    if self.active then recalculate() elseif self.frame then render() end
end
function DealsUI:hide()
    if inCombat() then return false end
    addon.Timer.cancelAll(self.owner); addon.Timer.cancelAll(OPEN_OWNER); self.timer = nil; self.active = false
    self.opened, self.live, self.activeItem, self.activeWasVisible, self.alerted = nil, nil, nil, nil, nil
    addon.LiveCheck.watch({})
    if self.frame then self.frame:Hide() end
    return true
end

addon.Modules:register("deals", { onEnable = function()
    addon.Events:subscribe("deals", "AUCTION_HOUSE_SHOW", function() DealsUI:start(); queueShoppingPrices() end)
    addon.Events:subscribe("deals", "AUCTION_HOUSE_CLOSED", function() DealsUI:hide() end)
    addon.Events:subscribe("deals", "PLAYER_REGEN_ENABLED", poll)
    addon.Events:subscribe("deals", "PLAYER_MONEY", function()
        if not addon.Settings.get("dealsAffordable") then return end
        if shown(DealsUI.frame) then recalculate() else DealsUI.cacheTime = 0 end
    end)
    addon.Events:subscribe("deals", "GOLDPILOT_SCAN_PROGRESS", function(progress)
        if progress ~= nil then return end
        alertShopping()
        DealsUI.cacheTime = 0
        if DealsUI.active then recalculate() end
    end)
    addon.Events:subscribe("deals", "GOLDPILOT_LIVE_PRICE", function(id)
        if DealsUI.active then render() end
        alertShopping(tonumber(id))
    end)
    addon.Events:subscribe("deals", "ITEM_DATA_LOAD_RESULT", function(id)
        if not DealsUI.active then return end
        if DealsUI.activeItem == id or (GoldPilotCharDB and GoldPilotCharDB.dealsView == "list") then render(); return end
        for _, kind in ipairs({ "resale", "vendor" }) do
            for _, row in ipairs((DealsUI.results or {})[kind] or {}) do
                if row.itemID == id then render(); return end
            end
        end
    end)
    addon.Events:subscribe("deals", "COMMODITY_SEARCH_RESULTS_UPDATED", function(itemID) updateLive(itemID, nil, true) end)
    addon.Events:subscribe("deals", "ITEM_SEARCH_RESULTS_UPDATED", function(itemKey) updateLive(itemKey, itemKey, false) end)
    addon.Events:subscribe("deals", "GOLDPILOT_SETTING_CHANGED", function(key, value)
        if key == "deals" then if value then DealsUI:start() else DealsUI:hide() end
        elseif key == "appPrices" and DealsUI.active then render()
        elseif (key == "dealsSmall" or key == "dealsAffordable") and DealsUI.frame then
            local checkbox = key == "dealsSmall" and DealsUI.frame.checkbox or DealsUI.frame.affordableCheckbox
            if checkbox.SetChecked then checkbox:SetChecked(value == true) end
            if DealsUI.active then render() end
        end
    end)
end })
return DealsUI
