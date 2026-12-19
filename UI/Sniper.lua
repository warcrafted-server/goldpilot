local addonName, addon = ...

-- Pestaña «GoldPilot» dentro de la ventana de subasta (como las de Auctionator) con la lista
-- de gangas y la compra. Si el cliente no permite añadir la pestaña, se muestra como
-- panel lateral junto a la subasta.
local Sniper = { owner = "sniper", rows = {}, offset = 0, dirty = true, alerted = {}, sortKey = "profit", sortDir = -1, filter = "" }
addon.Sniper = Sniper

local L = addon.L
local ROW_HEIGHT, TOP_ROWS, BOTTOM_SPACE = 22, 92, 30
local BUY_TIMEOUT, CLICK_TIMEOUT = 10, 20
local LATE_WINDOW = 60 -- segundos en que aún se acepta la confirmación de una compra dada por agotada
local DISPLAY_MODE = { "GoldPilotSniperContent" } -- modo propio: no se añade a la tabla global de Blizzard
Sniper.DISPLAY_MODE = DISPLAY_MODE
local GRAY, GREEN = { 0.6, 0.6, 0.6 }, { 0.4, 0.9, 0.4 }

local function money(value) return addon.Theme.money(value or 0) end
local function now() return time() end

local function enabled() return addon.Settings.get("sniper") ~= false end

-- GoldPilotDB.buy guarda los seguros de compra; puede faltar en una sesión antigua.
local function buy()
    GoldPilotDB = GoldPilotDB or {}
    if type(GoldPilotDB.buy) ~= "table" then GoldPilotDB.buy = {} end
    return GoldPilotDB.buy
end

local function noDirectItem()
    return type(GoldPilotDB) == "table" and type(GoldPilotDB.buy) == "table"
        and GoldPilotDB.buy.noDirectItem == true
end

local function manualConfirm()
    return type(GoldPilotDB) == "table" and type(GoldPilotDB.buy) == "table"
        and GoldPilotDB.buy.manualConfirm == true
end

local function playSound()
    if addon.Settings.get("sound") == false then return end
    local kit = SOUNDKIT and SOUNDKIT.READY_CHECK
    if kit and addon.Compat.call("PlaySound", kit, "Master") then return end
    addon.Compat.call("PlaySoundFile", "Sound\\Interface\\ReadyCheck.ogg", "Master")
end

-- ---------------------------------------------------------------------------
-- Compra de commodities con seguro de precio
--   clic → StartCommoditiesPurchase (el clic es el evento de hardware que exige)
--   COMMODITY_PRICE_UPDATED → si el total supera lo mostrado en la fila, se cancela;
--   si no, ConfirmCommoditiesPurchase (no exige clic). Si el cliente la bloqueara,
--   se pasa a confirmar con un segundo clic, y así queda para siguientes compras.
-- ---------------------------------------------------------------------------

local function finishBuy(message)
    addon.Timer.cancelAll(Sniper.owner .. "-buy")
    Sniper.buying = nil
    Sniper.dirty = true
    if message then addon.Log:info(message) end
end

-- Compra cancelada, fallida o agotada: el registro de ganancias lo cuenta en el informe.
local function noteFailed()
    if addon.Profit and addon.Profit.failed then addon.Profit.failed() end
end

local function cancelPurchase()
    Sniper.cancelling = true
    addon.Compat.call("C_AuctionHouse.CancelCommoditiesPurchase")
    Sniper.cancelling = false
end

-- Compra ya enviada al servidor: su confirmación puede llegar tarde y aún se anota.
local function markLate(buying)
    if buying.stage == "confirm" or buying.stage == "bid" then
        Sniper.late = { buying = buying, t = now() }
    end
end

local function armTimeout(seconds)
    addon.Timer.cancelAll(Sniper.owner .. "-buy")
    local buying = Sniper.buying
    addon.Timer.after(seconds, function()
        if Sniper.buying == buying then
            markLate(buying)
            -- Una compra de equipo (PlaceBid) no tiene nada que cancelar.
            if not buying.auctionID then cancelPurchase() end
            addon.Scanner:watch({ buying.itemID }, true)
            noteFailed()
            finishBuy(L.BUY_TIMEOUT)
        end
    end, Sniper.owner .. "-buy")
end

local function confirm(buying)
    buying.stage = "confirm"
    addon.Compat.call("C_AuctionHouse.ConfirmCommoditiesPurchase", buying.itemID, buying.qty)
    if Sniper.buying == buying and buying.stage == "confirm" then armTimeout(BUY_TIMEOUT) end
end

-- Tope del seguro: nunca más de lo mostrado y, además, en una ganga siempre por debajo de
-- lo que paga el vendedor; en la lista de la compra, nunca por encima del máximo por unidad.
local function maxTotal(deal, qty, expected)
    if deal.kind == "shopping" then return math.min(expected, (deal.max or 0) * qty) end
    return math.min(expected, (deal.vendor or 0) * qty - 1)
end

local function startCommodity(deal, single)
    local qty = single and 1 or deal.buyQty
    local expected = single and deal.min or deal.buyCost
    if not qty or qty < 1 or not expected then addon.Log:info(L.BUY_FAILED); return end
    local ok, gold = addon.Compat.call("GetMoney")
    if ok and tonumber(gold) and tonumber(gold) < expected then addon.Log:info(L.BUY_NO_MONEY); return end
    Sniper.buying = {
        itemID = deal.itemID, qty = qty, expected = expected, vendor = deal.vendor,
        name = deal.name, stage = "price", kind = deal.kind, maxTotal = maxTotal(deal, qty, expected),
    }
    Sniper.starting = true
    local started = addon.Compat.call("C_AuctionHouse.StartCommoditiesPurchase", deal.itemID, qty)
    Sniper.starting = false
    if not started then noteFailed(); finishBuy(L.BUY_FAILED); return end
    addon.Log:info(string.format(L.BUY_STARTED, qty, deal.name, money(expected)))
    armTimeout(BUY_TIMEOUT)
    Sniper.dirty = true
end

function Sniper:openItem(deal)
    local auction = _G.AuctionHouseFrame
    local key = addon.Vendor.itemKey(deal.itemID)
    -- Desde la pestaña Comprar, para que el título y la pestaña marcada sean los de Blizzard.
    if auction and AuctionHouseFrameDisplayMode and type(auction.SetDisplayMode) == "function" then
        pcall(auction.SetDisplayMode, auction, AuctionHouseFrameDisplayMode.Buy)
    end
    if not auction or not key or type(auction.SelectBrowseResult) ~= "function"
        or not pcall(auction.SelectBrowseResult, auction, { itemKey = key, minPrice = deal.min }) then
        addon.Log:info(L.OPEN_FAILED)
    end
end

-- ---------------------------------------------------------------------------
-- Compra directa de equipo: PlaceBid sobre el anuncio más barato de la última búsqueda en
-- vivo, con el mismo importe que pasa la ficha de Blizzard. El importe va fijado a un anuncio
-- concreto, así que no se puede pagar más; si alguien se adelanta, el servidor da error.
-- Si el cliente bloqueara PlaceBid, o el servidor lo tomara como puja, se vuelve a «Ver».
-- ---------------------------------------------------------------------------

local AUCTION_FRESH = 60 -- segundos que vale el anuncio leído; después se vuelve a buscar

-- El anuncio que compraría el clic, si es el de la fila y sigue cumpliendo el seguro.
function Sniper.directAuction(deal)
    if not deal or deal.isCommodity ~= false or noDirectItem() then return nil end
    local auction = addon.Scanner.auctions[deal.itemID]
    if not auction or now() - auction.t > AUCTION_FRESH then return nil end
    if auction.price ~= deal.min or auction.qty ~= deal.buyQty then return nil end
    local limit = deal.kind == "shopping" and (deal.max or 0) or (deal.vendor or 0) - 1
    if auction.price > limit then return nil end
    return auction
end

local function placeBid(deal, auction)
    local cost = auction.price * auction.qty
    local ok, gold = addon.Compat.call("GetMoney")
    if ok and tonumber(gold) and tonumber(gold) < cost then addon.Log:info(L.BUY_NO_MONEY); return end
    Sniper.buying = {
        itemID = deal.itemID, qty = auction.qty, expected = cost, total = cost, vendor = deal.vendor,
        name = deal.name, stage = "bid", kind = deal.kind, auctionID = auction.auctionID, deal = deal,
    }
    local sent = addon.Compat.call("C_AuctionHouse.PlaceBid", auction.auctionID, auction.amount)
    if not sent then noteFailed(); finishBuy(L.BUY_FAILED); return end
    addon.Log:info(string.format(L.BUY_STARTED, auction.qty, deal.name, money(cost)))
    armTimeout(BUY_TIMEOUT)
    Sniper.dirty = true
end

-- Hay una confirmación tardía en plazo: otra compra podría duplicarla.
local function latePending()
    local late = Sniper.late
    if not late then return false end
    if now() - late.t <= LATE_WINDOW then return true end
    Sniper.late = nil
    return false
end

-- Solo desde un clic: es el evento de hardware de la compra.
function Sniper:buy(deal, single)
    if not deal or not deal.itemID then return end
    local buying = Sniper.buying
    if buying then
        if buying.stage == "click" and buying.itemID == deal.itemID then confirm(buying) end
        return
    end
    if latePending() then addon.Log:info(L.BUY_LATE_WAIT); return end
    if deal.isCommodity == nil then
        -- Tipo sin confirmar: se pregunta a la subasta y no se compra a ciegas.
        addon.Scanner:urgent(deal.itemID)
        return
    end
    if deal.isCommodity then startCommodity(deal, single); return end
    if noDirectItem() then self:openItem(deal); return end
    local auction = Sniper.directAuction(deal)
    if auction then
        placeBid(deal, auction)
    else
        -- Anuncio sin leer o antiguo: se busca ya y el botón vuelve a «Comprar» al llegar.
        addon.Scanner:watch({ deal.itemID }, true)
        Sniper.dirty = true
    end
end

-- El servidor pide más de lo mostrado: lo que estaba a ese precio ya no existe. Se retira al
-- momento para que la fila desaparezca o se corrija sin esperar a la comprobación en vivo.
local function dropShown(buying)
    local unit = math.floor((buying.expected or 0) / math.max(1, buying.qty or 1))
    local list = addon.Scanner.house().byItem[buying.itemID]
    if not list or unit <= 0 then return end
    local kept = {}
    for i = 1, #list - 1, 2 do
        if list[i] > unit then kept[#kept + 1] = list[i]; kept[#kept + 1] = list[i + 1] end
    end
    addon.Scanner.house().byItem[buying.itemID] = #kept > 0 and kept or nil
    addon.Deals.evaluate(buying.itemID)
end

local function onPrice(_, totalPrice)
    local buying = Sniper.buying
    if not buying or buying.stage ~= "price" then return end
    local total = tonumber(totalPrice)
    -- El seguro: nunca más del tope (lo mostrado, y el vendedor o el máximo de la lista);
    -- un total nulo o no positivo no es una compra válida y se cancela igual.
    if not total or total <= 0 or total > buying.maxTotal then
        cancelPurchase()
        if total then dropShown(buying) end
        addon.Scanner:watch({ buying.itemID }, true)
        noteFailed()
        finishBuy(string.format(L.BUY_PRICE_CHANGED, money(buying.expected), total and money(total) or "?"))
        return
    end
    buying.total = total
    if manualConfirm() then
        buying.stage = "click"
        addon.Log:info(string.format(L.BUY_CLICK_CONFIRM, buying.qty, buying.name, money(total)))
        armTimeout(CLICK_TIMEOUT)
        Sniper.dirty = true
        return
    end
    confirm(buying)
end

-- Equipo: el cliente bloquea PlaceBid o el servidor lo toma como puja. Se vuelve a «Ver»
-- para siempre (la ficha de Blizzard compra con su propio botón).
local function directItemFailed(message)
    local buying = Sniper.buying
    buy().noDirectItem = true
    addon.Scanner:watch({ buying.itemID }, true)
    noteFailed()
    finishBuy(message)
end

local function onBlocked(blockedAddon, func)
    local buying = Sniper.buying
    if blockedAddon ~= addonName or not buying then return end
    if buying.stage == "bid" then
        if type(func) ~= "string" or string.find(func, "PlaceBid", 1, true) then directItemFailed(L.BUY_BID_BLOCKED) end
        return
    end
    if buying.stage ~= "confirm" then return end
    if type(func) == "string" and not string.find(func, "ConfirmCommoditiesPurchase", 1, true) then return end
    buy().manualConfirm = true
    buying.stage = "click"
    addon.Log:info(string.format(L.BUY_CLICK_CONFIRM, buying.qty, buying.name, money(buying.total or buying.expected)))
    armTimeout(CLICK_TIMEOUT)
    Sniper.dirty = true
end

-- buying: la compra en curso o, si la confirmación llega tarde, la que se dio por agotada.
local function onSucceeded(buying)
    buying = buying or Sniper.buying
    if not buying then return end
    addon.Scanner.consume(buying.itemID, buying.qty)
    addon.Scanner.auctions[buying.itemID] = nil
    local paid = buying.total or buying.expected
    local message
    if buying.kind == "shopping" then
        -- addon.Shopping llega en un paso posterior: hasta entonces no hay compras de la lista.
        if addon.Shopping then addon.Shopping.bought(buying.itemID, buying.qty) end
        local entry = addon.Shopping and addon.Shopping.get(buying.itemID)
        message = string.format(L.BUY_DONE_SHOPPING, buying.qty, buying.name, money(paid), entry and entry.qty or 0)
    else
        -- addon.Profit llega en un paso posterior: hasta entonces el registro se omite.
        if addon.Profit then addon.Profit.bought(buying.itemID, buying.qty, paid) end
        message = string.format(L.BUY_DONE, buying.qty, buying.name, money(paid), money(buying.vendor * buying.qty - paid))
    end
    addon.Deals.evaluate(buying.itemID)
    addon.Scanner:watch({ buying.itemID }, true)
    if Sniper.buying == buying then
        finishBuy(message)
    else
        -- Confirmación tardía: no se toca la compra que pueda haber en curso.
        Sniper.dirty = true
        addon.Log:info(message)
    end
end

-- Confirmación de una compra que ya se había dado por agotada (auctionID nil: commodity).
local function lateSuccess(auctionID)
    local late = Sniper.late
    if not late or now() - late.t > LATE_WINDOW then return end
    local buying = late.buying
    if auctionID then
        if buying.auctionID ~= tonumber(auctionID) then return end
    elseif buying.auctionID then
        return
    end
    Sniper.late = nil
    onSucceeded(buying)
end

local function onFailed(message)
    local buying = Sniper.buying
    if not buying then return end
    addon.Scanner:watch({ buying.itemID }, true)
    noteFailed()
    finishBuy(message)
end

-- Otra compra (la ventana de Blizzard u otro addon) anula la nuestra: no se confirma nada ajeno.
local function installHooks()
    if Sniper.hooked or type(hooksecurefunc) ~= "function" or type(C_AuctionHouse) ~= "table" then return end
    Sniper.hooked = true
    if C_AuctionHouse.StartCommoditiesPurchase then
        hooksecurefunc(C_AuctionHouse, "StartCommoditiesPurchase", function()
            if not Sniper.starting and Sniper.buying then noteFailed(); finishBuy(L.BUY_INTERRUPTED) end
        end)
    end
    if C_AuctionHouse.CancelCommoditiesPurchase then
        hooksecurefunc(C_AuctionHouse, "CancelCommoditiesPurchase", function()
            if not Sniper.cancelling and Sniper.buying then noteFailed(); finishBuy(L.BUY_INTERRUPTED) end
        end)
    end
end

-- ---------------------------------------------------------------------------
-- Interfaz
-- ---------------------------------------------------------------------------

-- Columnas numéricas, de derecha a izquierda; las de prioridad 2 se ocultan si no caben.
local COLUMNS = {
    { key = "margin", label = "COL_MARGIN", width = 46, priority = 1 },
    { key = "profit", label = "COL_PROFIT", width = 82, priority = 1 },
    { key = "cost", label = "COL_COST", width = 84, priority = 2 },
    { key = "vendor", label = "COL_VENDOR", width = 80, priority = 2 },
    { key = "price", label = "COL_PRICE", width = 80, priority = 1 },
    { key = "qty", label = "COL_QTY", width = 40, priority = 1 },
}
local BUY_WIDTH, NAME_MIN = 108, 150
local SORT_FIELDS = { qty = "buyQty", price = "min", profit = "buyProfit" }
local SORTABLE = { qty = true, price = true, profit = true, margin = true }

-- Margen del clic frente al vendedor: lo que se gana sobre lo que pagaría el vendedor.
local function marginOf(deal)
    local base = (deal.vendor or 0) * (deal.buyQty or 0)
    if base <= 0 then return 0 end
    return math.floor(deal.buyProfit / base * 100 + 0.5)
end

local function marginColor(percent)
    if percent >= 25 then return 0.4, 0.9, 0.4 end
    if percent >= 10 then return 1, 0.82, 0 end
    return 0.9, 0.45, 0.3
end

local function sortValue(deal, key)
    if key == "margin" then return marginOf(deal) end
    local field = SORT_FIELDS[key]
    return field and (deal[field] or 0) or 0
end

local function sortedDeals(list)
    local copy = {}
    for index = 1, #list do copy[index] = list[index] end
    local key, direction = Sniper.sortKey, Sniper.sortDir
    table.sort(copy, function(a, b)
        local av, bv = sortValue(a, key), sortValue(b, key)
        if av == bv then return (a.itemID or 0) < (b.itemID or 0) end
        if direction == -1 then return av > bv end
        return av < bv
    end)
    return copy
end

local function filterDeals(value)
    local source = addon.Deals.list()
    local needle = string.lower(tostring(value or ""):match("^%s*(.-)%s*$"))
    local list = {}
    for _, deal in ipairs(source) do
        local name = string.lower(tostring(deal.name or ""))
        if needle == "" or string.find(name, needle, 1, true) then list[#list + 1] = deal end
    end
    return list
end

local function fontString(parent, template, justify)
    local text = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    text:SetWordWrap(false)
    if justify then text:SetJustifyH(justify) end
    return text
end

-- Calcula qué columnas caben y su posición (desplazamiento desde la derecha).
local function layout(width)
    local positions, x = {}, BUY_WIDTH + 8
    for _, column in ipairs(COLUMNS) do
        local fits = width - (x + column.width) >= NAME_MIN + 30
        if column.priority == 1 or fits then
            positions[column.key] = x
            x = x + column.width + 6
        end
    end
    return positions, x
end

local function placeColumns(parent, texts, positions, nameRight, y, height)
    for _, column in ipairs(COLUMNS) do
        local text = texts[column.key]
        local x = positions[column.key]
        text:ClearAllPoints()
        if x then
            text:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -x, y)
            text:SetSize(column.width, height)
            text:Show()
        else
            text:Hide()
        end
    end
    texts.name:ClearAllPoints()
    texts.name:SetPoint("TOPLEFT", parent, "TOPLEFT", 28, y)
    texts.name:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -nameRight, y)
    texts.name:SetHeight(height)
end

local function showTooltip(row)
    local deal = row.deal
    if not deal then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if not pcall(GameTooltip.SetItemByID, GameTooltip, deal.itemID) then GameTooltip:SetText(deal.name or "?") end
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine(L.COL_VENDOR, money(deal.vendor) .. L.PER_UNIT, 0.4, 0.8, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine(L.COL_PRICE, money(deal.min) .. L.PER_UNIT, 0.4, 0.9, 0.4, 1, 1, 1)
    GameTooltip:AddDoubleLine(L.TIP_BELOW, string.format(L.UNITS, deal.belowQty), 1, 0.82, 0, 1, 1, 1)
    GameTooltip:AddDoubleLine(L.TIP_BELOW_PROFIT, money(deal.belowProfit), 1, 0.82, 0, 1, 1, 1)
    GameTooltip:AddDoubleLine(L.TIP_CLICK, string.format(L.TIP_CLICK_VALUE, deal.buyQty, money(deal.buyCost), money(deal.buyProfit)), 1, 0.82, 0, 1, 1, 1)
    if deal.untested then GameTooltip:AddLine(L.SNIPER_UNTESTED_TIP, 1, 0.82, 0, true) end
    local origin = addon.Scanner.origin[deal.itemID]
    GameTooltip:AddDoubleLine(L.TIP_SOURCE, origin == "live" and L.SOURCE_LIVE or origin == "saved" and L.SOURCE_SAVED
        or L.SOURCE_SCAN, 0.6, 0.6, 0.6, 1, 1, 1)
    if not addon.Scanner.fresh[deal.itemID] then GameTooltip:AddLine(L.SNIPER_UNCHECKED, 0.6, 0.6, 0.6, true) end
    if deal.isCommodity then
        GameTooltip:AddLine(L.TIP_SHIFT, 0.6, 0.6, 0.6, true)
    else
        GameTooltip:AddLine(L.TIP_ITEM, 0.6, 0.6, 0.6, true)
    end
    GameTooltip:AddLine(L.TIP_BLACKLIST, 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

local function createRow(content, index)
    local row = CreateFrame("Button", nil, content)
    row:SetHeight(ROW_HEIGHT)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", 8, -(TOP_ROWS + (index - 1) * ROW_HEIGHT))
    row:SetPoint("RIGHT", content, "RIGHT", -8, 0)
    if index % 2 == 0 then
        local stripe = row:CreateTexture(nil, "BACKGROUND")
        stripe:SetAllPoints()
        stripe:SetColorTexture(0.13, 0.10, 0.07, 0.45)
        row.stripe = stripe
    end
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 0.82, 0.2, 0.08)
    row.hover = hover
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", row, "LEFT", 4, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.texts = { name = fontString(row, "GameFontHighlight", "LEFT") }
    for _, column in ipairs(COLUMNS) do row.texts[column.key] = fontString(row, "GameFontHighlightSmall", "RIGHT") end
    row.buy = addon.Widgets.frame("Button", nil, row, "UIPanelButtonTemplate")
    row.buy:SetSize(BUY_WIDTH - 6, 20)
    row.buy:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    row.buy:SetScript("OnClick", function(self) Sniper:buy(self:GetParent().deal, IsShiftKeyDown()) end)
    row:RegisterForClicks("RightButtonUp")
    row:SetScript("OnClick", function(self, button)
        if self.deal and addon.BlacklistUI.isAddClick(button) then addon.BlacklistUI.addFromClick(self.deal.itemID) end
    end)
    row:SetScript("OnEnter", showTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row.buy:SetScript("OnEnter", function(self) showTooltip(self:GetParent()) end)
    row.buy:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function visibleRows(content)
    return math.max(1, math.floor((content:GetHeight() - TOP_ROWS - BOTTOM_SPACE) / ROW_HEIGHT))
end

local function updateHeaderLabels(content)
    for _, column in ipairs(COLUMNS) do
        local label = L[column.label] or ""
        if SORTABLE[column.key] and Sniper.sortKey == column.key then
            label = label .. (Sniper.sortDir == -1 and " v" or " ^")
        end
        content.headers[column.key]:SetText(label)
    end
end

local function updateScroll(content, total, count, offset)
    local track, thumb = content.scrollTrack, content.scrollThumb
    if not track or not thumb then return end
    if total <= count then
        track:Hide()
        thumb:Hide()
        return
    end
    local trackHeight = math.max(1, (content:GetHeight() or 0) - TOP_ROWS - BOTTOM_SPACE)
    local thumbHeight = math.max(12, math.floor(trackHeight * count / total + 0.5))
    if thumbHeight > trackHeight then thumbHeight = trackHeight end
    local maxOffset = math.max(1, total - count)
    local travel = math.max(0, trackHeight - thumbHeight)
    local y = math.floor(travel * (offset / maxOffset) + 0.5)
    if track.ClearAllPoints then track:ClearAllPoints() end
    track:SetPoint("TOPRIGHT", content, "TOPRIGHT", -2, -TOP_ROWS)
    track:SetSize(4, trackHeight)
    track:Show()
    if thumb.ClearAllPoints then thumb:ClearAllPoints() end
    thumb:SetPoint("TOPRIGHT", content, "TOPRIGHT", -2, -(TOP_ROWS + y))
    thumb:SetSize(4, thumbHeight)
    thumb:Show()
end

local function statusText(list)
    local state, extra = addon.Scanner:state()
    if state == "waiting" then return L.SNIPER_WAITING end
    if state == "processing" and extra and extra.total > 0 then
        return string.format(L.SNIPER_SCANNING, math.floor(extra.done / extra.total * 100))
    end
    local analyzing = addon.Deals.analyzing
    if analyzing and analyzing.total > 0 then
        return string.format(L.SNIPER_ANALYZING, math.floor(analyzing.done / analyzing.total * 100))
    end
    local house = addon.Scanner.house()
    local text = house.t > 0 and string.format(L.SNIPER_FRESH, #list, addon.Theme.age(now() - house.t)) or L.SNIPER_NODATA
    if state == "cooldown" then
        text = text .. "  ·  " .. string.format(L.SNIPER_COOLDOWN, math.floor(extra / 60), math.floor(extra % 60))
    else
        text = text .. "  ·  " .. L.SNIPER_READY
    end
    return text
end

local function buyLabel(deal)
    local buying = Sniper.buying
    if buying and buying.itemID == deal.itemID then
        return buying.stage == "click" and L.CONFIRM or "…", buying.stage == "click"
    end
    if deal.isCommodity == nil then return L.CHECKING, false end
    if deal.isCommodity then return string.format("%s %d", L.BUY, deal.buyQty), buying == nil end
    if noDirectItem() then return L.VIEW, buying == nil end
    -- Equipo: «Comprar» si el anuncio leído sigue valiendo; si no, el clic lo vuelve a buscar.
    if Sniper.directAuction(deal) then return string.format("%s %d", L.BUY, deal.buyQty), buying == nil end
    return L.CHECKING, buying == nil
end
-- Para la pestaña de la lista de la compra: mismo botón, mismos estados.
Sniper.buyLabel = buyLabel

function Sniper:render()
    local content = self.frame
    if not content or not content:IsShown() then return end
    self.dirty = false
    local filterText = content.filterBox and content.filterBox:GetText() or self.filter
    local list = sortedDeals(filterDeals(filterText))
    local count = visibleRows(content)
    self.offset = math.max(0, math.min(self.offset, #list - count))

    content.status:SetText(statusText(list))
    local state = addon.Scanner:state()
    content.scanButton:SetEnabled(state == "idle" and addon.Scanner.isOpen)

    local profit, cost = 0, 0
    for _, deal in ipairs(list) do profit, cost = profit + deal.buyProfit, cost + deal.buyCost end
    local ok, gold = addon.Compat.call("GetMoney")
    local summary = string.format(L.SNIPER_SUMMARY, money(profit), money(cost), ok and money(gold) or "?")
    if addon.Profit then
        local earned = addon.Profit.summary(1)
        summary = summary .. "  ·  " .. string.format(L.SNIPER_LEDGER_TODAY, money(earned and earned.profit or 0))
    end
    content.summary:SetText(summary)

    local positions, nameRight = layout(content:GetWidth() - 16)
    updateHeaderLabels(content)
    placeColumns(content.header, content.headers, positions, nameRight, 0, 16)

    local ids = {}
    for i = 1, math.max(count, #self.rows) do
        local row = self.rows[i]
        if i <= count and not row then row = createRow(content, i); self.rows[i] = row end
        local deal = i <= count and list[self.offset + i] or nil
        if row and deal then
            row.deal = deal
            placeColumns(row, row.texts, positions, nameRight, 0, ROW_HEIGHT)
            row.icon:SetTexture(deal.icon)
            row.icon:SetShown(deal.icon ~= nil)
            row.texts.name:SetText(deal.untested and (deal.name .. " (" .. L.SNIPER_UNTESTED .. ")") or deal.name)
            local fresh = addon.Scanner.fresh[deal.itemID] ~= nil
            local color = fresh and deal.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[deal.quality]
            if not fresh then row.texts.name:SetTextColor(unpack(GRAY))
            elseif color then row.texts.name:SetTextColor(color.r, color.g, color.b)
            else row.texts.name:SetTextColor(1, 1, 1) end
            row.texts.qty:SetText(deal.buyQty)
            row.texts.price:SetText(money(deal.min))
            row.texts.vendor:SetText(money(deal.vendor))
            row.texts.cost:SetText(money(deal.buyCost))
            row.texts.profit:SetText(money(deal.buyProfit))
            row.texts.profit:SetTextColor(unpack(GREEN))
            local percent = marginOf(deal)
            row.texts.margin:SetText(percent .. " %")
            row.texts.margin:SetTextColor(marginColor(percent))
            local label, clickable = buyLabel(deal)
            row.buy:SetText(label)
            row.buy:SetEnabled(clickable)
            row:Show()
            ids[#ids + 1] = deal.itemID
        elseif row then
            row.deal = nil
            row:Hide()
        end
    end

    content.empty:SetShown(#list == 0)
    if #list > count then
        content.page:SetText(string.format(L.SNIPER_PAGE, self.offset + 1, math.min(#list, self.offset + count), #list))
    else
        content.page:SetText("")
    end
    content.hint:SetText(manualConfirm() and L.SNIPER_HINT_MANUAL or L.SNIPER_HINT)
    updateScroll(content, #list, count, self.offset)

    -- Comprueba en vivo, por orden, las gangas a la vista.
    addon.Scanner:watch(ids)
end

local function openSettings()
    if not addon.Main then return end
    addon.Main:show()
    GoldPilotCharDB = GoldPilotCharDB or {}
    GoldPilotCharDB.settingsPage = "auction"
    if addon.Main.selectTab then addon.Main.selectTab("settings") end
end

local function buildContent(auction)
    local content = CreateFrame("Frame", "GoldPilotSniperContent", auction)
    content:Hide()
    local ok, inset = pcall(CreateFrame, "Frame", nil, content, "InsetFrameTemplate")
    if ok and inset then
        inset:SetAllPoints()
        inset:SetFrameLevel(content:GetFrameLevel())
        local fill = inset:CreateTexture(nil, "BACKGROUND")
        fill:SetAllPoints()
        fill:SetColorTexture(0.07, 0.055, 0.04, 0.85)
        content.background = fill
    else
        local fill = content:CreateTexture(nil, "BACKGROUND")
        fill:SetAllPoints()
        fill:SetColorTexture(0.07, 0.055, 0.04, 0.85)
        content.background = fill
    end

    content.status = fontString(content, "GameFontNormal", "LEFT")
    content.status:SetPoint("TOPLEFT", content, "TOPLEFT", 12, -10)
    content.status:SetPoint("RIGHT", content, "RIGHT", -356, 0)
    content.summary = fontString(content, "GameFontHighlightSmall", "LEFT")
    content.summary:SetPoint("TOPLEFT", content, "TOPLEFT", 12, -30)
    content.summary:SetPoint("RIGHT", content, "RIGHT", -12, 0)

    content.scanButton = addon.Widgets.frame("Button", nil, content, "UIPanelButtonTemplate")
    content.scanButton:SetSize(120, 22)
    content.scanButton:SetPoint("TOPRIGHT", content, "TOPRIGHT", -8, -6)
    content.scanButton:SetText(L.SCAN_BUTTON)
    content.scanButton:SetScript("OnClick", function() addon.Scanner:command(); Sniper.dirty = true end)
    content.settingsButton = addon.Widgets.frame("Button", nil, content, "UIPanelButtonTemplate")
    content.settingsButton:SetSize(110, 22)
    content.settingsButton:SetPoint("RIGHT", content.scanButton, "LEFT", -6, 0)
    content.settingsButton:SetText(L.SETTINGS_BUTTON)
    content.settingsButton:SetScript("OnClick", openSettings)
    content.blacklistButton = addon.BlacklistUI.button(content)
    content.blacklistButton:SetPoint("RIGHT", content.settingsButton, "LEFT", -6, 0)

    content.filterBox = CreateFrame("EditBox", nil, content, "InputBoxTemplate")
    content.filterBox:SetSize(170, 18)
    content.filterBox:SetPoint("TOPLEFT", content, "TOPLEFT", 12, -48)
    content.filterBox:SetAutoFocus(false)
    content.filterHint = fontString(content, "GameFontDisableSmall", "LEFT")
    content.filterHint:SetPoint("LEFT", content.filterBox, "LEFT", 8, 0)
    content.filterHint:SetText(L.INVENTORY_FILTER)
    content.filterClear = addon.Widgets.frame("Button", nil, content.filterBox)
    content.filterClear:SetSize(16, 16)
    content.filterClear:SetPoint("RIGHT", content.filterBox, "RIGHT", -4, 0)
    if content.filterClear.SetNormalFontObject then content.filterClear:SetNormalFontObject("GameFontNormalSmall") end
    content.filterClear:SetText("x")
    content.filterBox.clearButton = content.filterClear
    local function updateFilterHint()
        local box = content.filterBox
        local empty = (box:GetText() or "") == ""
        local focused = box.HasFocus and box:HasFocus()
        content.filterHint:SetShown(empty and not focused)
        content.filterClear:SetShown(not empty)
    end
    content.filterBox:SetScript("OnTextChanged", function(box)
        Sniper.filter = box:GetText() or ""
        updateFilterHint()
        Sniper.offset = 0
        Sniper.dirty = true
        Sniper:render()
    end)
    content.filterBox:SetScript("OnEditFocusGained", function() content.filterHint:Hide() end)
    content.filterBox:SetScript("OnEditFocusLost", updateFilterHint)
    content.filterBox:SetScript("OnEscapePressed", function(box)
        box:SetText("")
        if box.ClearFocus then box:ClearFocus() end
    end)
    content.filterBox:SetScript("OnEnterPressed", function(box) if box.ClearFocus then box:ClearFocus() end end)
    content.filterClear:SetScript("OnClick", function()
        content.filterBox:SetText("")
        Sniper.filter = ""
        updateFilterHint()
        Sniper.offset = 0
        Sniper.dirty = true
        Sniper:render()
    end)
    updateFilterHint()

    -- Cabecera con los mismos anclajes que las filas, para que las columnas coincidan.
    local header = CreateFrame("Frame", nil, content)
    header:SetHeight(16)
    header:SetPoint("TOPLEFT", content, "TOPLEFT", 8, -70)
    header:SetPoint("RIGHT", content, "RIGHT", -8, 0)
    local headerFill = header:CreateTexture(nil, "BACKGROUND")
    headerFill:SetAllPoints()
    headerFill:SetColorTexture(0.15, 0.11, 0.07, 0.95)
    local headerLine = header:CreateTexture(nil, "ARTWORK")
    headerLine:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
    headerLine:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
    headerLine:SetHeight(1)
    headerLine:SetColorTexture(0.42, 0.33, 0.2, 0.9)
    header.background = headerFill
    header.line = headerLine
    content.header = header
    content.headers = { name = fontString(header, "GameFontNormalSmall", "LEFT") }
    content.headers.name:SetText(L.COL_ITEM)
    for _, column in ipairs(COLUMNS) do
        if SORTABLE[column.key] then
            local button = addon.Widgets.frame("Button", nil, header)
            if button.SetNormalFontObject then button:SetNormalFontObject("GameFontNormalSmall") end
            local hover = button:CreateTexture(nil, "HIGHLIGHT")
            hover:SetAllPoints()
            hover:SetColorTexture(1, 0.82, 0.2, 0.08)
            button:SetScript("OnClick", function()
                if Sniper.sortKey == column.key then
                    Sniper.sortDir = -(Sniper.sortDir or -1)
                else
                    Sniper.sortKey = column.key
                    Sniper.sortDir = -1
                end
                Sniper.offset = 0
                Sniper.dirty = true
                Sniper:render()
            end)
            content.headers[column.key] = button
        else
            content.headers[column.key] = fontString(header, "GameFontNormalSmall", "RIGHT")
        end
    end
    updateHeaderLabels(content)

    content.empty = fontString(content, "GameFontDisable", "CENTER")
    content.empty:SetPoint("TOP", content, "TOP", 0, -(TOP_ROWS + 20))
    content.empty:SetText(L.SNIPER_NONE)
    content.hint = fontString(content, "GameFontDisableSmall", "LEFT")
    content.hint:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 12, 10)
    content.hint:SetPoint("RIGHT", content, "RIGHT", -150, 0)
    content.page = fontString(content, "GameFontHighlightSmall", "RIGHT")
    content.page:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -12, 10)

    content.scrollTrack = content:CreateTexture(nil, "OVERLAY")
    content.scrollTrack:SetColorTexture(0.06, 0.045, 0.03, 0.85)
    content.scrollTrack:Hide()
    content.scrollThumb = content:CreateTexture(nil, "OVERLAY")
    content.scrollThumb:SetColorTexture(0.62, 0.48, 0.24, 0.95)
    content.scrollThumb:Hide()

    content:EnableMouseWheel(true)
    content:SetScript("OnMouseWheel", function(_, delta)
        Sniper.offset = math.max(0, Sniper.offset - (tonumber(delta) or 0) * 3)
        Sniper.dirty = true
        Sniper:render()
    end)
    local elapsed = 0
    content:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if (Sniper.dirty and elapsed >= 0.2) or elapsed >= 1 then
            elapsed = 0
            Sniper:render()
        end
    end)
    content:SetScript("OnSizeChanged", function() Sniper.dirty = true end)
    content:SetScript("OnShow", function()
        Sniper.dirty = true
        if addon.Sweep then addon.Sweep:start() end
    end)
    -- Fuera de la vista no se gasta el límite de consultas ni se pisa la lista de Comprar.
    content:SetScript("OnHide", function()
        addon.Scanner:stopLive()
        if addon.Sweep then addon.Sweep:stop() end
    end)
    return content
end

function Sniper:attach()
    if self.frame then return true end
    local auction = _G.AuctionHouseFrame
    if not auction then return false end
    local content = buildContent(auction)
    self.frame = content
    self.tab = addon.Tabs.add(auction, "GoldPilotAuctionHouseTab", DISPLAY_MODE, content, L.TAB_AH_DEALS, L.TAB_WINDOW_TITLE)
    if self.tab then
        self.mode = "tab"
    else
        content:ClearAllPoints()
        self.mode = "panel"
        content:SetSize(620, 440)
        content:SetPoint("TOPLEFT", auction, "TOPRIGHT", 4, -30)
        content:SetFrameStrata("DIALOG")
        addon.Tabs.addPanel(content)
        addon.Log:warning(L.TAB_FALLBACK)
    end
    -- La pestaña de la lista de la compra va justo después de la nuestra.
    if addon.ShoppingUI then addon.ShoppingUI:attach() end
    self:applyEnabled()
    return true
end

function Sniper:applyEnabled()
    if not self.frame then return end
    if self.mode == "tab" then
        addon.Tabs.applyEnabled()
    else
        local auction = _G.AuctionHouseFrame
        self.frame:SetShown(enabled() and auction and auction:IsShown())
    end
end

-- Aviso de gangas nuevas: cada ganga de la lista se anuncia una vez mientras siga en ella
-- (si desaparece y vuelve, se anuncia otra vez). Chat, mensaje en pantalla, sonido y
-- parpadeo del icono del juego en la barra de tareas.
local function flushAlert()
    Sniper.alertPending = false
    if not enabled() or not addon.Scanner.isOpen then return end
    -- Claves "d<itemID>" (ganga) y "s<itemID>" (lista de la compra): un mismo objeto puede ser las dos cosas.
    local present, fresh = {}, {}
    local function consider(prefix, entry)
        local key = prefix .. entry.itemID
        present[key] = true
        if not Sniper.alerted[key] and entry.isCommodity ~= nil then
            Sniper.alerted[key] = true
            fresh[#fresh + 1] = entry
        end
    end
    -- Primero la lista de la compra: si hay algo de ella, es lo que encabeza el aviso.
    if addon.Shopping then
        for _, entry in ipairs(addon.Shopping.list()) do
            if entry.buyQty > 0 then consider("s", entry) end
        end
    end
    for _, deal in ipairs(addon.Deals.list()) do consider("d", deal) end
    for key in pairs(Sniper.alerted) do
        if not present[key] then Sniper.alerted[key] = nil end
    end
    if #fresh == 0 then return end
    local best = fresh[1]
    local message, mode
    if best.kind == "shopping" then
        message = string.format(L.ALERT_SHOPPING, best.name, money(best.min), money(best.max), best.wanted)
        mode = addon.ShoppingUI and addon.ShoppingUI.DISPLAY_MODE
    else
        message = string.format(L.ALERT_DEAL, best.name, money(best.min), money(best.vendor), money(best.buyProfit))
        mode = DISPLAY_MODE
    end
    if #fresh > 1 then message = string.format(L.ALERT_MORE, message, #fresh - 1) end
    addon.Log:info(message)
    -- El ajuste «sound» apaga el aviso entero: mensaje en pantalla, sonido y parpadeo.
    if addon.Settings.get("sound") == false then return end
    local title = #fresh > 1 and string.format(L.ALERT_TITLE_MANY, #fresh) or L.ALERT_TITLE
    pcall(addon.Alert.show, addon.Alert, title, message, best.icon, mode)
    playSound()
    addon.Compat.call("FlashClientIcon")
end

addon.Modules:register("sniper", { onEnable = function()
    installHooks()
    addon.Events:subscribe("sniper", "GOLDPILOT_AH_UI_LOADED", function() Sniper:attach() end)
    addon.Events:subscribe("sniper", "GOLDPILOT_AH_OPENED", function()
        Sniper:attach()
        Sniper:applyEnabled()
        Sniper.dirty = true
    end)
    addon.Events:subscribe("sniper", "GOLDPILOT_AH_CLOSED", function()
        local buying = Sniper.buying
        if buying then
            markLate(buying)
            -- Una compra de equipo (PlaceBid) no tiene nada que cancelar.
            if not buying.auctionID then cancelPurchase() end
            noteFailed()
            finishBuy(nil)
        end
        if Sniper.frame and Sniper.mode == "panel" then Sniper.frame:Hide() end
    end)
    local function queueAlert()
        Sniper.dirty = true
        if not Sniper.alertPending then
            Sniper.alertPending = true
            addon.Timer.after(1.5, flushAlert, Sniper.owner .. "-alert")
        end
    end
    addon.Events:subscribe("sniper", "GOLDPILOT_DEALS_CHANGED", queueAlert)
    addon.Events:subscribe("sniper", "GOLDPILOT_SHOPPING_CHANGED", queueAlert)
    for _, event in ipairs({ "GOLDPILOT_SCAN_PROGRESS", "GOLDPILOT_SCAN_DONE", "GOLDPILOT_LIVE_PRICE", "PLAYER_MONEY" }) do
        addon.Events:subscribe("sniper", event, function() Sniper.dirty = true end)
    end
    addon.Events:subscribe("sniper", "GOLDPILOT_SETTING_CHANGED", function(key)
        if key == "sniper" then Sniper:applyEnabled() end
        Sniper.dirty = true
    end)
    addon.Events:subscribe("sniper", "COMMODITY_PRICE_UPDATED", onPrice)
    addon.Events:subscribe("sniper", "COMMODITY_PRICE_UNAVAILABLE", function()
        if Sniper.buying then cancelPurchase() end
        onFailed(L.BUY_UNAVAILABLE)
    end)
    addon.Events:subscribe("sniper", "COMMODITY_PURCHASE_SUCCEEDED", function()
        local buying = Sniper.buying
        -- Solo una compra ya confirmada; si no, puede ser la confirmación tardía de la anterior.
        if buying and not buying.auctionID and buying.stage == "confirm" then onSucceeded() else lateSuccess(nil) end
    end)
    -- Equipo (PlaceBid).
    addon.Events:subscribe("sniper", "AUCTION_HOUSE_PURCHASE_COMPLETED", function(auctionID)
        local buying = Sniper.buying
        if buying and buying.auctionID and tonumber(auctionID) == buying.auctionID then onSucceeded() else lateSuccess(auctionID) end
    end)
    addon.Events:subscribe("sniper", "AUCTION_HOUSE_SHOW_ERROR", function()
        local buying = Sniper.buying
        if buying and buying.auctionID then
            addon.Scanner.auctions[buying.itemID] = nil
            onFailed(L.BUY_BID_ERROR)
        end
    end)
    addon.Events:subscribe("sniper", "BID_ADDED", function(bidID)
        local buying = Sniper.buying
        if not buying or not buying.auctionID then return end
        -- Una puja manual en otra subasta no dice nada de la nuestra.
        if tonumber(bidID) and tonumber(bidID) ~= buying.auctionID then return end
        directItemFailed(L.BUY_BID_AS_BID)
    end)
    addon.Events:subscribe("sniper", "COMMODITY_PURCHASE_FAILED", function() onFailed(L.BUY_FAILED) end)
    addon.Events:subscribe("sniper", "ADDON_ACTION_BLOCKED", onBlocked)
    addon.Events:subscribe("sniper", "ADDON_ACTION_FORBIDDEN", onBlocked)
end })

return Sniper
