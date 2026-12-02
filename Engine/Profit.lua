local _, addon = ...

-- Registro de ganancias del arbitraje con el vendedor (Engine/Ledger.lua de AHBot, ampliado
-- a informe del negocio): cada ganga comprada con GoldPilot y cada unidad de esos objetos
-- vendida al mercader. Las compras de la lista de la compra no cuentan (son para uso propio).
-- Se guarda en GoldPilotDB.profit: el stock pendiente por personaje y los totales por día,
-- con el coste de lo vendido, las pérdidas y las compras fallidas.
local Profit = {
    visit = { sold = 0, profit = 0 }, -- ventas de la visita actual al mercader
}
addon.Profit = Profit

local KEEP_DAYS = 400 -- días de historial que se conservan
local DAY = 86400

local function now()
    local ok, value = addon.Compat.call("time")
    return ok and tonumber(value) or nil
end

local function formatDate(format, stamp)
    local ok, value = addon.Compat.call("date", format, stamp)
    if ok and type(value) == "string" then return value end
    if type(os) == "table" and type(os.date) == "function" then
        local good, result = pcall(os.date, format, stamp)
        if good and type(result) == "string" then return result end
    end
    return nil
end

-- Fecha "AAAA-MM-DD" de hoy o de hace offset días; nil si el cliente no da fecha.
local function dayKey(offset)
    local stamp = now()
    if not stamp then return nil end
    return formatDate("%Y-%m-%d", stamp - (tonumber(offset) or 0) * DAY)
end

local function data()
    if type(GoldPilotDB) ~= "table" then return nil end
    if type(GoldPilotDB.profit) ~= "table" then GoldPilotDB.profit = {} end
    local profit = GoldPilotDB.profit
    if type(profit.stock) ~= "table" then profit.stock = {} end
    if type(profit.days) ~= "table" then profit.days = {} end
    return profit
end

local function character()
    local ok, name = addon.Compat.call("UnitName", "player")
    if not ok or type(name) ~= "string" then return "?" end
    local okRealm, realm = addon.Compat.call("GetRealmName")
    return name .. "-" .. (okRealm and realm ~= nil and tostring(realm) or "?")
end

-- Stock del personaje actual: [itemID] = { qty = unidades, cost = cobres pagados }.
local function stock()
    local profit = data()
    if not profit then return {} end
    local key = character()
    local list = profit.stock[key]
    if type(list) ~= "table" then
        list = {}
        profit.stock[key] = list
    end
    return list
end

local function dayEntry(key)
    local profit = data()
    if not profit or not key then return nil end
    local entry = profit.days[key]
    if type(entry) ~= "table" then
        entry = { bought = 0, spent = 0, sold = 0, revenue = 0, profit = 0, cost = 0,
            lost = 0, lostQty = 0, failed = 0 }
        profit.days[key] = entry
    end
    return entry
end

-- Totales de un objeto dentro del día; se crea al primer movimiento para que los días
-- guardados por versiones anteriores (sin `items`) sigan sirviendo.
local function itemEntry(day, itemID)
    if type(day.items) ~= "table" then day.items = {} end
    local entry = day.items[itemID]
    if type(entry) ~= "table" then
        entry = { bought = 0, spent = 0, sold = 0, revenue = 0, profit = 0, lost = 0, lostQty = 0 }
        day.items[itemID] = entry
    end
    return entry
end

local function emptyTotals()
    return { bought = 0, spent = 0, sold = 0, revenue = 0, profit = 0, cost = 0,
        lost = 0, lostQty = 0, failed = 0 }
end

local function addEntry(result, entry)
    result.bought = result.bought + (tonumber(entry.bought) or 0)
    result.spent = result.spent + (tonumber(entry.spent) or 0)
    result.sold = result.sold + (tonumber(entry.sold) or 0)
    result.revenue = result.revenue + (tonumber(entry.revenue) or 0)
    result.profit = result.profit + (tonumber(entry.profit) or 0)
    result.cost = result.cost + (tonumber(entry.cost) or 0)
    result.lost = result.lost + (tonumber(entry.lost) or 0)
    result.lostQty = result.lostQty + (tonumber(entry.lostQty) or 0)
    result.failed = result.failed + (tonumber(entry.failed) or 0)
end

-- Compra de una ganga: qty unidades por cost cobres en total.
function Profit.bought(itemID, qty, cost)
    itemID, qty, cost = tonumber(itemID), tonumber(qty), tonumber(cost)
    if not itemID or not qty or qty <= 0 then return end
    cost = cost or 0
    local list = stock()
    local entry = list[itemID]
    if not entry then
        entry = { qty = 0, cost = 0 }
        list[itemID] = entry
    end
    entry.qty = (tonumber(entry.qty) or 0) + qty
    entry.cost = (tonumber(entry.cost) or 0) + cost
    local day = dayEntry(dayKey(0))
    if day then
        day.bought = day.bought + qty
        day.spent = day.spent + cost
        local perItem = itemEntry(day, itemID)
        perItem.bought = perItem.bought + qty
        perItem.spent = perItem.spent + cost
    end
    addon.Events:send("GOLDPILOT_PROFIT_CHANGED", itemID)
end

-- Venta de count unidades al mercader. Devuelve las unidades registradas y la ganancia,
-- o nil si no había stock o el vendedor no paga nada por el objeto.
function Profit.sold(itemID, count)
    itemID, count = tonumber(itemID), tonumber(count)
    if not itemID or not count or count <= 0 then return nil end
    local list = stock()
    local entry = list[itemID]
    local have = entry and tonumber(entry.qty) or 0
    if have <= 0 then return nil end
    local units = math.min(count, have)
    local unit = addon.Vendor.peek(itemID)
    if not unit or unit <= 0 then return nil end
    local revenue = unit * units
    -- El coste va a prorrata: lo que queda en bolsas conserva su parte.
    local cost = math.floor((tonumber(entry.cost) or 0) * units / have)
    local profit = revenue - cost
    entry.qty = have - units
    entry.cost = math.max(0, (tonumber(entry.cost) or 0) - cost)
    if entry.qty <= 0 then list[itemID] = nil end
    local day = dayEntry(dayKey(0))
    if day then
        day.sold = day.sold + units
        day.revenue = day.revenue + revenue
        day.profit = day.profit + profit
        -- El coste de lo vendido se guarda aparte del invertido, para el rendimiento.
        day.cost = (tonumber(day.cost) or 0) + cost
        local perItem = itemEntry(day, itemID)
        perItem.sold = perItem.sold + units
        perItem.revenue = perItem.revenue + revenue
        perItem.profit = perItem.profit + profit
    end
    Profit.visit.sold = Profit.visit.sold + units
    Profit.visit.profit = Profit.visit.profit + profit
    addon.Events:send("GOLDPILOT_PROFIT_CHANGED", itemID)
    return units, profit
end

-- Recompra de unidades vendidas: vuelven al stock y se deshace lo anotado hoy por ellas.
-- Simétrica a sold; el coste de esas unidades es la diferencia entre su ingreso y su ganancia.
function Profit.unsold(itemID, count)
    itemID, count = tonumber(itemID), tonumber(count)
    if not itemID or not count or count <= 0 then return nil end
    local day = dayEntry(dayKey(0))
    local perItem = day and type(day.items) == "table" and day.items[itemID] or nil
    local sold = perItem and tonumber(perItem.sold) or 0
    if sold <= 0 then return nil end
    local units = math.min(count, sold)
    local revenue = math.floor((tonumber(perItem.revenue) or 0) * units / sold)
    local cost = math.floor(((tonumber(perItem.revenue) or 0) - (tonumber(perItem.profit) or 0)) * units / sold)
    local profit = revenue - cost
    local list = stock()
    local entry = list[itemID]
    if not entry then
        entry = { qty = 0, cost = 0 }
        list[itemID] = entry
    end
    entry.qty = (tonumber(entry.qty) or 0) + units
    entry.cost = (tonumber(entry.cost) or 0) + cost
    day.sold = math.max(0, (tonumber(day.sold) or 0) - units)
    day.revenue = math.max(0, (tonumber(day.revenue) or 0) - revenue)
    day.profit = (tonumber(day.profit) or 0) - profit
    day.cost = math.max(0, (tonumber(day.cost) or 0) - cost)
    perItem.sold = math.max(0, (tonumber(perItem.sold) or 0) - units)
    perItem.revenue = math.max(0, (tonumber(perItem.revenue) or 0) - revenue)
    perItem.profit = (tonumber(perItem.profit) or 0) - profit
    Profit.visit.sold = math.max(0, Profit.visit.sold - units)
    Profit.visit.profit = Profit.visit.profit - profit
    addon.Events:send("GOLDPILOT_PROFIT_CHANGED", itemID)
    return units, profit
end

-- El mercader no compra un objeto comprado con GoldPilot: todo su coste pasa a pérdidas del
-- día y sale del stock, porque ya no se podrá vender al vendedor.
function Profit.lost(itemID)
    itemID = tonumber(itemID)
    if not itemID then return end
    local list = stock()
    local entry = list[itemID]
    local qty = entry and tonumber(entry.qty) or 0
    if qty <= 0 then return end
    local cost = tonumber(entry.cost) or 0
    list[itemID] = nil
    local day = dayEntry(dayKey(0))
    if day then
        day.lost = (tonumber(day.lost) or 0) + cost
        day.lostQty = (tonumber(day.lostQty) or 0) + qty
        local perItem = itemEntry(day, itemID)
        perItem.lost = (tonumber(perItem.lost) or 0) + cost
        perItem.lostQty = (tonumber(perItem.lostQty) or 0) + qty
    end
    addon.Events:send("GOLDPILOT_PROFIT_CHANGED", itemID)
end

-- Compra cancelada, fallida o agotada: se cuenta en el día para el informe.
function Profit.failed()
    local day = dayEntry(dayKey(0))
    if day then day.failed = (tonumber(day.failed) or 0) + 1 end
    addon.Events:send("GOLDPILOT_PROFIT_CHANGED")
end

-- true si el personaje actual tiene unidades de ese objeto pendientes de vender.
function Profit.inStock(itemID)
    itemID = tonumber(itemID)
    if not itemID then return false end
    local entry = stock()[itemID]
    return entry ~= nil and (tonumber(entry.qty) or 0) > 0
end

-- Coste pagado por las unidades de ese objeto que quedan en el stock del personaje.
function Profit.stockCost(itemID)
    itemID = tonumber(itemID)
    if not itemID then return 0 end
    local entry = stock()[itemID]
    return entry and (tonumber(entry.cost) or 0) or 0
end

-- Unidades de ese objeto vendidas hoy y contadas en el registro (0 si no hay ninguna).
function Profit.soldToday(itemID)
    itemID = tonumber(itemID)
    local profit = data()
    local key = itemID and dayKey(0)
    local day = profit and key and profit.days[key]
    local perItem = type(day) == "table" and type(day.items) == "table" and day.items[itemID] or nil
    return perItem and tonumber(perItem.sold) or 0
end

-- Totales entre dos fechas "AAAA-MM-DD", ambas incluidas.
function Profit.range(from, to)
    local result = emptyTotals()
    result.from, result.to = from, to
    local profit = data()
    if not profit or type(from) ~= "string" or type(to) ~= "string" then return result end
    for key, entry in pairs(profit.days) do
        if type(key) == "string" and key >= from and key <= to and type(entry) == "table" then
            addEntry(result, entry)
        end
    end
    if result.sold > 0 and result.cost > 0 then
        result.roi = math.floor(result.profit * 100 / result.cost + 0.5)
    end
    return result
end

local function weekStartOffset()
    local stamp = now()
    local weekday = stamp and tonumber(formatDate("%w", stamp))
    if not weekday then return 0 end
    return (weekday + 6) % 7 -- el 0 es domingo: el lunes queda a cero
end

local function monthStartOffset()
    local stamp = now()
    local day = stamp and tonumber(formatDate("%d", stamp))
    return (day or 1) - 1
end

-- Totales de un periodo con nombre: 'today', 'week' (desde el lunes), 'month' (desde el 1),
-- 'd7' y 'd30' (los últimos 7 y 30 días, hoy incluido).
function Profit.period(name)
    local offset
    if name == "week" then offset = weekStartOffset()
    elseif name == "month" then offset = monthStartOffset()
    elseif name == "d7" then offset = 6
    elseif name == "d30" then offset = 29
    else offset = 0 end
    local result = Profit.range(dayKey(offset), dayKey(0))
    result.name = name
    return result
end

-- Totales de hoy (days = 1) o de hoy y los días anteriores que se pidan.
function Profit.summary(days)
    days = math.max(1, math.floor(tonumber(days) or 1))
    return Profit.range(dayKey(days - 1), dayKey(0))
end

local function shortDay(key)
    local _, month, day = string.match(key or "", "^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if not month then return key or "?" end
    return day .. "/" .. month
end

-- Semanas completas, de la más reciente a la más antigua; la actual acaba hoy.
function Profit.weeks(count)
    count = math.max(1, math.floor(tonumber(count) or 1))
    local monday = weekStartOffset()
    local result = {}
    for index = 0, count - 1 do
        local from = dayKey(monday + 7 * index)
        local to = index == 0 and dayKey(0) or dayKey(monday + 7 * index - 6)
        local value = Profit.range(from, to)
        value.label = shortDay(from) .. " - " .. shortDay(to)
        result[#result + 1] = value
    end
    return result
end

-- Meses completos, del más reciente al más antiguo; el actual acaba hoy.
function Profit.months(count)
    count = math.max(1, math.floor(tonumber(count) or 1))
    local stamp = now()
    local result = {}
    if not stamp then return result end
    local year, month = tonumber(formatDate("%Y", stamp)), tonumber(formatDate("%m", stamp))
    if not year or not month then return result end
    for index = 0, count - 1 do
        local number = month - index
        local targetYear = year + math.floor((number - 1) / 12)
        local targetMonth = (number - 1) % 12 + 1
        local from = string.format("%04d-%02d-01", targetYear, targetMonth)
        -- El 31 como fin de mes vale también para los meses cortos: range compara cadenas.
        local to = index == 0 and dayKey(0) or string.format("%04d-%02d-31", targetYear, targetMonth)
        local value = Profit.range(from, to)
        value.label = string.format("%02d/%04d", targetMonth, targetYear)
        result[#result + 1] = value
    end
    return result
end

-- Totales por objeto de hoy y los días anteriores que se pidan, más lo que quede en stock
-- aunque no tenga movimientos en el periodo. Lista ordenada por ganancia, de mayor a menor.
function Profit.byItemRange(from, to)
    local result, index = {}, {}
    local profit = data()
    if not profit or type(from) ~= "string" or type(to) ~= "string" then return result end
    local function row(itemID)
        local found = index[itemID]
        if not found then
            found = { itemID = itemID, bought = 0, spent = 0, sold = 0, revenue = 0, profit = 0,
                lost = 0, lostQty = 0, stock = 0 }
            index[itemID] = found
            result[#result + 1] = found
        end
        return found
    end
    for key, entry in pairs(profit.days) do
        if type(key) == "string" and key >= from and key <= to and type(entry) == "table"
            and type(entry.items) == "table" then
            for itemID, value in pairs(entry.items) do
                if type(value) == "table" then
                    local target = row(itemID)
                    target.bought = target.bought + (tonumber(value.bought) or 0)
                    target.spent = target.spent + (tonumber(value.spent) or 0)
                    target.sold = target.sold + (tonumber(value.sold) or 0)
                    target.revenue = target.revenue + (tonumber(value.revenue) or 0)
                    target.profit = target.profit + (tonumber(value.profit) or 0)
                    target.lost = target.lost + (tonumber(value.lost) or 0)
                    target.lostQty = target.lostQty + (tonumber(value.lostQty) or 0)
                end
            end
        end
    end
    local list = stock()
    for itemID, entry in pairs(list) do
        if (tonumber(entry.qty) or 0) > 0 then row(itemID) end
    end
    for _, item in ipairs(result) do
        local meta = addon.Vendor.meta(item.itemID)
        item.name = meta.name or ("item:" .. item.itemID)
        item.icon = meta.icon
        item.quality = meta.quality
        local entry = list[item.itemID]
        item.stock = entry and (tonumber(entry.qty) or 0) or 0
    end
    table.sort(result, function(a, b)
        if a.profit ~= b.profit then return a.profit > b.profit end
        return a.itemID < b.itemID
    end)
    return result
end

function Profit.byItem(days)
    days = math.max(1, math.floor(tonumber(days) or 1))
    return Profit.byItemRange(dayKey(days - 1), dayKey(0))
end

-- Lo que queda en bolsas: unidades, valor a precio de vendedor y coste pendiente.
function Profit.pending()
    local units, value, cost = 0, 0, 0
    for itemID, entry in pairs(stock()) do
        local qty = tonumber(entry.qty) or 0
        if qty > 0 then
            units = units + qty
            local unit = addon.Vendor.peek(itemID)
            if unit then value = value + unit * qty end
            cost = cost + (tonumber(entry.cost) or 0)
        end
    end
    return units, value, cost
end

-- Importe con monedas; una ganancia negativa lleva "-" y el importe en positivo.
function Profit.money(value)
    value = tonumber(value) or 0
    if value < 0 then return "-" .. addon.Theme.money(-value) end
    return addon.Theme.money(value)
end

function Profit.resetVisit()
    Profit.visit.sold = 0
    Profit.visit.profit = 0
end

-- Fecha de una clave "AAAA-MM-DD" en segundos; nil si no se puede calcular.
local function stamped(key)
    local year, month, day = string.match(key or "", "^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if not year then return nil end
    local parts = { year = tonumber(year), month = tonumber(month), day = tonumber(day) }
    if type(os) == "table" and type(os.time) == "function" then
        local ok, value = pcall(os.time, parts)
        if ok and tonumber(value) then return tonumber(value) end
    end
    -- Algunos clientes ignoran la tabla y devuelven la hora actual; eso no sirve como fecha.
    local ok, value = addon.Compat.call("time", parts)
    local current = now()
    if ok and tonumber(value) and (not current or math.abs(tonumber(value) - current) > DAY) then
        return tonumber(value)
    end
    return nil
end

-- Borra el historial más antiguo que KEEP_DAYS; si una clave no se puede convertir, se conserva.
function Profit.prune()
    local profit = data()
    local current = now()
    if not profit or not current then return end
    local limit = current - KEEP_DAYS * DAY
    for key in pairs(profit.days) do
        local stamp = stamped(key)
        if stamp and stamp < limit then profit.days[key] = nil end
    end
end

addon.Modules:register("profit", { onEnable = Profit.prune })

return Profit
