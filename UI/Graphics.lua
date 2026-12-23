local _, addon = ...

-- Piezas gráficas del detalle: mapa de zona con marcadores, modelo 3D de una criatura, rejilla de
-- objetos, tarjetas grandes y barras. Todo con texturas del propio cliente.
local N = addon.Native
local G = {}
addon.Graphics = G

local MAX_PINS = 80
-- Marcadores del mapa: textura y tamaño. Los puntos de aparición son pequeños porque suelen ser muchos.
local PIN = {
    kill = { "Interface\\Common\\Indicator-Red", 10 },
    object = { "Interface\\Common\\Indicator-Yellow", 10 },
    spot = { "Interface\\Common\\Indicator-Green", 10 },
    giver = { "Interface\\GossipFrame\\AvailableQuestIcon", 16 },
    turnin = { "Interface\\GossipFrame\\ActiveQuestIcon", 16 },
    vendor = { "Interface\\GossipFrame\\VendorGossipIcon", 16 },
    trainer = { "Interface\\GossipFrame\\TrainerGossipIcon", 16 },
    entrance = { "Interface\\TargetingFrame\\UI-TargetingFrame-Skull", 18 },
}
G.PIN = PIN

local function inCombat()
    if type(InCombatLockdown) ~= "function" then return false end
    local ok, value = pcall(InCombatLockdown)
    return ok and value == true
end

local function call(object, method, ...)
    local fn = object and object[method]
    if type(fn) ~= "function" then return false end
    return pcall(fn, object, ...)
end

-- Capa base del mapa: tamaño de la capa y de cada tesela, y la lista de texturas en orden de filas.
local function mapArt(uiMapID)
    if not (C_Map and type(C_Map.GetMapArtLayers) == "function" and type(C_Map.GetMapArtLayerTextures) == "function") then return nil end
    local ok, layers = pcall(C_Map.GetMapArtLayers, uiMapID)
    local layer = ok and type(layers) == "table" and layers[1] or nil
    if not layer or not layer.tileWidth or not layer.layerWidth then return nil end
    local okT, textures = pcall(C_Map.GetMapArtLayerTextures, uiMapID, 1)
    if not okT or type(textures) ~= "table" or #textures == 0 then return nil end
    return layer, textures
end

local function mapName(uiMapID)
    if not (C_Map and type(C_Map.GetMapInfo) == "function") then return nil end
    local ok, info = pcall(C_Map.GetMapInfo, uiMapID)
    return ok and type(info) == "table" and info.name or nil
end

local function playerPosition(uiMapID)
    if not (C_Map and type(C_Map.GetBestMapForUnit) == "function" and type(C_Map.GetPlayerMapPosition) == "function") then return nil end
    local ok, current = pcall(C_Map.GetBestMapForUnit, "player")
    if not ok or current ~= uiMapID then return nil end
    local okP, position = pcall(C_Map.GetPlayerMapPosition, uiMapID, "player")
    if not okP or type(position) ~= "table" then return nil end
    local okX, x, y = pcall(position.GetXY, position)
    if okX and x and y and x > 0 and y > 0 then return x, y end
    return nil
end

-- Mapa de zona con marcadores. SetData devuelve el alto ocupado (0 si el cliente no da el mapa).
-- data = { map = uiMapID, pins = { { x, y, kind, label? } }, label? }; x e y en 0-1.
function G.ZoneMap(parent)
    local frame = CreateFrame("Button", nil, parent)
    call(frame, "SetClipsChildren", true)
    frame.tiles, frame.pins = {}, {}
    frame.back = frame:CreateTexture(nil, "BACKGROUND")
    frame.back:SetAllPoints(frame)
    frame.back:SetColorTexture(0, 0, 0, 0.6)
    frame.border = N.Panel(frame)
    frame.border:SetAllPoints(frame)
    if frame.border.SetBackdropColor then frame.border:SetBackdropColor(0, 0, 0, 0) end
    call(frame.border, "SetFrameLevel", (frame.GetFrameLevel and frame:GetFrameLevel() or 1) + 3)
    frame.caption = N.Text(frame.border, "GameFontNormalSmall")
    frame.caption:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 8, 7)
    frame.player = frame:CreateTexture(nil, "OVERLAY")
    frame.player:SetTexture("Interface\\WorldMap\\WorldMapArrow")
    frame.player:SetSize(20, 20)

    local function pin(index)
        local texture = frame.pins[index]
        if not texture then
            texture = frame:CreateTexture(nil, "OVERLAY")
            frame.pins[index] = texture
        end
        return texture
    end

    function frame:SetData(data, width)
        for _, texture in ipairs(self.tiles) do texture:Hide() end
        for _, texture in ipairs(self.pins) do texture:Hide() end
        self.player:Hide()
        self.mapID = data and tonumber(data.map) or nil
        local layer, textures
        if self.mapID then layer, textures = mapArt(self.mapID) end
        if not layer then self:Hide(); return 0 end
        local scale = width / layer.layerWidth
        local height = math.floor(layer.layerHeight * scale + 0.5)
        self:SetSize(width, height)
        local columns = math.ceil(layer.layerWidth / layer.tileWidth)
        for index, fileID in ipairs(textures) do
            local tile = self.tiles[index]
            if not tile then
                tile = self:CreateTexture(nil, "ARTWORK")
                self.tiles[index] = tile
            end
            local column, row = (index - 1) % columns, math.floor((index - 1) / columns)
            tile:ClearAllPoints()
            tile:SetPoint("TOPLEFT", self, "TOPLEFT", column * layer.tileWidth * scale, -row * layer.tileHeight * scale)
            tile:SetSize(layer.tileWidth * scale, layer.tileHeight * scale)
            tile:SetTexture(fileID)
            tile:Show()
        end
        local count = 0
        for _, p in ipairs(data.pins or {}) do
            local x, y = tonumber(p.x or p[1]), tonumber(p.y or p[2])
            local style = PIN[p.kind or p[3]] or PIN.spot
            if x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 and count < MAX_PINS then
                count = count + 1
                local texture = pin(count)
                texture:SetTexture(style[1])
                if style[3] then texture:SetTexCoord(unpack(style[3])) else texture:SetTexCoord(0, 1, 0, 1) end
                texture:SetSize(style[2], style[2])
                texture:ClearAllPoints()
                texture:SetPoint("CENTER", self, "TOPLEFT", x * width, -y * height)
                texture:Show()
            end
        end
        local px, py = playerPosition(self.mapID)
        if px then
            self.player:ClearAllPoints()
            self.player:SetPoint("CENTER", self, "TOPLEFT", px * width, -py * height)
            self.player:Show()
        end
        self.caption:SetText(data.label or mapName(self.mapID) or "")
        self:Show()
        return height
    end

    -- Clic: abre el mapa del mundo en esa zona.
    frame:SetScript("OnClick", function(self)
        if not self.mapID or inCombat() then return end
        if type(OpenWorldMap) == "function" then pcall(OpenWorldMap, self.mapID)
        elseif WorldMapFrame and type(ToggleWorldMap) == "function" then pcall(ToggleWorldMap) end
    end)
    frame:SetScript("OnEnter", function(self)
        if not GameTooltip or inCombat() or not self.mapID then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(mapName(self.mapID) or "", 1, 0.82, 0)
        GameTooltip:AddLine((addon.L and addon.L.GFX_MAP_CLICK) or "", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return frame
end

-- Modelo 3D de una criatura que gira despacio; arrastrando con el ratón se gira a mano. Si el
-- cliente aún no tiene la criatura en caché, reintenta unas veces y deja el icono de respaldo.
local RETRIES, RETRY_SECONDS, SPIN = 4, 0.6, 0.35
function G.Model(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame.back = frame:CreateTexture(nil, "BACKGROUND")
    frame.back:SetAllPoints(frame)
    frame.back:SetTexture("Interface\\FrameGeneral\\UI-Background-Marble")
    frame.shade = frame:CreateTexture(nil, "BORDER")
    frame.shade:SetAllPoints(frame)
    frame.shade:SetColorTexture(0, 0, 0, 0.45)
    frame.border = N.Panel(frame)
    frame.border:SetAllPoints(frame)
    if frame.border.SetBackdropColor then frame.border:SetBackdropColor(0, 0, 0, 0) end
    frame.fallback = frame:CreateTexture(nil, "ARTWORK")
    frame.fallback:SetSize(56, 56)
    frame.fallback:SetPoint("CENTER", frame, "CENTER", 0, 6)
    frame.caption = N.Text(frame.border, "GameFontNormalSmall")
    frame.caption:SetPoint("BOTTOM", frame, "BOTTOM", 0, 8)
    frame.caption:SetJustifyH("CENTER")
    local okModel, model = pcall(CreateFrame, "PlayerModel", nil, frame)
    if okModel and model then
        model:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
        model:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 4)
        frame.model = model
    end

    local function loaded(self)
        local okFile, file = call(self, "GetModelFileID")
        return okFile and file ~= nil and file ~= 0
    end

    function frame:SetData(data, width, height)
        self:SetSize(width, height)
        self.npc, self.tries, self.wait, self.facing = data and tonumber(data.npc), 0, 0, 0
        self.fallback:SetTexture(data and data.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        self.fallback:Show()
        self.caption:SetText(data and data.label or "")
        if self.model then
            call(self.model, "ClearModel")
            if self.npc then
                call(self.model, "SetCreature", self.npc)
                call(self.model, "SetFacing", 0)
                self.model:Show()
            else
                self.model:Hide()
            end
        end
        self:Show()
        return height
    end

    frame:SetScript("OnUpdate", function(self, elapsed)
        local model = self.model
        if not model or not self.npc then return end
        if loaded(model) then
            self.fallback:Hide()
            if not self.dragging then
                self.facing = (self.facing + SPIN * (elapsed or 0)) % (2 * math.pi)
                call(model, "SetFacing", self.facing)
            end
        elseif self.tries < RETRIES then
            self.wait = self.wait + (elapsed or 0)
            if self.wait >= RETRY_SECONDS then
                self.wait, self.tries = 0, self.tries + 1
                call(model, "SetCreature", self.npc)
            end
        end
    end)
    if frame.model then
        call(frame.model, "EnableMouse", true)
        frame.model:SetScript("OnMouseDown", function(self)
            frame.dragging = GetCursorPosition and select(1, GetCursorPosition()) or nil
        end)
        frame.model:SetScript("OnMouseUp", function() frame.dragging = nil end)
        frame.model:SetScript("OnUpdate", function(self)
            if not frame.dragging or type(GetCursorPosition) ~= "function" then return end
            local x = GetCursorPosition()
            frame.facing = (frame.facing + (x - frame.dragging) / 80) % (2 * math.pi)
            frame.dragging = x
            call(self, "SetFacing", frame.facing)
        end)
    end
    return frame
end

-- Escena: modelo (o icono grande) a la izquierda y mapa a la derecha; con uno solo ocupa todo el ancho.
-- data = { npc?, icon?, label?, map?, pins?, mapLabel? }
local MODEL_WIDTH, MODEL_ONLY_HEIGHT, SIDE_BY_SIDE = 150, 170, 360
-- Solo, el modelo va en un marco casi cuadrado y centrado: en uno ancho y bajo la cámara corta la cabeza y los pies.
local SOLO_WIDTH, SOLO_HEIGHT = 230, 240
function G.Scene(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame.model = G.Model(frame)
    frame.map = G.ZoneMap(frame)
    function frame:SetData(data, width)
        local hasModel = data.npc ~= nil or data.icon ~= nil
        local mapData = data.map and { map = data.map, pins = data.pins, label = data.mapLabel } or nil
        -- En un hueco estrecho el modelo va encima del mapa en lugar de a su lado.
        local beside = hasModel and width >= SIDE_BY_SIDE
        local mapWidth = beside and (width - MODEL_WIDTH - 6) or width
        local mapHeight = mapData and self.map:SetData(mapData, mapWidth) or 0
        if mapHeight == 0 then self.map:Hide(); beside = false end
        local height, modelHeight = 0, 0
        if hasModel then
            local solo = not beside and mapHeight == 0
            modelHeight = beside and mapHeight or solo and SOLO_HEIGHT or MODEL_ONLY_HEIGHT
            local modelWidth = beside and MODEL_WIDTH or math.min(width, SOLO_WIDTH)
            self.model:ClearAllPoints()
            if beside then
                self.model:SetPoint("TOPLEFT", self, "TOPLEFT", 0, 0)
            else
                self.model:SetPoint("TOP", self, "TOP", 0, 0)
            end
            self.model:SetData(data, modelWidth, modelHeight)
        else
            self.model:Hide()
        end
        self.map:ClearAllPoints()
        if beside or not hasModel then
            self.map:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, 0)
            height = math.max(mapHeight, modelHeight)
        else
            self.map:SetPoint("TOPLEFT", self, "TOPLEFT", 0, -modelHeight - (mapHeight > 0 and 6 or 0))
            height = modelHeight + (mapHeight > 0 and mapHeight + 6 or 0)
        end
        self:SetSize(width, height)
        if height == 0 then self:Hide() else self:Show() end
        return height
    end
    return frame
end

-- Rejilla de huecos de objeto con su calidad, tooltip y un número opcional (cantidad o «2/5»).
-- data = { items = { { item, count?, dim?, mark? } }, size? }; mark = "up" pone la flecha verde de mejora.
local SLOT_GAP = 6
function G.Icons(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame.slots = {}
    function frame:SetData(data, width)
        local size = data.size or 34
        for _, slot in ipairs(self.slots) do slot:Hide() end
        local perRow = math.max(1, math.floor((width + SLOT_GAP) / (size + SLOT_GAP)))
        local count = 0
        for _, entry in ipairs(data.items or {}) do
            local itemID = tonumber(type(entry) == "table" and (entry.item or entry[1]) or entry)
            if itemID then
                count = count + 1
                local slot = self.slots[count]
                if not slot then
                    slot = N.ItemSlot(self, size)
                    slot.count = N.Text(slot, "NumberFontNormal")
                    slot.count:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -2, 2)
                    slot.count:SetJustifyH("RIGHT")
                    slot.mark = slot:CreateTexture(nil, "OVERLAY")
                    slot.mark:SetTexture("Interface\\Buttons\\UI-MicroStream-Green")
                    slot.mark:SetSize(14, 14)
                    slot.mark:SetPoint("TOPLEFT", slot, "TOPLEFT", -2, 2)
                    self.slots[count] = slot
                end
                slot:SetSize(size, size)
                slot:SetItem(itemID)
                slot.icon:SetDesaturated(type(entry) == "table" and entry.dim == true)
                slot.count:SetText(type(entry) == "table" and entry.count and tostring(entry.count) or "")
                if type(entry) == "table" and entry.mark == "up" then slot.mark:Show() else slot.mark:Hide() end
                local column, row = (count - 1) % perRow, math.floor((count - 1) / perRow)
                slot:ClearAllPoints()
                slot:SetPoint("TOPLEFT", self, "TOPLEFT", column * (size + SLOT_GAP), -row * (size + SLOT_GAP))
                slot:Show()
            end
        end
        local rows = math.ceil(count / perRow)
        local height = rows > 0 and rows * (size + SLOT_GAP) - SLOT_GAP + 2 or 0
        self:SetSize(width, height)
        return height
    end
    return frame
end

-- Barra ancha con texto a la izquierda y valor encima. data = { value, max, text?, label?, color? }
function G.Bar(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame.label = N.Text(frame, "GameFontHighlightSmall")
    frame.label:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, 0)
    frame.bar = N.ProgressBar(frame, 200, 12)
    function frame:SetData(data, width)
        local top = 0
        if data.label and data.label ~= "" then
            self.label:SetText(data.label); self.label:Show(); top = 15
        else
            self.label:Hide()
        end
        self.bar:ClearAllPoints()
        self.bar:SetPoint("TOPLEFT", self, "TOPLEFT", 6, -top - 6)
        self.bar:SetWidth(width - 12)
        self.bar:SetMinMaxValues(0, math.max(1, tonumber(data.max) or 1))
        self.bar:SetValue(math.min(tonumber(data.value) or 0, math.max(1, tonumber(data.max) or 1)))
        local c = data.color or { 0, 0.55, 0.1 }
        self.bar:SetStatusBarColor(c[1], c[2], c[3])
        self.bar.text:SetText(data.text or "")
        local height = top + 26
        self:SetSize(width, height)
        return height
    end
    return frame
end

-- Tarjeta: icono grande, título, línea de detalle, dato a la derecha y barra opcional.
-- data = { icon?, item?, spell?, npc?, text, sub?, meta?, color?, metaColor?, bar = { value, max, text, color }?, onClick? }
local CARD_HEIGHT, CARD_BAR = 44, 14
function G.Card(parent)
    local card = CreateFrame("Button", nil, parent)
    card.back = card:CreateTexture(nil, "BACKGROUND")
    card.back:SetAllPoints(card)
    card.back:SetColorTexture(1, 1, 1, 0.04)
    local highlight = card:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    highlight:SetBlendMode("ADD")
    highlight:SetAllPoints(card)
    card.slot = N.ItemSlot(card, 34)
    card.slot:SetPoint("TOPLEFT", card, "TOPLEFT", 4, -5)
    card.slot:EnableMouse(false)
    card.meta = N.Text(card, "GameFontNormal")
    card.meta:SetPoint("TOPRIGHT", card, "TOPRIGHT", -8, -8)
    card.meta:SetJustifyH("RIGHT")
    card.label = N.Text(card, "GameFontNormal")
    card.label:SetPoint("TOPLEFT", card.slot, "TOPRIGHT", 8, -2)
    card.label:SetPoint("RIGHT", card.meta, "LEFT", -6, 0)
    if card.label.SetWordWrap then card.label:SetWordWrap(false) end
    card.sub = N.Text(card, "GameFontHighlightSmall")
    card.sub:SetPoint("TOPLEFT", card.label, "BOTTOMLEFT", 0, -3)
    card.sub:SetPoint("RIGHT", card, "RIGHT", -8, 0)
    if card.sub.SetWordWrap then card.sub:SetWordWrap(false) end
    card.bar = N.ProgressBar(card, 200, 9)
    card.bar.text:SetFontObject("GameFontHighlightSmall")

    function card:SetData(data, width)
        self.data = data
        if data.item then
            self.slot:SetItem(data.item)
        else
            self.slot.itemID = nil
            self.slot.icon:SetTexture(data.icon or (data.spell and N.SpellIcon(data.spell)) or "Interface\\Icons\\INV_Misc_QuestionMark")
            self.slot.border:Hide()
        end
        self.slot.icon:SetDesaturated(data.dim == true)
        local c = data.color or (data.dim and { 0.5, 0.5, 0.5 }) or { 1, 0.82, 0 }
        self.label:SetText(data.text or "")
        self.label:SetTextColor(c[1], c[2], c[3])
        local m = data.metaColor or { 1, 1, 1 }
        self.meta:SetText(data.meta or "")
        self.meta:SetTextColor(m[1], m[2], m[3])
        self.sub:SetText(data.sub or "")
        self.sub:SetTextColor(0.8, 0.8, 0.8)
        local height = CARD_HEIGHT
        if data.bar then
            self.bar:ClearAllPoints()
            self.bar:SetPoint("TOPLEFT", self.slot, "BOTTOMLEFT", 46, -2)
            self.bar:SetWidth(width - 62)
            self.bar:SetMinMaxValues(0, math.max(1, tonumber(data.bar.max) or 1))
            self.bar:SetValue(tonumber(data.bar.value) or 0)
            local bc = data.bar.color or { 0, 0.55, 0.1 }
            self.bar:SetStatusBarColor(bc[1], bc[2], bc[3])
            self.bar.text:SetText(data.bar.text or "")
            self.bar:Show()
            height = height + CARD_BAR
        else
            self.bar:Hide()
        end
        self:SetSize(width, height)
        return height
    end
    card:SetScript("OnEnter", function(self)
        local data = self.data
        if not data or not GameTooltip or inCombat() then return end
        if data.item then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); pcall(GameTooltip.SetItemByID, GameTooltip, data.item); GameTooltip:Show()
        elseif data.spell then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); pcall(GameTooltip.SetSpellByID, GameTooltip, data.spell); GameTooltip:Show()
        elseif data.tooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(data.text or "", 1, 0.82, 0)
            GameTooltip:AddLine(data.tooltip, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    card:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    card:SetScript("OnClick", function(self)
        if self.data and type(self.data.onClick) == "function" and not inCombat() then self.data.onClick() end
    end)
    return card
end

-- Texto de monedas con iconos (oro, plata y cobre) para el precio de vendedor o el coste de un tramo.
function G.Money(copper)
    copper = math.floor(tonumber(copper) or 0)
    if type(GetCoinTextureString) == "function" then
        local ok, text = pcall(GetCoinTextureString, copper)
        if ok and text then return text end
    end
    local gold, silver = math.floor(copper / 10000), math.floor(copper / 100) % 100
    if gold > 0 then return string.format("%do %dp", gold, silver) end
    if silver > 0 then return string.format("%dp %dc", silver, copper % 100) end
    return string.format("%dc", copper % 100)
end
