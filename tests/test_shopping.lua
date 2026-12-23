local function find(list, id)
    for _, entry in ipairs(list) do if entry.itemID == id then return entry end end
end

local function countCalls(mock, name)
    local count = 0
    for _, call in ipairs(mock.calls) do if call.name == name then count = count + 1 end end
    return count
end

local function setup(addon, mock)
    mock.combat = false
    UnitFactionGroup = function() return "Alliance" end
    time = function() return 500000 end
    GetTime = function() return 100 end
    GetMoney = function() return 100000000 end
    IsShiftKeyDown = function() return false end
    IsControlKeyDown = function() return false end
    HandleModifiedItemClick = function() end
    GetMouseButtonClicked = function() return "RightButton" end
    SOUNDKIT = { READY_CHECK = 1 }
    PlaySound = function() end
    PlaySoundFile = function() end
    FlashClientIcon = function() end
    mock.items = {
        [2592] = { name = "Lana", sell = 33, stack = 20, class = 0 },
        [2770] = { name = "Cobre", sell = 4, stack = 20, class = 0 },
    }
    mock.calls = {}
    local function record(name, ...)
        local call = { name = name, ... }
        mock.calls[#mock.calls + 1] = call
        return call
    end
    C_AuctionHouse = {
        MakeItemKey = function(itemID, level) return { itemID = itemID, itemLevel = level or 0 } end,
        GetItemKeyInfo = function() return { itemName = "x", isCommodity = true } end,
        SendSearchQuery = function(key) record("SendSearchQuery", key.itemID) end,
        SendBrowseQuery = function() record("Browse") end,
        RequestMoreBrowseResults = function() record("BrowseMore") end,
        IsThrottledMessageSystemReady = function() return true end,
        StartCommoditiesPurchase = function(itemID, qty) record("Start", itemID, qty) end,
        ConfirmCommoditiesPurchase = function(itemID, qty) record("Confirm", itemID, qty) end,
        CancelCommoditiesPurchase = function() record("Cancel") end,
        GetNumCommoditySearchResults = function() return 0 end,
        GetNumItemSearchResults = function() return 0 end,
    }
    GoldPilotDB = { schema = 6, settings = { minMargin = 0, minProfit = 1, sniper = true,
        maxUntested = 1000000, sound = true } }
    addon.Modules:enableAll()
    local auction = mock.auctionHouseFrame()
    _G.AuctionHouseFrame = auction
    mock.fire("ADDON_LOADED", "Blizzard_AuctionHouseUI")
    mock.fire("AUCTION_HOUSE_SHOW")
    auction:Show()
    return auction
end

-- Los temporizadores del aviso se ejecutan a mano: el mock no avanza el reloj.
local function captureTimers(addon, owner)
    local captured, original = {}, addon.Timer.after
    addon.Timer.after = function(seconds, fn, timerOwner)
        if timerOwner == owner then captured[#captured + 1] = fn end
        return original(seconds, fn, timerOwner)
    end
    return captured, function() addon.Timer.after = original end
end

return {
    ["lista de la compra: la oferta se compra y descuenta lo que faltaba"] = function(addon, mock)
        setup(addon, mock)
        assert(addon.Shopping.set(2770, 0, 5) == false and addon.Shopping.set(2770, 8, 0) == false,
            "rechaza datos no válidos")
        assert(addon.Shopping.set(2770, 8, 30) == true and addon.Shopping.get(2770).qty == 30)

        addon.Scanner.house().byItem[2770] = { 6, 10, 7, 25, 9, 5 }
        addon.Deals.evaluate(2770)
        assert(addon.Deals.items[2770] == nil and addon.Scanner.house().byItem[2770] ~= nil,
            "no es ganga pero sus anuncios siguen en memoria")

        local shop = find(addon.Shopping.list(), 2770)
        assert(shop and shop.kind == "shopping" and shop.buyQty == 30
            and shop.buyCost == 6 * 10 + 7 * 20 and shop.min == 6,
            shop and (shop.buyQty .. "/" .. shop.buyCost))

        local starts = countCalls(mock, "Start")
        addon.Sniper:buy(shop, false)
        assert(countCalls(mock, "Start") == starts + 1 and addon.Sniper.buying ~= nil,
            "el clic inicia la compra")
        assert(addon.Sniper.buying.maxTotal == 200, "el tope es el máximo por unidad")
        mock.fire("COMMODITY_PRICE_UPDATED", 7, 200)
        assert(addon.Sniper.buying and addon.Sniper.buying.stage == "confirm", "precio igual: confirma")
        mock.fire("COMMODITY_PURCHASE_SUCCEEDED")

        local entry = addon.Shopping.get(2770)
        assert(entry.qty == 0 and entry.bought == 30 and addon.Shopping.items[2770] == nil,
            "completada tras la compra")
        assert(find(addon.Shopping.list(), 2770).buyQty == 0, "completada no se queda en memoria como oferta")
    end,

    ["lista de la compra: el seguro cancela si el servidor pide más que el máximo"] = function(addon, mock)
        setup(addon, mock)
        addon.Shopping.set(2770, 8, 5)
        addon.Scanner.house().byItem[2770] = { 6, 10 }
        addon.Deals.evaluate(2770)
        local shop = find(addon.Shopping.list(), 2770)
        assert(shop and shop.buyQty == 5 and shop.buyCost == 30)

        local cancels = countCalls(mock, "Cancel")
        addon.Sniper:buy(shop, false)
        mock.fire("COMMODITY_PRICE_UPDATED", 7, 35)
        assert(countCalls(mock, "Cancel") == cancels + 1 and addon.Sniper.buying == nil,
            "el servidor pide más de lo mostrado: cancela")

        addon.Shopping.remove(2770)
        assert(addon.Shopping.get(2770) == nil and addon.Scanner.house().byItem[2770] == nil,
            "quitar suelta los anuncios que no son ganga")
    end,

    ["lista de la compra: avisa cuando hay una oferta"] = function(addon, mock)
        setup(addon, mock)
        addon.Shopping.set(2770, 8, 30)
        addon.Scanner.house().byItem[2770] = { 6, 10 }
        addon.Deals.evaluate(2770)

        addon.Sniper.alerted = {}
        addon.Sniper.alertPending = false
        local alerts, restore = captureTimers(addon, "sniper-alert")
        addon.Events:send("GOLDPILOT_SHOPPING_CHANGED", 2770, true)
        restore()
        assert(#alerts > 0, "aviso programado")
        alerts[#alerts]()

        local prefix = string.match(addon.L.ALERT_SHOPPING, "^[^%%]+")
        local message
        for _, line in ipairs(mock.output) do
            if string.find(line, prefix, 1, true) then message = line end
        end
        assert(message ~= nil, "aviso de la oferta en el chat")
        assert(addon.Alert.frame and addon.Alert.frame:IsShown(), "aviso en pantalla")
    end,

    ["pestaña GP Compras: diálogo para guardar, editar y quitar"] = function(addon, mock)
        local auction = setup(addon, mock)
        assert(addon.ShoppingUI.tab ~= nil and addon.ShoppingUI.frame ~= nil, "pestaña creada")
        assert(auction.Tabs[#auction.Tabs] == addon.ShoppingUI.tab, "va tras la última pestaña")
        local content = addon.ShoppingUI.frame
        assert(content.panel and content.metricsBand and content.header.name.column.key == "name"
            and content.scrollBar and content.empty:GetText() == addon.L.SHOP_EMPTY,
            "usa el kit visual de la casa de subastas")
        assert(content.headers.name.width >= 150 and content.headers.max.label.wordWrap == false
            and content.headers.wanted.label.wordWrap == false, "cabeceras en una línea con objeto expandido")
        assert(content.background == nil and content.scrollTrack == nil, "sin inset ni barra propia")

        addon.Scanner.house().byItem[2592] = { 125, 10 }
        addon.ShoppingUI:open(2592)
        local dialog = addon.ShoppingUI.dialog
        assert(dialog and dialog:IsShown() and dialog.price:GetText() == "1s25c",
            dialog and dialog.price:GetText())

        dialog.price:SetText("1s25c"); dialog.qty:SetText("40")
        dialog.save:GetScript("OnClick")()
        local entry = addon.Shopping.get(2592)
        assert(entry and entry.max == 125 and entry.qty == 40 and not dialog:IsShown(),
            "guardar desde el diálogo")

        addon.ShoppingUI:open(2592)
        assert(dialog.price:GetText() == "1s25c", "al editar muestra la cantidad en monedas")
        dialog.remove:GetScript("OnClick")()
        assert(addon.Shopping.get(2592) == nil, "quitar desde el diálogo")
    end,

    ["pestaña GP Compras: en combate no abre el diálogo y lo abre al salir"] = function(addon, mock)
        setup(addon, mock)
        IsAltKeyDown = function() return true end
        mock.combat = true
        local before = #mock.output
        HandleModifiedItemClick("|cffffffff|Hitem:2592::::|h[Lana]|h|r")
        local dialog = addon.ShoppingUI.dialog
        assert(dialog == nil or dialog.hidden, "en combate no abre el diálogo")
        local text = table.concat(mock.output, "\n", before + 1)
        assert(text:find(addon.L.SHOP_COMBAT_LATER, 1, true), "avisa de que se abrirá al salir")
        mock.combat = false
        mock.fire("PLAYER_REGEN_ENABLED")
        dialog = addon.ShoppingUI.dialog
        assert(dialog and not dialog.hidden and dialog.itemID == 2592, "al salir abre el objeto del clic")
        IsShiftKeyDown = function() return false end
    end,

    ["/gpilot lista añade con id o enlace y abre la pestaña o lista en el chat"] = function(addon, mock)
        local auction = setup(addon, mock)
        SlashCmdList.GOLDPILOT("lista 2770 7c 12")
        assert(addon.Shopping.get(2770).max == 7 and addon.Shopping.get(2770).qty == 12,
            "id, precio y cantidad")

        SlashCmdList.GOLDPILOT("lista |cff0070dd|Hitem:2770::::|h[Cobre]|h|r 9c 4")
        assert(addon.Shopping.get(2770).max == 9 and addon.Shopping.get(2770).qty == 4, "enlace del objeto")

        auction:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
        SlashCmdList.GOLDPILOT("lista")
        assert(auction.displayMode == addon.ShoppingUI.DISPLAY_MODE, "sin argumentos abre la pestaña")

        auction:Hide()
        local before = #mock.output
        SlashCmdList.GOLDPILOT("lista")
        local text = table.concat(mock.output, "\n", before + 1)
        assert(text:find(addon.L.SHOP_TIP_MAX, 1, true) and text:find("2770", 1, true),
            "sin la subasta abierta, la lista en el chat")
        addon.Shopping.remove(2770)
    end,
}
