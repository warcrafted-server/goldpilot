local _, addon = ...
-- Lista y detalle con el aspecto de las ventanas del juego: resumen opcional arriba, lista con cabeceras
-- plegables a la izquierda y detalle con iconos y tooltips a la derecha. Lo usan todas las pestañas salvo Biblioteca.
--
-- model = { summary = {...}?, sections = { { key?, title, count?, color?, collapsed?, rows = { row } } }, empty = { title, body, hint } }
-- collapsed es como empieza la sección; después manda lo que elija el jugador.
-- row = { key, title, subtitle?, meta?, metaColor?, badge?, icon?, dim?, color?, marker?, detail = table | function }
-- detail = { icon?, title, subtitle?, hint?, lines? | blocks?, buttons = { { text, onClick, enabled? } } }
-- lines = { { kind = "head"|"text"|"entry"|"scene"|"icons"|"bar"|"card", ... } } (entry: ver N.Entry; el resto: ver Graphics)
-- blocks = { { label?, scene?, bars?, text?, icons?, cards?, steps?, lines?, after? } } en ese orden; after es texto final.
-- lines del bloque = { { text, segments?, icon?, color?, indent?, hint?, onClick?, button = { text, onClick }? } }.
-- summary = { icon, iconCoords?, title, lines = { { text, color? } }, bar = { value, max, text }?, buttons = {...} }
local N, W, G = addon.Native, addon.Widgets, addon.Graphics
local NativeList = {}
addon.NativeList = NativeList

local SUMMARY_HEIGHT = 76
local CONTENT_INDENT = 8
-- Icono de la ficha redondo y con aro, como el objeto que se fabrica en la ventana de profesiones.
local DETAIL_ICON, DETAIL_MASK, DETAIL_RING = 52, 48, 66
local GOLD, GREY, WHITE, GREEN = { 1, 0.82, 0 }, { 0.5, 0.5, 0.5 }, { 1, 1, 1 }, { 0.1, 1, 0.1 }
local DONE_MARK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t "

local function inCombat()
    if type(addon.InCombat) == "function" and addon.InCombat() then return true end
    if type(InCombatLockdown) == "function" then
        local ok, value = pcall(InCombatLockdown)
        return ok and value == true
    end
    return false
end

local function segmentsText(segments)
    if addon.Theme and type(addon.Theme.SegmentsText) == "function" then return addon.Theme.SegmentsText(segments) end
    local parts = {}
    for _, segment in ipairs(segments or {}) do parts[#parts + 1] = tostring(segment.text or "") end
    return table.concat(parts)
end

local function pool(create)
    local p = { free = {}, used = {} }
    function p:Acquire()
        local item = table.remove(self.free) or create()
        item:Show()
        self.used[#self.used + 1] = item
        return item
    end
    function p:ReleaseAll()
        for _, item in ipairs(self.used) do item:Hide(); self.free[#self.free + 1] = item end
        self.used = {}
    end
    return p
end

-- Convierte los bloques (label, text, steps) en líneas del detalle nativo.
local function linesFromBlocks(blocks)
    local lines = {}
    for _, block in ipairs(blocks or {}) do
        if block.label then lines[#lines + 1] = { kind = "head", text = block.label } end
        if block.scene then lines[#lines + 1] = { kind = "scene", data = block.scene } end
        for _, bar in ipairs(block.bars or {}) do lines[#lines + 1] = { kind = "bar", data = bar } end
        if block.text and block.text ~= "" then
            lines[#lines + 1] = { kind = "text", text = block.text, color = block.color, indent = CONTENT_INDENT }
        end
        if block.icons and #block.icons > 0 then lines[#lines + 1] = { kind = "icons", data = { items = block.icons, size = block.iconSize } } end
        for _, card in ipairs(block.cards or {}) do lines[#lines + 1] = { kind = "card", data = card } end
        for _, step in ipairs(block.steps or {}) do
            local icon = step.icon or (step.spell and N.SpellIcon(step.spell)) or (step.item and N.ItemIcon(step.item)) or nil
            local entry = { kind = "entry", text = step.text, sub = step.sub, meta = step.meta, icon = icon,
                spell = step.spell, item = step.item, color = step.color, metaColor = step.metaColor,
                indent = CONTENT_INDENT + math.max(0, tonumber(step.indent) or 0) }
            if step.state == "done" then entry.text = DONE_MARK .. tostring(step.text or ""); entry.color = entry.color or GREY
            elseif step.state == "now" then entry.color = entry.color or GOLD end
            lines[#lines + 1] = entry
        end
        for _, line in ipairs(block.lines or {}) do
            lines[#lines + 1] = { kind = "entry", text = line.text, segments = line.segments, icon = line.icon,
                color = line.color, indent = CONTENT_INDENT + math.max(0, tonumber(line.indent) or 0),
                hint = line.hint, onClick = line.onClick, button = line.button, meta = line.meta, slot = line.slot }
        end
        if block.after and block.after ~= "" then
            lines[#lines + 1] = { kind = "text", text = block.after, color = block.afterColor, indent = CONTENT_INDENT }
        end
    end
    return lines
end

local function buildSummary(widget, root)
    local s = N.Panel(root, "list")
    s:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
    s:SetPoint("TOPRIGHT", root, "TOPRIGHT", 0, 0)
    s:SetHeight(SUMMARY_HEIGHT)
    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetSize(40, 40)
    s.icon:SetPoint("TOPLEFT", s, "TOPLEFT", 14, -14)
    s.title = N.Text(s, "GameFontNormalLarge")
    s.title:SetPoint("TOPLEFT", s.icon, "TOPRIGHT", 10, 0)
    s.bar = N.ProgressBar(s, 250, 14)
    s.bar:SetPoint("TOPLEFT", s.title, "BOTTOMLEFT", 2, -8)
    s.buttons = {}
    for index = 1, 2 do
        local button = N.Button(s, "", 160, function(b) if b.action then b.action() end end)
        if index == 1 then button:SetPoint("TOPRIGHT", s, "TOPRIGHT", -12, -12)
        else button:SetPoint("TOPRIGHT", s.buttons[1], "BOTTOMRIGHT", 0, -6) end
        s.buttons[index] = button
    end
    s.title:SetPoint("RIGHT", s.buttons[1], "LEFT", -10, 0)
    s.lines = {}
    for index = 1, 2 do
        local line = N.Text(s, "GameFontHighlightSmall")
        line:SetPoint("RIGHT", s.buttons[1], "LEFT", -10, 0)
        s.lines[index] = line
    end
    widget.summary = s
    return s
end

local function buildDetail(widget, root)
    local d = N.Panel(root, "detail")
    d.icon = d:CreateTexture(nil, "ARTWORK")
    d.icon:SetSize(DETAIL_ICON, DETAIL_ICON)
    d.icon:SetPoint("TOPLEFT", d, "TOPLEFT", 24, -22)
    if type(d.CreateMaskTexture) == "function" and type(d.icon.AddMaskTexture) == "function" then
        local mask = d:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetSize(DETAIL_MASK, DETAIL_MASK)
        mask:SetPoint("CENTER", d.icon, "CENTER")
        d.icon:AddMaskTexture(mask)
        if N.HasAtlas("auctionhouse-itemicon-border-white") then
            d.ring = d:CreateTexture(nil, "OVERLAY")
            d.ring:SetAtlas("auctionhouse-itemicon-border-white")
            d.ring:SetSize(DETAIL_RING, DETAIL_RING)
            d.ring:SetPoint("CENTER", d.icon, "CENTER")
        end
    end
    d.title = N.Text(d, type(_G.GameFontHighlightMed2) == "table" and "GameFontHighlightMed2" or "GameFontHighlightLarge")
    d.title:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 12, -8)
    d.title:SetPoint("RIGHT", d, "RIGHT", -16, 0)
    if d.title.SetWordWrap then d.title:SetWordWrap(false) end
    d.subtitle = N.Text(d, "GameFontHighlight")
    d.subtitle:SetPoint("TOPLEFT", d.title, "BOTTOMLEFT", 0, -4)
    d.subtitle:SetPoint("RIGHT", d, "RIGHT", -16, 0)
    if d.subtitle.SetWordWrap then d.subtitle:SetWordWrap(false) end
    d.buttons = {}
    for index = 1, 3 do
        local button = N.Button(d, "", 140, function(b) if b.action then b.action() end end)
        if index == 1 then button:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -12, 12)
        else button:SetPoint("RIGHT", d.buttons[index - 1], "LEFT", -8, 0) end
        button:Hide()
        d.buttons[index] = button
    end
    d.hint = N.Text(d, "GameFontHighlightSmall")
    d.hint:SetPoint("BOTTOMLEFT", d, "BOTTOMLEFT", 16, 18)
    d.hint:SetTextColor(0.6, 0.6, 0.6)
    local scroll = W.CreateScroll(d)
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", d.icon, "BOTTOMLEFT", 0, -12)
    scroll:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -30, 42)
    d.scroll = scroll
    widget.detail = d
    local content = scroll.content
    widget.heads = pool(function() return N.Text(content, "GameFontNormalSmall") end)
    widget.paragraphs = pool(function() return N.Paragraph(content) end)
    widget.entries = pool(function() return N.Entry(content) end)
    widget.graphics = {
        scene = pool(function() return G.Scene(content) end),
        icons = pool(function() return G.Icons(content) end),
        bar = pool(function() return G.Bar(content) end),
        card = pool(function() return G.Card(content) end),
    }
    return d
end

local function rowTooltip(row)
    local data = row.data
    local markerTooltip = row.markerTooltip
    if not data or (not markerTooltip and (not data.subtitle or data.subtitle == "")) or not GameTooltip or inCombat() then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(data.title or "", 1, 0.82, 0)
    if markerTooltip then GameTooltip:AddLine(markerTooltip, 1, 1, 1, true) end
    if data.subtitle and data.subtitle ~= "" then GameTooltip:AddLine(data.subtitle, 1, 1, 1, true) end
    GameTooltip:Show()
end

-- opts.top deja sitio arriba, p. ej. para una barra de filtros; opts.card es el fondo de la ficha
-- cuando la fila no trae el suyo (una clave de N.CARD_FILES o un atlas).
function NativeList.New(parent, opts)
    -- La lista y las piezas gráficas del detalle llegan en los pasos siguientes del plan.
    if not (N and W and G and W.TryCreateFrame and W.CreateScroll and W.CreateEmptyState) then return nil end
    local root = W.TryCreateFrame("Frame", nil, parent)
    if not root then return nil end
    local listWidth = math.max(300, math.floor((parent:GetWidth() or 900) * 0.4))
    local top = opts and tonumber(opts.top) or 0
    root:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -top)
    root:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
    local widget = { frame = root, collapsed = {}, card = opts and opts.card or nil }
    buildSummary(widget, root)
    local list = N.Panel(root, "list")
    list:SetWidth(listWidth)
    local scroll = W.CreateScroll(list)
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", list, "TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -28, 8)
    list.scroll = scroll
    widget.list = list
    local detail = buildDetail(widget, root)
    detail:SetPoint("TOPLEFT", list, "TOPRIGHT", 6, 0)
    detail:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 0)
    widget.empty = W.CreateEmptyState(root)
    widget.empty:SetAllPoints(root)
    local listContent = scroll.content
    widget.headers = pool(function()
        return N.Header(listContent, function(h)
            widget.collapsed[h.group] = not h.isCollapsed
            widget:SetModel(widget.model)
        end)
    end)
    widget.rows = pool(function()
        local row = N.Row(listContent, function(r)
            widget.selectedKey = r.key
            if widget.onSelect then widget.onSelect(r.data) end
            widget:SetModel(widget.model)
        end)
        row:SetScript("OnEnter", rowTooltip)
        row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        return row
    end)

    function widget:_layout(hasSummary)
        list:ClearAllPoints()
        if hasSummary then
            self.summary:Show()
            list:SetPoint("TOPLEFT", self.summary, "BOTTOMLEFT", 0, -6)
        else
            self.summary:Hide()
            list:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
        end
        list:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 0, 0)
    end

    function widget:_renderSummary(data)
        local s = self.summary
        s.icon:SetTexture(data.icon)
        if data.iconCoords then s.icon:SetTexCoord(unpack(data.iconCoords)) else s.icon:SetTexCoord(0, 1, 0, 1) end
        s.title:SetText(data.title or "")
        local anchor = s.title
        if data.bar then
            s.bar:Show()
            s.bar:SetMinMaxValues(0, math.max(1, data.bar.max or 1))
            s.bar:SetValue(data.bar.value or 0)
            s.bar.text:SetText(data.bar.text or "")
            anchor = s.bar
        else
            s.bar:Hide()
        end
        for index, line in ipairs(s.lines) do
            local value = data.lines and data.lines[index]
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, index == 1 and -6 or -4)
            line:SetPoint("RIGHT", s.buttons[1], "LEFT", -10, 0)
            if value then
                local c = value.color or N.ROW_COLOR
                line:SetText(value.segments and segmentsText(value.segments) or value.text or "")
                line:SetTextColor(c[1], c[2], c[3])
                line:Show()
                anchor = line
            else
                line:SetText("")
                line:Hide()
            end
        end
        for index, button in ipairs(s.buttons) do
            local spec = data.buttons and data.buttons[index]
            if spec then
                button:SetText(spec.text or "")
                button.action = spec.onClick
                if spec.enabled == false then button:Disable() else button:Enable() end
                button:Show()
            else
                button:Hide()
            end
        end
    end

    function widget:_renderDetail(row)
        if self.detail.SetCard then -- row.card solo cuenta como ilustración si es su nombre: Ahora guarda ahí los datos de la fila.
        self.detail:SetCard(type(row and row.card) == "string" and row.card or self.card) end
        local d = self.detail
        self.heads:ReleaseAll(); self.paragraphs:ReleaseAll(); self.entries:ReleaseAll()
        for _, p in pairs(self.graphics) do p:ReleaseAll() end
        for _, button in ipairs(d.buttons) do button:Hide() end
        local data = row and row.detail
        if type(data) == "function" then data = data(row) end
        self.shown = data
        data = data or {}
        d.icon:SetTexture(data.icon or (row and row.icon))
        d.title:SetText(data.title or (row and row.title) or "")
        d.subtitle:SetText(data.subtitle or (row and row.subtitle) or "")
        d.hint:SetText(data.hint or "")
        local lines = data.lines or linesFromBlocks(data.blocks)
        local content = d.scroll.content
        local width = d.scroll:SyncWidth(300)
        local y = 0
        for _, line in ipairs(lines) do
            if line.kind == "head" then
                local label = self.heads:Acquire()
                if y > 0 then y = y + 14 end
                label:ClearAllPoints()
                label:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
                label:SetText(line.text or "")
                y = y + 18
            elseif line.kind == "text" then
                local paragraph = self.paragraphs:Acquire()
                local indent = tonumber(line.indent) or 0
                paragraph:ClearAllPoints()
                paragraph:SetPoint("TOPLEFT", content, "TOPLEFT", indent, -y - 2)
                y = y + paragraph:SetData(line.text, line.color, math.max(40, width - indent - 4)) + 9
            elseif self.graphics[line.kind] then
                local piece = self.graphics[line.kind]:Acquire()
                piece:ClearAllPoints()
                piece:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y - 2)
                local height = piece:SetData(line.data or {}, width - 4)
                if height > 0 then y = y + height + (line.kind == "card" and 4 or 8) end
            else
                local entry = self.entries:Acquire()
                entry:ClearAllPoints()
                entry:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
                entry:SetWidth(width)
                y = y + entry:SetData(line) + 3
            end
        end
        d.scroll:SetContentHeight(y)
        local count = 0
        for _, spec in ipairs(data.buttons or {}) do
            count = count + 1
            local button = d.buttons[count]
            if button then
                button:SetText(spec.text or "")
                button.action = spec.onClick
                if spec.enabled == false then button:Disable() else button:Enable() end
                button:Show()
            end
        end
        d.hint:SetPoint("RIGHT", count > 0 and d.buttons[math.min(count, 3)] or d, count > 0 and "LEFT" or "RIGHT", -10, 0)
    end

    function widget:SetModel(model)
        if inCombat() then return end
        self.model = type(model) == "table" and model or { sections = {} }
        local flat = {}
        for _, section in ipairs(self.model.sections or {}) do
            for _, row in ipairs(section.rows or {}) do flat[#flat + 1] = row end
        end
        self.headers:ReleaseAll(); self.rows:ReleaseAll()
        if #flat == 0 then
            self.summary:Hide(); list:Hide(); self.detail:Hide(); self.empty:Show()
            local data = self.model.empty or {}
            self.empty:SetData(data.title, data.body, data.hint)
            self.selectedKey = nil
            return
        end
        self.empty:Hide(); list:Show(); self.detail:Show()
        self:_layout(self.model.summary ~= nil)
        if self.model.summary then self:_renderSummary(self.model.summary) end
        local selected
        for _, row in ipairs(flat) do if row.key == self.selectedKey then selected = row end end
        if not selected then selected = flat[1]; self.selectedKey = selected.key end
        local y, width = 0, scroll:SyncWidth(listWidth - 36)
        for _, section in ipairs(self.model.sections or {}) do
            local rows = section.rows or {}
            if #rows > 0 then
                local group = section.key or section.title
                local header = self.headers:Acquire()
                header.group = group
                header:ClearAllPoints()
                header:SetPoint("TOPLEFT", listContent, "TOPLEFT", 0, -y)
                header:SetWidth(width)
                local collapsed = self.collapsed[group]
                if collapsed == nil then collapsed = section.collapsed == true end
                header.isCollapsed = collapsed
                header:SetData(section.title, section.count, collapsed)
                local hc = section.color or GOLD
                header.label:SetTextColor(hc[1], hc[2], hc[3])
                y = y + (N.HEADER_HEIGHT or N.ROW_HEIGHT) + 4
                if not collapsed then
                    for _, data in ipairs(rows) do
                        local row = self.rows:Acquire()
                        row.key, row.data = data.key, data
                        row:ClearAllPoints()
                        row:SetPoint("TOPLEFT", listContent, "TOPLEFT", 0, -y)
                        row:SetWidth(width)
                        row.icon:SetTexture(data.icon)
                        row.icon:SetDesaturated(data.dim == true)
                        row.label:SetText(data.title or "")
                        row.meta:SetText(data.meta or data.badge or "")
                        row.warning:SetText(data.warning or "")
                        local marker = data.marker
                        if marker then
                            if marker.atlas and N.HasAtlas(marker.atlas) then
                                row.marker:SetAtlas(marker.atlas)
                            else
                                row.marker:SetTexture(marker.texture or "Interface\\Buttons\\Arrow-Up-Up")
                            end
                            local mc = marker.color or WHITE
                            row.marker:SetVertexColor(mc[1], mc[2], mc[3])
                            row.marker:Show()
                            row.markerTooltip = marker.tooltip
                        else
                            row.marker:Hide()
                            row.markerTooltip = nil
                        end
                        local c = data.color or (data.dim and GREY) or N.ROW_COLOR
                        row.label:SetTextColor(c[1], c[2], c[3])
                        local mc = data.metaColor or c
                        row.meta:SetTextColor(mc[1], mc[2], mc[3])
                        row:SetSelected(data.key == self.selectedKey)
                        y = y + N.ROW_HEIGHT
                    end
                    y = y + 8
                end
            end
        end
        scroll:SetContentHeight(y)
        self:_renderDetail(selected)
        if self.shownKey ~= self.selectedKey then
            self.shownKey = self.selectedKey
            self.detail.scroll:SetVerticalScroll(0)
        end
    end
    -- Repinta con el mismo modelo sin perder la fila elegida ni el desplazamiento de la ficha.
    function widget:Refresh()
        if not self.model then return end
        local position = self.detail.scroll.GetVerticalScroll and self.detail.scroll:GetVerticalScroll() or 0
        self:SetModel(self.model)
        if self.detail.scroll.SetVerticalScroll then self.detail.scroll:SetVerticalScroll(position) end
    end
    return widget
end

NativeList.GOLD, NativeList.GREY, NativeList.WHITE, NativeList.GREEN = GOLD, GREY, WHITE, GREEN
