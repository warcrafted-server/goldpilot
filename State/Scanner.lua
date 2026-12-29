local _, addon = ...

-- Mercado en memoria. Cada lista de anuncios es plana para ahorrar memoria
-- (un escaneo completo puede traer cientos de miles de anuncios):
--   byItem[itemID] = { precio1, unidades1, precio2, unidades2, ... }  (cobre por unidad)
-- Único punto de acceso a la subasta de GoldPilot: solo este archivo llama a ReplicateItems,
-- SendSearchQuery, SendBrowseQuery y RequestMoreBrowseResults. Los demás módulos piden por él
-- (watch, urgent, search, browse) o escuchan lo que lee (consumidores del escaneo completo).
local Scanner = {
    market = {}, fresh = {}, wanted = {}, urgentList = {}, visible = {}, askedAt = {}, pending = nil,
    -- Resultado de la última búsqueda en vivo por objeto, para Mis subastas:
    -- itemID -> { t, min, next, variants = { [clave] = { min, next } } } o { t, gone = true }
    live = {},
    consumers = {}, -- { onStart(count, casa), onAd(index, name, quantity, buyout, itemID), onDone(complete) }
    origin = {}, -- itemID -> "live" | "saved"; sin entrada = escaneo completo
    -- Equipo: anuncio más barato de la última búsqueda en vivo, para comprarlo con PlaceBid.
    -- itemID -> { auctionID, amount (buyoutAmount tal cual), price (por unidad), qty, t }
    auctions = {},
    isOpen = false, inProgress = false, processing = false, progress = nil,
}
addon.Scanner = Scanner

-- Límite del servidor entre escaneos completos (por cuenta), contado desde la PETICIÓN
-- (medido por GoldPilot). Una petición antes de tiempo se descarta sin aviso.
local COOLDOWN = 15 * 60
local QUIET_WAIT = 60         -- tras pedirlo, ninguna otra consulta (suele responder en 30-40 s)
local TIMEOUT = 300           -- el servidor puede tardar más de 160 s en responder
local RETRY = { 60, 120, 300 } -- espera tras un escaneo fallido, creciente
local QUIET = 10 * 60         -- tras procesar, los REPLICATE_ITEM_LIST_UPDATE siguientes son cargas de objetos
local SLICE_MS = 8
local REFRESH = 20            -- segundos entre comprobaciones en vivo de un mismo objeto
local MAX_RESULTS = 100
local PET_CAGE = 82800
local OWNER = "scanner"

-- Contadores independientes: invalidan temporizadores de su propio flujo y de ningún otro.
local scanToken, liveToken = 0, 0
local failures, retryAt, lastProcessed = 0, 0, 0

local function now()
    local ok, value = addon.Compat.call("time")
    return ok and tonumber(value) or 0
end

local function api(path, ...)
    local ok, value = addon.Compat.call(path, ...)
    if ok then return value end
end

local function houseKey() return addon.AuctionHouse.houseKey() end
Scanner.houseKey = houseKey

-- Los consumidores reciben cada anuncio leído del escaneo completo: así se lee una sola vez.
function Scanner:addConsumer(consumer)
    if type(consumer) ~= "table" then return end
    for _, existing in ipairs(self.consumers) do if existing == consumer then return end end
    self.consumers[#self.consumers + 1] = consumer
end

local function notify(method, ...)
    for _, consumer in ipairs(Scanner.consumers) do
        local fn = consumer[method]
        if type(fn) == "function" then
            local ok, err = pcall(fn, consumer, ...)
            if not ok then addon.Log:error("escaneo (" .. method .. "): " .. tostring(err)) end
        end
    end
end

function Scanner.house(key)
    key = key or houseKey()
    Scanner.market[key] = Scanner.market[key] or { t = 0, byItem = {} }
    return Scanner.market[key]
end

function Scanner.listings(itemID)
    return Scanner.house().byItem[itemID]
end

function Scanner:secondsLeft()
    local last = GoldPilotDB and GoldPilotDB.scan and tonumber(GoldPilotDB.scan.t) or 0
    local t = now()
    return math.max(0, COOLDOWN - (t - last), retryAt - t)
end

-- "waiting" (esperando al servidor) | "processing" (+progreso) | "cooldown" (+segundos) | "idle"
function Scanner:state()
    if self.processing then return "processing", self.progress end
    if self.inProgress then return "waiting" end
    local left = self:secondsLeft()
    if left > 0 then return "cooldown", left end
    return "idle"
end

-- ---------------------------------------------------------------------------
-- Escaneo completo (ReplicateItems)
-- ---------------------------------------------------------------------------

local function scheduleRetry()
    addon.Timer.cancelAll(OWNER .. "-retry")
    local left = Scanner:secondsLeft()
    addon.Timer.after(left + 1, function()
        if Scanner.isOpen then Scanner:start(false) end
    end, OWNER .. "-retry")
end

local function fail(message)
    Scanner.inProgress, Scanner.processing, Scanner.progress = false, false, nil
    scanToken = scanToken + 1
    addon.Timer.cancelAll(OWNER .. "-scan")
    failures = failures + 1
    local wait = RETRY[math.min(failures, #RETRY)]
    retryAt = now() + wait
    addon.Log:info(message .. " " .. string.format(addon.L.SCAN_RETRY, math.ceil(Scanner:secondsLeft() / 60)))
    addon.Events:send("GOLDPILOT_SCAN_DONE", false)
    if Scanner.isOpen then scheduleRetry() end
end

-- Lee el listado en trozos de pocos milisegundos por fotograma, sobre una tabla nueva:
-- el mercado anterior no se toca hasta que la lectura termina bien.
local function process(count, key)
    local incoming, unreadable = {}, 0
    local getInfo = C_AuctionHouse and C_AuctionHouse.GetReplicateItemInfo
    local index = 0
    local mine = scanToken
    Scanner.processing = true
    Scanner.progress = { done = 0, total = count }
    notify("onStart", count, key)

    local function finish()
        Scanner.inProgress, Scanner.processing, Scanner.progress = false, false, nil
        lastProcessed = now()
        addon.Timer.cancelAll(OWNER .. "-scan")
        local house = Scanner.house(key)
        if unreadable * 2 > count then
            -- Lectura incompleta (por ejemplo, el cliente dejó de dar datos): lo leído es
            -- más reciente y se mezcla, pero no pasa por un escaneo completo.
            for itemID, list in pairs(incoming) do house.byItem[itemID] = list end
            addon.Log:info(addon.L.SCAN_PARTIAL)
            notify("onDone", false)
            addon.Events:send("GOLDPILOT_SCAN_DONE", true, key, incoming)
            return
        end
        house.byItem = incoming
        Scanner.origin = {}
        house.t = lastProcessed
        Scanner.lastCount = count
        if GoldPilotDB and GoldPilotDB.scan then GoldPilotDB.scan.count = count end
        Scanner.fresh = {}
        addon.Log:info(string.format(addon.L.SCAN_DONE, count))
        notify("onDone", true)
        addon.Events:send("GOLDPILOT_SCAN_DONE", true, key)
    end

    local function step()
        if mine ~= scanToken then return end
        local started = debugprofilestop and debugprofilestop() or nil
        while index < count do
            local ok, name, _, quantity, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = pcall(getInfo, index)
            index = index + 1
            quantity, buyout, itemID = tonumber(quantity), tonumber(buyout), tonumber(itemID)
            if ok and itemID then notify("onAd", index, name, quantity, buyout, itemID) end
            if not ok or not itemID then
                unreadable = unreadable + 1
            elseif itemID ~= PET_CAGE and quantity and quantity > 0 and buyout and buyout > 0 then
                local list = incoming[itemID]
                if not list then list = {}; incoming[itemID] = list end
                list[#list + 1] = math.floor(buyout / quantity)
                list[#list + 1] = quantity
            end
            if started and debugprofilestop() - started > SLICE_MS then break end
        end
        Scanner.progress.done = index
        addon.Events:send("GOLDPILOT_SCAN_PROGRESS", Scanner.progress)
        if index < count then
            addon.Compat.call("C_Timer.After", 0, step)
        else
            finish()
        end
    end
    step()
end

-- También llega cuando otro addon (Auctionator, TSM…) lanza el escaneo: se aprovecha.
local function onReplicate()
    if Scanner.processing then return end
    local passive = not Scanner.inProgress
    if passive and now() - lastProcessed < QUIET then return end
    local count = tonumber(api("C_AuctionHouse.GetNumReplicateItems") or 0) or 0
    if count <= 0 then
        if not passive then fail(addon.L.SCAN_EMPTY) end
        return
    end
    -- El nuestro ya apuntó la hora al pedirlo; el de otro addon, desde ahora (la mejor estimación).
    GoldPilotDB = GoldPilotDB or {}
    if passive or type(GoldPilotDB.scan) ~= "table" then GoldPilotDB.scan = { t = now() } end
    failures, retryAt = 0, 0
    addon.Timer.cancelAll(OWNER .. "-retry")
    if passive then
        Scanner.inProgress = true
        scanToken = scanToken + 1
        addon.Log:info(addon.L.SCAN_FOREIGN)
    end
    -- La respuesta puede llegar con la subasta ya cerrada o en otra casa: vale la de cuando se pidió.
    process(count, not passive and Scanner.scanHouse or houseKey())
end

function Scanner:start(manual)
    if self.inProgress or self.processing then return false, "busy" end
    if not self.isOpen then return false, "closed" end
    if not addon.Compat.has("C_AuctionHouse.ReplicateItems") then return false, "unsupported" end
    if not manual and addon.Settings.get("fullScan") == false then return false, "disabled" end
    local left = self:secondsLeft()
    if left > 0 then return false, "cooldown", left end
    -- Con el límite de consultas ocupado, el servidor descarta la petición sin avisar y nos
    -- quedaríamos esperando en vano: se reintenta cada segundo hasta que esté libre.
    local throttleOK, ready = addon.Compat.call("C_AuctionHouse.IsThrottledMessageSystemReady")
    if throttleOK and ready == false then
        addon.Timer.cancelAll(OWNER .. "-retry")
        addon.Timer.after(1, function() if Scanner.isOpen then Scanner:start(manual) end end, OWNER .. "-retry")
        return false, "queued"
    end
    self.inProgress = true
    self.waitingSince = now()
    self.scanHouse = houseKey()
    scanToken = scanToken + 1
    local mine = scanToken
    local ok = addon.Compat.call("C_AuctionHouse.ReplicateItems")
    if not ok then fail(addon.L.SCAN_EMPTY); return false, "error" end
    -- Aunque no responda, el servidor ya cuenta los 15 min: reintentar antes sería en vano.
    GoldPilotDB = GoldPilotDB or {}
    GoldPilotDB.scan = type(GoldPilotDB.scan) == "table" and GoldPilotDB.scan or {}
    GoldPilotDB.scan.t = now()
    addon.Log:info(addon.L.SCAN_START)
    addon.Events:send("GOLDPILOT_SCAN_PROGRESS")
    addon.Events:send("GOLDPILOT_SCAN_STARTED")
    -- Sigue esperando aunque se cierre la subasta: si la respuesta llega, se aprovecha.
    addon.Timer.after(TIMEOUT, function()
        if mine == scanToken and Scanner.inProgress and not Scanner.processing then fail(addon.L.SCAN_TIMEOUT) end
    end, OWNER .. "-scan")
    return true
end

-- Falta muy poco para el escaneo automático, o se acaba de pedir: las demás consultas
-- (vigilancia y comprobación en vivo) le dejan paso para no pisarlo.
function Scanner:scanDue()
    if not self.isOpen or self.processing then return false end
    if self.inProgress then return now() - (self.waitingSince or 0) < QUIET_WAIT end
    return addon.Settings.get("fullScan") ~= false and addon.Compat.has("C_AuctionHouse.ReplicateItems")
        and self:secondsLeft() <= 3
end

function Scanner:command()
    local started, reason, left = self:start(true)
    if started then return end
    if reason == "closed" then addon.Log:info(addon.L.SCAN_CLOSED)
    elseif reason == "cooldown" then addon.Log:info(string.format(addon.L.SCAN_COOLDOWN, math.ceil(left / 60)))
    elseif reason == "busy" then addon.Log:info(addon.L.SCAN_BUSY)
    elseif reason == "queued" then addon.Log:info(addon.L.SCAN_QUEUED)
    elseif reason == "unsupported" then addon.Log:info(addon.L.SCAN_UNSUPPORTED) end
end

-- ---------------------------------------------------------------------------
-- Comprobación en vivo de las gangas visibles. Solo la pide la pestaña de AHBot
-- mientras está a la vista, para no gastar el límite de consultas de la subasta
-- cuando el jugador (u otro addon) está buscando.
-- ---------------------------------------------------------------------------

local PRICE_ORDER = Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price or 0
local SORTS = { { sortOrder = PRICE_ORDER, reverseSort = false } }

-- Con una ficha de compra o venta de Blizzard abierta no se busca nada: sus paneles escuchan
-- las mismas respuestas y la de otro objeto les rompe (itemKeyInfo nil al publicar).
local function blizzardBusy()
    local house = addon.AuctionHouse
    return house ~= nil and type(house.blizzardFrameShown) == "function" and house:blizzardFrameShown() == true
end

local function later(delay)
    addon.Timer.cancelAll(OWNER .. "-pump")
    addon.Timer.after(delay, function() Scanner:pump() end, OWNER .. "-pump")
end

local function removeFrom(list, itemID)
    for i, value in ipairs(list) do
        if value == itemID then table.remove(list, i); return end
    end
end

local function unwant(itemID)
    removeFrom(Scanner.wanted, itemID)
    removeFrom(Scanner.urgentList, itemID)
end

-- Cola de consultas: primero las forzadas (tras una compra) y las urgentes (gangas nuevas
-- de la vigilancia continua); después las gangas a la vista que llevan 20 s sin comprobar.
function Scanner:watch(ids, force)
    local wanted, seen, t = {}, {}, now()
    local function add(id)
        id = tonumber(id)
        if id and not seen[id] and #wanted < 25 then
            seen[id] = true
            wanted[#wanted + 1] = id
        end
    end
    if force then for _, id in ipairs(ids or {}) do add(id) end end
    for _, id in ipairs(self.urgentList) do add(id) end
    if force then
        for _, id in ipairs(self.wanted) do add(id) end
    else
        self.visible = ids or {}
        for _, id in ipairs(self.visible) do
            if t - (self.fresh[tonumber(id)] or 0) >= REFRESH then add(id) end
        end
    end
    self.wanted = wanted
    self:pump()
end

local MAX_URGENT = 20

function Scanner:urgent(itemID)
    for _, value in ipairs(self.urgentList) do if value == itemID then return end end
    if #self.urgentList >= MAX_URGENT then return end
    self.urgentList[#self.urgentList + 1] = itemID
    self:watch(self.visible)
end

-- La pestaña se oculta: no se consulta nada más.
function Scanner:stopLive()
    self.wanted, self.urgentList, self.visible = {}, {}, {}
end

local MAX_LOADS = 4
local loads = {} -- itemID -> intentos de carga de datos antes de buscar

-- Hay consultas en vivo pendientes: la cola de fondo de GoldPilot espera.
function Scanner:liveDue()
    return self.pending ~= nil or self.finding ~= nil or #self.wanted > 0 or #self.urgentList > 0
end

-- Envía la búsqueda de un objeto y espera su respuesta como mucho 8 s.
local function send(id, key)
    Scanner.pending = id
    Scanner.askedAt[id] = now()
    liveToken = liveToken + 1
    local mine = liveToken
    local sent = addon.Compat.call("C_AuctionHouse.SendSearchQuery", key, SORTS, false)
    if not sent then
        Scanner.pending = nil
        return false
    end
    addon.Timer.after(8, function()
        if Scanner.pending == id and mine == liveToken then
            Scanner.pending = nil
            Scanner.fresh[id] = now() -- sin respuesta: no se insiste hasta el siguiente turno
            unwant(id)
            later(0.3)
        end
    end, OWNER .. "-watch")
    return true
end

-- Búsqueda de la cola de fondo (precios de bolsas, banco, tooltip). Solo pasa si no hay nada
-- más urgente ni un escaneo completo esperando o en lectura. Devuelve true si se envió, nil si
-- ahora no toca (el llamante reintenta después) y false si el cliente rechazó el envío.
function Scanner:search(itemID, key)
    itemID = tonumber(itemID)
    if not itemID or not key or self:liveDue() then return nil end
    if not (self.isOpen or addon.AuctionHouse:isOpen()) then return nil end
    if self.inProgress or self.processing or self:scanDue() then return nil end
    local throttleOK, ready = addon.Compat.call("C_AuctionHouse.IsThrottledMessageSystemReady")
    if throttleOK and ready == false then return nil end
    return send(itemID, key)
end

-- El llamante da por perdida su búsqueda (sin respuesta): deja libre la cola.
function Scanner:release(itemID)
    if self.pending ~= nil and self.pending == tonumber(itemID) then
        self.pending = nil
        liveToken = liveToken + 1
        later(0.3)
    end
end

function Scanner:pump()
    if self.pending or self.finding or #self.wanted == 0 then return end
    if not self.isOpen then return end
    if blizzardBusy() then later(1); return end
    if self:scanDue() then later(1); return end
    local throttleOK, ready = addon.Compat.call("C_AuctionHouse.IsThrottledMessageSystemReady")
    if throttleOK and ready == false then later(1); return end
    local id = self.wanted[1]
    local key = addon.Vendor.itemKey(id)
    if not key then table.remove(self.wanted, 1); later(0.2); return end
    -- Forever ignora en silencio la búsqueda de un objeto cuyos datos no tiene cargados
    -- (comprobado por GoldPilot: 33 de 66 consultas agotaban la espera). Se piden, el objeto
    -- pasa al final de la cola y se reintenta; tras MAX_LOADS intentos se deja para otro turno.
    local infoOK, keyInfo = addon.Compat.call("C_AuctionHouse.GetItemKeyInfo", key)
    if infoOK and keyInfo == nil then
        loads[id] = (loads[id] or 0) + 1
        table.remove(self.wanted, 1)
        if loads[id] <= MAX_LOADS then
            addon.Compat.call("C_Item.RequestLoadItemDataByID", id)
            self.wanted[#self.wanted + 1] = id
        else
            loads[id] = nil
            self.fresh[id] = now()
            removeFrom(self.urgentList, id)
        end
        later(0.3)
        return
    end
    loads[id] = nil
    if not send(id, key) then
        table.remove(self.wanted, 1)
        later(0.5)
    end
end

local function readCommodities(itemID)
    local list = {}
    local count = math.min(MAX_RESULTS, tonumber(api("C_AuctionHouse.GetNumCommoditySearchResults", itemID) or 0) or 0)
    for i = 1, count do
        local info = api("C_AuctionHouse.GetCommoditySearchResultInfo", itemID, i)
        local price = type(info) == "table" and tonumber(info.unitPrice)
        -- Las unidades propias no se pueden comprar: no cuentan.
        local qty = type(info) == "table" and (tonumber(info.quantity) or 0) - (tonumber(info.numOwnerItems) or 0) or 0
        if price and price > 0 and qty > 0 then
            list[#list + 1] = price
            list[#list + 1] = qty
        end
    end
    return list
end

local function readItems(itemKey)
    local list = {}
    local cheapest
    local count = math.min(MAX_RESULTS, tonumber(api("C_AuctionHouse.GetNumItemSearchResults", itemKey) or 0) or 0)
    for i = 1, count do
        local info = api("C_AuctionHouse.GetItemSearchResultInfo", itemKey, i)
        local buyout = type(info) == "table" and tonumber(info.buyoutAmount)
        local qty = type(info) == "table" and math.max(1, tonumber(info.quantity) or 1) or 1
        if buyout and buyout > 0 and not info.containsOwnerItem then
            -- En Forever buyoutAmount ya es por unidad: la ficha de Blizzard muestra un anuncio
            -- de 35 unidades a 2s 49c con el mismo valor (comprobado en el juego).
            list[#list + 1] = buyout
            list[#list + 1] = qty
            local auctionID = tonumber(info.auctionID)
            if auctionID and (not cheapest or buyout < cheapest.price) then
                -- amount es el valor tal cual: la ficha de Blizzard pasa ese mismo a PlaceBid.
                cheapest = { auctionID = auctionID, amount = info.buyoutAmount, price = buyout, qty = qty, t = now() }
            end
        end
    end
    return list, cheapest
end

-- Mínimo y siguiente precio de otros vendedores (sin anuncios propios). En equipo, un anuncio
-- de varias unidades se compra entero: su precio es también el siguiente.
local function market(listings, commodity)
    local others = {}
    for _, listing in ipairs(listings) do
        if addon.Sell.otherMin({ listing }) then others[#others + 1] = listing end
    end
    table.sort(others, function(a, b) return a.price < b.price end)
    local first = others[1]
    if not first then return nil end
    if not commodity then
        if (tonumber(first.qty) or 1) > 1 then return first.price, first.price end
        return first.price, others[2] and others[2].price
    end
    for _, listing in ipairs(others) do
        if listing.price > first.price then return first.price, listing.price end
    end
    return first.price
end
Scanner.otherMarket = market

-- Resultado en vivo para Mis subastas: mínimo, siguiente y, en equipo, por variante (sufijo).
local function liveResult(itemID, isCommodity, itemKey)
    local listings, groups = {}, {}
    if isCommodity then
        local count = math.min(50, tonumber(api("C_AuctionHouse.GetNumCommoditySearchResults", itemID) or 0) or 0)
        for i = 1, count do
            local info = api("C_AuctionHouse.GetCommoditySearchResultInfo", itemID, i)
            if type(info) == "table" and tonumber(info.unitPrice) then
                listings[#listings + 1] = { price = tonumber(info.unitPrice), qty = info.quantity, own = info.numOwnerItems }
            end
        end
    else
        local count = math.min(50, tonumber(api("C_AuctionHouse.GetNumItemSearchResults", itemKey) or 0) or 0)
        for i = 1, count do
            local info = api("C_AuctionHouse.GetItemSearchResultInfo", itemKey, i)
            if type(info) == "table" and tonumber(info.buyoutAmount) then
                local listing = { price = tonumber(info.buyoutAmount), qty = info.quantity, own = info.containsOwnerItem }
                listings[#listings + 1] = listing
                local variant = info.itemLink and addon.ItemKey.fromLink(info.itemLink, true)
                if type(variant) == "string" and string.find(variant, ":", 1, true) then
                    groups[variant] = groups[variant] or {}
                    groups[variant][#groups[variant] + 1] = listing
                end
            end
        end
    end
    local min, nextPrice = market(listings, isCommodity)
    if not min then return { t = now(), gone = true } end
    local variants
    for variant, group in pairs(groups) do
        local vmin, vnext = market(group, false)
        if vmin then
            variants = variants or {}
            variants[variant] = { min = vmin, next = vnext }
        end
    end
    return { t = now(), min = min, next = nextPrice, variants = variants }
end

-- Último resultado en vivo de un objeto si tiene menos de maxAge segundos (60 por defecto).
function Scanner.liveFor(itemID, at, maxAge)
    local result = Scanner.live[tonumber(itemID)]
    at = tonumber(at) or now()
    if result and at - (tonumber(result.t) or 0) <= (tonumber(maxAge) or 60) then return result end
end

local function sameKey(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    return a.itemID == b.itemID and (a.itemLevel or 0) == (b.itemLevel or 0)
        and (a.itemSuffix or 0) == (b.itemSuffix or 0)
end

local function receive(itemID, isCommodity, itemKey)
    itemID = tonumber(itemID)
    if not itemID then return end
    local house = Scanner.house()
    -- Respuestas tardías: vale cualquier objeto consultado en el último minuto.
    local ours = Scanner.pending == itemID
    local asked = ours or now() - (Scanner.askedAt[itemID] or 0) <= 60
    if not asked then
        for _, value in ipairs(Scanner.wanted) do if value == itemID then asked = true; break end end
    end
    -- También sirven las búsquedas del propio jugador sobre objetos que seguimos.
    if not asked and not house.byItem[itemID] and not (addon.Shopping and addon.Shopping.get(itemID)) then return end
    local wasKnown = addon.Vendor.commodity[itemID] ~= nil
    addon.Vendor.setCommodity(itemID, isCommodity)
    if not wasKnown then addon.Events:send("GOLDPILOT_ITEM_KIND", itemID) end
    local list, cheapest
    if isCommodity then list = readCommodities(itemID) else list, cheapest = readItems(itemKey) end
    Scanner.auctions[itemID] = cheapest
    Scanner.live[itemID] = liveResult(itemID, isCommodity, itemKey)
    if #list > 0 then
        house.byItem[itemID] = list
        Scanner.origin[itemID] = "live"
    elseif isCommodity or sameKey(itemKey, addon.Vendor.keys[itemID]) then
        -- Sin anuncios con la clave real (la que da la subasta): se ha vendido.
        house.byItem[itemID] = nil
    elseif ours then
        -- Equipo sin resultados con una clave construida a mano: puede haber variantes (sufijo)
        -- que esa clave no cubre; se conserva y se busca por nombre la clave real.
        addon.Timer.after(0.5, function() Scanner:findKey(itemID) end, OWNER .. "-find")
    end
    Scanner.fresh[itemID] = now()
    if Scanner.pending == itemID then Scanner.pending = nil end
    unwant(itemID)
    addon.Events:send("GOLDPILOT_LIVE_PRICE", itemID)
    later(0.3)
end

-- Resumen de la subasta para la vigilancia continua (State/Sweep.lua).
function Scanner:browse(query)
    if not self.isOpen then return false end
    return addon.Compat.call("C_AuctionHouse.SendBrowseQuery", query) and true or false
end

function Scanner:browseMore()
    if not self.isOpen then return false end
    return addon.Compat.call("C_AuctionHouse.RequestMoreBrowseResults") and true or false
end

-- Clave real de un equipo con variantes: búsqueda por nombre en el resumen de la subasta,
-- que trae una clave por variante con su mínimo. Se queda la más barata y se vuelve a buscar.
local FIND_AGAIN = 5 * 60
local findTried, findToken = {}, 0

local function finishFind(key)
    local itemID = Scanner.finding
    Scanner.finding = nil
    findToken = findToken + 1
    addon.Timer.cancelAll(OWNER .. "-find")
    if itemID and key then
        addon.Vendor.setKey(itemID, key)
        Scanner:urgent(itemID)
    else
        later(0.3)
    end
    if addon.Sweep then addon.Sweep:start() end
end

function Scanner:findKey(itemID)
    itemID = tonumber(itemID)
    if not itemID or self.finding or not self.isOpen then return false end
    if now() - (findTried[itemID] or 0) < FIND_AGAIN then return false end
    local info = addon.Vendor.info[itemID]
    local name = info and info.name
    if type(name) ~= "string" or name == "" then return false end
    local throttleOK, ready = addon.Compat.call("C_AuctionHouse.IsThrottledMessageSystemReady")
    if self.pending or blizzardBusy() or (throttleOK and ready == false) then
        addon.Timer.after(1, function() Scanner:findKey(itemID) end, OWNER .. "-find")
        return false
    end
    findTried[itemID] = now()
    -- La vigilancia usa el mismo resumen: se para mientras tanto y sigue al terminar.
    if addon.Sweep then addon.Sweep:stop() end
    local query = { searchString = name, sorts = { { sortOrder = PRICE_ORDER, reverseSort = false } },
        filters = {}, itemClassFilters = {} }
    self.finding = itemID
    if not self:browse(query) then finishFind(nil); return false end
    local mine = findToken
    addon.Timer.after(8, function() if mine == findToken and Scanner.finding then finishFind(nil) end end, OWNER .. "-find")
    return true
end

local function onFindResults()
    local itemID = Scanner.finding
    if not itemID then return end
    local results = api("C_AuctionHouse.GetBrowseResults")
    if type(results) ~= "table" then return end
    local best, bestPrice
    for _, info in ipairs(results) do
        local key = type(info) == "table" and info.itemKey
        local price = key and tonumber(info.minPrice)
        if key and tonumber(key.itemID) == itemID and price and price > 0 and (not bestPrice or price < bestPrice) then
            best, bestPrice = key, price
        end
    end
    finishFind(best)
end

-- Descuenta unidades compradas, las más baratas primero, sin esperar a la siguiente consulta.
function Scanner.consume(itemID, quantity)
    local list = Scanner.house().byItem[itemID]
    if not list then return end
    local pairs_ = {}
    for i = 1, #list - 1, 2 do pairs_[#pairs_ + 1] = { list[i], list[i + 1] } end
    table.sort(pairs_, function(a, b) return a[1] < b[1] end)
    local left = quantity
    local rebuilt = {}
    for _, entry in ipairs(pairs_) do
        local take = math.min(left, entry[2])
        left = left - take
        if entry[2] - take > 0 then
            rebuilt[#rebuilt + 1] = entry[1]
            rebuilt[#rebuilt + 1] = entry[2] - take
        end
    end
    Scanner.house().byItem[itemID] = #rebuilt > 0 and rebuilt or nil
end

addon.Modules:register("scanner", {
    requires = { "C_AuctionHouse.SendSearchQuery" },
    onEnable = function()
        addon.Events:subscribe("scanner", "AUCTION_HOUSE_SHOW", function()
            Scanner.isOpen = true
            addon.AuctionHouse.enter()
            local started, reason = Scanner:start(false)
            if not started and reason == "cooldown" then scheduleRetry() end
            addon.Events:send("GOLDPILOT_AH_OPENED")
        end)
        addon.Events:subscribe("scanner", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", onFindResults)
        addon.Events:subscribe("scanner", "AUCTION_HOUSE_CLOSED", function()
            Scanner.isOpen = false
            Scanner.pending = nil
            Scanner.finding = nil
            findToken = findToken + 1
            addon.Timer.cancelAll(OWNER .. "-find")
            Scanner:stopLive()
            Scanner.live = {}
            liveToken = liveToken + 1
            addon.Timer.cancelAll(OWNER .. "-pump")
            addon.Timer.cancelAll(OWNER .. "-watch")
            addon.Timer.cancelAll(OWNER .. "-retry")
            addon.Events:send("GOLDPILOT_AH_CLOSED")
        end)
        addon.Events:subscribe("scanner", "REPLICATE_ITEM_LIST_UPDATE", onReplicate)
        addon.Events:subscribe("scanner", "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function() Scanner:pump() end)
        addon.Events:subscribe("scanner", "COMMODITY_SEARCH_RESULTS_UPDATED", function(itemID) receive(itemID, true, nil) end)
        addon.Events:subscribe("scanner", "ITEM_SEARCH_RESULTS_UPDATED", function(itemKey)
            if type(itemKey) == "table" then receive(itemKey.itemID, false, itemKey)
            elseif tonumber(itemKey) then receive(itemKey, false, addon.Vendor.itemKey(itemKey)) end
        end)
    end,
})

return Scanner
