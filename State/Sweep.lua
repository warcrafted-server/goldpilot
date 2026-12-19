local _, addon = ...

-- Vigilancia continua entre escaneos completos: recorre en bucle el resumen de la subasta
-- (Scanner:browse + Scanner:browseMore, como el escaneo resumido de Auctionator), ordenado
-- por precio. Cada resultado trae el precio mínimo de un objeto, y manda: si baja del precio
-- de vendedor se pide su detalle al momento; si sube, la ganga se corrige o se va; y al
-- cerrar la ronda, las gangas que no han aparecido (vendidas) se retiran.
--
-- Solo con una pestaña de GoldPilot a la vista: el resumen es la misma lista que usa la
-- pestaña Comprar de Blizzard, y fuera de la pestaña se la pisaríamos al jugador.
local Sweep = { running = false, round = 0, seen = 0, checked = 0, rate = 0, fullChecked = 0 }
addon.Sweep = Sweep

local GAP = 1          -- segundos entre rondas
local STALL = 15       -- sin respuesta: se reinicia la ronda
local FULL_EVERY = 5   -- cada tantas rondas, una entera sin cortar por precio
local LOAD_PER_PAGE = 50
local PET_CAGE = 82800
local OWNER = "sweep"

local checkedMin = {}  -- itemID -> mínimo del resumen ya comprobado con una búsqueda
local seenRound = {}   -- itemID visto en la ronda (la primera vez es su variante más barata)
local maxSeenVendor = 0    -- precio de vendedor más alto conocido: por encima no puede haber gangas
local lastPrice = 0

local function cutoff()
    return math.max(maxSeenVendor, addon.Shopping and addon.Shopping.highest() or 0)
end
local roundStarted = 0
local waitingThrottle = false
-- Objetos distintos vistos en la última ronda entera fiable. Una ronda que ve muchos menos no
-- es una subasta que se ha vaciado: es una respuesta que no era el resumen (p. ej. la búsqueda
-- por nombre de Scanner:findKey), y no debe borrar gangas.
local ANOMALY_MIN, ANOMALY_RATIO = 40, 0.3

local function now() return time() end

local PRICE_ORDER = Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price or 0
local QUERY = {
    searchString = "",
    sorts = { { sortOrder = PRICE_ORDER, reverseSort = false } },
    filters = {},
    itemClassFilters = {},
}

local function allowed()
    local scanner = addon.Scanner
    local tabs = addon.Tabs
    return addon.Settings.get("sniper") ~= false and addon.Settings.get("continuous") ~= false
        and scanner.isOpen and not scanner:scanDue() and tabs and tabs.anyShown()
end

local function throttleReady()
    local ok, ready = addon.Compat.call("C_AuctionHouse.IsThrottledMessageSystemReady")
    return not ok or ready ~= false
end

local function schedule(delay, fn)
    addon.Timer.cancelAll(OWNER)
    addon.Timer.after(delay, fn, OWNER)
end

local function setListings(itemID, list)
    addon.Scanner.house().byItem[itemID] = list
    addon.Deals.evaluate(itemID)
end

-- Un resultado del resumen: { itemKey, minPrice, totalQuantity, containsOwnerItem }.
local function inspect(info, budget)
    local key = type(info) == "table" and info.itemKey
    local itemID = key and tonumber(key.itemID)
    local minPrice = tonumber(info and info.minPrice)
    if not itemID or not minPrice or minPrice <= 0 or itemID == PET_CAGE then return budget end
    if (tonumber(key.battlePetSpeciesID) or 0) > 0 then return budget end
    lastPrice = minPrice
    if seenRound[itemID] then return budget end
    seenRound[itemID] = true
    Sweep.checked = Sweep.checked + 1
    Sweep.rate = math.floor(Sweep.checked / math.max(1, now() - roundStarted))
    addon.Vendor.setKey(itemID, key)
    local vendor = addon.Vendor.peek(itemID)
    local wanted = addon.Shopping and addon.Shopping.limit(itemID)
    if vendor == nil and not wanted then
        if budget > 0 and addon.Vendor.request(itemID) then budget = budget - 1 end
        return budget
    end
    if vendor and vendor > maxSeenVendor then maxSeenVendor = vendor end
    -- Precio por unidad más alto que interesa: bajo el vendedor (ganga) o hasta el máximo
    -- de la lista de la compra.
    local limit = math.max(vendor and vendor - 1 or 0, wanted or 0)
    local record = addon.Deals.items[itemID] or (addon.Shopping and addon.Shopping.items[itemID])
    if minPrice <= limit then
        if not record then
            -- El mínimo del resumen puede ser una puja de salida (subasta sin compra inmediata):
            -- no se lista nada hasta que la búsqueda confirme un precio de compra. Si ya se
            -- comprobó con este mismo mínimo y no era ganga, no se repite la consulta.
            if checkedMin[itemID] ~= minPrice then
                checkedMin[itemID] = minPrice
                addon.Scanner:urgent(itemID)
            end
        elseif record.min ~= minPrice then
            if record.min < minPrice then
                -- Lo más barato que teníamos ya no existe: fuera lo que esté por debajo del mínimo real.
                local list, kept = addon.Scanner.house().byItem[itemID] or {}, {}
                for i = 1, #list - 1, 2 do
                    if list[i] >= minPrice then kept[#kept + 1] = list[i]; kept[#kept + 1] = list[i + 1] end
                end
                -- Si no queda nada, fuera: el mínimo del resumen puede ser una puja, no un precio de compra.
                setListings(itemID, #kept > 0 and kept or nil)
            end
            addon.Scanner:urgent(itemID)
        end
    elseif record then
        -- El mínimo ya no está bajo el límite: la ganga u oferta se ha ido.
        setListings(itemID, nil)
    end
    return budget
end

local start, yieldToScan

-- Ronda terminada (entera, o cortada porque los precios ya superan cualquier vendedor):
-- las gangas que no han salido en el resumen ya no están en la subasta. Si la ronda se cortó
-- por precio, lo que tenía un mínimo mayor aún no se ha podido ver y se queda.
local function finishRound(priceCut)
    Sweep.running = false
    Sweep.lastRound = now()
    local elapsed = math.max(1, now() - roundStarted)
    Sweep.rate = math.floor(Sweep.checked / elapsed)
    if not priceCut then
        if Sweep.fullChecked >= ANOMALY_MIN and Sweep.checked < Sweep.fullChecked * ANOMALY_RATIO then
            Sweep.anomalies = (Sweep.anomalies or 0) + 1
            schedule(GAP, start)
            return
        end
        Sweep.fullChecked = Sweep.checked
    end
    local gone = {}
    for itemID, record in pairs(addon.Deals.items) do
        if not seenRound[itemID] and (not priceCut or (record.min and record.min <= lastPrice)) then
            gone[#gone + 1] = itemID
        end
    end
    if addon.Shopping then
        for itemID, record in pairs(addon.Shopping.items) do
            if not seenRound[itemID] and not addon.Deals.items[itemID]
                and (not priceCut or (record.min and record.min <= lastPrice)) then
                gone[#gone + 1] = itemID
            end
        end
    end
    for _, itemID in ipairs(gone) do setListings(itemID, nil) end
    schedule(GAP, start)
end

local function readNew()
    local ok, results = addon.Compat.call("C_AuctionHouse.GetBrowseResults")
    if not ok or type(results) ~= "table" then return end
    local budget = LOAD_PER_PAGE
    for i = Sweep.seen + 1, #results do budget = inspect(results[i], budget) end
    Sweep.seen = math.max(Sweep.seen, #results)
end

local function step()
    if not Sweep.running then return end
    if addon.Scanner:scanDue() then Sweep.running = false; yieldToScan(); return end
    if not allowed() then Sweep:stop(); return end
    local ok, full = addon.Compat.call("C_AuctionHouse.HasFullBrowseResults")
    full = ok and full and true or false
    local limit = cutoff()
    local cut = not Sweep.wholeRound and limit > 0 and lastPrice > limit
    if full or cut then finishRound(cut and not full); return end
    -- Primero las consultas de detalle (precio exacto de una ganga); después la página siguiente.
    local scanner = addon.Scanner
    if scanner.pending or #scanner.urgentList > 0 or not throttleReady() then
        waitingThrottle = true
        schedule(0.5, step)
        return
    end
    waitingThrottle = false
    -- Si el cliente no acepta la página siguiente, se reintenta el paso en vez de esperar al STALL.
    if not scanner:browseMore() then
        schedule(0.5, step)
        return
    end
    schedule(STALL, function() if Sweep.running then Sweep.running = false; start() end end)
end

-- Toca el escaneo completo: se lanza (si nadie lo ha hecho) y se vuelve a mirar en 2 s.
yieldToScan = function()
    addon.Scanner:start(false)
    schedule(2, start)
end

start = function()
    if Sweep.running then return end
    if addon.Scanner:scanDue() then yieldToScan(); return end
    if not allowed() then return end
    if addon.Scanner.pending or addon.Scanner.finding or not throttleReady() then schedule(0.5, start); return end
    Sweep.round = Sweep.round + 1
    Sweep.running, Sweep.seen, Sweep.checked = true, 0, 0
    Sweep.wholeRound = Sweep.round % FULL_EVERY == 1
    seenRound, lastPrice, roundStarted = {}, 0, now()
    -- La ronda se corta por precio: nunca por debajo del vendedor de una ganga ya conocida
    -- (puede venir de un escaneo o búsqueda, sin que la vigilancia la haya visto) ni del
    -- máximo de la lista de la compra.
    for _, record in pairs(addon.Deals.items) do
        local vendor = tonumber(record.vendor)
        if vendor and vendor > maxSeenVendor then maxSeenVendor = vendor end
    end
    local sent = addon.Scanner:browse(QUERY)
    if not sent then
        Sweep.running = false
        schedule(STALL, start)
        return
    end
    schedule(STALL, function() if Sweep.running then Sweep.running = false; start() end end)
end

local function onResults()
    if not Sweep.running or addon.Scanner.finding then return end
    readNew()
    schedule(0, step) -- la página siguiente en cuanto el servidor lo permita
end

function Sweep:start()
    if not self.running then start() end
end

function Sweep:stop()
    self.running = false
    waitingThrottle = false
    addon.Timer.cancelAll(OWNER)
end

-- Para la barra: la vigilancia está en marcha (aunque sea entre rondas).
function Sweep:watching()
    return allowed() and self.round > 0
end

addon.Modules:register("sweep", {
    requires = { "C_AuctionHouse.SendBrowseQuery" },
    onEnable = function()
        addon.Events:subscribe("sweep", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", onResults)
        addon.Events:subscribe("sweep", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", onResults)
        addon.Events:subscribe("sweep", "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function()
            if Sweep.running and waitingThrottle then schedule(0, step) end
        end)
        addon.Events:subscribe("sweep", "AUCTION_HOUSE_BROWSE_FAILURE", function()
            if Sweep.running then Sweep.running = false; schedule(STALL, start) end
        end)
        addon.Events:subscribe("sweep", "GOLDPILOT_AH_CLOSED", function()
            Sweep:stop(); checkedMin = {}; Sweep.fullChecked = 0; maxSeenVendor = 0
        end)
        addon.Events:subscribe("sweep", "GOLDPILOT_SCAN_DONE", function() Sweep:start() end)
        addon.Events:subscribe("sweep", "GOLDPILOT_SCAN_STARTED", function() Sweep:start() end)
        addon.Events:subscribe("sweep", "GOLDPILOT_SETTING_CHANGED", function(key)
            if key == "continuous" or key == "sniper" then
                if allowed() then Sweep:start() else Sweep:stop() end
            end
        end)
    end,
})

return Sweep
