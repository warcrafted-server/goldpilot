-- Un día fijo a mediodía para que las semanas y los meses no dependan de cuándo se ejecute.
local function fixedTime(year, month, day)
    local stamp = os.time({ year = year, month = month, day = day, hour = 12 })
    time = function() return stamp end
    return stamp
end

local function setup(addon)
    _G.AuctionHouseFrame = nil
    GoldPilotDB = {}
    addon.Modules:enableAll()
end

-- Mercader simulado: dos ganchos de UseContainerItem y el error de rechazo del servidor.
local function merchantSetup(addon, mock)
    local state = { items = {} }
    UnitFactionGroup = function() return "Alliance" end
    GetTime = function() return 100 end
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
        if target == C_Container then state.containerHook = callback
        elseif target == "UseContainerItem" then state.globalHook = method
        elseif target == "BuybackItem" then state.buybackHook = method end
    end
    BuybackItem = function() end
    GetBuybackItemInfo = function() return "Cobre", "texture", 5, 4 end
    return state
end

return {
    ["profit anota compras y ventas al vendedor con su ganancia y rendimiento"] = function(addon, mock)
        mock.items = {
            [2589] = { name = "Lino", sell = 22, stack = 20, class = 0 },
            [2770] = { name = "Cobre", sell = 10, stack = 10, class = 0 },
        }
        setup(addon)
        local P = addon.Profit
        assert(not P.inStock(2589))
        P.bought(2589, 20, 380)
        assert(P.inStock(2589))
        local today = P.period("today")
        assert(today.bought == 20 and today.spent == 380 and today.sold == 0)
        assert(today.roi == nil, "sin ventas no hay rendimiento")
        local units, profit = P.sold(2589, 20)
        assert(units == 20 and profit == 60)
        today = P.period("today")
        assert(today.sold == 20 and today.revenue == 440 and today.profit == 60)
        assert(today.cost == 380 and today.roi == 16)
        assert(not P.inStock(2589))
        local pending, value, cost = P.pending()
        assert(pending == 0 and value == 0 and cost == 0)
        P.bought(2770, 4, 100)
        pending, value, cost = P.pending()
        assert(pending == 4 and value == 40 and cost == 100)
        local items = P.byItem(1)
        assert(items[1] and items[1].itemID == 2589 and items[1].sold == 20 and items[1].profit == 60)
    end,

    ["profit: semana, mes, weeks y months con fechas fijas"] = function(addon, mock)
        mock.items = { [2589] = { name = "Lino", sell = 22, stack = 20, class = 0 } }
        fixedTime(2026, 12, 1) -- martes: la semana empieza el 30/11
        setup(addon)
        GoldPilotDB.profit.days = {
            ["2026-11-02"] = {  bought = 4, spent = 40, sold = 4, revenue = 80, profit = 40, cost = 41  },
            ["2026-11-25"] = {  bought = 1, spent = 10, sold = 1, revenue = 20, profit = 10, cost = 10  },
            ["2026-11-30"] = {  bought = 2, spent = 20, sold = 2, revenue = 40, profit = 20, cost = 20  },
            ["2026-12-01"] = {  bought = 3, spent = 30, sold = 3, revenue = 60, profit = 30, cost = 30  },
        }
        local P = addon.Profit
        local today = P.period("today")
        assert(today.from == "2026-12-01" and today.to == "2026-12-01" and today.profit == 30)
        local week = P.period("week")
        assert(week.from == "2026-11-30" and week.bought == 5 and week.spent == 50 and week.profit == 50)
        assert(week.roi == 100)
        local month = P.period("month")
        assert(month.from == "2026-12-01" and month.bought == 3 and month.profit == 30)
        local d7, d30 = P.period("d7"), P.period("d30")
        assert(d7.from == "2026-11-25" and d7.bought == 6)
        assert(d30.from == "2026-11-02" and d30.bought == 10)
        assert(P.range("2026-11-02", "2026-11-02").roi == 98, "rendimiento redondeado")

        local weeks = P.weeks(2)
        assert(#weeks == 2)
        assert(weeks[1].from == "2026-11-30" and weeks[1].to == "2026-12-01" and weeks[1].bought == 5)
        assert(weeks[2].from == "2026-11-23" and weeks[2].to == "2026-11-29" and weeks[2].profit == 10)
        assert(weeks[1].label ~= nil and weeks[2].label ~= nil)

        local months = P.months(2)
        assert(#months == 2)
        assert(months[1].from == "2026-12-01" and months[1].bought == 3 and months[1].label == "12/2026")
        assert(months[2].from == "2026-11-01" and months[2].to == "2026-11-31")
        assert(months[2].bought == 7 and months[2].profit == 70 and months[2].roi == 99)
        assert(#P.months(13) == 13)
    end,

    ["profit: el rechazo del mercader pasa el stock a pérdidas y lo saca"] = function(addon, mock)
        mock.items = { [2770] = { name = "Cobre", sell = 10, stack = 10, class = 0 } }
        GoldPilotDB = { settings = {} }
        local state = merchantSetup(addon, mock)
        addon.Modules:enableAll()
        addon.Profit.bought(2770, 4, 100)
        assert(addon.Profit.inStock(2770))
        mock.fire("MERCHANT_SHOW")
        state.items["0:1"] = { itemID = 2770, stack = 4, link = "|cffffffff|Hitem:2770|h[Cobre]|h|r" }
        state.containerHook(0, 1)
        ERR_VENDOR_DOESNT_BUY = "The merchant does not buy that item."
        mock.fire("UI_ERROR_MESSAGE", 52, ERR_VENDOR_DOESNT_BUY)
        local today = addon.Profit.period("today")
        assert(today.lost == 100 and today.lostQty == 4, "todo el coste va a pérdidas")
        assert(today.sold == 0 and today.failed == 0)
        assert(not addon.Profit.inStock(2770), "sale del stock")
        local pending, value, cost = addon.Profit.pending()
        assert(pending == 0 and value == 0 and cost == 0)
        -- Un segundo rechazo del mismo objeto no vuelve a contar la pérdida.
        state.items["0:1"] = { itemID = 2770, stack = 4 }
        state.containerHook(0, 1)
        mock.fire("UI_ERROR_MESSAGE", 52, ERR_VENDOR_DOESNT_BUY)
        assert(addon.Profit.period("today").lost == 100)
    end,

    ["profit: vender una ganga y recomprarla deja el registro como antes"] = function(addon, mock)
        mock.items = { [2770] = { name = "Cobre", sell = 30, stack = 10, class = 0 } }
        GoldPilotDB = { settings = {} }
        local state = merchantSetup(addon, mock)
        GetBuybackItemLink = function() return "|cffffffff|Hitem:2770|h[Cobre]|h|r" end
        addon.Modules:enableAll()
        addon.Profit.bought(2770, 4, 100)
        local before = addon.Profit.period("today")
        assert(before.bought == 4 and before.spent == 100 and before.sold == 0)
        mock.fire("MERCHANT_SHOW")
        state.items["0:1"] = { itemID = 2770, stack = 4, link = "|cffffffff|Hitem:2770|h[Cobre]|h|r" }
        state.containerHook(0, 1)
        state.items["0:1"] = nil
        mock.flushTimers()
        local sold = addon.Profit.period("today")
        assert(sold.sold == 4 and sold.revenue == 120 and sold.profit == 20 and sold.cost == 100,
            "la venta se anota: " .. tostring(sold.sold) .. "/" .. tostring(sold.revenue) ..
            "/" .. tostring(sold.profit))
        assert(not addon.Profit.inStock(2770))
        state.buybackHook(1)
        GetBuybackItemLink = nil
        local after = addon.Profit.period("today")
        assert(after.bought == 4 and after.spent == 100, "la compra sigue")
        assert(after.sold == 0 and after.revenue == 0 and after.profit == 0 and after.cost == 0,
            "la venta se deshace: " .. tostring(after.sold) .. "/" .. tostring(after.revenue) ..
            "/" .. tostring(after.profit))
        assert(addon.Profit.inStock(2770), "las unidades vuelven al stock")
        local pending, value, cost = addon.Profit.pending()
        assert(pending == 4 and value == 120 and cost == 100)
    end,

    ["profit: solo cuentan las unidades compradas con GoldPilot y hay resumen al cerrar"] = function(addon, mock)
        mock.items = { [2589] = { name = "Lino", sell = 22, stack = 20, class = 0 } }
        GoldPilotDB = { settings = {} }
        local state = merchantSetup(addon, mock)
        addon.Modules:enableAll()
        -- 10 compradas con GoldPilot dentro de un montón de 25 (15 de fuera).
        addon.Profit.bought(2589, 10, 190)
        mock.fire("MERCHANT_SHOW")
        mock.flushTimers() -- la lectura de precios del vendedor, ajena a lo que se prueba
        assert(addon.Merchant.open, "mercader abierto")
        assert(not addon.safeMode, "sin modo seguro")
        state.items["0:2"] = { itemID = 2589, stack = 25, link = "|cffffffff|Hitem:2589|h[Lino]|h|r" }
        state.containerHook(0, 2)
        assert(state.containerHook ~= nil)
        local okInfo, info = addon.Compat.call("C_Container.GetContainerItemInfo", 0, 2)
        assert(okInfo and info and info.stackCount == 25, "info de la ranura")
        local okID, id = addon.Compat.call("C_Container.GetContainerItemID", 0, 2)
        assert(okID and id == 2589, "id de la ranura")
        assert(addon.Valuation.vendor(2589) ~= nil and addon.Valuation.vendor(2589).price == 22, "precio de vendedor")
        assert(addon.Profit.inStock(2589), "en stock antes de vender")
        local calls = 0
        local originalSold = addon.Profit.sold
        addon.Profit.sold = function(...) calls = calls + 1; return originalSold(...) end
        local ledgerCalls = 0
        local originalVendorSale = addon.Ledger.vendorSale
        addon.Ledger.vendorSale = function(...) ledgerCalls = ledgerCalls + 1; return originalVendorSale(...) end
        assert(#mock.timers == 1, "pendiente programado: " .. #mock.timers)
        state.items["0:2"] = nil -- el mercader se lo ha llevado entero
        mock.flushTimers()
        assert(calls == 1, "sold llamado una vez: " .. calls .. " ledger " .. ledgerCalls
            .. " open " .. tostring(addon.Merchant.open))
        local today = addon.Profit.period("today")
        assert(today.sold == 10 and today.revenue == 220 and today.profit == 30,
            "solo cuentan las 10 compradas: " .. tostring(today.sold) .. "/" .. tostring(today.bought) .. "/" .. tostring(today.spent) .. "/" .. tostring(today.revenue))
        assert(not addon.Profit.inStock(2589))
        mock.fire("MERCHANT_CLOSED")
        mock.flushTimers()
        assert(mock.output[#mock.output]:find(string.format(addon.L.PROFIT_VISIT, 10,
            addon.Profit.money(30), addon.Profit.money(30)), 1, true) ~= nil,
            "resumen de la visita en el chat")
        -- La visita siguiente empieza a cero.
        mock.fire("MERCHANT_SHOW")
        assert(addon.Profit.visit.sold == 0 and addon.Profit.visit.profit == 0)
    end,

    ["profit: una compra cancelada en Sniper cuenta como fallida"] = function(addon, mock)
        mock.items = { [2589] = { name = "Lino", sell = 22, stack = 20, class = 0 } }
        GetMoney = function() return 1000000 end
        C_AuctionHouse = {
            MakeItemKey = function(itemID, level) return { itemID = itemID, itemLevel = level or 0 } end,
            GetItemKeyInfo = function() return { isCommodity = true } end,
            StartCommoditiesPurchase = function() return true end,
            ConfirmCommoditiesPurchase = function() end,
            CancelCommoditiesPurchase = function() end,
        }
        GoldPilotDB = { settings = {} }
        addon.Modules:enableAll()
        local deal = { itemID = 2589, min = 440, vendor = 22, qty = 20, buyQty = 20, buyCost = 440,
            buyProfit = 60, isCommodity = true, name = "Lino", kind = "deal" }
        addon.Sniper:buy(deal, false)
        assert(addon.Sniper.buying ~= nil)
        mock.fire("COMMODITY_PRICE_UPDATED", 2589, 999999)
        assert(addon.Sniper.buying == nil, "la compra se cancela")
        local today = addon.Profit.period("today")
        assert(today.failed == 1)
        assert(today.bought == 0 and today.lost == 0, "el seguro no compró ni perdió nada")
    end,

    ["profit: poda los días de más de 400 y conserva los recientes"] = function(addon, mock)
        fixedTime(2026, 12, 1)
        setup(addon)
        GoldPilotDB.profit.days = {
            ["2025-10-01"] = {  bought = 1, spent = 1  },
            ["2025-12-01"] = {  bought = 1, spent = 1  },
            ["2026-12-01"] = {  bought = 1, spent = 1  },
        }
        addon.Profit.prune()
        assert(GoldPilotDB.profit.days["2025-10-01"] == nil, "más de 400 días")
        assert(GoldPilotDB.profit.days["2025-12-01"] ~= nil)
        assert(GoldPilotDB.profit.days["2026-12-01"] ~= nil)
    end,

    ["ganancias: el comando abre la pestaña de la subasta con la subasta abierta"] = function(addon, mock)
        mock.items = { [2589] = { name = "Lino", sell = 22, stack = 20, class = 0 } }
        GoldPilotDB = { settings = {} }
        addon.Modules:enableAll()
        local auction = mock.auctionHouseFrame()
        _G.AuctionHouseFrame = auction
        mock.fire("ADDON_LOADED", "Blizzard_AuctionHouseUI")
        addon.Profit.bought(2589, 20, 380)
        SlashCmdList.GOLDPILOT("ganancias")
        local ui = addon.ProfitUI
        assert(ui.tab ~= nil and ui.frame:IsShown())
        assert(auction.displayMode == ui.DISPLAY_MODE)
        assert(not addon.Tabs.anyShown(), "es pasiva: no arranca la vigilancia")
        ui:render(ui.frame)
        assert(ui.frame.rows[1] and ui.frame.rows[1].entry ~= nil)
        assert(ui.frame.panel.background and ui.frame.metricsBand.background,
            "la pestaña de ganancias de la subasta mantiene los paneles AuctionSkin")
        assert(ui.frame.status:GetText():find(addon.L.PROFIT_PERIOD_TODAY, 1, true) ~= nil)
        local labels = {}
        for _, entry in ipairs(ui.frame.periodButton.getOptions()) do labels[entry.value] = entry.label end
        assert(labels.week == addon.L.PROFIT_PERIOD_WEEK and labels.month == addon.L.PROFIT_PERIOD_MONTH)
        assert(labels.d7 == addon.L.PROFIT_PERIOD_7 and labels.d30 == addon.L.PROFIT_PERIOD_30)
        ui.frame.periodButton:Choose("d30")
        ui:render(ui.frame)
        assert(ui.period == "d30" and ui.frame.periodButton.value == addon.L.PROFIT_PERIOD_30
            and ui.frame.status:GetText():find(addon.L.PROFIT_PERIOD_30, 1, true))
    end,

    ["ganancias: la ventana /gpilot tiene la pestaña con el informe"] = function(addon, mock)
        mock.items = { [2589] = { name = "Lino", sell = 22, stack = 20, class = 0 } }
        fixedTime(2026, 12, 1)
        setup(addon)
        addon.Profit.bought(2589, 20, 380)
        addon.Profit.sold(2589, 20)
        SlashCmdList.GOLDPILOT("profit")
        local ui = addon.ProfitUI
        assert(addon.Main.activeTab == "profit" and addon.Main.pages.profit,
            tostring(addon.Main.activeTab) .. "/" .. tostring(addon.Main.pages.profit) .. "/" .. tostring(addon.Main.frame))
        assert(addon.Main.tabsBar.buttons[5].name == "profit")
        assert(addon.Main.tabsBar.buttons[5].label == addon.L.TAB_PROFIT)
        assert(ui.mainFrame and not ui.mainFrame.hidden)
        ui:render(ui.mainFrame)
        assert(ui.mainFrame.rows[1] and ui.mainFrame.rows[1].entry ~= nil)
        assert(ui.mainFrame.panel.bg and ui.mainFrame.metricsBand.bg,
            "la ventana principal usa paneles nativos marrones")
        assert(ui.mainFrame.panel.card == "plain" and ui.mainFrame.metricsBand.card == "plain")
        local metricsPoint, contentPoint = ui.mainFrame.metrics.points[1], ui.mainFrame.points[1]
        assert(metricsPoint[1] == "TOPLEFT" and metricsPoint[4] == 12 and metricsPoint[5] == -8
            and contentPoint[1] == "TOPLEFT" and contentPoint[4] == 2 and contentPoint[5] == -36
            and ui.mainFrame.metrics.height == 50,
            "Ganancias alinea las cifras con las otras pestañas bajo el corte y el retrato")
        assert(ui.mainFrame.headers.name.wordWrap == false and ui.mainFrame.headers.profit.wordWrap == false,
            "cabeceras del informe en una línea")
        assert(ui.mainFrame.headers.profit.value == addon.L.PROFIT_COL_PROFIT)
        assert(ui.mainFrame.periodButton and not ui.mainFrame.periodButtons)
        assert(ui.mainFrame.rows[1].selection ~= nil)
        assert(ui.mainFrame.status:GetText():find(addon.L.PROFIT_PERIOD_TODAY, 1, true) ~= nil)
        -- El selector cambia la tabla a semanas y meses.
        ui.mainFrame.groupButton:Choose("weeks")
        ui:render(ui.mainFrame)
        assert(ui.group == "weeks" and ui.mainFrame.rows[1].entry.label ~= nil)
        ui.mainFrame.groupButton:Choose("months")
        ui:render(ui.mainFrame)
        assert(ui.group == "months" and ui.mainFrame.rows[1].entry.label ~= nil)
        assert(ui.mainFrame.groupButton.value == addon.L.PROFIT_GROUP_MONTHS)
        -- En combate no se redibuja.
        mock.combat = true
        assert(not ui:render(ui.mainFrame))
        mock.combat = false
    end,
}
