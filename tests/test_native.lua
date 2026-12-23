return {
    ["native: piezas del juego con atlas y respaldo sin ellos"] = function(addon, mock)
        local N = addon.Native
        assert(type(N) == "table" and N.ROW_HEIGHT == 22 and N.HEADER_HEIGHT == 25)
        assert(type(addon.NativeList) == "table" and addon.NativeList.GOLD[1] == 1)
        local mounted = addon.NativeList.New(CreateFrame("Frame"))
        assert(type(mounted) == "table" and mounted.list and mounted.detail and mounted.empty, "con el kit completo monta la lista")

        local originalTexture = C_Texture
        local ok, err = pcall(function()
            local parent = CreateFrame("Frame")
            C_Texture = nil
            assert(N.HasAtlas("Professions-background-summarylist") == false)
            local plain = N.Panel(parent, "list")
            assert(plain.backdrop and plain.bg.hidden == true and plain.backdropColor[1] == 0.07)
            local header
            header = N.Header(parent, function(target) header.clicked = target end)
            assert(header.height == N.ROW_HEIGHT and header.toggle ~= nil)
            header:SetData("Sección", 3, false)
            assert(header.label.value == "Sección" and header.count.value == "3")
            assert(header.toggle.texture == "Interface\\Buttons\\UI-MinusButton-Up")
            header.scripts.OnClick(header)
            assert(header.clicked == header)
            local row
            row = N.Row(parent, function(target) row.clicked = target end)
            assert(row.selectedTexture.hidden == true)
            row:SetSelected(true)
            assert(row.selectedTexture.hidden == false)
            row.scripts.OnClick(row)
            assert(row.clicked == row)
            local bar = N.ProgressBar(parent, 200, 12)
            bar:SetMinMaxValues(0, 10)
            bar:SetValue(4)
            assert(bar.value == 4 and bar.text.value == nil)
            local entry = N.Entry(parent)
            local height = entry:SetData({ text = "Objeto", segments = { { text = "Seg" } }, sub = "Detalle", meta = "2g" })
            assert(height == 32 and entry.label.value == "Seg" and entry.meta.value == "2g" and entry.sub.value == "Detalle")
            local host = entry.action
            assert(entry.hasSlot == false)
            local clicked = false
            entry:SetData({ text = "Clic", onClick = function() clicked = true end })
            entry.scripts.OnClick(entry)
            assert(clicked, "el clic de la entrada llama a su acción")
            assert(host ~= nil)
            local slot = N.ItemSlot(parent, 24)
            slot:SetItem(1)
            assert(slot.icon.texture == "Interface\\Icons\\INV_Misc_QuestionMark")
            local button
            button = N.Button(parent, "Aceptar", 90, function(target) assert(target == button) end)
            assert(button.value == "Aceptar")
            button.scripts.OnClick(button)
        end)
        C_Texture = originalTexture
        if not ok then error(err) end
    end,
    ["native: atlasAsFile pinta el archivo y recorta con las coordenadas del atlas"] = function(addon, mock)
        local N = addon.Native
        local originalTexture = C_Texture
        local ok, err = pcall(function()
            local parent = CreateFrame("Frame")
            C_Texture = {
                GetAtlasInfo = function(name)
                    return {
                        width = 400, height = 200,
                        leftTexCoord = 0.1, rightTexCoord = 0.9, topTexCoord = 0.2, bottomTexCoord = 0.8,
                        file = "Interface\\Atlas\\" .. name,
                    }
                end,
            }
            local list = N.Panel(parent, "list")
            assert(list.bg.atlas == "Professions-background-summarylist")

            local detail = N.Panel(parent, "detail")
            assert(detail.bg.texture == "Interface\\Atlas\\Profession-background-card-leatherworking")
            assert(detail.bg.texCoord[1] == 0.1 and detail.bg.texCoord[2] == 0.9)
            assert(math.abs(detail.bg.texCoord[4] - 0.44) < 1e-9, "la ficha usa la parte superior lisa del pergamino")
            assert(detail.page and detail.page.texture == "Interface\\Atlas\\Profession-Background-Template2")
            assert(detail.art and detail.art.hidden == true and detail.art.texture == nil)

            detail:SetSize(304, 204)
            detail:SetCard("Profession-background-card-leatherworking")
            assert(detail.bg.hidden == true and detail.art.hidden == false and detail.page.hidden == false)
            assert(detail.art.texture == "Interface\\Atlas\\Profession-background-card-leatherworking")
            assert(detail.glow.hidden == false and detail.glow.texture == detail.art.texture)
            assert(detail.cardRatio == 2)
            local l, r, t, b = unpack(detail.art.texCoord)
            assert(l >= 0.1 and r <= 0.9 and t >= 0.2 and b <= 0.8, "la ilustración se recorta dentro de su región")
            detail:SetCard("otra")
            assert(detail.art.texture == "Interface\\Atlas\\otra" and detail.glow.texture == "Interface\\Atlas\\otra")
            detail:SetCard(nil)
            assert(detail.bg.hidden == false and detail.art.hidden == true and detail.page.hidden == true)
            assert(detail.bg.texCoord[1] == detail.pageCoords[1])

            local header = N.Header(parent)
            assert(header.height == N.HEADER_HEIGHT)
            header:SetData("Recetas", 2, false)
            assert(header.toggle.atlas == "common-button-list-minus")
            header:SetData("Recetas", 2, true)
            assert(header.toggle.atlas == "common-button-list-plus")

            local row = N.Row(parent)
            assert(row.selectedTexture.atlas == "Professions_Recipe_Active")
        end)
        C_Texture = originalTexture
        if not ok then error(err) end
    end,
    ["native: sin archivo en el atlas se queda el atlas entero"] = function(addon, mock)
        local N = addon.Native
        local originalTexture = C_Texture
        local ok, err = pcall(function()
            local parent = CreateFrame("Frame")
            C_Texture = {
                GetAtlasInfo = function()
                    return { width = 400, height = 200, leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 1 }
                end,
            }
            local detail = N.Panel(parent, "detail")
            assert(detail.bg.atlas == "Profession-background-card-leatherworking")
            assert(detail.bg.texture == nil and detail.bg.texCoord == nil)
            assert(detail.art ~= nil and detail.art.hidden == true and detail.art.texture == nil)
            assert(detail.page ~= nil and detail.page.atlas == "Profession-Background-Template2")
        end)
        C_Texture = originalTexture
        if not ok then error(err) end
    end,
    ["graphics: piezas gráficas del detalle con respaldo del cliente"] = function(addon, mock)
        local G = addon.Graphics
        assert(type(G) == "table" and G.PIN and G.PIN.kill)
        local parent = CreateFrame("Frame")
        local icons = G.Icons(parent)
        local height = icons:SetData({ items = { 1, { item = 2, count = 3 }, { item = 3, mark = "up" } }, size = 24 }, 120)
        assert(height == 26 and #icons.slots >= 3 and icons.slots[1].width == 24)
        local bar = G.Bar(parent)
        local barHeight = bar:SetData({ label = "Progreso", value = 5, max = 10, text = "5/10", color = { 0, 1, 0 } }, 200)
        assert(barHeight == 41 and bar.label.value == "Progreso" and bar.bar.value == 5 and bar.bar.text.value == "5/10")
        local card = G.Card(parent)
        local cardHeight = card:SetData({ icon = "Interface/Icons/x", text = "Título", sub = "Sub", meta = "10g",
            bar = { value = 1, max = 2, text = "Mitad" } }, 240)
        assert(cardHeight == 58 and card.label.value == "Título" and card.sub.value == "Sub" and card.meta.value == "10g")
        assert(card.bar.hidden == false and card.bar.value == 1 and card.bar.text.value == "Mitad")
        local scene = G.Scene(parent)
        local sceneHeight = scene:SetData({ icon = "Interface/Icons/x", label = "Modelo" }, 300)
        assert(sceneHeight == 240 and scene.model.caption.value == "Modelo")
        local map = G.ZoneMap(parent)
        assert(map:SetData({ map = 1 }, 200) == 0 and map.hidden == true)
    end,
    ["widgets: CreateScroll, CreateEmptyState y TryCreateFrame"] = function(addon, mock)
        local W = addon.Widgets
        local parent = CreateFrame("Frame")
        local scroll = W.CreateScroll(parent)
        assert(scroll.kind == "ScrollFrame" and scroll.template == "UIPanelScrollFrameTemplate")
        assert(scroll.content and scroll.scrollChild == scroll.content)
        scroll:SetWidth(240)
        assert(scroll:SyncWidth(100) == 240 and scroll.content.width == 240)
        scroll.verticalScrollRange = 100
        scroll.scripts.OnMouseWheel(scroll, -1)
        assert(scroll.verticalScroll == 40)
        scroll.scripts.OnMouseWheel(scroll, 1)
        assert(scroll.verticalScroll == 0)
        scroll:SetContentHeight(500)
        assert(scroll.content.height == 500)
        scroll.verticalScrollRange = 30
        scroll.verticalScroll = 80
        scroll:SetContentHeight(20)
        assert(scroll.verticalScroll == 30 and scroll.content.height == 20)
        scroll:ResetScroll()
        assert(scroll.verticalScroll == 0)

        local empty = W.CreateEmptyState(parent)
        assert(empty and empty.title and empty.body and empty.hint and empty.icon)
        empty:SetData("Nada", "Cuerpo", "Pista")
        assert(empty.title.value == "Nada" and empty.body.value == "Cuerpo" and empty.hint.value == "Pista")
        assert(empty.icon.texture == addon.Theme.iconPath())

        mock.missingTemplates = { MissingTemplate = true }
        local created = W.TryCreateFrame("Frame", nil, parent, { "MissingTemplate" })
        mock.missingTemplates = nil
        assert(created and created.goldpilotTemplate == nil)
        local withTemplate = W.TryCreateFrame("Frame", nil, parent, { "UIPanelButtonTemplate" })
        assert(withTemplate and withTemplate.goldpilotTemplate == "UIPanelButtonTemplate")
    end,
    ["nativeList: secciones plegables, detalle con líneas y botones, selección y vacío"] = function(addon, mock)
        local parent = CreateFrame("Frame")
        local widget = addon.NativeList.New(parent, { top = 104 })
        assert(type(widget) == "table" and widget.frame and widget.list and widget.detail and widget.empty and widget.summary)
        assert(widget.card == nil, "sin opts.card no lleva fondo ilustrado")
        local clicked = 0
        local model = {
            sections = {
                { key = "uno", title = "Uno", color = { 0.35, 0.9, 0.4 }, rows = {
                    { key = "a", title = "Fila A", subtitle = "Sub A", meta = "+10", icon = "Interface/Icons/a",
                        detail = { title = "Detalle A", lines = {
                            { kind = "head", text = "CABECERA" },
                            { kind = "text", text = "Texto A" },
                            { kind = "entry", text = "Línea", meta = "10g" } },
                            buttons = { { text = "Hacer", onClick = function() clicked = clicked + 1 end } } } },
                } },
                { key = "dos", title = "Dos", color = { 1, 0.8, 0.25 }, rows = {
                    { key = "b", title = "Fila B", meta = "+20", icon = "Interface/Icons/b",
                        marker = { color = { 1, 0.5, 0.25 }, atlas = "missing-skill-atlas", tooltip = "Habilidad" },
                        detail = { title = "Detalle B", lines = { { kind = "text", text = "Texto B" } } } },
                } },
            },
            empty = { title = "Vacío" },
        }
        widget:SetModel(model)
        assert(widget.selectedKey == "a" and widget.detail.title.value == "Detalle A")
        assert(#widget.rows.used == 2 and #widget.headers.used == 2)
        local markerRow
        for _, row in ipairs(widget.rows.used) do if row.key == "b" then markerRow = row end end
        assert(markerRow.marker.texture == "Interface\\Buttons\\Arrow-Up-Up" and markerRow.marker.vertexColor[1] == 1
            and markerRow.markerTooltip == "Habilidad", "el marcador opcional usa flecha teñida y tooltip")
        assert(widget.detail.buttons[1].hidden == false and widget.detail.buttons[1].value == "Hacer")
        widget.detail.buttons[1].scripts.OnClick(widget.detail.buttons[1])
        assert(clicked == 1)
        assert(widget.entries.used[1].label.value == "Línea" and widget.entries.used[1].meta.value == "10g")

        local header = widget.headers.used[1]
        header.scripts.OnClick(header)
        assert(widget.collapsed.uno == true)
        local collapsed
        for _, item in ipairs(widget.headers.used) do if item.group == "uno" then collapsed = item end end
        assert(collapsed and collapsed.isCollapsed == true and #widget.rows.used == 1)

        widget.selectedKey = "b"
        widget:SetModel(model)
        assert(widget.detail.title.value == "Detalle B")
        widget:Refresh()
        assert(widget.selectedKey == "b" and widget.detail.title.value == "Detalle B")

        widget:SetModel({ sections = {}, empty = { title = "Vacío" } })
        assert(widget.selectedKey == nil and widget.empty.hidden == false)
        assert(widget.list.hidden == true and widget.detail.hidden == true)
        assert(widget.empty.title.value == "Vacío")
    end,
    ["selector: usa WowStyle1DropdownTemplate cuando existe y mantiene la API y el respaldo"] = function(addon, mock)
        local Widgets = addon.Widgets
        local originalCreateFrame, originalMenuUtil = CreateFrame, MenuUtil
        local parent = CreateFrame("Frame")
        local ok, err = pcall(function()
            MenuUtil = nil
            local fallback = Widgets.selector(parent, 150)
            assert(fallback.goldpilotTemplate == nil and fallback.template == nil and fallback.width == 150 and fallback.height == 24)
            fallback:SetText("Hora")
            assert(fallback:GetText() == "Hora")
            local current, changes = "uno", 0
            fallback:SetOptions(
                function()
                    return {
                        { value = "uno", label = "Uno" },
                        { value = "dos", label = "Dos" },
                        { value = "tres", label = "Tres" },
                    }
                end,
                function(value) return value == current end,
                function(value) current = value; changes = changes + 1 end)
            fallback.scripts.OnClick(fallback)
            assert(current == "dos" and changes == 1, "el respaldo pasa a la siguiente opción")
            fallback.scripts.OnClick(fallback)
            assert(current == "tres" and changes == 2)
            fallback.scripts.OnClick(fallback)
            assert(current == "uno" and changes == 3, "el respaldo da la vuelta a la lista")
            fallback:Choose("dos")
            assert(current == "dos" and changes == 4)

            MenuUtil = {}
            CreateFrame = function(kind, name, parentFrame, template)
                local frame = originalCreateFrame(kind, name, parentFrame, template)
                if kind == "DropdownButton" and template == "WowStyle1DropdownTemplate" then
                    function frame:SetupMenu(generator) self.menuGenerator = generator end
                    function frame:GenerateMenu() self.generated = (self.generated or 0) + 1 end
                    function frame:OverrideText(text) self.overridden = text end
                end
                return frame
            end
            local native = Widgets.selector(parent, 180)
            assert(native.goldpilotTemplate == "WowStyle1DropdownTemplate")
            assert(native.width == 180 and native.height == 24 and type(native.SetupMenu) == "function")
            local selected, chosen = "a", nil
            native:SetOptions(
                function()
                    return { { value = "a", label = "A" }, { value = "b", label = "B" } }
                end,
                function(value) return value == selected end,
                function(value) chosen = value; selected = value end)
            assert(type(native.menuGenerator) == "function", "SetOptions registra el menú")
            local root = { items = {} }
            function root:CreateRadio(label, isSelected, onSelect)
                local item = { label = label, isSelected = isSelected, onSelect = onSelect }
                self.items[#self.items + 1] = item
                return item
            end
            native.menuGenerator(native, root)
            assert(#root.items == 2 and root.items[1].label == "A" and root.items[2].label == "B",
                "SetOptions crea una opción por elemento")
            assert(root.items[1].isSelected() == true and root.items[2].isSelected() == false)
            root.items[2].onSelect()
            assert(chosen == "b" and selected == "b", "elegir una opción llama a onSelect")
            assert(native.generated == 1, "tras elegir regenera el menú")

            CreateFrame = originalCreateFrame
            mock.missingTemplates = { WowStyle1DropdownTemplate = true }
            local plain = Widgets.selector(parent, 120)
            assert(plain.goldpilotTemplate == nil and plain.template == nil and plain.width == 120,
                "sin plantilla vuelve el selector propio")
            mock.missingTemplates = nil

            CreateFrame = function(kind, name, parentFrame, template)
                return originalCreateFrame(kind, name, parentFrame, template)
            end
            local noMenu = Widgets.selector(parent, 100)
            assert(noMenu.goldpilotTemplate == nil and noMenu.template == nil, "sin SetupMenu también vuelve el respaldo")
        end)
        CreateFrame, MenuUtil = originalCreateFrame, originalMenuUtil
        mock.missingTemplates = nil
        if not ok then error(err) end
    end,
}
