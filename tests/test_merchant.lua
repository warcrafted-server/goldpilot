local function setup(addon, mock)
    local state = { clock = 100, items = {} }
    UnitFactionGroup = function() return "Alliance" end
    GetTime = function() return state.clock end
    mock.items = {
        [77] = { name = "Ore", sell = 5, stack = 20, class = 0 },
        [2592] = { name = "Wool", sell = 33, stack = 20, class = 0 },
    }
    C_Container = {
        UseContainerItem = function() end,
        GetContainerItemID = function(bag, slot)
            local item = state.items[bag .. ":" .. slot]
            return item and item.itemID or nil
        end,
        GetContainerItemInfo = function(bag, slot)
            local item = state.items[bag .. ":" .. slot]
            if not item then return nil end
            return { itemID = item.itemID, stackCount = item.stack, hyperlink = item.link }
        end,
    }
    UseContainerItem = function() end
    hooksecurefunc = function(target, method, callback)
        if type(target) == "table" then state.containerHook = callback
        elseif target == "UseContainerItem" then state.globalHook = method
        elseif target == "BuybackItem" then state.buybackHook = method end
    end
    BuybackItem = function() end
    GetBuybackItemInfo = function() return "Ore", "texture", 15, 3 end
    GoldPilotDB = { ledger = { [1970] = {
        { t = 199990, char = "Player", kind = "buy", name = "Ore", itemID = 77, qty = 3, gross = 9 },
        { t = 199990, char = "Player", kind = "buy", name = "Wool", itemID = 2592, qty = 100, gross = 3100 },
    } } }
    addon.Modules:enableAll()
    return state
end

return {
    ["venta aceptada: se confirma al segundo, se anota y queda probada"] = function(addon, mock)
        local state = setup(addon, mock)
        mock.fire("MERCHANT_SHOW")
        state.items["0:1"] = { itemID = 77, stack = 3, link = "|cffffffff|Hitem:77|h[Ore]|h|r" }
        local entries = GoldPilotDB.ledger[1970]
        local before = #entries
        state.containerHook(0, 1)
        state.globalHook(0, 1) -- el mismo clic por los dos ganchos
        assert(#GoldPilotDB.ledger[1970] == before, "la venta no se anota al hacer clic")
        state.items["0:1"] = nil -- el mercader se lo ha llevado entero
        mock.flushTimers()
        entries = GoldPilotDB.ledger[1970]
        assert(#entries == before + 1, "una sola vez por el mismo clic")
        local sale = entries[#entries]
        assert(sale.kind == "sell" and sale.venue == "vendor" and sale.qty == 3)
        assert(sale.gross == 15 and sale.net == 15)
        assert(GoldPilotDB.vendorOK[77] == true, "venta aceptada: objeto probado")
        local ore
        for _, item in ipairs(addon.Trading.analyze(GoldPilotDB.ledger[1970])) do
            if item.name == "Ore" then ore = item end
        end
        assert(ore and ore.vendorSold == 3 and ore.vendorIncome == 15 and ore.resaleProfit == 6,
            "la venta anotada alimenta Comercio")
        state.buybackHook(1)
        assert(#GoldPilotDB.ledger[1970] == before, "la recompra deshace la venta")
    end,

    ["recompra antes de confirmar la venta: ni venta, ni rechazo, ni lista negra"] = function(addon, mock)
        local state = setup(addon, mock)
        mock.fire("MERCHANT_SHOW")
        state.items["0:1"] = { itemID = 77, stack = 3, link = "|cffffffff|Hitem:77|h[Ore]|h|r" }
        local before = #GoldPilotDB.ledger[1970]
        state.containerHook(0, 1)
        state.buybackHook(1) -- recompra a los pocos instantes, con la venta aún sin confirmar
        mock.flushTimers()
        assert(#GoldPilotDB.ledger[1970] == before, "la venta no llegó a anotarse y la recompra no deshace otra")
        assert(not (GoldPilotDB.unsellable and GoldPilotDB.unsellable[77]), "la ranura repuesta no es un rechazo")
        assert(not (GoldPilotDB.vendorOK and GoldPilotDB.vendorOK[77]))
    end,

    ["un objeto de la lista negra no tiene precio de vendedor aunque el cliente lo muestre"] = function(addon, mock)
        setup(addon, mock)
        assert(addon.Valuation.vendor(77) and addon.Valuation.vendor(77).price == 5)
        addon.Vendor.markUnsellable(77)
        assert(addon.Valuation.vendor(77) == nil, "en la lista negra no se recomienda vender al mercader")
        addon.Vendor.unmarkUnsellable(77)
        assert(addon.Valuation.vendor(77) and addon.Valuation.vendor(77).price == 5, "al quitarlo vuelve el precio")
    end,

    ["rechazo del mercader: lista negra, ganga retirada y sin venta anotada"] = function(addon, mock)
        ERR_VENDOR_DOESNT_BUY = "The merchant does not buy that item."
        local state = setup(addon, mock)
        addon.Scanner.house("Alliance").byItem[2592] = { 5, 100 }
        addon.Deals.evaluate(2592)
        assert(addon.Deals.items[2592] ~= nil, "antes era ganga")
        mock.fire("MERCHANT_SHOW")
        state.items["0:2"] = { itemID = 2592, stack = 100, link = "|cffffffff|Hitem:2592|h[Wool]|h|r" }
        local before = #GoldPilotDB.ledger[1970]
        state.containerHook(0, 2)
        mock.fire("UI_ERROR_MESSAGE", 51, "Another error")
        assert(not addon.Vendor.unsellable(2592), "otro error no marca nada")
        mock.fire("UI_ERROR_MESSAGE", 52, ERR_VENDOR_DOESNT_BUY)
        assert(addon.Vendor.unsellable(2592) and GoldPilotDB.unsellable[2592] == true)
        assert(addon.Deals.items[2592] == nil, "la ganga se retira")
        mock.flushTimers()
        assert(#GoldPilotDB.ledger[1970] == before, "la venta rechazada no se anota")
        assert(not GoldPilotDB.vendorOK or GoldPilotDB.vendorOK[2592] == nil, "un rechazo no prueba el objeto")
    end,

    ["sin el mercader abierto no se marca ni se anota nada"] = function(addon, mock)
        ERR_VENDOR_DOESNT_BUY = "The merchant does not buy that item."
        local state = setup(addon, mock)
        state.items["0:3"] = { itemID = 2592, stack = 20, link = "|cffffffff|Hitem:2592|h[Wool]|h|r" }
        state.containerHook(0, 3)
        mock.fire("UI_ERROR_MESSAGE", 52, ERR_VENDOR_DOESNT_BUY)
        state.items["0:3"] = nil
        mock.flushTimers()
        assert(not addon.Vendor.unsellable(2592))
        assert(#GoldPilotDB.ledger[1970] == 2 and GoldPilotDB.vendorOK == nil)
    end,
    ["sin mensaje de error: si el montón no cambia en 3 s, el mercader no lo compra"] = function(addon, mock)
        local state = setup(addon, mock)
        addon.Scanner.house("Alliance").byItem[2592] = { 5, 100 }
        addon.Deals.evaluate(2592)
        mock.fire("MERCHANT_SHOW")
        state.items["0:2"] = { itemID = 2592, stack = 100, link = "|cffffffff|Hitem:2592|h[Wool]|h|r" }
        state.containerHook(0, 2)
        mock.fire("UI_ERROR_MESSAGE", 51, "Ese objeto no se puede vender aquí")
        assert(GoldPilotDB.diag.merchantErrors[1].mensaje == "Ese objeto no se puede vender aquí"
            and GoldPilotDB.diag.merchantErrors[1].itemID == 2592, "se guarda el texto de Forever")
        mock.flushTimers()
        assert(not addon.Vendor.unsellable(2592), "al segundo aún puede ser el servidor lento")
        mock.flushTimers()
        assert(addon.Vendor.unsellable(2592) and addon.Deals.items[2592] == nil, "a los 3 s sigue: lista negra")
        assert(not GoldPilotDB.vendorOK or GoldPilotDB.vendorOK[2592] == nil)
    end,

    ["mercader cerrado o confirmación visible a los 3 s: no es un rechazo"] = function(addon, mock)
        local state = setup(addon, mock)
        addon.Scanner.house("Alliance").byItem[2592] = { 5, 100 }
        addon.Deals.evaluate(2592)
        addon.Profit.bought(2592, 100, 500)
        mock.fire("MERCHANT_SHOW")
        state.items["0:2"] = { itemID = 2592, stack = 100, link = "|cffffffff|Hitem:2592|h[Wool]|h|r" }
        state.containerHook(0, 2)
        mock.flushTimers()
        assert(addon.Profit.inStock(2592), "sigue en stock tras la primera comprobación")
        -- El mercader se cierra: la ranura igual no prueba que lo rechace.
        mock.fire("MERCHANT_CLOSED")
        mock.flushTimers()
        assert(not addon.Vendor.unsellable(2592), "con el mercader cerrado no se marca")
        assert(addon.Deals.items[2592] ~= nil, "la ganga sigue")
        assert(addon.Profit.inStock(2592) and addon.Profit.period("today").lost == 0,
            "ni va a pérdidas")
        -- Con el mercader abierto pero una ventana de confirmación del juego, tampoco.
        mock.fire("MERCHANT_SHOW")
        state.containerHook(0, 2)
        mock.flushTimers()
        StaticPopup1 = { IsShown = function() return true end }
        mock.flushTimers()
        StaticPopup1 = nil
        assert(not addon.Vendor.unsellable(2592), "un StaticPopup visible no marca")
        assert(addon.Deals.items[2592] ~= nil, "la ganga sigue con el popup")
        assert(addon.Profit.inStock(2592) and addon.Profit.period("today").lost == 0,
            "tampoco va a pérdidas con el popup")
    end,

    ["una venta lenta que llega antes de 3 s no es un rechazo, ni una bolsa llena"] = function(addon, mock)
        local state = setup(addon, mock)
        mock.items[804] = { name = "Bag", sell = 50, stack = 1, class = 1 }
        mock.fire("MERCHANT_SHOW")
        state.items["0:2"] = { itemID = 2592, stack = 100 }
        state.items["0:3"] = { itemID = 804, stack = 1 }
        state.containerHook(0, 2)
        state.containerHook(0, 3)
        mock.flushTimers()
        state.items["0:2"] = nil
        mock.flushTimers()
        assert(not addon.Vendor.unsellable(2592) and GoldPilotDB.vendorOK[2592] == true)
        assert(not addon.Vendor.unsellable(804), "una bolsa con cosas dentro no se vende, pero no es rechazo")
    end,

}
