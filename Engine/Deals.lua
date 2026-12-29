local _, addon = ...

-- Gangas de arbitraje de vendedor, calculadas de forma incremental: cada objeto se
-- evalúa cuando cambian sus datos (escaneo, carga del objeto, consulta en vivo, compra),
-- nunca recorriendo todo el mercado en cada refresco de pantalla.
local Deals = {
    MIN_PROFIT = 50,  -- cobres: umbral si el ajuste minProfit falta
    MAX_BUY = 200,    -- unidades por clic
    items = {},       -- [itemID] = registro (solo objetos con alguna unidad bajo vendedor)
    version = 0,      -- sube con cada cambio en items
    vendorVersion = 0, -- sube al probar un objeto con el vendedor
    analyzing = nil,  -- { done, total } durante la evaluación tras un escaneo
    state = {},       -- [itemID] = por qué está o no en items (ver Deals.funnel)
    stateMin = {},    -- [itemID] = precio mínimo visto al evaluarlo
}
addon.Deals = Deals

local SLICE_MS = 5
local LOAD_BATCH, LOAD_EVERY = 50, 0.5
local MAX_SAVED = 60 -- pares precio/unidades guardados por objeto
local OWNER = "deals"
local rebuildToken = 0

local function changed(itemID, isNew)
    Deals.version = Deals.version + 1
    addon.Events:send("GOLDPILOT_DEALS_CHANGED", itemID, isNew)
end

local function saved(key)
    if not GoldPilotDB then return nil end
    GoldPilotDB.deals = GoldPilotDB.deals or {}
    GoldPilotDB.deals[key] = GoldPilotDB.deals[key] or { t = 0, items = {} }
    return GoldPilotDB.deals[key]
end

-- ¿El juego ha aceptado ya una venta de este objeto al mercader? Hasta la primera, la
-- compra se limita al tope de objetos sin probar.
function Deals.tested(itemID)
    return type(GoldPilotDB) == "table" and type(GoldPilotDB.vendorOK) == "table"
        and GoldPilotDB.vendorOK[itemID] == true
end

function Deals.markVendorOK(itemID)
    itemID = tonumber(itemID)
    if not itemID then return false end
    GoldPilotDB = GoldPilotDB or {}
    if type(GoldPilotDB.vendorOK) ~= "table" then GoldPilotDB.vendorOK = {} end
    if GoldPilotDB.vendorOK[itemID] then return false end
    GoldPilotDB.vendorOK[itemID] = true
    Deals.vendorVersion = Deals.vendorVersion + 1
    changed(itemID, false)
    return true
end

-- Mínimo de una lista plana { precio, unidades, ... }.
function Deals.minPrice(list)
    local min
    for i = 1, #list - 1, 2 do
        local price = list[i]
        if price and (not min or price < min) then min = price end
    end
    return min
end

-- Analiza los anuncios de un objeto frente a lo que paga el vendedor.
-- Devuelve nil si nada está por debajo; si no, las unidades bajo vendedor ordenadas por precio.
function Deals.analyze(list, vendor)
    if type(list) ~= "table" or not vendor or vendor <= 0 then return nil end
    local below = {}
    for i = 1, #list - 1, 2 do
        local price, qty = tonumber(list[i]), tonumber(list[i + 1])
        if price and qty and price > 0 and qty > 0 and price < vendor then
            below[#below + 1] = { price, qty }
        end
    end
    if #below == 0 then return nil end
    table.sort(below, function(a, b) return a[1] < b[1] end)
    local flat, qty, profit, cost = {}, 0, 0, 0
    for _, entry in ipairs(below) do
        flat[#flat + 1] = entry[1]
        flat[#flat + 1] = entry[2]
        qty = qty + entry[2]
        profit = profit + (vendor - entry[1]) * entry[2]
        cost = cost + entry[1] * entry[2]
    end
    return {
        below = flat, min = flat[1], vendor = vendor,
        belowQty = qty, belowProfit = profit, belowCost = cost,
        perUnit = vendor - flat[1], percent = math.floor((1 - flat[1] / vendor) * 100 + 0.5),
    }
end

-- Lo que compraría un clic: las unidades más baratas, hasta maxQty y hasta el oro disponible
-- (money nil = sin límite). Para equipo (no commodity), el anuncio más barato entero.
-- maxPrice (opcional): solo unidades a ese precio o menos (margen mínimo por unidad).
function Deals.buyable(record, maxQty, money, isCommodity, maxPrice)
    local below, vendor = record.below, record.vendor
    if isCommodity == false then
        -- Equipo: la ficha de Blizzard compra el anuncio entero (todas sus unidades).
        local price, units = below[1], below[2]
        if (money and price * units > money) or (maxPrice and price > maxPrice) then return 0, 0, 0 end
        return units, price * units, (vendor - price) * units
    end
    local qty, cost = 0, 0
    for i = 1, #below - 1, 2 do
        local price, units = below[i], below[i + 1]
        if maxPrice and price > maxPrice then break end -- ordenadas de menor a mayor
        local take = math.min(units, maxQty - qty)
        if money then take = math.min(take, math.floor((money - cost) / price)) end
        if take <= 0 then break end
        qty = qty + take
        cost = cost + take * price
        if qty >= maxQty then break end
    end
    return qty, cost, qty * vendor - cost
end

-- Evalúa un objeto con sus datos actuales. Los objetos sin ganga salen del mercado en
-- memoria (su precio de vendedor no cambia), así el escaneo no ocupa memoria de más.
function Deals.evaluate(itemID, key)
    key = key or addon.Scanner.houseKey()
    local house = addon.Scanner.house(key)
    local list = house.byItem[itemID]
    local store = saved(key)
    local previous = Deals.items[itemID]
    local shopping = addon.Shopping
    if shopping and key == addon.Scanner.houseKey() then shopping.evaluate(itemID) end
    if not list then
        Deals.state[itemID], Deals.stateMin[itemID] = nil, nil
        if previous then
            Deals.items[itemID] = nil
            if store then store.items[itemID] = nil end
            changed(itemID, false)
        end
        return nil
    end
    local vendor = addon.Vendor.peek(itemID)
    Deals.stateMin[itemID] = Deals.minPrice(list)
    if vendor == nil then Deals.state[itemID] = "nodata"; return nil end
    local result = Deals.analyze(list, vendor)
    if not result then
        if vendor > 0 then Deals.state[itemID] = "notdeal"
        elseif addon.Vendor.unsellable(itemID) then Deals.state[itemID] = "blacklist"
        else Deals.state[itemID] = "novendor" end
        -- Lo que sigue la lista de la compra o gastan tus recetas se queda en memoria aunque no sea ganga.
        if not (shopping and shopping.wants(itemID))
            and not (addon.Crafting and addon.Crafting.usesReagent(itemID)) then house.byItem[itemID] = nil end
        if previous then
            Deals.items[itemID] = nil
            if store then store.items[itemID] = nil end
            changed(itemID, false)
        end
        return nil
    end
    result.itemID = itemID
    Deals.state[itemID] = "deal"
    Deals.items[itemID] = result
    if store then
        local copy = {}
        for i = 1, math.min(#result.below, MAX_SAVED * 2) do copy[i] = result.below[i] end
        store.items[itemID] = copy
    end
    changed(itemID, previous == nil)
    return result
end

-- Tras un escaneo: primero lo que ya está en la caché del cliente (sin consultas) y,
-- de lo que falta, se piden los datos empezando por lo más barato, a ritmo suave.
function Deals.rebuild(key, only)
    rebuildToken = rebuildToken + 1
    local mine = rebuildToken
    addon.Timer.cancelAll(OWNER .. "-load")
    local house = addon.Scanner.house(key)
    if not only then
        Deals.items = {}
        Deals.state, Deals.stateMin = {}, {}
        local store = saved(key)
        if store then store.items, store.t = {}, house.t end
        changed(nil, false)
    end
    local ids = {}
    for itemID, list in pairs(only or house.byItem) do
        local min = Deals.minPrice(list)
        if min then ids[#ids + 1] = { itemID, min } end
    end
    table.sort(ids, function(a, b) return a[2] < b[2] end)
    local pending, index = {}, 1
    Deals.analyzing = { done = 0, total = #ids }

    local function load()
        if mine ~= rebuildToken then return end
        local sent = 0
        while #pending > 0 and sent < LOAD_BATCH do
            local itemID = table.remove(pending, 1)
            if house.byItem[itemID] and addon.Vendor.request(itemID) then sent = sent + 1 end
        end
        if #pending > 0 then addon.Timer.after(LOAD_EVERY, load, OWNER .. "-load") end
    end

    local function step()
        if mine ~= rebuildToken then return end
        local started = debugprofilestop and debugprofilestop() or nil
        while index <= #ids do
            local itemID = ids[index][1]
            index = index + 1
            if addon.Vendor.peek(itemID) ~= nil then
                Deals.evaluate(itemID, key)
            else
                pending[#pending + 1] = itemID
            end
            if started and debugprofilestop() - started > SLICE_MS then break end
        end
        Deals.analyzing.done = index - 1
        if index <= #ids then
            addon.Compat.call("C_Timer.After", 0, step)
        else
            Deals.analyzing = nil
            changed(nil, false)
            load()
        end
    end
    step()
end

-- Al iniciar sesión: las gangas guardadas vuelven al mercado en memoria, pendientes de
-- comprobar en vivo, para no esperar al siguiente escaneo (límite de 15 min).
function Deals.restore()
    local key = addon.Scanner.houseKey()
    local store = saved(key)
    if not store then return end
    local house = addon.Scanner.house(key)
    house.t = tonumber(store.t) or 0
    for itemID, list in pairs(store.items) do
        if type(list) == "table" and #list >= 2 then
            house.byItem[tonumber(itemID)] = list
            addon.Scanner.origin[tonumber(itemID)] = "saved"
        end
    end
    Deals.rebuild(key, house.byItem)
end

-- Lista filtrada y ordenada para la pantalla. Se rehace solo si algo cambió.
local cache = { version = -1 }

function Deals.list()
    local money
    if addon.Settings.get("affordable") ~= false then
        local ok, value = addon.Compat.call("GetMoney")
        money = ok and tonumber(value) or nil
    end
    local threshold = math.max(1, tonumber(addon.Settings.get("minProfit")) or Deals.MIN_PROFIT)
    local margin = math.max(0, tonumber(addon.Settings.get("minMargin")) or 0)
    local untestedCap = math.max(0, tonumber(addon.Settings.get("maxUntested")) or 0)
    if cache.version == Deals.version and cache.money == money and cache.threshold == threshold
        and cache.margin == margin and cache.untested == untestedCap
        and cache.vendorVersion == Deals.vendorVersion then
        return cache.list
    end
    local list = {}
    for itemID, record in pairs(Deals.items) do
        local isCommodity = addon.Vendor.isCommodity(itemID)
        local tested = Deals.tested(itemID)
        -- Precio por unidad más alto que deja el margen mínimo frente al vendedor.
        local maxPrice = math.floor(record.vendor * (100 - margin) / 100)
        -- Lo que nunca se ha vendido al mercader no arriesga más del tope acumulado:
        -- se descuenta lo que ya hay en stock comprado de ese objeto.
        local limit = money
        if not tested then
            local profit = addon.Profit
            local invested = profit and type(profit.stockCost) == "function" and profit.stockCost(itemID) or 0
            limit = math.max(0, untestedCap - invested)
            if money and money < limit then limit = money end
        end
        local qty, cost, profit = Deals.buyable(record, Deals.MAX_BUY, limit, isCommodity, maxPrice)
        if qty > 0 and profit >= threshold then
            local meta = addon.Vendor.meta(itemID)
            list[#list + 1] = {
                itemID = itemID, name = meta.name, icon = meta.icon, quality = meta.quality,
                isCommodity = isCommodity, vendor = record.vendor, min = record.min,
                buyQty = qty, buyCost = cost, buyProfit = profit, untested = not tested,
                belowQty = record.belowQty, belowProfit = record.belowProfit, belowCost = record.belowCost,
                percent = record.percent,
            }
        end
    end
    table.sort(list, function(a, b)
        if a.buyProfit ~= b.buyProfit then return a.buyProfit > b.buyProfit end
        return a.itemID < b.itemID
    end)
    cache = { version = Deals.version, money = money, threshold = threshold, margin = margin,
        untested = untestedCap, vendorVersion = Deals.vendorVersion, list = list }
    return list
end


-- Embudo de ofertas: de los objetos que el escaneo ha traído, cuántos acaban siendo ganga y por
-- qué se quedan fuera los demás. Para ver dónde se pierde dinero y qué ajuste mover.
-- Devuelve contadores y hasta SAMPLE ejemplos por motivo (itemID, precio mínimo, vendedor).
local SAMPLE = 15

local function bump(counts, samples, reason, itemID, min, vendor)
    counts[reason] = (counts[reason] or 0) + 1
    local list = samples[reason]
    if not list then list = {}; samples[reason] = list end
    if #list < SAMPLE then list[#list + 1] = { itemID = itemID, min = min, vendor = vendor } end
end

function Deals.funnel()
    local counts, samples = {}, {}
    local shown = {}
    for _, entry in ipairs(Deals.list()) do shown[entry.itemID] = true end
    local threshold = math.max(1, tonumber(addon.Settings.get("minProfit")) or Deals.MIN_PROFIT)
    local margin = math.max(0, tonumber(addon.Settings.get("minMargin")) or 0)
    local untestedCap = math.max(0, tonumber(addon.Settings.get("maxUntested")) or 0)
    for itemID, why in pairs(Deals.state) do
        local record = Deals.items[itemID]
        local reason = why
        if why == "deal" then
            if shown[itemID] then reason = "shown"
            else
                -- Es ganga pero no sale en la lista: se mira qué filtro la deja fuera.
                local maxPrice = math.floor(record.vendor * (100 - margin) / 100)
                local isCommodity = addon.Vendor.isCommodity(itemID)
                if record.min > maxPrice then reason = "margin"
                elseif not Deals.tested(itemID) and untestedCap <= (addon.Profit and addon.Profit.stockCost
                    and addon.Profit.stockCost(itemID) or 0) then reason = "untested"
                else
                    local qty, _, profit = Deals.buyable(record, Deals.MAX_BUY, nil, isCommodity, maxPrice)
                    if qty > 0 and profit < threshold then reason = "smallprofit"
                    else reason = "limits" end -- tope de sin probar parcial u oro disponible
                end
            end
        end
        local info = addon.Vendor.info[itemID]
        bump(counts, samples, reason, itemID, record and record.min or Deals.stateMin[itemID],
            record and record.vendor or info and info.sell)
    end
    local total = 0
    for _, n in pairs(counts) do total = total + n end
    return { total = total, counts = counts, samples = samples,
        settings = { minProfit = threshold, minMargin = margin, maxUntested = untestedCap } }
end

local function onItemData(itemID)
    itemID = tonumber(itemID)
    if itemID and addon.Scanner.house().byItem[itemID] then Deals.evaluate(itemID) end
end

addon.Modules:register("deals", {
    onEnable = function()
        addon.Events:subscribe("deals", "GET_ITEM_INFO_RECEIVED", onItemData)
        addon.Events:subscribe("deals", "ITEM_DATA_LOAD_RESULT", onItemData)
        addon.Events:subscribe("deals", "GOLDPILOT_LIVE_PRICE", function(itemID) Deals.evaluate(itemID) end)
        addon.Events:subscribe("deals", "GOLDPILOT_ITEM_KIND", function(itemID)
            if Deals.items[itemID] then changed(itemID, false) end
        end)
        addon.Events:subscribe("deals", "GOLDPILOT_PROFIT_CHANGED", function()
            -- El stock cambia el margen del tope sin probar: invalida la lista sin avisar
            -- a la pantalla, que ya se refresca por la compra o el cambio de ganancias.
            Deals.version = Deals.version + 1
        end)
        addon.Events:subscribe("deals", "GOLDPILOT_SCAN_DONE", function(ok, key, only)
            if ok then Deals.rebuild(key, only) end
        end)
        Deals.restore()
    end,
})

return Deals
