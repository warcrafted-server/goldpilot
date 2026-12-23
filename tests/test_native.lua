return {
    ["native: piezas del juego con atlas y respaldo sin ellos"] = function(addon, mock)
        local N = addon.Native
        assert(type(N) == "table" and N.ROW_HEIGHT == 22 and N.HEADER_HEIGHT == 25)
        assert(type(addon.NativeList) == "table" and addon.NativeList.GOLD[1] == 1)
        assert(addon.NativeList.New(CreateFrame("Frame")) == nil, "sin piezas gráficas del detalle no monta la lista")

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

            MenuUtil = {}
            CreateFrame = function(kind, name, parentFrame, template)
                local frame = originalCreateFrame(kind, name, parentFrame, template)
                if kind == "DropdownButton" and template == "WowStyle1DropdownTemplate" then
                    function frame:SetupMenu(generator) self.menuGenerator = generator end
                    function frame:OverrideText(text) self.overridden = text end
                end
                return frame
            end
            local native = Widgets.selector(parent, 180)
            assert(native.goldpilotTemplate == "WowStyle1DropdownTemplate")
            assert(native.width == 180 and native.height == 24 and type(native.SetupMenu) == "function")
            native:SetText("Todos")
            assert(native:GetText() == "Todos" and native.overridden == "Todos")
            local clicked = 0
            native:SetScript("OnClick", function() clicked = clicked + 1 end)
            native.scripts.OnClick(native)
            assert(clicked == 1, "el OnClick de las pestañas sigue funcionando")
            native:SetText(nil)
            assert(native:GetText() == "" and native.overridden == "")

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
