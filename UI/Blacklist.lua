local _, addon = ...

-- Ventana de la lista negra: lo que el mercader no compra. Buscador por nombre para añadir,
-- hueco para soltar un objeto, y la lista con su botón Quitar. Ctrl+clic derecho sobre un
-- objeto (filas de GoldPilot, bolsas, enlaces) lo añade sin abrirla.
local BlacklistUI = { offset = 0, results = {} }
addon.BlacklistUI = BlacklistUI

local L = addon.L
local WIDTH, HEIGHT, ROW_HEIGHT = 460, 520, 22
local RESULT_ROWS, LIST_ROWS = 6, 8
local MAX_RESULTS = 50
local LEFT = 20

local function inCombat() return InCombatLockdown and InCombatLockdown() end

local function call(path, ...)
    local ok, value = addon.Compat.call(path, ...)
    if ok then return value end
end

local function itemName(itemID)
    local info = addon.Vendor.info[itemID]
    if info and type(info.name) == "string" then return info.name end
    local name = call("C_Item.GetItemNameByID", itemID)
    if type(name) == "string" and name ~= "" then return name end
    name = call("GetItemInfo", itemID)
    return type(name) == "string" and name ~= "" and name or nil
end

local function itemIcon(itemID)
    local meta = addon.Vendor.meta(itemID)
    if meta.icon then return meta.icon end
    return call("C_Item.GetItemIconByID", itemID) or call("GetItemIcon", itemID)
end

local function blacklisted()
    local list = {}
    local db = type(GoldPilotDB) == "table" and type(GoldPilotDB.unsellable) == "table" and GoldPilotDB.unsellable or {}
    for itemID, value in pairs(db) do
        if value == true and tonumber(itemID) then
            list[#list + 1] = { itemID = tonumber(itemID), name = itemName(tonumber(itemID)) or ("#" .. itemID) }
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

-- Objetos que GoldPilot conoce: último escaneo de la subasta, gangas, lista de la compra,
-- ganancias, nombres aprendidos del libro y bolsas. Se guarda mientras la ventana está abierta;
-- el contenido de las bolsas y los datos del escaneo no cambian con cada pulsación del buscador.
local candidateCache

local function candidates()
    if candidateCache then return candidateCache end
    local ids = {}
    local function add(id) id = tonumber(id); if id and id > 0 then ids[id] = true end end
    for id in pairs(addon.Scanner.house().byItem or {}) do add(id) end
    for id in pairs(addon.Deals.items or {}) do add(id) end
    if addon.Shopping then for id in pairs(addon.Shopping.items or {}) do add(id) end end
    for id in pairs(addon.Vendor.info or {}) do add(id) end
    local db = type(GoldPilotDB) == "table" and GoldPilotDB or {}
    for _, id in pairs(type(db.itemNames) == "table" and db.itemNames or {}) do add(id) end
    local profit = type(db.profit) == "table" and db.profit or {}
    for _, stock in pairs(type(profit.stock) == "table" and profit.stock or {}) do
        if type(stock) == "table" then for id in pairs(stock) do add(id) end end
    end
    for _, day in pairs(type(profit.days) == "table" and profit.days or {}) do
        if type(day) == "table" and type(day.items) == "table" then for id in pairs(day.items) do add(id) end end
    end
    for bag = 0, tonumber(NUM_TOTAL_EQUIPPED_BAG_SLOTS) or 5 do
        local slots = tonumber((call("C_Container.GetContainerNumSlots", bag))) or 0
        for slot = 1, slots do add((call("C_Container.GetContainerItemID", bag, slot))) end
    end
    candidateCache = ids
    return ids
end

function BlacklistUI.search(text)
    local needle = string.lower(text or "")
    needle = string.gsub(needle, "^%s+", "")
    needle = string.gsub(needle, "%s+$", "")
    if string.len(needle) < 2 then return {} end
    local found = {}
    for itemID in pairs(candidates()) do
        local name = itemName(itemID)
        if name and string.find(string.lower(name), needle, 1, true) then
            found[#found + 1] = { itemID = itemID, name = name }
        end
    end
    table.sort(found, function(a, b) return a.name < b.name end)
    while #found > MAX_RESULTS do table.remove(found) end
    return found
end

local function fontString(parent, template, justify)
    local text = parent:CreateFontString(nil, "OVERLAY", template)
    text:SetJustifyH(justify or "LEFT")
    if text.SetWordWrap then text:SetWordWrap(false) end
    return text
end

local function showTooltip(row)
    if not row.itemID then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if not pcall(GameTooltip.SetItemByID, GameTooltip, row.itemID) then GameTooltip:SetText(row.name or "?") end
    GameTooltip:Show()
end

local function createRow(parent, y, onButton)
    local row = addon.AuctionSkin.Row(parent)
    row:SetHeight(ROW_HEIGHT)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", LEFT, y)
    row:SetPoint("RIGHT", parent, "RIGHT", -LEFT, 0)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", row, "LEFT", 2, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.text = fontString(row, "GameFontHighlight", "LEFT")
    row.text:SetPoint("LEFT", row, "LEFT", 26, 0)
    row.text:SetPoint("RIGHT", row, "RIGHT", -96, 0)
    row.button = addon.Widgets.frame("Button", nil, row, "UIPanelButtonTemplate")
    row.button:SetSize(88, 20)
    row.button:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    row.button:SetScript("OnClick", function() if row.itemID then onButton(row.itemID) end end)
    row:SetScript("OnEnter", showTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:Hide()
    return row
end

local function fill(row, entry, label, enabled)
    row.itemID, row.name = entry.itemID, entry.name
    row.icon:SetTexture(itemIcon(entry.itemID))
    row.text:SetText(entry.name)
    row.button:SetText(label)
    row.button:SetEnabled(enabled)
    row:Show()
end

function BlacklistUI:render()
    local frame = self.frame
    if not frame or not frame:IsShown() then return end
    for i, row in ipairs(frame.resultRows) do
        local entry = self.results[i]
        if entry then
            local listed = addon.Vendor.unsellable(entry.itemID)
            fill(row, entry, listed and L.BLACKLIST_IN or L.BLACKLIST_ADD, not listed)
        else
            row:Hide()
        end
    end
    local text = frame.search:GetText() or ""
    if string.len(text) >= 2 and #self.results == 0 then frame.noResults:SetText(L.BLACKLIST_NO_RESULTS)
    elseif #self.results > RESULT_ROWS then
        frame.noResults:SetText(string.format(L.BLACKLIST_MORE_RESULTS, #self.results - RESULT_ROWS))
    else frame.noResults:SetText("") end

    local list = blacklisted()
    self.offset = math.max(0, math.min(self.offset, #list - LIST_ROWS))
    frame.listTitle:SetText(string.format(L.BLACKLIST_LISTED, #list))
    for i, row in ipairs(frame.listRows) do
        local entry = list[self.offset + i]
        if entry then fill(row, entry, L.BLACKLIST_REMOVE, true) else row:Hide() end
    end
    frame.empty:SetShown(#list == 0)
    if #list > LIST_ROWS then
        frame.page:SetText(string.format(L.SHOP_PAGE, self.offset + 1, math.min(#list, self.offset + LIST_ROWS), #list))
    else
        frame.page:SetText("")
    end
end

local function refresh()
    candidateCache = nil
    if BlacklistUI.frame and BlacklistUI.frame:IsShown() then BlacklistUI:render() end
end

-- Pone o quita un objeto; avisa en el chat y retira la ganga al momento.
function BlacklistUI.set(itemID, on)
    itemID = tonumber(itemID)
    if not itemID then return false end
    local changed
    if on then changed = addon.Vendor.markUnsellable(itemID) else changed = addon.Vendor.unmarkUnsellable(itemID) end
    if changed then
        local name = itemName(itemID) or addon.Vendor.meta(itemID).name
        addon.Log:info(string.format(on and L.BLACKLIST_ADDED or L.BLACKLIST_REMOVED, name))
        if addon.Deals then addon.Deals.evaluate(itemID) end
    end
    refresh()
    return changed
end

-- Ctrl+clic derecho en cualquier sitio: solo añade (quitar se hace en la ventana, para que un
-- clic sin querer no saque nada). Si ya estaba, abre la ventana.
function BlacklistUI.addFromClick(itemID)
    itemID = tonumber(itemID)
    if not itemID then return false end
    if addon.Vendor.unsellable(itemID) then
        addon.Log:info(string.format(L.BLACKLIST_ALREADY, itemName(itemID) or ("#" .. itemID)))
        BlacklistUI:open()
        return false
    end
    return BlacklistUI.set(itemID, true)
end

function BlacklistUI.isAddClick(button)
    if button ~= "RightButton" then return false end
    local ok, ctrl = addon.Compat.call("IsControlKeyDown")
    return ok and ctrl == true
end

local function runSearch()
    local frame = BlacklistUI.frame
    if not frame then return end
    BlacklistUI.results = BlacklistUI.search(frame.search:GetText())
    BlacklistUI:render()
end

local function pickCursor()
    local kind, itemID
    if type(GetCursorInfo) == "function" then kind, itemID = GetCursorInfo() end
    itemID = tonumber(itemID)
    if kind == "item" and itemID then
        if type(ClearCursor) == "function" then ClearCursor() end
        BlacklistUI.set(itemID, true)
    else
        addon.Log:info(L.BLACKLIST_DROP_HELP)
    end
end

local function build()
    local frame = addon.Widgets.window("GoldPilotBlacklistFrame", L.BLACKLIST_TITLE, WIDTH, HEIGHT)
    -- Se abre desde la ventana principal (HIGH): un estrato por encima para no quedar detrás.
    if frame.SetFrameStrata then frame:SetFrameStrata("DIALOG") end
    if frame.SetToplevel then frame:SetToplevel(true) end
    frame.contentPanel = addon.AuctionSkin.Panel(frame)
    frame.contentPanel:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -60)
    frame.contentPanel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 12)
    if type(UISpecialFrames) ~= "table" then UISpecialFrames = {} end
    local registered
    for _, name in ipairs(UISpecialFrames) do if name == "GoldPilotBlacklistFrame" then registered = true end end
    if not registered then UISpecialFrames[#UISpecialFrames + 1] = "GoldPilotBlacklistFrame" end

    -- A la derecha del logo de la ventana, que tapa la esquina superior izquierda.
    frame.intro = fontString(frame, "GameFontHighlightSmall", "LEFT")
    frame.intro:SetPoint("TOPLEFT", frame, "TOPLEFT", 70, -32)
    frame.intro:SetPoint("RIGHT", frame, "RIGHT", -LEFT, 0)
    if frame.intro.SetWordWrap then frame.intro:SetWordWrap(true) end
    frame.intro:SetText(L.BLACKLIST_INTRO)

    frame.searchLabel = fontString(frame, "GameFontNormal", "LEFT")
    frame.searchLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", LEFT, -72)
    frame.searchLabel:SetText(L.BLACKLIST_SEARCH)
    frame.search = addon.Widgets.editBox(frame, 250, 22)
    frame.search:SetPoint("TOPLEFT", frame, "TOPLEFT", LEFT + 6, -90)
    frame.search:SetScript("OnTextChanged", function()
        addon.Timer.cancelAll("blacklist-search")
        addon.Timer.after(0.3, runSearch, "blacklist-search")
    end)
    frame.search:SetScript("OnEnterPressed", function(self) runSearch(); self:ClearFocus() end)
    frame.search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    frame.drop = addon.Widgets.frame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.drop:SetSize(150, 22)
    frame.drop:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -LEFT, -90)
    frame.drop:SetText(L.BLACKLIST_DROP)
    frame.drop:SetScript("OnClick", pickCursor)
    frame.drop:SetScript("OnReceiveDrag", pickCursor)

    frame.resultRows = {}
    for i = 1, RESULT_ROWS do
        frame.resultRows[i] = createRow(frame, -118 - (i - 1) * ROW_HEIGHT, function(itemID) BlacklistUI.set(itemID, true) end)
    end
    frame.noResults = fontString(frame, "GameFontDisableSmall", "LEFT")
    frame.noResults:SetPoint("TOPLEFT", frame, "TOPLEFT", LEFT, -118 - RESULT_ROWS * ROW_HEIGHT - 2)

    local listTop = -118 - RESULT_ROWS * ROW_HEIGHT - 24
    frame.listTitle = fontString(frame, "GameFontNormal", "LEFT")
    frame.listTitle:SetPoint("TOPLEFT", frame, "TOPLEFT", LEFT, listTop)
    frame.listRows = {}
    for i = 1, LIST_ROWS do
        frame.listRows[i] = createRow(frame, listTop - 18 - (i - 1) * ROW_HEIGHT, function(itemID) BlacklistUI.set(itemID, false) end)
    end
    frame.empty = fontString(frame, "GameFontDisable", "LEFT")
    frame.empty:SetPoint("TOPLEFT", frame, "TOPLEFT", LEFT, listTop - 22)
    frame.empty:SetText(L.BLACKLIST_EMPTY)
    frame.hint = fontString(frame, "GameFontDisableSmall", "LEFT")
    frame.hint:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", LEFT, 14)
    frame.hint:SetPoint("RIGHT", frame, "RIGHT", -110, 0)
    frame.hint:SetText(L.BLACKLIST_HINT)
    frame.page = fontString(frame, "GameFontHighlightSmall", "RIGHT")
    frame.page:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -LEFT, 14)

    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(_, delta)
        BlacklistUI.offset = math.max(0, BlacklistUI.offset - delta * 3)
        BlacklistUI:render()
    end)
    frame:SetScript("OnShow", function(self)
        if self.Raise then self:Raise() end
        BlacklistUI:render()
    end)
    frame:Hide()
    return frame
end

function BlacklistUI:open()
    if inCombat() then
        self.pending = true
        addon.Log:info(L.BLACKLIST_COMBAT_LATER)
        return false
    end
    if not self.frame then self.frame = build() end
    candidateCache = nil
    self.frame:Show()
    self:render()
    return true
end

function BlacklistUI:toggle()
    if self.frame and self.frame:IsShown() then self.frame:Hide(); return true end
    return self:open()
end

-- Botón «Lista negra» para las cabeceras de las pestañas.
function BlacklistUI.button(parent)
    local button = addon.Widgets.frame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(100, 22)
    button:SetText(L.BLACKLIST_BUTTON)
    button:SetScript("OnClick", function() BlacklistUI:toggle() end)
    return button
end

-- Ctrl+clic derecho sobre un objeto de las bolsas, un enlace del chat, etc.
local function onModifiedItemClick(link)
    pcall(function()
        if type(link) ~= "string" then return end
        if type(GetMouseButtonClicked) ~= "function" or not BlacklistUI.isAddClick(GetMouseButtonClicked()) then return end
        local itemID = tonumber(string.match(link, "item:(%d+)"))
        if itemID then BlacklistUI.addFromClick(itemID) end
    end)
end

addon.Modules:register("blacklistui", {
    onEnable = function()
        if type(hooksecurefunc) == "function" and type(HandleModifiedItemClick) == "function" then
            hooksecurefunc("HandleModifiedItemClick", onModifiedItemClick)
        end
        addon.Events:subscribe("blacklistui", "GOLDPILOT_BLACKLIST_CHANGED", refresh)
        addon.Events:subscribe("blacklistui", "PLAYER_REGEN_ENABLED", function()
            if BlacklistUI.pending then
                BlacklistUI.pending = nil
                BlacklistUI:open()
            end
        end)
    end,
})

return BlacklistUI
