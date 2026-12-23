local function tooltip()
    local frame = { lines = {} }
    function frame:AddLine(line) self.lines[#self.lines + 1] = line end
    function frame:GetItem() return "Item", "item:25" end
    return frame
end

return {
    ["sidePanel dibuja icono, titulo y separador con el desplazamiento comun"] = function(addon, mock)
        mock.combat = false
        local parent = CreateFrame("Frame")
        local panel = addon.Widgets.sidePanel(parent, "Venta", 230)
        assert(panel.title:GetText() == "Venta" and panel.icon.texture == addon.Theme.iconPath())
        assert(panel.contentTop == 36 and panel.width == 230)
        assert(panel.template == "BackdropTemplate" and panel.frameStrata == "DIALOG")
        assert(panel.separator.color[1] == 0.52 and panel.separator.color[4] == 0.8)
    end,
    ["main crea ventana perezosa con pestañas, Escape y posición por personaje"] = function(addon, mock)
        assert(not addon.Main.frame)
        SlashCmdList.GOLDPILOT("")
        local frame = addon.Main.frame
        assert(frame and frame.width == 900 and frame.height == 620)
        assert(_G.GoldPilotMainFrame == frame)
        assert(#UISpecialFrames == 1 and UISpecialFrames[1] == "GoldPilotMainFrame")
        assert(addon.Main.activeTab == "now")
        addon.Main.tabsBar:select("inventory")
        assert(addon.Main.tabsBar.buttons[3].name == "trading")
        assert(addon.Main.tabsBar.buttons[4].name == "zones")
        assert(addon.Main.tabsBar.buttons[5].name == "craft")
        assert(addon.Main.tabsBar.buttons[6].name == "settings")
        addon.Main.tabsBar.buttons[6].scripts.OnClick(addon.Main.tabsBar.buttons[6])
        assert(addon.Main.activeTab == "settings")
        -- Pestañas laterales a la derecha, como la ficha del personaje: icono propio, la elegida marcada.
        for index, button in ipairs(addon.Main.tabsBar.buttons) do
            assert(button.background.atlasName == "common-sidetab", button.name)
            assert(button.point and button.point[3] == "TOPRIGHT" and button.point[5] == -40 - (index - 1) * 57, button.name)
            assert((not button.selectedTexture.hidden) == (button.name == "settings"), button.name)
        end
        assert(addon.Main.tabsBar.buttons[1].icon.texture:find("PocketWatch", 1, true))
        frame.x, frame.y = 120, -45
        frame.scripts.OnDragStop(frame)
        assert(GoldPilotCharDB.window.x == 120 and GoldPilotCharDB.window.y == -45)
        addon.Main:hide()
        addon.Main:show()
        assert(frame.x == 120 and frame.y == -45 and not frame.hidden)
    end,
    ["la pestaña Ganancias muestra su página y la orden la marca"] = function(addon, mock)
        mock.combat = false
        mock.fire("ADDON_LOADED", "GoldPilot")
        mock.fire("PLAYER_LOGIN")
        addon.Main:show()
        local bar = addon.Main.tabsBar
        local profitButton
        for _, button in ipairs(bar.buttons) do if button.name == "profit" then profitButton = button end end
        assert(profitButton, "falta la pestaña Ganancias")
        bar:select("settings")
        profitButton.scripts.OnClick(profitButton)
        local pages = addon.Main.pages
        assert(not pages.profit.hidden and pages.settings.hidden and pages.now.hidden)
        assert(addon.ProfitUI.mainFrame and addon.ProfitUI.mainFrame:GetParent() == pages.profit)
        bar:select("now")
        SlashCmdList.GOLDPILOT("ganancias")
        assert(bar.selected == "profit" and addon.Main.activeTab == "profit")
        assert(not pages.profit.hidden and pages.now.hidden)
    end,
    ["lista recicla filas y dibuja solo las visibles"] = function(addon)
        addon.Main:show()
        local rows = {}
        for i = 1, 1000 do rows[i] = { text = "Item " .. i } end
        addon.Main.widgets.list:setRows(rows)
        assert(#addon.Main.widgets.list.rows < 40)
        addon.Main.widgets.list.scripts.OnVerticalScroll(addon.Main.widgets.list, 280)
        assert(addon.Main.widgets.list.rows[1].dataIndex == 11)
    end,
    ["plantillas opcionales tienen respaldo y las pestañas admiten extensiones"] = function(addon, mock)
        mock.missingTemplates = {
            BackdropTemplate = true,
            UIPanelScrollFrameTemplate = true,
            UIPanelCloseButton = true,
            UICheckButtonTemplate = true,
        }
        local built
        assert(addon.Main:registerTab("Future", function() end, "Future Label"))
        assert(addon.Main:registerTab("Future", function() built = true end))
        addon.Main:show()
        assert(addon.Main.pages.Future and addon.Main.tabsBar.buttons[7])
        assert(addon.Main.tabsBar.buttons[7].label == "Future Label")
        addon.Main.tabsBar.buttons[7].scripts.OnClick(addon.Main.tabsBar.buttons[7])
        assert(built and addon.Main.activeTab == "Future")
    end,
    ["main no se abre ni crea en combate y avisa"] = function(addon, mock)
        mock.combat = true
        SlashCmdList.GOLDPILOT("")
        assert(not addon.Main.frame and not _G.GoldPilotMainFrame)
        assert(#mock.output == 1 and mock.output[1]:find(addon.L.COMBAT_BLOCKED, 1, true))
    end,
    ["ajustes guardan minimapa y tooltip y tooltip respeta desactivación"] = function(addon, mock)
        addon.Main:show()
        addon.Main.tabsBar.buttons[6].scripts.OnClick(addon.Main.tabsBar.buttons[6])
        local page = addon.Main.pages.settings
        assert(#page.settingPanels == 4 and page.settingPanels[1].bg and page.settingPanels[1].bg.hidden,
            "ajustes usan paneles nativos")
        assert(page.settingPanels[1].card == "plain" and page.settingPanels[2].card == "plain")
        assert(page.pageButtons.general.template == "UIPanelButtonTemplate"
            and page.pageButtons.general.lockedHighlight == true
            and page.pageButtons.auction.lockedHighlight == false
            and page.pageButtons.general.active == true and page.pageButtons.auction.active == false)
        local minimap, tooltipSetting = page.checkboxes.minimap, page.checkboxes.tooltip
        assert(minimap.template == "UICheckButtonTemplate" and tooltipSetting.template == "UICheckButtonTemplate")
        minimap:SetChecked(false)
        minimap.scripts.OnClick(minimap)
        assert(GoldPilotDB.settings.minimap.hidden)
        tooltipSetting:SetChecked(false)
        tooltipSetting.scripts.OnClick(tooltipSetting)
        assert(GoldPilotDB.settings.tooltip == false)
        local waypoint = page.checkboxes.routeWaypoint
        assert(waypoint and waypoint.label.value == addon.L.SETTING_WAYPOINT)
        assert(page.checkboxes["tooltipFields.vendor"] and page.checkboxes["tooltipFields.vendor"].x >= 10)
        assert(page.checkboxes.appPrices and page.checkboxes.appPrices.label.value == addon.L.SETTING_APP_PRICES)
        assert(page.checkboxes.appPrices:GetChecked() == true)
        assert(waypoint:GetChecked() == true)
        waypoint:SetChecked(false)
        waypoint.scripts.OnClick(waypoint)
        assert(GoldPilotDB.settings.routeWaypoint == false and addon.RouteFollow.enabled == false)
        waypoint:SetChecked(true)
        waypoint.scripts.OnClick(waypoint)
        assert(GoldPilotDB.settings.routeWaypoint == true and addon.RouteFollow.enabled == true)
        addon.Main.tabsBar:select("now")
        addon.Main.tabsBar:select("settings")
        assert(page.checkboxes.routeWaypoint:GetChecked() == true)
        local frame = tooltip()
        addon.Tooltip:add(frame, { id = 25 })
        assert(#frame.lines == 0)
    end,
    ["/gpilot help y window tienen acciones separadas"] = function(addon, mock)
        SlashCmdList.GOLDPILOT("help")
        assert(#mock.output == 1 and mock.output[1]:find("window", 1, true))
        SlashCmdList.GOLDPILOT("window")
        assert(addon.Main.frame and not addon.Main.frame.hidden)
    end,
    ["widgets metrics usan cabeceras nativas y list y cards aplican degradados, bordes y marcos"] = function(addon, mock)
        mock.combat = false
        local parent = CreateFrame("Frame")
        local metrics = addon.Widgets.metrics(parent, {
            { value = "10g", label = "Total", color = { 0.4, 0.9, 0.4 } },
            { value = "20g", label = "Ventas" }, { value = "30g", label = "Beneficio" },
        })
        local item = metrics.items[1]
        assert(item.value.value == "10g" and item.label.value == "Total")
        assert(metrics.panel and metrics.panel.bg and metrics.panel.level < metrics.level,
            "las cifras van dentro de un panel nativo detrás del texto")
        assert(item.fill == nil and item.border == nil and item.topLine == nil and item.gold == nil,
            "cabecera nativa sin tarjeta, degradado ni línea dorada")
        assert(item.value.justify == "CENTER" and item.label.justify == "CENTER")
        assert(item.value.color[1] == 0.4 and item.value.color[2] == 0.9 and item.label.color == nil,
            "el valor lleva el color del dato y la etiqueta usa la letra nativa")
        assert(#metrics.dividers == 2 and metrics.dividers[1].point[1] == "BOTTOMLEFT"
            and metrics.dividers[1].point[4] > 0 and metrics.dividers[2].point[4] > metrics.dividers[1].point[4],
            "hay un separador desde el borde izquierdo entre cada pareja de cifras")

        local selected
        local list = addon.Widgets.list(parent, function(data) selected = data end, 320)
        list:setRows({ { text = "Uno" }, { text = "Dos", icon = "Interface/Icons/x" } })
        local first, second = list.rows[1], list.rows[2]
        assert(first.divider.color[1] == 0.52 and first.divider.height == 1)
        assert(first.iconBorder.hidden == true)
        assert(second.iconBorder.hidden == false and second.icon.hidden == false)
        assert(second.iconBorder.width == 22 and second.icon.width == 20)
        assert(second.iconBorder.color[1] == 0.45)
        first.scripts.OnClick(first)
        assert(selected and selected.text == "Uno")
        assert(first.background.color[1] == 0.60 and first.band.color[1] == 0.9)

        local picked
        local cards = addon.Widgets.cards(parent, function(data) picked = data end, 420)
        cards:setCards({
            { key = "a", title = "A", reason = "RA", right = "1g", confidence = "80%", icon = "Interface/Icons/a" },
            { key = "b", title = "B", reason = "RB", right = "2g", confidence = "", icon = "Interface/Icons/b" },
        })
        local card = cards.items[1]
        assert(card.fill.color[1] == 0.10 and card.border.top.color[1] == 0.45)
        assert(card.iconBorder.color[1] == 0.45 and card.iconBorder.width == 34 and card.icon.width == 32)
        assert(card.confBg.hidden == false and cards.items[2].confBg.hidden == true)
        card.scripts.OnClick(card)
        assert(cards.items[1].fill.color[1] == 0.26 and cards.items[1].border.top.color[1] == 0.62)
        assert(picked and picked.key == "a")
    end,
    ["la barra de cifras comparte posicion y medidas en las pestanas principales"] = function(addon, mock)
        mock.combat = false
        addon.Main:show()
        local tabs = { "now", "inventory", "trading", "zones", "craft" }
        local metrics = {}
        for _, name in ipairs(tabs) do
            addon.Main.tabsBar:select(name)
            local strip
            if name == "now" then strip = addon.NowUI.widgets.metrics
            elseif name == "inventory" then strip = addon.InventoryUI.widgets.metrics
            elseif name == "trading" then strip = addon.TradingUI.widgets.metrics
            elseif name == "zones" then strip = addon.ZonesUI.widgets.metrics
            else strip = addon.CraftUI.widgets.metrics end
            metrics[#metrics + 1] = strip
        end
        for _, strip in ipairs(metrics) do
            assert(strip.point[1] == "TOPRIGHT" and strip.point[4] == -14 and strip.point[5] == -40)
            assert(strip.height == 50)
        end
    end,
    ["detail tiene scroll vertical, rueda y cajas destacadas"] = function(addon, mock)
        mock.combat = false
        local parent = CreateFrame("Frame")
        local panel = addon.Widgets.detail(parent)
        assert(panel.scroll and panel.scroll.kind == "ScrollFrame"
            and panel.scroll.template == "UIPanelScrollFrameTemplate")
        assert(panel.content and panel.scroll.scrollChild == panel.content)
        assert(panel.scroll.scripts.OnMouseWheel ~= nil)
        panel.contentWidth = 300
        panel:setLines({
            { text = "Titulo", box = "gold" },
            { text = "Dato", right = "10g", box = "green" },
            { text = "Normal" },
        })
        assert(#panel.lines == 3 and panel.lines[1] == panel.labels[1])
        assert(panel.labels[1].value == "Titulo" and panel.values[2].value == "10g")
        assert(panel.boxes[1] and not panel.boxes[1].hidden)
        assert(panel.boxes[1].fill.color[1] == 0.26 and panel.boxes[1].border.top.color[1] == 0.62)
        assert(panel.boxes[2].fill.color[1] == 0.10 and panel.boxes[2].border.top.color[1] == 0.24)
        assert(panel.boxes[3] == nil or panel.boxes[3].hidden)
        local many = {}
        for i = 1, 60 do many[i] = { text = "Linea " .. i } end
        panel:setLines(many)
        assert(panel.content.height > 360 and panel.scroll.contentHeight == panel.content.height)
        panel.scroll.scripts.OnMouseWheel(panel.scroll, -1)
        assert((panel.scroll.verticalScroll or 0) > 0)
        panel.scroll.scripts.OnMouseWheel(panel.scroll, 1)
        assert(panel.scroll.verticalScroll == 0)
        panel.scroll.scripts.OnMouseWheel(panel.scroll, -1)
        assert(panel.scroll.verticalScroll > 0)
        panel:setLines({ { text = "Otra" } })
        assert(panel.scroll.verticalScroll == 0)
        assert(panel.boxes[1].hidden == true)
        panel:setLines({ { text = "Oscura", box = "dark" } })
        assert(panel.boxes[1].fill.color[1] == 0.05 and panel.boxes[1].border.top.color[1] == 0.45)
    end,
    ["searchBox avisa cambios, alterna placeholder y limpia con boton o Escape"] = function(addon, mock)
        mock.combat = false
        local parent = CreateFrame("Frame")
        local changes = {}
        local search = addon.Widgets.searchBox(parent, 220, "Buscar", function(value)
            changes[#changes + 1] = value
        end)
        assert(search.kind == "EditBox" and search.template == nil and search.width == 220)
        assert(search.fill.color[1] == 0.05)
        assert(search.placeholder.value == "Buscar" and not search.placeholder.hidden)
        assert(search.clear.hidden == true)
        search.scripts.OnEditFocusGained(search)
        assert(search.border.top.color[1] == 0.83 and search.placeholder.hidden == true)
        search:SetText("oro")
        search.scripts.OnTextChanged(search)
        assert(#changes == 1 and changes[1] == "oro")
        assert(search.clear.hidden == false and search.placeholder.hidden == true)
        search.scripts.OnEditFocusLost(search)
        assert(search.border.top.color[1] == 0.45 and search.placeholder.hidden == true)
        search.clear.scripts.OnClick(search.clear)
        assert(search:GetText() == "" and #changes == 2 and changes[2] == "")
        assert(search.clear.hidden == true and search.placeholder.hidden == false)
        search:SetFocus()
        search.scripts.OnEditFocusGained(search)
        assert(search.placeholder.hidden == true)
        search.scripts.OnEscapePressed(search)
        assert(search:HasFocus() == false and search.border.top.color[1] == 0.45
            and search.placeholder.hidden == false)
    end,
    ["lista usa los atlas del juego y el respaldo sigue igual sin ellos"] = function(addon, mock)
        mock.combat = false
        local previousTexture = C_Texture
        local ok, err = pcall(function()
            C_Texture = { GetAtlasInfo = function(name)
                if name == "Professions_Recipe_Hover" or name == "Professions_Recipe_Active" then
                    return { width = 32, height = 32 }
                end
            end }
            local parent = CreateFrame("Frame")
            local selected
            local list = addon.Widgets.list(parent, function(data) selected = data end, 320)
            list:setRows({
                { text = "Uno" },
                { text = "Dos", color = { 1, 0.5, 0 } },
                { text = "Tres", icon = "Interface/Icons/x", accent = { 0.2, 0.4, 0.6 } },
            })
            local first, second = list.rows[1], list.rows[2]
            assert(first.highlight.atlas == "Professions_Recipe_Hover")
            assert(first.divider.hidden == true)
            assert(first.band.hidden == true)
            assert(first.text.color[1] == 0.89 and first.text.color[2] == 0.86 and first.text.color[3] == 0.84)
            assert(second.text.color[1] == 1 and second.text.color[2] == 0.5)
            first.scripts.OnClick(first)
            assert(selected and selected.text == "Uno")
            assert(first.background.atlas == "Professions_Recipe_Active" and first.band.hidden == true)
            assert(list.rows[3].band.hidden == true)
        end)
        C_Texture = previousTexture
        if not ok then error(err) end
    end,
    ["searchBox usa SearchBoxTemplate con Instructions y ClearButton si existe"] = function(addon, mock)
        mock.combat = false
        local previousCreateFrame, previousTexture = CreateFrame, C_Texture
        local ok, err = pcall(function()
            CreateFrame = function(kind, name, parent, template)
                local frame = previousCreateFrame(kind, name, parent, template)
                if template == "SearchBoxTemplate" then
                    frame.Instructions = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
                    frame.ClearButton = previousCreateFrame("Button", nil, frame)
                end
                return frame
            end
            local parent = CreateFrame("Frame")
            local changes = {}
            local search = addon.Widgets.searchBox(parent, 220, "Buscar", function(value)
                changes[#changes + 1] = value
            end)
            assert(search.template == "SearchBoxTemplate")
            assert(search.width == 220 and search.height == 20)
            assert(search.fill == nil and search.border == nil)
            assert(search.placeholder == search.Instructions and search.hint == search.Instructions)
            assert(search.placeholder.value == "Buscar" and not search.placeholder.hidden)
            assert(search.edit == search and search.editBox == search)
            assert(search.clear == search.ClearButton and search.clearButton == search.ClearButton)
            search.scripts.OnEditFocusGained(search)
            assert(search.placeholder.hidden == true)
            search:SetText("oro")
            search.scripts.OnTextChanged(search)
            assert(#changes == 1 and changes[1] == "oro")
            assert(search.placeholder.hidden == true)
            search.scripts.OnEditFocusLost(search)
            assert(search.placeholder.hidden == true)
            search.scripts.OnEscapePressed(search)
            assert(search.focused == false and search:GetText() == "")
            assert(#changes == 2 and changes[2] == "")
            assert(search.placeholder.hidden == false)
            search.scripts.OnTextChanged(search)
            assert(#changes == 3 and changes[3] == "")
        end)
        CreateFrame = previousCreateFrame
        C_Texture = previousTexture
        if not ok then error(err) end
    end,
    ["goldButton usa degradado, borde dorado y alterna habilitado"] = function(addon)
        local parent = CreateFrame("Frame")
        local button = addon.Widgets.goldButton(parent, 140, 26, "Aplicar")
        assert(button.width == 140 and button.height == 26)
        assert(button.fill.color[1] == 0.26 and button.border.top.color[1] == 0.62)
        assert(button:GetText() == "Aplicar" and button.label.value == "Aplicar")
        assert(button.label.color[1] == 0.96)
        assert(button:IsEnabled() == true and button:GetAlpha() == 1)
        button:Disable()
        assert(button:IsEnabled() == false and button:GetAlpha() == 0.55)
        assert(button.enabled == false and button.border.top.color[1] < 0.56)
        button:Enable()
        assert(button:IsEnabled() == true and button:GetAlpha() == 1)
        button:SetEnabled(false)
        assert(button:IsEnabled() == false)
        button:SetText("Guardar")
        assert(button:GetText() == "Guardar" and button.label.value == "Guardar")
    end,
}
