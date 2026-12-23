local function find(list, id)
    for _, entry in ipairs(list) do if entry.itemID == id then return entry end end
end

local function countCalls(mock, name)
    local count = 0
    for _, call in ipairs(mock.calls) do if call.name == name then count = count + 1 end end
    return count
end

local function lastCall(mock, name)
    for index = #mock.calls, 1, -1 do
        if mock.calls[index].name == name then return mock.calls[index] end
    end
end

local function setup(addon, mock)
    UnitFactionGroup = function() return "Alliance" end
    time = function() return 500000 end
    GetTime = function() return 100 end
    GetMoney = function() return 100000000 end
    IsShiftKeyDown = function() return false end
    SOUNDKIT = { READY_CHECK = 1 }
    mock.sounds, mock.flashes = 0, 0
    PlaySound = function() mock.sounds = mock.sounds + 1 end
    PlaySoundFile = function() mock.sounds = mock.sounds + 1 end
    FlashClientIcon = function() mock.flashes = mock.flashes + 1 end
    mock.items = {
        [2589] = { name = "Lino", sell = 22, stack = 20, class = 0 },
        [2592] = { name = "Lana", sell = 33, stack = 20, class = 0 },
        [3000] = { name = "Página", sell = 400, stack = 20, class = 0 },
        [1001] = { name = "Espada", sell = 500, stack = 1, class = 2 },
    }
    mock.calls, mock.commodity, mock.itemSearch = {}, {}, {}
    mock.blockConfirm, mock.kind3000 = false, false
    local function record(name, ...)
        local call = { name = name, ... }
        mock.calls[#mock.calls + 1] = call
        return call
    end
    C_AuctionHouse = {
        MakeItemKey = function(itemID, level) return { itemID = itemID, itemLevel = level or 0 } end,
        GetItemKeyInfo = function(key)
            if key.itemID == 3000 and not mock.kind3000 then return nil end
            return { itemName = "x", isCommodity = key.itemID ~= 3000 and key.itemID ~= 1001 }
        end,
        SendSearchQuery = function(key) record("SendSearchQuery", key.itemID) end,
        SendBrowseQuery = function() record("Browse") end,
        RequestMoreBrowseResults = function() record("BrowseMore") end,
        IsThrottledMessageSystemReady = function() return true end,
        StartCommoditiesPurchase = function(itemID, qty) record("Start", itemID, qty) end,
        ConfirmCommoditiesPurchase = function(itemID, qty)
            record("Confirm", itemID, qty)
            if mock.blockConfirm then
                mock.fire("ADDON_ACTION_BLOCKED", "GoldPilot", "C_AuctionHouse.ConfirmCommoditiesPurchase()")
            end
        end,
        CancelCommoditiesPurchase = function() record("Cancel") end,
        PlaceBid = function(auctionID, amount) record("PlaceBid", auctionID, amount) end,
        GetNumCommoditySearchResults = function(itemID) return #(mock.commodity[itemID] or {}) end,
        GetCommoditySearchResultInfo = function(itemID, index)
            local row = mock.commodity[itemID][index]
            return { unitPrice = row[1], quantity = row[2], numOwnerItems = row[3] or 0 }
        end,
        GetNumItemSearchResults = function(key) return #(mock.itemSearch[key.itemID] or {}) end,
        GetItemSearchResultInfo = function(key, index)
            local row = mock.itemSearch[key.itemID][index]
            return { buyoutAmount = row[1], quantity = row[2], auctionID = key.itemID * 1000 + index }
        end,
    }
    GoldPilotDB = { settings = { minMargin = 0, minProfit = 1, sniper = true,
        maxUntested = 1000000, sound = true } }
    addon.Modules:enableAll()
    local auction = mock.auctionHouseFrame()
    _G.AuctionHouseFrame = auction
    mock.fire("ADDON_LOADED", "Blizzard_AuctionHouseUI")
    mock.fire("AUCTION_HOUSE_SHOW")
    return auction
end

-- Los temporizadores de la compra se ejecutan a mano: el mock no avanza el reloj.
local function captureTimers(addon, owner)
    local captured, original = {}, addon.Timer.after
    addon.Timer.after = function(seconds, fn, timerOwner)
        if timerOwner == owner then captured[#captured + 1] = fn end
        return original(seconds, fn, timerOwner)
    end
    return captured, function() addon.Timer.after = original end
end

local function lastTimer(captured)
    assert(#captured > 0, "no se ha programado ningún temporizador")
    captured[#captured]()
end

local function evaluate(addon, itemID, listings)
    addon.Scanner.house().byItem[itemID] = listings
    addon.Deals.evaluate(itemID)
    return find(addon.Deals.list(), itemID)
end

local function refreshItem(addon, mock, itemID, rows)
    mock.itemSearch[itemID] = rows
    addon.Scanner.askedAt[itemID] = 500000
    mock.fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = itemID, itemLevel = 0 })
    return find(addon.Deals.list(), itemID)
end

return {
    ["sniper añade la pestaña, dibuja las gangas y actualiza la barra"] = function(addon, mock)
        local auction = setup(addon, mock)
        evaluate(addon, 2589, { 20, 20, 20, 20, 50, 10 })
        evaluate(addon, 2592, { 5, 100 })

        local tab = addon.Sniper.tab
        assert(tab and auction.Tabs[4] == tab and auction.numTabs == 5, "pestaña añadida a la subasta")
        assert(auction.tabsForDisplayMode[addon.Sniper.DISPLAY_MODE] == 4, "modo de pantalla registrado")
        auction:SetDisplayMode(tab.displayMode)
        assert(addon.Sniper.frame:IsShown(), "al pulsar la pestaña se ve el contenido")
        assert(addon.Sniper.frame.panel and addon.Sniper.frame.metricsBand, "fondo y resumen usan paneles AuctionSkin")
        assert(addon.Sniper.frame.header.name and addon.Sniper.frame.scrollBar, "cabecera y barra usan AuctionSkin")
        assert(addon.Sniper.frame.headers.margin.label.wordWrap == false
            and addon.Sniper.frame.headers.vendor.label.wordWrap == false, "rótulos en una línea")
        assert(addon.Sniper.frame.headers.margin.width >= 64 and addon.Sniper.frame.headers.vendor.width >= 72,
            "las columnas caben en español")
        assert(not addon.Sniper.frame.background, "sin fondo propio")
        addon.Sniper:render()
        assert(#addon.Sniper.rows > 0 and addon.Sniper.rows[1].deal ~= nil, "filas con gangas")
        assert(addon.Sniper.rows[1].selection and addon.Sniper.rows[1].buy.template == "UIPanelButtonTemplate",
            "fila y botón de compra usan el aspecto nativo")
        assert(addon.Sniper.frame.headers.profit.sortArrow:IsShown(), "la orden se indica con la flecha nativa")
        auction:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
        assert(not addon.Sniper.frame:IsShown(), "otra pestaña oculta el contenido")

        assert(addon.ScanBar.frame ~= nil, "barra de progreso creada")
        addon.ScanBar:update()
        assert((addon.ScanBar.frame.text:GetText() or "") ~= "", "la barra muestra el estado")

        local shown = 0
        for _, entry in ipairs(auction.Tabs) do if entry == tab then shown = shown + 1 end end
        assert(shown == 1, "pestaña una sola vez en Tabs")

        addon.Sniper.frame.settingsButton:GetScript("OnClick")()
        assert(GoldPilotCharDB and GoldPilotCharDB.settingsPage == "auction", "Ajustes abre la página Subasta")
        assert(addon.Main.activeTab == "settings", "Ajustes abre la pestaña Ajustes")
    end,

    ["sniper cancela si el servidor pide más y confirma si el precio cabe"] = function(addon, mock)
        setup(addon, mock)
        local deal = evaluate(addon, 2589, { 20, 20, 20, 20, 50, 10 })
        assert(deal and deal.buyQty == 40 and deal.buyCost == 800 and deal.buyProfit == 80)

        addon.Sniper:buy(deal, false)
        assert(countCalls(mock, "Start") == 1 and addon.Sniper.buying ~= nil, "el clic inicia la compra")
        mock.fire("COMMODITY_PRICE_UPDATED", 12, 900)
        assert(countCalls(mock, "Cancel") == 1 and countCalls(mock, "Confirm") == 0 and addon.Sniper.buying == nil,
            "precio mayor que lo mostrado: cancela")
        assert(find(addon.Deals.list(), 2589) == nil, "lo que estaba a ese precio ya no existe: la fila se retira")

        addon.Sniper:buy(deal, false)
        mock.fire("COMMODITY_PRICE_UPDATED", 11, 800)
        assert(countCalls(mock, "Confirm") == 1, "precio igual: confirma")
        mock.fire("COMMODITY_PURCHASE_SUCCEEDED")
        local left = find(addon.Deals.list(), 2589)
        assert(left == nil or left.buyQty ~= 40, "unidades descontadas")
        assert(addon.Sniper.buying == nil, "sin compra pendiente")
    end,

    ["sniper anota una sola vez la confirmación que llega tarde"] = function(addon, mock)
        setup(addon, mock)
        local recorded = {}
        addon.Profit = {
            bought = function(itemID, qty, paid) recorded[#recorded + 1] = { itemID, qty, paid } end,
            summary = function() return { profit = 0 } end,
        }
        local deal = evaluate(addon, 2589, { 10, 20 })
        local timeouts, restore = captureTimers(addon, "sniper-buy")
        addon.Sniper:buy(deal, false)
        mock.fire("COMMODITY_PRICE_UPDATED", 10, 200)
        restore()
        assert(countCalls(mock, "Confirm") == 1)
        lastTimer(timeouts)
        assert(addon.Sniper.buying == nil and #recorded == 0, "agotada y aún sin anotar")
        mock.fire("COMMODITY_PURCHASE_SUCCEEDED")
        assert(#recorded == 1 and recorded[1][2] == 20, "la confirmación tardía se anota")
        mock.fire("COMMODITY_PURCHASE_SUCCEEDED")
        assert(#recorded == 1, "una segunda confirmación no se cuenta dos veces")
        addon.Profit = nil
    end,

    ["sniper confirma con un segundo clic si el cliente bloquea la confirmación"] = function(addon, mock)
        setup(addon, mock)
        local deal = evaluate(addon, 2589, { 10, 20 })
        mock.blockConfirm = true
        local confirms = countCalls(mock, "Confirm")
        addon.Sniper:buy(deal, false)
        mock.fire("COMMODITY_PRICE_UPDATED", 10, 200)
        assert(addon.Sniper.buying and addon.Sniper.buying.stage == "click", "se pasa a confirmar con clic")
        assert(GoldPilotDB.buy and GoldPilotDB.buy.manualConfirm == true, "el seguro queda activado")
        mock.blockConfirm = false
        addon.Sniper:buy(deal, false)
        assert(countCalls(mock, "Confirm") == confirms + 2, "el segundo clic confirma")
        mock.fire("COMMODITY_PURCHASE_SUCCEEDED")
        GoldPilotDB.buy.manualConfirm = nil
    end,

    ["sniper anula su compra si empieza otra en la subasta"] = function(addon, mock)
        setup(addon, mock)
        local deal = evaluate(addon, 2589, { 10, 20 })
        addon.Sniper:buy(deal, false)
        C_AuctionHouse.StartCommoditiesPurchase(777, 1)
        local confirms = countCalls(mock, "Confirm")
        mock.fire("COMMODITY_PRICE_UPDATED", 1, 1)
        assert(addon.Sniper.buying == nil and countCalls(mock, "Confirm") == confirms,
            "la compra ajena anula la nuestra y no confirma nada")
    end,

    ["sniper cancela la compra sin respuesta en 10 s"] = function(addon, mock)
        setup(addon, mock)
        local deal = evaluate(addon, 2589, { 10, 20 })
        local cancels = countCalls(mock, "Cancel")
        local timeouts, restore = captureTimers(addon, "sniper-buy")
        addon.Sniper:buy(deal, false)
        restore()
        lastTimer(timeouts)
        assert(addon.Sniper.buying == nil and countCalls(mock, "Cancel") == cancels + 1, "sin respuesta: cancela")
    end,

    ["sniper retira la ganga sin anuncios en vivo y descuenta lo propio"] = function(addon, mock)
        setup(addon, mock)
        evaluate(addon, 2589, { 10, 20 })
        addon.Scanner:watch({ 2589 }, true)
        assert(countCalls(mock, "SendSearchQuery") >= 1, "consulta en vivo enviada")
        mock.commodity[2589] = {}
        mock.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
        assert(find(addon.Deals.list(), 2589) == nil, "agotada: desaparece de la lista")

        evaluate(addon, 2589, { 10, 20 })
        mock.commodity[2589] = { { 10, 5, 5 }, { 11, 10, 0 } }
        addon.Scanner:watch({ 2589 }, true)
        mock.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
        local record = addon.Deals.items[2589]
        assert(record and record.min == 11 and record.belowQty == 10, "propias descontadas")
    end,

    ["sniper no compra a ciegas un tipo desconocido"] = function(addon, mock)
        setup(addon, mock)
        local page = evaluate(addon, 3000, { 100, 2 })
        local starts = countCalls(mock, "Start")
        addon.Sniper:buy(page, false)
        assert(page and page.isCommodity == nil and countCalls(mock, "Start") == starts,
            "tipo sin confirmar: no intenta comprar")

        mock.kind3000 = true
        page = refreshItem(addon, mock, 3000, { { 249, 35 }, { 300, 2 } })
        assert(page and page.isCommodity == false, "tras la búsqueda: es equipo")
        assert(page.min == 249 and page.buyQty == 35 and page.buyCost == 249 * 35, "precio por unidad y anuncio entero")
    end,

    ["sniper avisa de la ganga nueva y respeta el ajuste sound"] = function(addon, mock)
        setup(addon, mock)
        evaluate(addon, 2589, { 10, 20 })
        local alerts, restore = captureTimers(addon, "sniper-alert")
        addon.Sniper.alertPending = false
        addon.Events:send("GOLDPILOT_DEALS_CHANGED", 2589, true)
        restore()
        lastTimer(alerts)
        local prefix = string.match(addon.L.ALERT_DEAL, "^[^%%]+")
        local message
        for _, line in ipairs(mock.output) do
            if string.find(line, prefix, 1, true) then message = line end
        end
        assert(message ~= nil, "aviso en el chat")
        assert(addon.Alert.frame and addon.Alert.frame:IsShown(), "aviso en pantalla")
        assert(mock.sounds == 1 and mock.flashes == 1, "sonido y parpadeo")

        addon.Alert.frame:Hide()
        addon.Sniper.alerted = {}
        addon.Settings.set("sound", false)
        local muted, restoreMuted = captureTimers(addon, "sniper-alert")
        addon.Events:send("GOLDPILOT_DEALS_CHANGED", 2589, true)
        restoreMuted()
        lastTimer(muted)
        assert(not addon.Alert.frame:IsShown() and mock.sounds == 1 and mock.flashes == 1,
            "con sound desactivado no hay aviso ni sonido")
        addon.Settings.set("sound", true)
    end,

    ["sniper compra equipo con PlaceBid y no compra un anuncio antiguo"] = function(addon, mock)
        setup(addon, mock)
        local gear = refreshItem(addon, mock, 3000, { { 300, 2 }, { 249, 35 } })
        local auction = addon.Scanner.auctions[3000]
        assert(auction and auction.auctionID == 3000002 and auction.price == 249 and auction.qty == 35,
            "anuncio más barato guardado")
        assert(addon.Sniper.buyLabel(gear):find("^" .. addon.L.BUY), "el botón dice Comprar")

        addon.Sniper:buy(gear, false)
        local bid = lastCall(mock, "PlaceBid")
        assert(bid and bid[1] == 3000002 and bid[2] == 249, "PlaceBid con el importe tal cual")
        assert(addon.Sniper.buying and addon.Sniper.buying.stage == "bid")
        mock.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 9999)
        assert(addon.Sniper.buying ~= nil, "otro anuncio completado no cuenta")
        mock.fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 3000002)
        assert(addon.Sniper.buying == nil and addon.Scanner.auctions[3000] == nil, "compra hecha")

        gear = refreshItem(addon, mock, 3000, { { 249, 35 } })
        addon.Scanner.auctions[3000].t = addon.Scanner.auctions[3000].t - 120
        local bids = countCalls(mock, "PlaceBid")
        addon.Sniper:buy(gear, false)
        assert(countCalls(mock, "PlaceBid") == bids and addon.Sniper.buying == nil,
            "anuncio antiguo: no se compra a ciegas")
    end,

    ["sniper vuelve a Ver ante un error del servidor o si lo toma como puja"] = function(addon, mock)
        setup(addon, mock)
        local gear = refreshItem(addon, mock, 3000, { { 249, 35 } })
        addon.Sniper:buy(gear, false)
        mock.fire("AUCTION_HOUSE_SHOW_ERROR", 1)
        assert(addon.Sniper.buying == nil and addon.Scanner.auctions[3000] == nil, "error del servidor")

        gear = refreshItem(addon, mock, 3000, { { 249, 35 } })
        addon.Sniper:buy(gear, false)
        mock.fire("BID_ADDED", 1)
        assert(addon.Sniper.buying ~= nil and not (GoldPilotDB.buy and GoldPilotDB.buy.noDirectItem),
            "una puja en otra subasta no desactiva la compra directa")
        mock.fire("BID_ADDED", addon.Sniper.buying and addon.Sniper.buying.auctionID)
        assert(addon.Sniper.buying == nil and GoldPilotDB.buy.noDirectItem == true, "registrado como puja")
        assert(addon.Sniper.buyLabel(gear) == addon.L.VIEW, "el botón pasa a Ver")
        GoldPilotDB.buy.noDirectItem = nil
    end,

    ["sniper marca lo no probado y limita la compra a maxUntested"] = function(addon, mock)
        setup(addon, mock)
        addon.Settings.set("maxUntested", 300)
        local deal = evaluate(addon, 2589, { 20, 20, 20, 20, 50, 10 })
        assert(deal and deal.untested == true and deal.buyQty == 15 and deal.buyCost == 300,
            "sin probar: la compra no pasa del tope")

        local auction = _G.AuctionHouseFrame
        auction:SetDisplayMode(addon.Sniper.DISPLAY_MODE)
        addon.Sniper:render()
        local row
        for _, candidate in ipairs(addon.Sniper.rows) do
            if candidate.deal and candidate.deal.itemID == 2589 then row = candidate end
        end
        assert(row and string.find(row.texts.name:GetText(), addon.L.SNIPER_UNTESTED, 1, true),
            "la fila muestra la marca sin probar")

        local lines, original = {}, GameTooltip
        GameTooltip = {
            SetOwner = function() end, Show = function() end, Hide = function() end,
            SetText = function() end, SetItemByID = function() end,
            AddLine = function(_, text) lines[#lines + 1] = text end,
            AddDoubleLine = function(_, text) lines[#lines + 1] = text end,
        }
        row:GetScript("OnEnter")(row)
        GameTooltip = original
        local hint = false
        for _, line in ipairs(lines) do
            if line == addon.L.SNIPER_UNTESTED_TIP then hint = true end
        end
        assert(hint, "el tooltip explica el tope sin probar")

        addon.Sniper:buy(deal, false)
        local started = lastCall(mock, "Start")
        assert(started and started[2] == 15, "la compra usa las unidades del tope")
    end,

    ["sniper cancela la compra si el total llega a cero"] = function(addon, mock)
        setup(addon, mock)
        local deal = evaluate(addon, 2589, { 10, 20 })
        addon.Sniper:buy(deal, false)
        assert(countCalls(mock, "Start") == 1 and addon.Sniper.buying ~= nil, "compra iniciada")
        local cancels = countCalls(mock, "Cancel")
        mock.fire("COMMODITY_PRICE_UPDATED", 20, 0)
        assert(countCalls(mock, "Cancel") == cancels + 1 and countCalls(mock, "Confirm") == 0,
            "total cero: se cancela sin confirmar")
        assert(addon.Sniper.buying == nil, "sin compra pendiente")
    end,

    ["sniper bloquea otra compra mientras espera la confirmación tardía"] = function(addon, mock)
        setup(addon, mock)
        local deal = evaluate(addon, 2589, { 10, 20 })
        local timeouts, restore = captureTimers(addon, "sniper-buy")
        addon.Sniper:buy(deal, false)
        mock.fire("COMMODITY_PRICE_UPDATED", 10, 200)
        restore()
        lastTimer(timeouts)
        assert(addon.Sniper.late ~= nil and addon.Sniper.buying == nil, "compra tardía pendiente")

        local starts = countCalls(mock, "Start")
        addon.Sniper:buy(deal, false)
        assert(countCalls(mock, "Start") == starts and addon.Sniper.buying == nil,
            "con una confirmación pendiente no se inicia otra compra")

        mock.fire("COMMODITY_PURCHASE_SUCCEEDED")
        assert(addon.Sniper.late == nil, "la confirmación tardía cierra la espera")
        addon.Sniper:buy(deal, false)
        assert(countCalls(mock, "Start") == starts + 1, "después de confirmar, se puede comprar")
    end,

    ["sniper guarda la compra tardía al cerrar la subasta y no cancela una puja"] = function(addon, mock)
        setup(addon, mock)
        local deal = evaluate(addon, 2589, { 10, 20 })
        addon.Sniper:buy(deal, false)
        mock.fire("COMMODITY_PRICE_UPDATED", 10, 200)
        local cancels = countCalls(mock, "Cancel")
        addon.Events:send("GOLDPILOT_AH_CLOSED")
        assert(addon.Sniper.late ~= nil and addon.Sniper.buying == nil, "compra en confirm: queda como tardía")
        assert(countCalls(mock, "Cancel") == cancels + 1, "commodity: se cancela")

        addon.Sniper.late = nil
        local gear = refreshItem(addon, mock, 3000, { { 300, 2 }, { 249, 35 } })
        addon.Sniper:buy(gear, false)
        assert(addon.Sniper.buying and addon.Sniper.buying.stage == "bid", "puja enviada")
        cancels = countCalls(mock, "Cancel")
        addon.Events:send("GOLDPILOT_AH_CLOSED")
        assert(addon.Sniper.late ~= nil and addon.Sniper.buying == nil, "puja en vuelo: queda como tardía")
        assert(countCalls(mock, "Cancel") == cancels, "equipo: no se cancela")
    end,
}
