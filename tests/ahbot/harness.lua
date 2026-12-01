-- Simulación mínima de la API de WoW para correr los escenarios de AHBot contra GoldPilot.
-- Copia del arnés de AHBot adaptada: marcos con plantillas, subastas, temporizadores y objetos.
-- Cada resultado sale por dos sitios, como en el arnés original: en vivo (LIVE) y en el
-- volcado final del chat (CHAT). El original lo escribía en vivo por stderr; aquí se guarda
-- en una tabla para poder contarlo sin depender de la consola.
CHAT = {}
LIVE = {}
function print(...)
    local t = {}
    for i = 1, select("#", ...) do t[#t + 1] = tostring(select(i, ...)) end
    local line = table.concat(t, " ")
    CHAT[#CHAT + 1] = line
    LIVE[#LIVE + 1] = line
end

local clock = 1000000
function time() return math.floor(clock) end
function date(format, value) return os.date(format, value) end
local prof = 0
function debugprofilestop() prof = prof + 0.01; return prof end
function GetLocale() return "esES" end
function UnitFactionGroup() return "Alliance", "Alianza" end
function UnitName(unit) return "Player", "Player" end
function GetRealmName() return "Realm" end
MONEY = 10000000
function GetMoney() return MONEY end
function InCombatLockdown() return false end
function IsShiftKeyDown() return false end
function GetCursorPosition() return 0, 0 end
function GetCoinTextureString(c) return tostring(c) .. "c" end
SOUNDKIT = { READY_CHECK = 1 }
function PlaySound() return true end
UISpecialFrames = {}
SlashCmdList = {}
Enum = { AuctionHouseSortOrder = { Price = 0 }, BagIndex = { Reagentbank = -3 } }
ITEM_QUALITY_COLORS = {}
C_AddOns = { GetAddOnMetadata = function() return "0.41.0" end, IsAddOnLoaded = function() return false end }
function GetInboxNumItems() return 0 end

-- Temporizadores: cola ordenada por instante.
local timers = {}
C_Timer = { After = function(s, fn) timers[#timers + 1] = { at = clock + s, fn = fn, src = debug.traceback("", 2) } end }
function advance(seconds)
    local target = clock + seconds
    local guard = 0
    while true do
        guard = guard + 1
        if guard > 200000 then error("bucle de temporizadores: " .. tostring(LAST_SRC)) end
        table.sort(timers, function(a, b) return a.at < b.at end)
        local t = timers[1]
        if not t or t.at > target then break end
        table.remove(timers, 1)
        LAST_SRC = t.src
        clock = math.max(clock, t.at)
        t.fn()
    end
    clock = target
end

-- Campos que el addon consulta como si existieran (CloseButton, Text, ScrollBar…) deben poder
-- encadenar métodos sin romper: cualquier método desconocido es un objeto llamable y navegable.
local stub
stub = setmetatable({}, {
    __index = function() return stub end,
    __call = function() return stub end,
    __tostring = function() return "stub" end,
})
local frames = {}
local Frame = {}
Frame.__index = function(self, key)
    local v = rawget(Frame, key)
    if v ~= nil then return v end
    if type(key) == "string" and key:match("^%u") then return stub end
    return nil
end
local function newObject(kind, name, parent)
    local o = setmetatable({ _kind = kind, _shown = true, _scripts = {}, _parent = parent, _text = "" }, Frame)
    if name then _G[name] = o end
    return o
end
function Frame:SetPoint(_, rel)
    if rel == self then error("Action[SetPoint] failed because[Cannot anchor to itself]") end
end
function Frame:Show() local was = self._shown; self._shown = true; if not was and self._scripts.OnShow then self._scripts.OnShow(self) end end
function Frame:Hide() local was = self._shown; self._shown = false; if was and self._scripts.OnHide then self._scripts.OnHide(self) end end
function Frame:SetShown(v) if v then self:Show() else self:Hide() end end
function Frame:IsShown() return self._shown end
function Frame:IsVisible() return self._shown end
function Frame:SetScript(k, fn) self._scripts[k] = fn end
function Frame:GetScript(k) return self._scripts[k] end
function Frame:HookScript(k, fn) self._scripts[k] = fn end
function Frame:CreateTexture() return newObject("Texture") end
function Frame:CreateFontString() return newObject("FontString") end
function Frame:SetText(t) self._text = t end
function Frame:GetText() return self._text end
function Frame:GetHeight() return 420 end
function Frame:GetWidth() return 780 end
function Frame:GetStringWidth() return 0 end
function Frame:GetFrameLevel() return 1 end
function Frame:GetEffectiveScale() return 1 end
function Frame:GetCenter() return 0, 0 end
function Frame:GetChecked() return self._checked end
function Frame:SetChecked(v) self._checked = v end
function Frame:SetEnabled(v) self._enabled = v end
function Frame:GetParent() return self._parent end
function Frame:SetValue(value)
    self.value = value
    local handler = self._scripts and self._scripts.OnValueChanged
    if handler then handler(self, value) end
end
function Frame:GetValue() return self.value end
function Frame:RegisterEvent(e) if not rawget(self, "_events") then frames[#frames + 1] = self; self._events = {} end; self._events[e] = true end
function Frame:UnregisterEvent(e) if self._events then self._events[e] = nil end end
function CreateFrame(kind, name, parent, template)
    local o = newObject(kind, name, parent)
    o._template = template
    -- Como en Forever: la plantilla de pestaña se mete sola en parent.Tabs (parentArray).
    if template == "AuctionHouseFrameDisplayModeTabTemplate" and parent and rawget(parent, "Tabs") then
        table.insert(parent.Tabs, o)
    end
    return o
end
UIParent = CreateFrame("Frame", "UIParent")
Minimap = CreateFrame("Frame", "Minimap")
GameTooltip = CreateFrame("Frame", "GameTooltip")
function hooksecurefunc(t, name, fn)
    if type(t) == "string" then t, name, fn = _G, t, fn end
    local orig = t[name]
    t[name] = function(...) local r = { orig(...) }; fn(...); return unpack(r) end
end
function PanelTemplates_SetNumTabs(f, n) f.numTabs = n end
function PanelTemplates_TabResize() end

function fire(event, ...)
    local copy = {}
    for i, f in ipairs(frames) do copy[i] = f end
    for _, f in ipairs(copy) do
        if f._events and f._events[event] and f._scripts.OnEvent then f._scripts.OnEvent(f, event, ...) end
    end
end

-- Objetos: id -> { nombre, precio de vendedor, pila }
ITEMS = {
    [2589] = { "Tela de lino", 13, 200 },
    [2770] = { "Mineral de cobre", 5, 20 },
    [2592] = { "Tela de lana", 33, 200 },
    [1001] = { "Espada", 500, 1 },
    [9999] = { "Sin cargar", 100, 20 },
    [3000] = { "Pagina", 400, 20 },
}
LOADED = { [3000] = true, [2589] = true, [2770] = true, [2592] = true, [1001] = true }
local function itemInfo(id)
    local it = ITEMS[id]
    if not it or not LOADED[id] then return nil end
    return it[1], "link", 1, 10, 1, "t", "s", it[3], "", 134400, it[2]
end
C_Item = {
    GetItemInfo = itemInfo,
    GetItemInfoInstant = function() return nil end,
    RequestLoadItemDataByID = function(id) REQUESTED = (REQUESTED or 0) + 1 end,
    GetItemIconByID = function() return 134400 end,
}
function GetItemInfo(id) return itemInfo(id) end

-- Subasta
REPLICATE = {}   -- { itemID, count, buyout }
BROWSE = {}
ITEMSEARCH = {}
BROWSE_LOADED = 0
COMMODITY = {}   -- [itemID] = { {unitPrice, quantity}, ... }
CALLS = {}
local function call(name, ...) CALLS[#CALLS + 1] = { name, ... } end
C_AuctionHouse = {
    ReplicateItems = function() call("ReplicateItems") end,
    GetNumReplicateItems = function() return #REPLICATE end,
    GetReplicateItemInfo = function(i)
        local r = REPLICATE[i + 1]
        return "n", 1, r[2], 1, true, 1, "", 0, 0, r[3], 0, nil, nil, nil, nil, 0, r[1], true
    end,
    SendSearchQuery = function(key) call("SendSearchQuery", key.itemID) end,
    MakeItemKey = function(id, lvl) return { itemID = id, itemLevel = lvl or 0 } end,
    GetItemKeyInfo = function(key) if key.itemID == 3000 then return nil end; return { itemName = "x", isCommodity = ITEMS[key.itemID] and ITEMS[key.itemID][3] > 1 } end,
    IsThrottledMessageSystemReady = function() return true end,
    GetNumCommoditySearchResults = function(id) return #(COMMODITY[id] or {}) end,
    GetCommoditySearchResultInfo = function(id, i) local r = COMMODITY[id][i]; return { unitPrice = r[1], quantity = r[2], numOwnerItems = r[3] or 0 } end,
    GetNumItemSearchResults = function(key) return #(ITEMSEARCH[key.itemID] or {}) end,
    GetItemSearchResultInfo = function(key, i) local r = ITEMSEARCH[key.itemID][i]; return { buyoutAmount = r[1], quantity = r[2], auctionID = key.itemID * 1000 + i } end,
    PlaceBid = function(id, amount) call("PlaceBid", id, amount) end,
    StartCommoditiesPurchase = function(id, q) call("Start", id, q) end,
    ConfirmCommoditiesPurchase = function(id, q) call("Confirm", id, q); if BLOCK_CONFIRM then fire("ADDON_ACTION_BLOCKED", "GoldPilot", "C_AuctionHouse.ConfirmCommoditiesPurchase()") end end,
    CancelCommoditiesPurchase = function() call("Cancel") end,
    SendBrowseQuery = function() call("Browse"); BROWSE_LOADED = math.min(2, #BROWSE); C_Timer.After(0.2, function() fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end) end,
    RequestMoreBrowseResults = function() call("BrowseMore"); BROWSE_LOADED = math.min(BROWSE_LOADED + 2, #BROWSE); C_Timer.After(0.2, function() fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", {}) end) end,
    HasFullBrowseResults = function() return BROWSE_LOADED >= #BROWSE end,
    GetBrowseResults = function()
        local out = {}
        for i = 1, BROWSE_LOADED do out[i] = { itemKey = { itemID = BROWSE[i][1], battlePetSpeciesID = 0 }, minPrice = BROWSE[i][2], totalQuantity = 5 } end
        return out
    end,
    GetAuctionHouseCut = function() return 0.05, 0.05 end,
}

-- Ventana de subasta con pestañas como la de Blizzard.
AuctionHouseFrameDisplayMode = { Buy = { "BrowseResultsFrame" } }
AuctionHouseFrame = CreateFrame("Frame", "AuctionHouseFrame")
AuctionHouseFrame.BrowseResultsFrame = CreateFrame("Frame")
AuctionHouseFrame.MoneyFrameBorder = CreateFrame("Frame")
function GetTime() return clock end
BAGS = {}
COUNTS = {}
C_Container = {
    GetContainerNumSlots = function() return 0 end,
    GetContainerItemID = function(bag, slot) return BAGS[bag .. ":" .. slot] end,
    GetContainerItemInfo = function(bag, slot)
        local id = BAGS[bag .. ":" .. slot]
        if not id then return nil end
        return { itemID = id, stackCount = COUNTS[bag .. ":" .. slot] or 1, hyperlink = "item:" .. id }
    end,
    UseContainerItem = function(bag, slot) call("UseContainerItem", bag, slot) end,
}
ERR_VENDOR_DOESNT_BUY = "El mercader no quiere eso."
AuctionHouseFrame.Tabs = { CreateFrame("Button"), CreateFrame("Button"), CreateFrame("Button") }
AuctionHouseFrame.tabsForDisplayMode = { [AuctionHouseFrameDisplayMode.Buy] = 1 }
function AuctionHouseFrame:SetDisplayMode(mode)
    if self.displayMode == mode then return end
    self.displayMode = mode
    for _, m in pairs(AuctionHouseFrameDisplayMode) do for _, k in ipairs(m) do self[k]:Hide() end end
    for _, k in ipairs(mode) do self[k]:Show() end
end
function AuctionHouseFrame:SelectBrowseResult(r) self.selected = r end

function countCalls(name)
    local n = 0
    for _, c in ipairs(CALLS) do if c[1] == name then n = n + 1 end end
    return n
end
