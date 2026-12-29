local _, addon = ...

-- Precios observados a partir del escaneo completo. No lanza nada: el Scanner le pasa cada
-- anuncio que lee (así se lee una sola vez) y aquí se agrupan por clave (el equipo por variante,
-- con el enlace del anuncio), se aprenden los nombres del libro y se guardan en Prices.
local ScanPrices = {}
addon.ScanPrices = ScanPrices

local SLICE_MS, SLICE_ITEMS = 10, 200
-- El cliente carga los objetos poco a poco: se insiste mientras sigan llegando enlaces.
local MAX_ROUNDS, MAX_STALLED, ROUND_DELAY = 15, 3, 2
local PET_CAGE = 82800 -- todas las mascotas comparten este identificador: un precio medio no significa nada
local ticket = 0
local state

local function now()
    local ok, value = addon.Compat.call("time")
    return ok and tonumber(value) or 0
end

-- Sin reloj de alta resolución (pruebas) se procesa un número fijo de elementos por trozo.
local function clock()
    if debugprofilestop then return debugprofilestop() end
end

-- Ejecuta step(i) para i = 1..total repartido en fotogramas y llama a done() al terminar.
local function sliced(total, step, done, mine, sync)
    local index = 1
    local function run()
        if mine ~= ticket then return end
        local started = not sync and clock() or nil
        local limit = index + SLICE_ITEMS - 1
        while index <= total do
            step(index)
            index = index + 1
            -- En síncrono se completa todo sin dejar trabajo para el siguiente fotograma.
            if not sync then
                if started then
                    if clock() - started > SLICE_MS then break end
                elseif index > limit then break end
            end
        end
        if index <= total then addon.Compat.call("C_Timer.After", 0, run) else done() end
    end
    run()
end

local function linkKey(position)
    local getLink = C_AuctionHouse and C_AuctionHouse.GetReplicateItemLink
    if type(getLink) ~= "function" then return nil end
    local ok, link = pcall(getLink, position - 1)
    return ok and addon.ItemKey.fromLink(link, true) or nil
end

local function add(itemID, key, price, quantity)
    local entries = state.listings[key]
    if not entries then
        entries = {}
        state.listings[key], state.order[#state.order + 1] = entries, key
    end
    entries[#entries + 1] = { price = price / quantity, qty = quantity }
    state.seen[itemID] = true
end

function ScanPrices:onStart(count, house)
    -- Un escaneo nuevo deja sin efecto los reintentos del anterior: lo pendiente se guarda ya.
    if state and state.flush then
        local previous = state
        state = nil
        previous.flush(true)
    end
    addon.Prices.refreshInterest(GoldPilotDB or {})
    ticket = ticket + 1
    state = { count = count, house = house or addon.AuctionHouse.houseKey(), listings = {}, order = {}, seen = {}, pending = {}, requested = {},
        registered = {}, held = {}, wanted = addon.Ledger.unknownNames(GoldPilotDB or {}) }
end

-- position empieza en 1 (el índice de GetReplicateItemInfo es position - 1).
function ScanPrices:onAd(position, name, quantity, buyout, itemID)
    if not state then return end
    if name and state.wanted[name] then
        addon.Ledger.learn(GoldPilotDB, name, itemID)
        state.wanted[name] = nil
    end
    if not (itemID ~= PET_CAGE and quantity and quantity > 0 and buyout and buyout > 0) then return end
    if addon.ItemKey.isGear(itemID) then
        local key = linkKey(position)
        if key then add(itemID, key, buyout, quantity)
        else
            state.pending[#state.pending + 1] = { position = position, itemID = itemID, price = buyout, qty = quantity }
            if not state.requested[itemID] then
                state.requested[itemID] = true
                addon.Compat.call("C_Item.RequestLoadItemDataByID", itemID)
            end
        end
    else
        add(itemID, itemID, buyout, quantity)
    end
end

local function saveStats(current, phase)
    local items, keys = 0, 0
    for _ in pairs(current.seen) do items = items + 1 end
    for _ in pairs(current.registered) do keys = keys + 1 end
    if current ~= state then return items, keys end
    GoldPilotDB = GoldPilotDB or {}
    local previous = GoldPilotDB.scan or {}
    -- t es la hora de la petición (la pone el Scanner) y no se toca: de ella depende el límite de 15 min.
    previous.t = previous.t or now()
    previous.items, previous.keys, previous.ads, previous.noLink = items, keys, current.count, #current.pending
    previous[phase] = now() - previous.t
    previous.byHouse = previous.byHouse or {}
    previous.byHouse[current.house] = { t = previous.t, items = items, keys = keys }
    GoldPilotDB.scan = previous
    return items, keys
end

-- Las variantes de un objeto con anuncios aún sin enlace se registran al final, completas.
local function record(current, position, late)
    local key = current.order[position]
    if not current.listings[key] or (not late and current.held[addon.ItemKey.itemID(key)]) then return end
    if addon.AuctionHouse:recordListings(key, current.listings[key], current.house) then current.registered[key] = true end
    current.listings[key] = nil
end

function ScanPrices:onDone(complete)
    local current = state
    if not current then return end
    local mine = ticket
    for _, ad in ipairs(current.pending) do current.held[ad.itemID], current.seen[ad.itemID] = true, true end

    local flushed = false
    local function flush(sync)
        if flushed then return end
        flushed, current.flush = true, nil
        local own = ticket
        sliced(#current.order, function(position) record(current, position, true) end,
            function() saveStats(current, "late") end, own, sync)
    end

    local function retry(round, stalled)
        if flushed or mine ~= ticket then return end
        local unresolved, before, asked = {}, #current.pending, {}
        sliced(#current.pending, function(index)
            local ad = current.pending[index]
            local key = linkKey(ad.position)
            if key then
                -- add usa el estado activo: se apunta al de este escaneo mientras dura el reintento.
                local saved = state
                state = current
                add(ad.itemID, key, ad.price, ad.qty)
                state = saved
            else
                unresolved[#unresolved + 1] = ad
                if not asked[ad.itemID] then
                    asked[ad.itemID] = true
                    addon.Compat.call("C_Item.RequestLoadItemDataByID", ad.itemID)
                end
            end
        end, function()
            if flushed then return end
            current.pending = unresolved
            stalled = #current.pending < before and 0 or stalled + 1
            if #current.pending == 0 or round >= MAX_ROUNDS or stalled >= MAX_STALLED then
                if #current.pending > 0 and addon.AuctionHouse:isOpen() then
                    local queued = {}
                    for _, ad in ipairs(current.pending) do
                        if not queued[ad.itemID] then
                            queued[ad.itemID] = true
                            addon.AuctionHouse:enqueue(ad.itemID, false)
                        end
                    end
                end
                flush()
            else addon.Compat.call("C_Timer.After", ROUND_DELAY, function() retry(round + 1, stalled) end) end
        end, mine)
    end

    sliced(#current.order, function(position) record(current, position, false) end, function()
        if complete then addon.AuctionHouse:resolveQueue(current.seen) end
        local items, keys = saveStats(current, "main")
        addon.Log:info(string.format(addon.L.SCAN_PRICES, items, keys))
        addon.Events:send("GOLDPILOT_PRICES_RECORDED")
        if #current.pending == 0 then return end
        -- Los enlaces que faltan se reintentan en segundo plano; cerrar la subasta guarda lo que haya.
        current.flush = flush
        addon.Compat.call("C_Timer.After", ROUND_DELAY, function() retry(1, 0) end)
    end, mine)
end

addon.Modules:register("scan-prices", {
    onEnable = function()
        if addon.Scanner then addon.Scanner:addConsumer(ScanPrices) end
        addon.Events:subscribe("scan-prices", "AUCTION_HOUSE_CLOSED", function()
            if state and state.flush then state.flush() end
        end)
    end,
})

return ScanPrices
