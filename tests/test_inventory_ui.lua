local function setup(addon, mock, items, db)
    UnitFactionGroup = function() return "Alliance" end
    mock.items = items
    GoldPilotDB = db
    addon.Main:show()
    addon.Main.tabsBar:select("inventory")
    return addon.InventoryUI, addon.Main.pages.inventory
end

local function modelRows(widget)
    local rows = {}
    for _, section in ipairs(widget.model.sections or {}) do
        for _, row in ipairs(section.rows or {}) do rows[#rows + 1] = row end
    end
    return rows
end

local function rowByKey(widget, key)
    for _, row in ipairs(modelRows(widget)) do
        if row.key == key then return row end
    end
end

local function sectionByKey(widget, key)
    for _, section in ipairs(widget.model.sections or {}) do
        if section.key == key then return section end
    end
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

local function findEntry(widget, text)
    for _, item in ipairs(widget.entries.used or {}) do
        if item.label.value == text then return item end
    end
end

local function headTexts(widget)
    local parts = {}
    for _, head in ipairs(widget.heads.used or {}) do parts[#parts + 1] = head.value or "" end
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
    ["inventory construye lista nativa, filtra, cambia ambito, reserva y sigue"] = function(addon, mock)
        local ui = setup(addon, mock, {
            [10] = { sell = 100, stack = 1, class = 0, bind = 0 },
            [11] = { sell = 50, stack = 1, class = 0, bind = 0 },
        }, {
            chars = { Player = { bags = { [10] = 2 } }, Other = { bank = { [11] = 3 } } },
            prices = { Alliance = { [10] = { last = { t = 199000, p50 = 1000, min = 900, qty = 5 } } } },
        })
        local page = addon.Main.pages.inventory
        local widget = ui.widgets.list
        assert(page and widget and widget == ui.list)
        assert(widget.headers and widget.rows and widget.detail and widget.empty)
        assert(ui.reserveButton == widget.detail.buttons[1] and ui.watchButton == widget.detail.buttons[2])
        assert(ui.widgets.metrics and ui.widgets.metrics.items[1] ~= nil)
        local rows = modelRows(widget)
        assert(#rows == 1 and rows[1].key == 10)
        assert(sectionByKey(widget, "auction") and sectionByKey(widget, "auction").count == 1)
        assert(ui.selected and ui.selected.key == 10)
        assert(widget.detail.title.value == addon.InventoryUI.itemName(10, 10) .. " ×2")
        assert(#widget.shown.lines > 0)

        ui.scopeButton:Choose(true)
        assert(ui.account == true)
        assert(#modelRows(widget) == 2)
        assert(#widget.model.sections == 2)
        assert(widget.model.sections[1].key == "auction"
            and widget.model.sections[1].title == addon.L.INVENTORY_SECTION_AUCTION
            and widget.model.sections[1].count == 1)
        assert(widget.model.sections[2].key == "vendor"
            and widget.model.sections[2].title == addon.L.INVENTORY_SECTION_VENDOR)

        ui.filterBox:SetText("11")
        ui.filterBox.scripts.OnTextChanged(ui.filterBox)
        rows = modelRows(widget)
        assert(#rows == 1 and rows[1].key == 11)
        assert(#widget.model.sections == 1 and widget.model.sections[1].key == "vendor")
        assert(widget.selectedKey == 11 and ui.selected.key == 11)
        ui.filterBox:SetText("")
        ui.filterBox.scripts.OnTextChanged(ui.filterBox)
        assert(#modelRows(widget) == 2)
        assert(widget.selectedKey == 11 and ui.selected.key == 11, "la selección se conserva al refrescar")

        local row10 = renderedRow(widget, 10)
        assert(row10)
        row10.scripts.OnClick(row10)
        assert(widget.selectedKey == 10 and ui.selected.key == 10)
        assert(renderedRow(widget, 10).selectedTexture.hidden == false)
        assert(renderedRow(widget, 11).selectedTexture.hidden == true)
        ui:refresh()
        assert(widget.selectedKey == 10 and ui.selected.key == 10)

        ui.reserveButton.scripts.OnClick(ui.reserveButton)
        assert(GoldPilotDB.reserved[10] == 2)
        assert(ui.reserveButton.value == addon.L.INVENTORY_UNRESERVE)
        assert(widget.selectedKey == 10 and ui.selected.key == 10)
        assert(rowByKey(widget, 10).title:find("[R]", 1, true))
        ui.watchButton.scripts.OnClick(ui.watchButton)
        assert(GoldPilotDB.watch[10] == true)
        assert(ui.watchButton.value == addon.L.INVENTORY_UNWATCH)
        assert(rowByKey(widget, 10).title:find("[*]", 1, true))
        assert(ui.selected.watched == true)
        ui.reserveButton.scripts.OnClick(ui.reserveButton)
        assert(GoldPilotDB.reserved[10] == nil)
        assert(ui.reserveButton.value == addon.L.INVENTORY_RESERVE)
        local originalShift = IsShiftKeyDown
        IsShiftKeyDown = function() return true end
        ui.reserveButton.scripts.OnClick(ui.reserveButton)
        assert(GoldPilotDB.reserved[10] == 1, "Mayús aparta solo una unidad")
        IsShiftKeyDown = originalShift
        ui.reserveButton.scripts.OnClick(ui.reserveButton)
        assert(GoldPilotDB.reserved[10] == nil)
        assert(#widget.shown.lines > 0)
    end,
    ["inventory muestra estado vacio y no cambia datos en combate"] = function(addon, mock)
        local ui = setup(addon, mock, {
            [10] = { sell = 100, stack = 1, class = 0, bind = 0 },
        }, { chars = {} })
        local widget = ui.widgets.list
        assert(widget.empty.title.value == addon.L.INVENTORY_EMPTY_PRICES)
        assert(widget.empty.hidden == false and widget.list.hidden == true and widget.detail.hidden == true)
        assert(widget.selectedKey == nil and ui.selected == nil)
        assert(#visibleButtons(widget) == 0)
        GoldPilotDB.prices = { Alliance = { [10] = { last = { t = 199000, p50 = 1000, min = 900, qty = 5 } } } }
        addon.Refresh.invalidate("inventory")
        ui:refresh()
        assert(widget.empty.title.value == addon.L.INVENTORY_EMPTY)
        GoldPilotDB.chars = { Player = { bags = { [10] = 2 } } }
        addon.Refresh.invalidate("inventory")
        ui:refresh()
        assert(#modelRows(widget) == 1 and widget.empty.hidden == true)
        local original = ui.account
        mock.combat = true
        ui.scopeButton:Choose(true)
        assert(ui.account == original)
        ui.hideCheckbox:SetChecked(true)
        ui.hideCheckbox.scripts.OnClick(ui.hideCheckbox)
        assert(ui.hideReserved == false)
        ui.filterBox:SetText("zzz")
        ui.filterBox.scripts.OnTextChanged(ui.filterBox)
        assert(ui.filter == "")
        assert(not ui:refresh())
        assert(#modelRows(widget) == 1)
        assert(widget.selectedKey == 10 and ui.selected and ui.selected.key == 10)
        local reservedBefore = GoldPilotDB.reserved
        local button = visibleButtons(widget)[1]
        if button and button.scripts and button.scripts.OnClick then button.scripts.OnClick(button) end
        assert(GoldPilotDB.reserved == reservedBefore)
        mock.combat = false
    end,
    ["inventory reserva variante por clave y limpia seleccion al desaparecer"] = function(addon, mock)
        local ui = setup(addon, mock, {
            [100] = { sell = 1, stack = 1, class = 4, bind = 0 },
        }, {
            chars = { Player = { bags = { ["100:222"] = 2 } } },
            links = { ["100:222"] = "item:100::::::::::::1:222" },
        })
        local widget = ui.widgets.list
        local row = rowByKey(widget, "100:222")
        assert(row and row.title:find("[100]", 1, true) and row.subtitle == "×2")
        assert(ui.selected and ui.selected.key == "100:222")
        ui.reserveButton.scripts.OnClick(ui.reserveButton)
        assert(GoldPilotDB.reserved["100:222"] == 2 and GoldPilotDB.reserved[100] == nil)
        assert(widget.selectedKey == "100:222" and ui.selected.key == "100:222")
        GoldPilotDB.chars.Player.bags["100:222"] = nil
        addon.Refresh.invalidate("inventory")
        ui:refresh()
        assert(ui.selected == nil and widget.selectedKey == nil)
        assert(#modelRows(widget) == 0 and #widget.model.sections == 0)
        assert(widget.empty.hidden == false and widget.empty.title.value == addon.L.INVENTORY_EMPTY_PRICES)
        assert(#visibleButtons(widget) == 0)
    end,
    ["inventory usa la lista nativa con secciones, ficha, lineas y botones; sin cajas ni degradados"] = function(addon, mock)
        local ui = setup(addon, mock, {
            [10] = { sell = 100, stack = 1, class = 0, bind = 0 },
            [11] = { sell = 50, stack = 1, class = 0, bind = 0 },
            [12] = { sell = nil, stack = 1, class = 0, bind = 0 },
            [13] = { sell = 100, stack = 1, class = 0, bind = 0 },
        }, {
            chars = { Player = { bags = { [10] = 2, [11] = 1, [12] = 1, [13] = 1 },
                bank = { [10] = 1 }, bound = { [10] = 1 } } },
            reserved = { [10] = 1 },
            watch = { [10] = true },
            prices = { Alliance = {
                [10] = { last = { t = 199000, p50 = 1000, min = 900, qty = 5 } },
                [13] = { last = { t = 1, p50 = 1000, min = 900, qty = 5 } },
            } },
        })
        local L = addon.L
        local page = addon.Main.pages.inventory
        local widget = ui.widgets.list
        assert(ui.widgets.detail and ui.widgets.detail.boxes == nil, "la ficha nativa no usa cajas propias")
        assert(page.emptyText == nil and widget.data == nil, "sin lista ni vacio propios")
        assert(ui.filterBox.fill and ui.filterBox.border and ui.filterBox.hint and ui.filterBox.clearButton ~= nil)

        assert(#widget.model.sections == 4)
        local order = { "auction", "vendor", "none", "stale" }
        local titles = { L.INVENTORY_SECTION_AUCTION, L.INVENTORY_SECTION_VENDOR,
            L.INVENTORY_SECTION_NONE, L.INVENTORY_SECTION_STALE }
        for i, key in ipairs(order) do
            local section = widget.model.sections[i]
            assert(section.key == key and section.title == titles[i] and section.count == 1)
            assert(section.color == nil, "cabecera sin color propio")
            local header = renderedHeader(widget, key)
            assert(header and header.label.value == titles[i] and header.count.value == "1")
            assert(header.label.color[1] == 1 and header.label.color[2] == 0.82 and header.label.color[3] == 0)
            assert(header.isCollapsed == false)
        end

        local auction = rowByKey(widget, 10)
        assert(auction and auction.subtitle == "×3")
        assert(auction.title:find("Item 10", 1, true))
        assert(auction.title:find("[R]", 1, true) and auction.title:find("[*]", 1, true))
        assert(auction.icon ~= nil and auction.icon == ui.itemIcon(10, 10))
        assert(auction.meta == addon.Theme.money(auction.entry.valueBest))
        assert(auction.entry.action == "auction" and auction.entry.stale == false)
        local vendor = rowByKey(widget, 11)
        assert(vendor and vendor.subtitle == "×1" and vendor.meta == addon.Theme.money(50))
        assert(vendor.metaColor[1] == 1 and vendor.metaColor[2] == 0.8 and vendor.metaColor[3] == 0.25)
        assert(vendor.color == nil)
        local none = rowByKey(widget, 12)
        assert(none and none.meta == L.INVENTORY_NO_PRICE)
        assert(none.color[1] == 0.65 and none.metaColor[1] == 0.65)
        local stale = rowByKey(widget, 13)
        assert(stale and stale.entry.stale == true and stale.meta == addon.Theme.money(100))
        assert(stale.color[1] == 0.5 and stale.color[2] == 0.5 and stale.color[3] == 0.5)
        assert(stale.metaColor[1] == 0.5 and stale.metaColor[2] == 0.5 and stale.metaColor[3] == 0.5)
        local rendered = renderedRow(widget, 10)
        assert(rendered and rendered.background == nil and rendered.divider == nil and rendered.tag == nil,
            "sin fondo, degradado ni etiqueta propios")
        assert(rendered.selectedTexture.texture == "Interface\\QuestFrame\\UI-QuestTitleHighlight")

        local header = renderedHeader(widget, "auction")
        header.scripts.OnClick(header)
        assert(widget.collapsed.auction == true and renderedHeader(widget, "auction").isCollapsed == true)
        assert(renderedRow(widget, 10) == nil and #widget.rows.used == 3)
        header = renderedHeader(widget, "auction")
        header.scripts.OnClick(header)
        assert(widget.collapsed.auction == false and renderedRow(widget, 10) ~= nil and #widget.rows.used == 4)

        assert(widget.selectedKey == 10 and ui.selected.key == 10)
        assert(widget.detail.title.value == "Item 10 ×3")
        local best = findEntry(widget, L.INVENTORY_BEST_OPTION)
        assert(best and best.meta.value == L.INVENTORY_ACTION_AUCTION
            and best.meta.color[1] == 0.35 and best.meta.color[2] == 0.9 and best.meta.color[3] == 0.4)
        assert(ui.selected.qtySellable == 2 and ui.selected.qtyReserved == 1 and ui.selected.qtyBound == 1)
        local youGet = findEntry(widget, string.format(L.INVENTORY_YOU_GET, ui.selected.qtySellable))
        assert(youGet and youGet.meta.value == addon.Theme.money(ui.selected.valueBest))
        local heads = headTexts(widget)
        assert(heads:find(L.INVENTORY_PER_UNIT, 1, true))
        local vendorUnit = findEntry(widget, L.TOOLTIP_ROW_VENDOR)
        assert(vendorUnit and vendorUnit.meta.value == addon.Theme.money(ui.selected.vendorUnit))
        assert(findEntry(widget, L.TOOLTIP_ROW_LAST).meta.value == addon.Theme.money(900))
        assert(findEntry(widget, L.TOOLTIP_ROW_MEDIAN).meta.value == addon.Theme.money(1000))
        local net = findEntry(widget, string.format(L.INVENTORY_NET_UNIT, 5))
        assert(net and net.meta.value == addon.Theme.money(950))
        local diff = findEntry(widget, L.INVENTORY_DIFFERENCE)
        assert(diff and diff.meta.value == "+" .. addon.Theme.money(850))
        assert(diff.meta.color[1] == 0.35 and diff.meta.color[2] == 0.9 and diff.meta.color[3] == 0.4)
        assert(heads:find(L.INVENTORY_MARKET, 1, true) and heads:find(L.INVENTORY_WHERE, 1, true))
        assert(findEntry(widget, L.TOOLTIP_ROW_FORSALE).meta.value == string.format(L.TOOLTIP_UNITS, 5))
        assert(findEntry(widget, L.INVENTORY_SEEN).meta.value == addon.Theme.age(1000))
        assert(findEntry(widget, "Player · " .. L.INVENTORY_BAGS).meta.value == "2")
        assert(findEntry(widget, "Player · " .. L.INVENTORY_BANK).meta.value == "1")
        assert(findEntry(widget, L.INVENTORY_RESERVED_COUNT).meta.value == "1")
        assert(findEntry(widget, L.INVENTORY_BOUND_COUNT).meta.value == "1")

        local buttons = visibleButtons(widget)
        assert(#buttons == 2)
        assert(buttons[1] == ui.reserveButton and buttons[1].value == L.INVENTORY_UNRESERVE)
        assert(buttons[2] == ui.watchButton and buttons[2].value == L.INVENTORY_UNWATCH)
        assert(buttons[1].helpTitle == L.INVENTORY_RESERVE and buttons[2].helpTitle == L.INVENTORY_WATCH)
        assert(buttons[1].scripts.OnEnter and buttons[1].scripts.OnLeave)
        local originalTooltip = GameTooltip
        local tooltipLines = {}
        GameTooltip = {
            SetOwner = function() end,
            AddLine = function(_, text) tooltipLines[#tooltipLines + 1] = text end,
            Show = function() end,
            Hide = function() end,
        }
        local ok, err = pcall(function()
            buttons[1].scripts.OnEnter(buttons[1])
            assert(tooltipLines[1] == L.INVENTORY_RESERVE and tooltipLines[2] == L.INVENTORY_RESERVE_HELP)
            tooltipLines = {}
            buttons[1].scripts.OnLeave(buttons[1])
            buttons[2].scripts.OnEnter(buttons[2])
            assert(tooltipLines[1] == L.INVENTORY_WATCH and tooltipLines[2] == L.INVENTORY_WATCH_HELP)
            buttons[2].scripts.OnLeave(buttons[2])
        end)
        GameTooltip = originalTooltip
        if not ok then error(err) end

        buttons[2].scripts.OnClick(buttons[2])
        assert(GoldPilotDB.watch[10] == nil)
        assert(widget.selectedKey == 10 and ui.selected.key == 10)
        assert(widget.detail.buttons[2].value == L.INVENTORY_WATCH)
        buttons[1].scripts.OnClick(buttons[1])
        assert(GoldPilotDB.reserved[10] == nil)
        assert(widget.selectedKey == 10 and ui.selected.key == 10)
        assert(widget.detail.buttons[1].value == L.INVENTORY_RESERVE)

        local vendorRendered = renderedRow(widget, 11)
        vendorRendered.scripts.OnClick(vendorRendered)
        assert(widget.selectedKey == 11 and ui.selected.key == 11)
        assert(findEntry(widget, L.INVENTORY_BEST_OPTION).meta.value == L.INVENTORY_ACTION_VENDOR)
        assert(widget.detail.buttons[1].value == L.INVENTORY_RESERVE)
        assert(widget.detail.buttons[2].value == L.INVENTORY_WATCH)

        local staleRendered = renderedRow(widget, 13)
        staleRendered.scripts.OnClick(staleRendered)
        assert(widget.selectedKey == 13 and ui.selected.key == 13)
        local seen = findEntry(widget, L.INVENTORY_SEEN)
        assert(seen and seen.meta.value:find(L.TOOLTIP_STALE, 1, true))
        assert(seen.meta.color[1] == 0.54 and seen.meta.color[2] == 0.54 and seen.meta.color[3] == 0.54)
        assert(findEntry(widget, L.INVENTORY_DIFFERENCE) == nil, "sin diferencia con precio caducado")
    end,
    ["inventory alterna ocultar reservados y solo vigilados"] = function(addon, mock)
        local ui = setup(addon, mock, {
            [10] = { sell = 100, stack = 1, class = 0, bind = 0 },
            [11] = { sell = 50, stack = 1, class = 0, bind = 0 },
        }, {
            chars = { Player = { bags = { [10] = 2, [11] = 1 } } },
            reserved = { [10] = 1 },
            watch = { [11] = true },
        })
        local widget = ui.widgets.list
        assert(#modelRows(widget) == 2)
        ui.hideCheckbox:SetChecked(true)
        ui.hideCheckbox.scripts.OnClick(ui.hideCheckbox)
        assert(ui.hideReserved == true)
        local rows = modelRows(widget)
        assert(#rows == 1 and rows[1].key == 11)
        assert(#widget.model.sections == 1 and widget.model.sections[1].key == "vendor")
        ui.hideCheckbox:SetChecked(false)
        ui.hideCheckbox.scripts.OnClick(ui.hideCheckbox)
        assert(ui.hideReserved == false and #modelRows(widget) == 2)
        ui.watchedCheckbox:SetChecked(true)
        ui.watchedCheckbox.scripts.OnClick(ui.watchedCheckbox)
        assert(ui.onlyWatched == true)
        rows = modelRows(widget)
        assert(#rows == 1 and rows[1].key == 11)
        assert(renderedRow(widget, 11).label.value:find("[*]", 1, true))
        ui.watchedCheckbox:SetChecked(false)
        ui.watchedCheckbox.scripts.OnClick(ui.watchedCheckbox)
        assert(ui.onlyWatched == false and #modelRows(widget) == 2)
        assert(widget.selectedKey ~= nil and ui.selected ~= nil)
    end,
}
