local function tradingRows(list)
    local rows = {}
    for _, section in ipairs(list.model and list.model.sections or {}) do
        for _, row in ipairs(section.rows or {}) do rows[#rows + 1] = row end
    end
    return rows
end


return {
    ["trading FIFO parcial, venta externa, orden temporal y deposito excluido"] = function(addon)
        local items, totals = addon.Trading.analyze({
            { t = 1, kind = "buy", name = "Ore", qty = 2, gross = 20 },
            { t = 2, kind = "buy", name = "Ore", qty = 3, gross = 60 },
            { t = 3, kind = "sell", name = "Ore", qty = 4, gross = 100, cut = 5, deposit = 40 },
            { t = 0, kind = "sell", name = "Ore", qty = 2, gross = 30, cut = 0 },
        })
        local ore = items[1]
        assert(ore.name == "Ore" and ore.sold == 6 and ore.resold == 4 and ore.other == 2)
        assert(ore.resaleProfit == 35 and ore.otherIncome == 30)
        assert(ore.stock == 1 and ore.stockCost == 20)
        assert(ore.bought == 5 and ore.spent == 80 and ore.income == 125)
        assert(totals.spent == 80 and totals.income == 125 and totals.balance == 45)
        assert(totals.stockCost == 20)
    end,
    ["trading mismo instante compra antes de venta y devoluciones no afectan"] = function(addon)
        local items = addon.Trading.analyze({
            { t = 10, kind = "sell", name = "Same", qty = 1, gross = 30, cut = 2 },
            { t = 10, kind = "buy", name = "Same", qty = 1, gross = 10 },
            { t = 11, kind = "return", name = "Same", qty = 9, gross = 900 },
            { t = 12, kind = "buy", name = "Ignored", qty = 0, gross = 10 },
        })
        local same = items[1]
        assert(same.resold == 1 and same.other == 0 and same.resaleProfit == 18)
        assert(#items == 1)
    end,
    ["trading aparta compras personales de los totales"] = function(addon)
        local items, totals = addon.Trading.analyze({
            { t = 1, kind = "buy", name = "Personal", qty = 2, gross = 50 },
            { t = 2, kind = "sell", name = "Personal", qty = 1, gross = 40, cut = 2 },
            { t = 1, kind = "buy", name = "Trade", qty = 1, gross = 10 },
        }, { Personal = true })
        local byName = {}
        for _, item in ipairs(items) do byName[item.name] = item end
        assert(byName.Personal.personal and totals.personalSpent == 50)
        assert(totals.spent == 10 and totals.income == 0 and totals.balance == -10)
        assert(totals.resaleProfit == 0 and totals.stockCost == 10)
    end,
    ["trading analyze con periodo y personaje mantiene el FIFO de todo el historial"] = function(addon)
        local entries = {
            { t = 100, char = "Alt", kind = "buy", name = "Ore", itemID = 25, qty = 4, gross = 40, net = -40 },
            { t = 200, char = "Player", kind = "buy", name = "Ore", qty = 2, gross = 60, net = -60 },
            { t = 300, char = "Player", kind = "sell", name = "Ore", qty = 3, gross = 90, cut = 5, deposit = 10, net = 95 },
            { t = 400, char = "Alt", kind = "sell", name = "Ore", qty = 1, gross = 40, cut = 2, net = 38 },
            { t = 500, char = "Player", kind = "return", name = "Ore", qty = 1, net = 0 },
        }
        local items, totals = addon.Trading.analyze(entries, nil, { since = 250, char = "Player" })
        assert(#items == 1)
        local ore = items[1]
        assert(ore.active and ore.bought == 0 and ore.spent == 0 and ore.sold == 3 and ore.income == 85)
        assert(ore.gross == 90 and ore.cut == 5 and ore.deposit == 10 and ore.net == 95)
        assert(ore.balance == 95 and ore.chars.Player == 95 and ore.returned == 1)
        assert(ore.resold == 3 and ore.resaleProfit == 55 and ore.other == 0)
        assert(ore.stock == 2 and ore.stockCost == 60)
        assert(totals.spent == 0 and totals.income == 85 and totals.balance == 85)
        assert(totals.gross == 90 and totals.cut == 5 and totals.deposit == 10 and totals.net == 95)
        assert(totals.ledgerBalance == 95 and totals.resaleProfit == 55 and totals.stockCost == 60)
        local full = addon.Trading.analyze(entries)
        local all = full[1]
        assert(all.bought == 6 and all.spent == 100 and all.sold == 4 and all.income == 123)
        assert(all.gross == 130 and all.cut == 7 and all.net == 133 and all.balance == 33)
        assert(all.resold == 4 and all.resaleProfit == 83 and all.returned == 1)
        assert(all.stock == 2 and all.stockCost == 60)
    end,
    ["trading analyze sin personaje filtra por fecha y deja el stock de toda la cuenta"] = function(addon)
        local items, totals = addon.Trading.analyze({
            { t = 10, char = "A", kind = "buy", name = "Herb", qty = 5, gross = 50, net = -50 },
            { t = 20, char = "A", kind = "sell", name = "Herb", qty = 2, gross = 40, cut = 2, net = 38 },
            { t = 30, char = "B", kind = "sell", name = "Herb", qty = 1, gross = 25, cut = 1, deposit = 2, net = 26 },
            { t = 5, char = "A", kind = "buy", name = "Old", qty = 1, gross = 7, net = -7 },
        }, nil, { since = 15 })
        local byName = {}
        for _, item in ipairs(items) do byName[item.name] = item end
        local herb, old = byName.Herb, byName.Old
        assert(herb.active and herb.bought == 0 and herb.spent == 0 and herb.sold == 3)
        assert(herb.gross == 65 and herb.cut == 3 and herb.deposit == 2 and herb.net == 64)
        assert(herb.resold == 3 and herb.resaleProfit == 32)
        assert(herb.chars.A == 38 and herb.chars.B == 26 and herb.balance == 64)
        assert(old and not old.active and old.stock == 1 and old.stockCost == 7)
        assert(totals.spent == 0 and totals.income == 62 and totals.net == 64)
        assert(totals.ledgerBalance == 64 and totals.stockCost == 27)
    end,
    ["trading UI registra Comercio, cambia periodo y ambito y ajusta las metricas"] = function(addon)
        local previousDB, previousChar = GoldPilotDB, GoldPilotCharDB
        GoldPilotDB = { ledger = { [1970] = {
            { t = 199980, char = "Player", kind = "buy", name = "Mixed", itemID = 25, qty = 2, gross = 20, net = -20 },
            { t = 199981, char = "Alt", kind = "sell", name = "Mixed", qty = 2, gross = 70, cut = 3, deposit = 4, net = 71 },
            { t = 199982, char = "Player", kind = "sell", name = "Mixed", qty = 1, gross = 40, cut = 2, net = 38 },
            { t = 199983, char = "Player", kind = "return", name = "Mixed", qty = 1, net = 0 },
            { t = 199984, char = "Player", kind = "sell", name = "Sold", itemID = 26, qty = 1, gross = 40, cut = 2, net = 38 },
            { t = 199985, char = "Alt", kind = "sell", name = "AltOnly", itemID = 27, qty = 1, gross = 10, cut = 0, net = 10 },
            { t = 199986, char = "Player", kind = "buy", name = "Bought", itemID = 29, qty = 3, gross = 30, net = -30 },
            { t = -1000000, char = "Player", kind = "sell", name = "Mid", itemID = 28, qty = 1, gross = 60, cut = 0, net = 60 },
        } } }
        GoldPilotCharDB = {}
        addon.Main:show()
        local order = addon.Main.tabOrder
        local trading, zones
        for i, tab in ipairs(order) do
            if tab == "trading" then trading = i elseif tab == "zones" then zones = i end
        end
        assert(trading and zones == trading + 1 and not addon.Main.pages.ledger)
        addon.Main.tabsBar:select("trading")
        local ui = addon.TradingUI
        assert(ui.filter == "all" and ui.period == 30 and ui.account and GoldPilotCharDB.ledgerAccount == true)
        assert(ui.filterButton:GetText() == addon.L.TRADING_FILTER_ALL)
        assert(ui.periodButton:GetText() == addon.L.LEDGER_PERIOD_30)
        assert(ui.scopeButton:GetText() == addon.L.INVENTORY_SCOPE_ACCOUNT)
        assert(#tradingRows(ui.widgets.list) == 5)
        local sectionKeys = {}
        for _, section in ipairs(ui.widgets.list.model.sections) do sectionKeys[section.key] = true end
        assert(sectionKeys.gain and sectionKeys.stock)
        assert(ui.widgets.metrics.items[1].value.value == addon.Theme.money(217))
        assert(ui.widgets.metrics.items[2].value.value == addon.Theme.money(50))
        assert(ui.widgets.metrics.items[3].value.value == "+" .. addon.Theme.money(47))
        assert(ui.widgets.metrics.items[4].value.value == addon.Theme.money(30))
        assert(ui.widgets.metrics.items[5].value.value == "+" .. addon.Theme.money(167))
        ui.periodButton:Choose(0)
        assert(GoldPilotCharDB.ledgerPeriod == 0 and #tradingRows(ui.widgets.list) == 4)
        ui.periodButton:Choose(7)
        assert(GoldPilotCharDB.ledgerPeriod == 7 and ui.periodButton:GetText() == addon.L.LEDGER_PERIOD_7)
        assert(#tradingRows(ui.widgets.list) == 4 and ui.widgets.metrics.items[1].value.value == addon.Theme.money(157))
        ui.periodButton:Choose(30)
        assert(GoldPilotCharDB.ledgerPeriod == 30 and #tradingRows(ui.widgets.list) == 5)
        ui.scopeButton:Choose(false)
        assert(GoldPilotCharDB.ledgerAccount == false and ui.scopeButton:GetText() == addon.L.INVENTORY_SCOPE_CHARACTER)
        assert(#tradingRows(ui.widgets.list) == 4 and ui.widgets.metrics.items[1].value.value == addon.Theme.money(136))
        local names = {}
        for _, row in ipairs(tradingRows(ui.widgets.list)) do names[row.item.name] = true end
        assert(not names.AltOnly and names.Mixed)
        ui.scopeButton:Choose(true)
        assert(#tradingRows(ui.widgets.list) == 5)
        ui.filterButton:Choose("resale")
        assert(GoldPilotCharDB.tradingFilter == "resale" and #tradingRows(ui.widgets.list) == 2)
        ui.filterButton:Choose("stock")
        assert(GoldPilotCharDB.tradingFilter == "stock" and #tradingRows(ui.widgets.list) == 1)
        assert(tradingRows(ui.widgets.list)[1].item.name == "Bought")
        assert(tradingRows(ui.widgets.list)[1].meta == string.format(addon.L.TRADING_STOCK_ROW, 3))
        ui.filterButton:Choose("personal")
        assert(GoldPilotCharDB.tradingFilter == "personal" and #tradingRows(ui.widgets.list) == 0)
        GoldPilotCharDB.tradingFilter = "all"
        ui:refresh()
        GoldPilotDB, GoldPilotCharDB = previousDB, previousChar
    end,
    ["trading UI muestra la ficha unida con ventas, recompra y movimientos del libro"] = function(addon)
        local previousDB, previousChar = GoldPilotDB, GoldPilotCharDB
        GoldPilotDB = { ledger = { [1970] = {
            { t = 199980, char = "Player", kind = "buy", name = "Mixed", itemID = 25, qty = 2, gross = 20, net = -20 },
            { t = 199981, char = "Alt", kind = "sell", name = "Mixed", qty = 2, gross = 70, cut = 3, deposit = 4, net = 71 },
            { t = 199982, char = "Player", kind = "sell", name = "Mixed", qty = 1, gross = 40, cut = 2, net = 38 },
            { t = 199983, char = "Player", kind = "return", name = "Mixed", qty = 1, net = 0 },
            { t = 199984, char = "Player", kind = "sell", name = "Sold", itemID = 26, qty = 1, gross = 40, cut = 2, net = 38 },
            { t = 199985, char = "Player", kind = "buy", name = "Bought", itemID = 29, qty = 3, gross = 30, net = -30 },
        } } }
        GoldPilotCharDB = {}
        addon.Main:show()
        addon.Main.tabsBar:select("trading")
        local ui, list = addon.TradingUI, addon.TradingUI.widgets.list
        local function selectItem(name)
            for _, row in ipairs(tradingRows(list)) do
                if row.item.name == name then ui.selectedName = name; ui:refresh(); return row end
            end
            error("No se encontro " .. name)
        end
        local row = selectItem("Mixed")
        local detail, textParts = row.detail(row), {}
        for _, line in ipairs(detail.lines) do textParts[#textParts + 1] = line.text end
        local text = table.concat(textParts, " ")
        assert(text:find(addon.L.LEDGER_SALES, 1, true) and text:find(addon.L.LEDGER_PURCHASES, 1, true), text)
        assert(text:find(string.format(addon.L.TRADING_RESOLD, 2), 1, true), text)
        assert(text:find(addon.L.LEDGER_RETURNED, 1, true) and text:find(addon.L.LEDGER_BY_CHARACTER, 1, true), text)
        assert(text:find(addon.L.LEDGER_RECENT, 1, true))
        assert(text:find(string.format(addon.L.LEDGER_SALE, 1), 1, true))
        assert(not text:find(string.format(addon.L.LEDGER_PURCHASE, 2), 1, true))
        assert(ui.selectedName == "Mixed")
        ui.scopeButton:Choose(false)
        row = selectItem("Mixed"); detail, textParts = row.detail(row), {}
        for _, line in ipairs(detail.lines) do textParts[#textParts + 1] = line.text end
        text = table.concat(textParts, " ")
        assert(ui.selectedName == "Mixed" and not text:find(addon.L.LEDGER_BY_CHARACTER, 1, true))
        row = selectItem("Sold"); detail, textParts = row.detail(row), {}
        for _, line in ipairs(detail.lines) do textParts[#textParts + 1] = line.text end
        text = table.concat(textParts, " ")
        assert(text:find(addon.L.LEDGER_SALES, 1, true) and not text:find(addon.L.LEDGER_PURCHASES, 1, true))
        assert(text:find(string.format(addon.L.TRADING_OTHER, 1), 1, true), text)
        row = selectItem("Bought"); detail, textParts = row.detail(row), {}
        for _, line in ipairs(detail.lines) do textParts[#textParts + 1] = line.text end
        text = table.concat(textParts, " ")
        assert(text:find(addon.L.LEDGER_PURCHASES, 1, true) and not text:find(addon.L.LEDGER_SALES, 1, true))
        assert(text:find(string.format(addon.L.TRADING_UNSOLD, 3), 1, true), text)
        GoldPilotDB, GoldPilotCharDB = previousDB, previousChar
    end,
    ["trading UI textos vacios de registros y de periodo"] = function(addon)
        local previousDB, previousChar = GoldPilotDB, GoldPilotCharDB
        GoldPilotDB = { ledger = { [1970] = { { t = -5000000, char = "Player", kind = "sell",
            name = "Old", qty = 1, gross = 100, net = 95 } } } }
        GoldPilotCharDB = { ledgerPeriod = 7 }
        addon.Main:show()
        addon.Main.tabsBar:select("trading")
        local ui = addon.TradingUI
        assert(#tradingRows(ui.widgets.list) == 0)
        assert(ui.widgets.list.model.empty.title == addon.L.LEDGER_EMPTY_PERIOD)
        GoldPilotDB.ledger[1970] = {}
        ui:refresh()
        assert(ui.selectedName == nil and ui.widgets.list.model.empty.title == addon.L.TRADING_EMPTY)
        GoldPilotDB, GoldPilotCharDB = previousDB, previousChar
    end,
    ["trading UI aparta un objeto personal y no cambia nada en combate"] = function(addon, mock)
        local previousDB, previousChar = GoldPilotDB, GoldPilotCharDB
        GoldPilotDB = { ledger = { [1970] = {
            { t = 199990, char = "Player", kind = "buy", name = "Ore", itemID = 25, qty = 2, gross = 20, net = -20 },
            { t = 199991, char = "Player", kind = "sell", name = "Ore", qty = 1, gross = 30, cut = 1, deposit = 2, net = 31 },
        } } }
        GoldPilotCharDB = {}
        addon.Main:show()
        addon.Main.tabsBar:select("trading")
        local ui, list = addon.TradingUI, addon.TradingUI.widgets.list
        assert(#tradingRows(list) == 1)
        ui.selectedName = "Ore"
        ui:refresh()
        local row = tradingRows(list)[1]
        local detail = row.detail(row)
        assert(detail.buttons[1].text == addon.L.TRADING_MARK_PERSONAL)
        row.detail(row).buttons[1].onClick()
        assert(GoldPilotDB.personal.Ore == true and #tradingRows(list) == 0)
        assert(ui.widgets.metrics.items[2].value.value == addon.Theme.money(0))
        GoldPilotCharDB.tradingFilter = "personal"
        ui:refresh()
        assert(#tradingRows(list) == 1 and tradingRows(list)[1].item.name == "Ore")
        local count = #tradingRows(list)
        mock.combat = true
        assert(not ui:refresh())
        ui.filterButton:Choose("all")
        ui.periodButton:Choose(7)
        ui.scopeButton:Choose(false)
        assert(GoldPilotCharDB.tradingFilter == "personal" and GoldPilotCharDB.ledgerPeriod == 30)
        assert(GoldPilotCharDB.ledgerAccount == true and #tradingRows(list) == count)
        mock.combat = false
        GoldPilotDB, GoldPilotCharDB = previousDB, previousChar
    end,
}
