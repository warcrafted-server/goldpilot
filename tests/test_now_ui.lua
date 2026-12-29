local function setCards(addon, cards)
    addon.Refresh.invalidate("now")
    addon.Advice.build = function(context)
        addon.NowUI.lastAdviceContext = context
        return { cards = cards, totals = { now = 25, mail = 10, elsewhere = 15 } }
    end
    addon.NowUI:refresh()
end

local function card(id, fields)
    fields = fields or {}
    fields.id = id
    fields.kind = fields.kind or "action"
    fields.gain = fields.gain or 50
    fields.confidence = fields.confidence or 0.8
    fields.count = fields.count == nil and 2 or fields.count
    fields.items = fields.items or {}
    return fields
end

local function listWidget(addon)
    return addon.NowUI.widgets.list
end

local function modelRows(widget)
    local rows = {}
    for _, section in ipairs(widget.model.sections or {}) do
        for _, row in ipairs(section.rows or {}) do rows[#rows + 1] = row end
    end
    return rows
end

local function firstRow(widget)
    return modelRows(widget)[1]
end

local function renderedRows(widget)
    local rows = {}
    for _, row in ipairs(widget.rows.used or {}) do rows[#rows + 1] = row end
    return rows
end

local function renderedRow(widget, key)
    for _, row in ipairs(widget.rows.used or {}) do
        if row.key == key then return row end
    end
end

local function renderedHeader(widget, group)
    for _, header in ipairs(widget.headers.used or {}) do
        if header.group == group then return header end
    end
end

local function detailText(widget)
    local parts = {}
    for _, head in ipairs(widget.heads.used or {}) do parts[#parts + 1] = head.value or "" end
    for _, paragraph in ipairs(widget.paragraphs.used or {}) do parts[#parts + 1] = paragraph.value or "" end
    for _, entry in ipairs(widget.entries.used or {}) do
        parts[#parts + 1] = entry.label.value or ""
        if entry.meta.value and entry.meta.value ~= "" then parts[#parts + 1] = entry.meta.value end
        if entry.sub.value and entry.sub.value ~= "" then parts[#parts + 1] = entry.sub.value end
    end
    return table.concat(parts, " ")
end

local function visibleButtons(widget)
    local result = {}
    if widget.detail.hidden then return result end
    for _, button in ipairs(widget.detail.buttons or {}) do
        if not button.hidden then result[#result + 1] = button end
    end
    return result
end

return {
    ["Now abre inicialmente y muestra el estado vacío si no hay consejos"] = function(addon)
        GoldPilotDB = { prices = {} }
        addon.Main:show()
        assert(addon.Main.activeTab == "now")
        local widget = listWidget(addon)
        assert(widget and addon.NowUI.list == widget)
        assert(#widget.model.sections == 0)
        assert(widget.empty.title.value == addon.L.NOW_EMPTY_SCAN and widget.empty.hidden == false)
        assert(widget.list.hidden == true and widget.detail.hidden == true)
        assert(addon.NowUI.selected == nil and widget.selectedKey == nil)
        assert(#visibleButtons(widget) == 0)
        GoldPilotDB.prices = { h = { item = {} } }
        addon.NowUI:refresh()
        assert(widget.empty.title.value == addon.L.NOW_EMPTY)
    end,
    ["Now conserva la selección, la pinta y la repone cuando desaparece"] = function(addon)
        addon.Main:show()
        setCards(addon, { card("auction"), card("vendor") })
        local widget = listWidget(addon)
        assert(widget.selectedKey == "auction||")
        assert(#widget.model.sections == 2)
        assert(widget.model.sections[1].key == "auction"
            and widget.model.sections[1].title == addon.L.NOW_SECTION_AUCTION)
        assert(#widget.model.sections[1].rows == 1)
        local auctionRow = renderedRow(widget, "auction||")
        local vendorRow = renderedRow(widget, "vendor||")
        assert(auctionRow.selectedTexture.hidden == false and vendorRow.selectedTexture.hidden == true)
        assert(auctionRow.label.value == string.format(addon.L.NOW_AUCTION, 2))
        assert(auctionRow.meta.value == "+" .. addon.Theme.money(50))
        assert(auctionRow.data.subtitle == addon.L.NOW_REASON_AUCTION)
        assert(auctionRow.icon.texture == "Interface/Icons/INV_Misc_Coin_01")
        local header = renderedHeader(widget, "auction")
        assert(header.label.value == addon.L.NOW_SECTION_AUCTION and header.count.value == "1")
        assert(widget.model.sections[1].color == nil)
        assert(header.label.color[1] == 1 and header.label.color[2] == 0.82 and header.label.color[3] == 0)
        assert(addon.NowUI.selected.card.id == "auction")
        vendorRow.scripts.OnClick(vendorRow)
        assert(widget.selectedKey == "vendor||")
        assert(addon.NowUI.selected.card.id == "vendor")
        assert(renderedRow(widget, "vendor||").selectedTexture.hidden == false)
        setCards(addon, { card("vendor"), card("auction") })
        assert(widget.selectedKey == "vendor||")
        setCards(addon, { card("auction") })
        assert(widget.selectedKey == "auction||")
    end,
    ["Now pliega y despliega las secciones de la lista"] = function(addon)
        addon.Main:show()
        setCards(addon, { card("auction"), card("vendor") })
        local widget = listWidget(addon)
        assert(#renderedRows(widget) == 2)
        local header = renderedHeader(widget, "auction")
        assert(header.isCollapsed == false)
        header.scripts.OnClick(header)
        assert(widget.collapsed.auction == true)
        local collapsed = renderedHeader(widget, "auction")
        assert(collapsed.isCollapsed == true)
        assert(renderedRow(widget, "auction||") == nil and #renderedRows(widget) == 1)
        collapsed.scripts.OnClick(collapsed)
        assert(widget.collapsed.auction == false)
        assert(renderedRow(widget, "auction||") ~= nil and #renderedRows(widget) == 2)
    end,
    ["Now limita a seis filas y bloquea refresco durante combate"] = function(addon, mock)
        addon.Main:show()
        local cards = {
            card("auction"), card("vendor"), card("mail", { count = 1 }),
            card("mail_other", { char = "Alt1", count = 1 }),
            card("elsewhere", { char = "Alt1", where = "bank", count = 1 }),
            card("elsewhere", { char = "Alt2", where = "bags", count = 1 }),
            card("trend_up", { kind = "info" }), card("trend_down", { kind = "info" }),
        }
        setCards(addon, cards)
        local widget = listWidget(addon)
        assert(#modelRows(widget) == 6)
        assert(renderedRow(widget, "trend_down||") == nil)
        local count = #renderedRows(widget)
        mock.combat = true
        assert(not addon.NowUI:refresh())
        assert(#renderedRows(widget) == count)
        mock.combat = false
    end,
    ["Now dibuja todos los tipos de tarjeta en ambos idiomas"] = function(addon)
        addon.Main:show()
        local originals = addon.L
        local variants = {
            card("auction", { count = 1 }), card("auction", { crowded = true }), card("vendor", { count = 3 }),
            card("mail", { count = 0, gain = 20, seen = 199000 }),
            card("mail", { count = 1, gain = 0, seen = 199000 }),
            card("mail", { count = 2, gain = 20, seen = 0 }), card("mail_other", { char = "Alt", count = 1, gain = 0 }),
            card("elsewhere", { char = "Alt", where = "bank", count = 1, seen = 199000 }),
            card("elsewhere", { char = "Alt", where = "bank", count = 2, seen = 0 }),
            card("elsewhere", { char = "Alt", where = "bags", count = 1, seen = 199000 }),
            card("elsewhere", { char = "Alt", where = "bags", count = 2, seen = 0 }),
            card("trend_up", { kind = "info", gain = 12, count = 1, items = { { itemID = 25, key = "25", qty = 3, value = 12, percent = 18 } } }),
            card("trend_down", { kind = "info", gain = -12, count = 2, items = { { itemID = 25, key = "25", qty = 3, value = -12, percent = -18 } } }),
            card("sell_now", { kind = "info", gain = 20, count = 1,
                items = { { itemID = 25, key = "25", qty = 1, value = 20, percent = 20 } } }),
            card("sell_wait", { kind = "info", gain = -20, count = 2,
                items = { { itemID = 25, key = "25", qty = 1, value = -20, percent = -20 } } }),
            card("zone", { kind = "info", gain = 1900, count = 2, active = 3600, mapID = 6,
                items = { { mapID = 6, value = 1900, active = 3600 } } }),
            card("refresh", { kind = "refresh", gain = 0, count = 1 }),
        }
        for _, language in ipairs({ "enUS", "esES" }) do
            addon.L = addon.LocaleStrings[language]
            for _, fixture in ipairs(variants) do
                setCards(addon, { fixture })
                local widget = listWidget(addon)
                local row = firstRow(widget)
                assert(row and row.title ~= "" and row.subtitle ~= "")
                assert(widget.shown and #widget.shown.lines > 0)
                assert(widget.detail.title.value == row.title)
                assert(detailText(widget) ~= "")
                if fixture.id == "refresh" then
                    assert(row.meta == "")
                    assert(widget.shown.lines[1].kind == "head" and widget.shown.lines[1].text == addon.L.NOW_WHY)
                end
                local shouldShow = fixture.id == "auction" or fixture.id == "vendor" or fixture.id == "elsewhere"
                local inventoryVisible = false
                for _, button in ipairs(visibleButtons(widget)) do
                    if button.value == addon.L.NOW_VIEW_INVENTORY then inventoryVisible = true end
                end
                assert(inventoryVisible == shouldShow)
            end
            local plural = card("auction", { count = 4 })
            setCards(addon, { plural })
            assert(firstRow(listWidget(addon)).title == string.format(addon.L.NOW_AUCTION, 4))
            local singular = card("auction", { count = 1 })
            setCards(addon, { singular })
            assert(firstRow(listWidget(addon)).title == string.format(addon.L.NOW_AUCTION_ONE, 1))
            local vendorPlural = card("vendor", { count = 4 })
            setCards(addon, { vendorPlural })
            assert(firstRow(listWidget(addon)).title == string.format(addon.L.NOW_VENDOR, 4))
            local vendorSingular = card("vendor", { count = 1 })
            setCards(addon, { vendorSingular })
            assert(firstRow(listWidget(addon)).title == string.format(addon.L.NOW_VENDOR_ONE, 1))
            local bagsSeen = card("elsewhere", { char = "Alt", where = "bags", count = 1, seen = 199000 })
            setCards(addon, { bagsSeen })
            local bagsWhy = string.format(addon.L.NOW_WHY_ELSEWHERE, "Alt", addon.L.NOW_PLACE_BAGS,
                addon.Theme.age(1000))
            assert(detailText(listWidget(addon)):find(bagsWhy, 1, true))
            local seen = card("elsewhere", { char = "Alt", where = "bank", count = 1, seen = 0 })
            setCards(addon, { seen })
            assert(firstRow(listWidget(addon)).subtitle == addon.L.NOW_REASON_ELSEWHERE_ONE)
            local bank = addon.L.NOW_PLACE_BANK
            local whereText = string.format(addon.L.NOW_WHY_ELSEWHERE_NEVER, "Alt", bank)
            assert(detailText(listWidget(addon)):find(whereText, 1, true))
            local once = card("elsewhere", { char = "Alt", where = "bank", count = 1, seen = 199000 })
            setCards(addon, { once })
            assert(firstRow(listWidget(addon)).subtitle
                == string.format(addon.L.NOW_REASON_ELSEWHERE_SEEN_ONE, addon.Theme.age(1000)))
            setCards(addon, { card("trend_up", { kind = "info", gain = 12, count = 1 }) })
            assert(firstRow(listWidget(addon)).subtitle
                == string.format(addon.L.NOW_REASON_TREND_ONE, addon.Advice.defaults.trendPercent))
            local sellNowOne = card("sell_now", { kind = "info", gain = 20, count = 1,
                items = { { itemID = 25, key = "25", qty = 1, value = 20, percent = 20 } } })
            setCards(addon, { sellNowOne })
            local widget = listWidget(addon)
            local row = firstRow(widget)
            assert(row.title == addon.L.NOW_SELL_NOW)
            assert(row.subtitle == string.format(addon.L.NOW_REASON_SELL_NOW_ONE, addon.Advice.defaults.timingPercent))
            assert(row.meta == "+" .. addon.Theme.money(20))
            assert(detailText(widget):find("+20%", 1, true))
            assert(detailText(widget):find(addon.L.NOW_WHY_SELL_NOW, 1, true))
            setCards(addon, { card("sell_now", { kind = "info", gain = 20, count = 2,
                items = { { itemID = 25, key = "25", qty = 1, value = 20, percent = 16 } } }) })
            assert(firstRow(listWidget(addon)).subtitle
                == string.format(addon.L.NOW_REASON_SELL_NOW, 2, addon.Advice.defaults.timingPercent))
            local sellWaitOne = card("sell_wait", { kind = "info", gain = -20, count = 1,
                items = { { itemID = 25, key = "25", qty = 1, value = -20, percent = -20 } } })
            setCards(addon, { sellWaitOne })
            widget = listWidget(addon)
            row = firstRow(widget)
            assert(row.title == addon.L.NOW_SELL_WAIT)
            assert(row.subtitle == string.format(addon.L.NOW_REASON_SELL_WAIT_ONE, addon.Advice.defaults.timingPercent))
            assert(row.meta == "-" .. addon.Theme.money(20))
            assert(detailText(widget):find("-20%", 1, true))
            assert(detailText(widget):find(addon.L.NOW_WHY_SELL_WAIT, 1, true))
            setCards(addon, { card("sell_wait", { kind = "info", gain = -20, count = 3,
                items = { { itemID = 25, key = "25", qty = 1, value = -20, percent = -16 } } }) })
            assert(firstRow(listWidget(addon)).subtitle
                == string.format(addon.L.NOW_REASON_SELL_WAIT, 3, addon.Advice.defaults.timingPercent))
            seen.count = 3
            setCards(addon, { seen })
            assert(firstRow(listWidget(addon)).subtitle == string.format(addon.L.NOW_REASON_ELSEWHERE, 3))
        end
        addon.L = originals
    end,
    ["Now muestra cantidades con multiplicación, limpia la ficha de refresh y vacía la lista"] = function(addon)
        addon.Main:show()
        local auction = card("auction", { items = { { itemID = 25, key = "25", qty = 4, value = 100 } } })
        setCards(addon, { auction })
        local widget = listWidget(addon)
        assert(detailText(widget):find("×4", 1, true))
        local refresh = card("refresh", { kind = "refresh", gain = 0 })
        setCards(addon, { refresh })
        local row = firstRow(widget)
        assert(row.meta == "")
        assert(widget.shown.lines[1].kind == "head" and widget.shown.lines[1].text == addon.L.NOW_WHY)
        assert(#widget.entries.used == 0)
        setCards(addon, {})
        assert(addon.NowUI.selected == nil and widget.selectedKey == nil)
        assert(#widget.model.sections == 0 and #visibleButtons(widget) == 0)
        assert(widget.empty.hidden == false and widget.detail.hidden == true)
    end,
    ["Now abre Inventario y activa cuenta solo para otro personaje"] = function(addon)
        addon.Main:show()
        setCards(addon, { card("elsewhere", { char = "Player", where = "bank" }) })
        local buttons = visibleButtons(listWidget(addon))
        assert(#buttons == 1 and buttons[1].value == addon.L.NOW_VIEW_INVENTORY)
        buttons[1].scripts.OnClick(buttons[1])
        assert(addon.Main.activeTab == "inventory" and addon.InventoryUI.account == false)
        addon.Main.tabsBar:select("now")
        setCards(addon, { card("elsewhere", { char = "Alt", where = "bags" }) })
        buttons = visibleButtons(listWidget(addon))
        assert(#buttons == 1 and buttons[1].value == addon.L.NOW_VIEW_INVENTORY)
        buttons[1].scripts.OnClick(buttons[1])
        assert(addon.Main.activeTab == "inventory" and addon.InventoryUI.account == true)
    end,
    ["Now alterna el ámbito, lo guarda y refresca el texto"] = function(addon)
        local original = GoldPilotCharDB
        GoldPilotCharDB = nil
        addon.Main:show()
        setCards(addon, {})
        local button = addon.NowUI.scopeButton
        assert(GoldPilotCharDB.nowAccount == false)
        assert(button.value == addon.L.INVENTORY_SCOPE_CHARACTER)
        assert(button.width == 150 and button.height == 24 and button.x == 16 and button.y == -100)
        assert(addon.NowUI.lastAdviceContext.account == false)
        assert(button.scripts.OnEnter and button.scripts.OnLeave)
        button:Choose(true)
        assert(GoldPilotCharDB.nowAccount == true and button.value == addon.L.INVENTORY_SCOPE_ACCOUNT)
        assert(addon.NowUI.lastAdviceContext.account == true)
        GoldPilotCharDB = original
    end,
    ["Now no alterna el ámbito en combate"] = function(addon, mock)
        local original = GoldPilotCharDB
        GoldPilotCharDB = { nowAccount = false }
        addon.Main:show()
        local button = addon.NowUI.scopeButton
        mock.combat = true
        button:Choose(true)
        assert(GoldPilotCharDB.nowAccount == false)
        assert(button.value == addon.L.INVENTORY_SCOPE_CHARACTER)
        mock.combat = false
        GoldPilotCharDB = original
    end,
    ["Now dibuja el consejo de zona con el nombre del mapa y su lista"] = function(addon)
        addon.Main:show()
        local original = C_Map
        C_Map = { GetMapInfo = function(id) return { name = "Zona " .. id } end }
        local zone = card("zone", { kind = "info", gain = 1900, count = 2, active = 3600, mapID = 6,
            confidence = 0.9, items = { { mapID = 6, value = 1900, active = 3600 },
                { mapID = 5, value = 950, active = 1800 } } })
        setCards(addon, { zone })
        local widget = listWidget(addon)
        local row = firstRow(widget)
        assert(row.title == string.format(addon.L.NOW_ZONE, "Zona 6"))
        assert(row.meta == "+" .. addon.Theme.money(1900) .. addon.L.NOW_PER_HOUR)
        assert(row.subtitle == string.format(addon.L.NOW_REASON_ZONE, 60))
        assert(#visibleButtons(widget) == 0)
        local text = detailText(widget)
        assert(text:find(addon.L.NOW_WHY_ZONE, 1, true))
        assert(text:find(addon.L.NOW_ZONES_TOP, 1, true))
        assert(text:find(string.format(addon.L.NOW_ZONE_LINE, "Zona 6", 60), 1, true))
        assert(text:find(string.format(addon.L.NOW_ZONE_LINE, "Zona 5", 30), 1, true))
        C_Map = nil
        setCards(addon, { zone })
        assert(firstRow(widget).title == string.format(addon.L.NOW_ZONE,
            string.format(addon.L.NOW_ZONE_UNKNOWN, 6)))
        C_Map = original
    end,
    ["Now pasa la sesión y los objetos subastables a los consejos"] = function(addon)
        addon.Main:show()
        GoldPilotCharDB = GoldPilotCharDB or {}
        local session = { char = "Player", last = 200000, maps = {} }
        GoldPilotCharDB.session = session
        setCards(addon, {})
        assert(addon.NowUI.lastAdviceContext.session == session)
        assert(addon.NowUI.lastAdviceContext.auctionable == addon.ItemData.auctionable)
    end,
    ["Now cuenta los correos sin oro, deja la confianza a la derecha y pide abrir el buzón"] = function(addon)
        addon.Main:show()
        local originals = addon.L
        for _, language in ipairs({ "enUS", "esES" }) do
            addon.L = addon.LocaleStrings[language]
            local mail = card("mail", { gain = 0, count = 2, seen = 199000 })
            setCards(addon, { mail })
            local widget = listWidget(addon)
            local expected = string.format(addon.L.NOW_MAIL_COUNT, 2)
            assert(firstRow(widget).meta == expected)
            assert(widget.shown.lines[1].kind == "entry" and widget.shown.lines[1].text == expected
                and widget.shown.lines[1].meta == addon.L.NOW_HIGH)
            assert(detailText(widget):find(addon.L.NOW_MAIL_OPEN, 1, true))
            local expiring = string.format(addon.L.NOW_MAIL_EXPIRES, 10)
            assert(not detailText(widget):find(expiring, 1, true))
            setCards(addon, { card("mail", { gain = 0, count = 2, expires = time() + 10 * 3600 + 60 }) })
            assert(detailText(widget):find(expiring, 1, true), "avisa del correo que caduca")
            setCards(addon, { card("mail", { gain = 0, count = 2, expires = time() + 80 * 3600 }) })
            assert(not detailText(widget):find(addon.L.NOW_MAIL_EXPIRES:match("%%d(.*)"), 1, true))
            local single = card("mail_other", { char = "Alt", gain = 0, count = 1 })
            setCards(addon, { single })
            assert(firstRow(widget).meta == addon.L.NOW_MAIL_COUNT_ONE)
            assert(detailText(widget):find(addon.L.NOW_MAIL_OPEN, 1, true))
            local withGold = card("mail", { gain = 50, count = 2, seen = 199000,
                mails = { { name = "Venta", qty = 1, money = 50 } } })
            setCards(addon, { withGold })
            assert(firstRow(widget).meta == "+" .. addon.Theme.money(50))
            assert(widget.shown.lines[1].meta == addon.L.NOW_HIGH)
            local withGoldText = detailText(widget)
            assert(not withGoldText:find(addon.L.NOW_MAIL_OPEN, 1, true))
            assert(withGoldText:find(addon.L.NOW_MAILS, 1, true))
            assert(withGoldText:find("Venta", 1, true))
            local listed = card("mail", { gain = 0, count = 2, mailCount = 3, seen = 199000,
                mails = { { name = "Venta", qty = 1, money = 0 }, { name = "Devolución", qty = 2, money = 0 } } })
            setCards(addon, { listed })
            assert(firstRow(widget).meta == string.format(addon.L.NOW_MAIL_COUNT, 3))
            local listedText = detailText(widget)
            assert(not listedText:find(addon.L.NOW_MAIL_OPEN, 1, true))
            assert(listedText:find("Devolución ×2", 1, true))
        end
        addon.L = originals
    end,
    ["Now dibuja la fila Fabricar y su botón abre la pestaña craft"] = function(addon, mock)
        addon.Main:show()
        local L = addon.L
        local craft = card("craft", { kind = "info", gain = 700, confidence = 0.85, count = 2,
            profession = "Peletería",
            items = { { itemID = 501, key = 501, qty = 1, value = 700, name = "Otra" },
                { itemID = 500, key = 500, qty = 2, value = 400, name = "Capa" } } })
        setCards(addon, { craft })
        local widget = listWidget(addon)
        local row = firstRow(widget)
        assert(row.title == string.format(L.NOW_CRAFT, 2))
        assert(row.subtitle == L.NOW_REASON_CRAFT)
        assert(row.meta == "+" .. addon.Theme.money(700))
        assert(row.icon == "Interface/Icons/INV_Misc_Gear_01")
        local header = renderedHeader(widget, "craft")
        assert(header.label.color[1] == 1 and header.label.color[2] == 0.82 and header.label.color[3] == 0)
        local buttons = visibleButtons(widget)
        assert(#buttons == 1 and buttons[1].value == L.NOW_OPEN_CRAFT)
        assert(buttons[1].kind == "Button" and buttons[1].action)
        local text = detailText(widget)
        assert(text:find(L.NOW_WHY_CRAFT, 1, true))
        assert(text:find("Otra ×1", 1, true) and text:find("Capa ×2", 1, true))
        local single = card("craft", { kind = "info", gain = 400, confidence = 0.85, count = 1,
            items = { { itemID = 500, key = 500, qty = 1, value = 400, name = "Capa" } } })
        setCards(addon, { single })
        assert(firstRow(widget).title == string.format(L.NOW_CRAFT_ONE, 1))
        assert(#visibleButtons(widget) == 1 and visibleButtons(widget)[1].value == L.NOW_OPEN_CRAFT)
        setCards(addon, { card("auction") })
        buttons = visibleButtons(widget)
        assert(#buttons == 1 and buttons[1].value == L.NOW_VIEW_INVENTORY)
        setCards(addon, { single })
        mock.combat = true
        local button = visibleButtons(widget)[1]
        button.scripts.OnClick(button)
        assert(addon.Main.activeTab == "now", "en combate no cambia de pestaña")
        mock.combat = false
        button.scripts.OnClick(button)
        assert(addon.Main.activeTab == "craft")
    end,
    ["Now usa la ficha nativa sin tarjetas doradas ni degradados"] = function(addon)
        addon.Main:show()
        local cases = {
            { id = "auction", green = true },
            { id = "craft", green = true },
            { id = "sell_now", green = true },
            { id = "trend_up", green = true },
            { id = "vendor", green = false },
            { id = "trend_down", green = false },
        }
        for _, case in ipairs(cases) do
            setCards(addon, { card(case.id, { kind = "info" }) })
            local widget = listWidget(addon)
            local entry = widget.shown.lines[1]
            assert(entry.kind == "entry" and entry.text ~= "")
            local expected = case.green and { 0.39, 0.9, 0.46 } or { 1, 0.82, 0.4 }
            assert(entry.color[1] == expected[1] and entry.color[2] == expected[2] and entry.color[3] == expected[3],
                "color de importe para " .. case.id)
        end
        assert(addon.NowUI.widgets.cards == nil and addon.NowUI.widgets.detail == nil)
        assert(addon.NowUI.list and addon.NowUI.list.card == "now", "la ficha de Ahora lleva su fondo")
    end,
}
