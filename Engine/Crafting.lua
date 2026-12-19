local _, addon = ...

-- «Qué fabricar»: para cada receta aprendida, cuánto cuesta fabricarla comprando los reactivos
-- (en la subasta o al vendedor, lo más barato), cuánto se saca vendiendo el producto (subasta
-- con la comisión descontada, o al vendedor si paga más) y si sube habilidad. El oro manda el
-- orden; la habilidad es un extra. Lógica pura: los precios llegan por funciones (ctx) y
-- Crafting.build las conecta con los datos reales.
local Crafting = {}
addon.Crafting = Crafting

Crafting.CRASHED = 0.7  -- el mínimo de subasta por debajo de esta fracción de lo habitual es un precio hundido
Crafting.INFLATED = 2   -- por encima de esto × lo habitual es un precio inflado (quedan pocas unidades sueltas)
Crafting.THIN = 3       -- menos unidades a la venta que esto: mercado fino
Crafting.CROWDED = 100      -- a partir de estas unidades apilables a la venta: producto saturado
Crafting.CROWDED_GEAR = 10  -- lo mismo para equipo (suma de variantes)
Crafting.RELISTS = 2        -- publicaciones que se suponen si no se vende a la primera
Crafting.BAIT = 0.7         -- anuncio suelto muy barato frente a lo habitual
-- Probabilidad aproximada de subir un punto de habilidad según la dificultad de la receta.
Crafting.CHANCE = { [0] = 1, [1] = 0.75, [2] = 0.25 }
Crafting.SHOP_MARGIN = 1.2 -- margen sobre el precio unitario al añadir reactivos a GP Compras
Crafting.CRAFT_DEPTH = 2 -- capas de fabricación que se valoran al calcular un reactivo fabricado

-- Probabilidad de subir un punto de habilidad según los umbrales de la receta.
function Crafting.skillChance(skill, req, yellow, green, gray)
    skill, req, yellow, gray = tonumber(skill) or 0, tonumber(req) or 0, tonumber(yellow) or 0, tonumber(gray) or 0
    if skill < req or skill >= gray then return 0 end
    if skill < yellow or yellow >= gray then return 1 end
    return math.max(0.01, (gray - skill) / (gray - yellow))
end

local function number(value)
    value = tonumber(value)
    if value and value > 0 then return value end
end

-- Precio al que se puede conseguir un reactivo: { unit, source } con la opción más barata entre
-- la subasta y el vendedor, o nil si no se conoce ninguna. Con costForQty, la subasta se valora
-- con el coste real de comprar qty unidades de la curva de oferta en memoria.
local function reagentPrice(itemID, ctx, qty)
    local best
    local ah = ctx.ah and ctx.ah(itemID)
    local auction = type(ah) == "table" and number(ah.min)
    if auction then
        local unit = auction
        qty = tonumber(qty)
        if ctx.costForQty and qty and qty >= 1 then
            local total, covered = ctx.costForQty(itemID, qty)
            if total and total > 0 and covered and covered >= qty then unit = total / qty end
        end
        best = { unit = unit, source = "ah", t = tonumber(ah.t), qty = tonumber(ah.qty), p50 = number(ah.p50) }
    end
    if ctx.vendorBuy then
        local price, unlimited, stamp = ctx.vendorBuy(itemID)
        price = number(price)
        if price and (not best or price < best.unit) then
            best = { unit = price, source = "vendor", t = tonumber(stamp), limited = unlimited ~= true }
        end
    end
    return best
end

local craftUnit

-- Valora una ranura de reactivo con varios objetos alternativos: gana el más barato entre
-- la subasta, el vendedor y lo que el personaje sepa fabricar.
local function slotCost(slot, ctx, visiting)
    local chosen
    for _, itemID in ipairs(slot.ids) do
        local price = reagentPrice(itemID, ctx, slot.q)
        if price and (not chosen or price.unit < chosen.unit) then
            chosen = { itemID = itemID, unit = price.unit, source = price.source, t = price.t, qty = price.qty,
                p50 = price.p50, limited = price.limited }
        end
    end
    if visiting then
        for _, itemID in ipairs(slot.ids) do
            local craft = craftUnit(itemID, ctx, 1, visiting)
            if craft and (not chosen or craft.unit < chosen.unit) then
                chosen = { itemID = itemID, unit = craft.unit, source = "craft", t = craft.t, sub = craft }
            end
        end
    end
    return chosen
end

-- Ingreso neto por unidad del producto: { net, via, crashed }.
local function productValue(itemID, ctx)
    local best
    local crashed, inflated, thin, crowded = false, false, false, false
    if ctx.sellMode ~= "vendor" then
        local auctionable = not (addon.ItemData and type(addon.ItemData.auctionable) == "function"
            and addon.ItemData.auctionable(itemID) == false)
        if auctionable then
            local ah = ctx.ah and ctx.ah(itemID)
            local latest = type(ah) == "table" and number(ah.min)
            if latest then
                -- Lo habitual: la mediana de los últimos días guardados, o la mediana del último escaneo.
                local typical = number(ah.typical) or number(ah.p50)
                local price = latest
                -- Un mínimo muy por encima de lo habitual suele ser una sola unidad suelta a precio de
                -- fantasía: nadie la compra, así que el producto se valora a lo habitual.
                if number(ah.typical) and latest > number(ah.typical) * Crafting.INFLATED then
                    price, inflated = number(ah.typical), true
                elseif typical and latest < typical * Crafting.CRASHED then
                    crashed = true
                end
                local qty = tonumber(ah.qty)
                thin = qty ~= nil and qty < Crafting.THIN
                local crowdedAt = ah.variant == true and Crafting.CROWDED_GEAR or Crafting.CROWDED
                crowded = qty ~= nil and qty >= crowdedAt
                local cut = tonumber(ctx.cut) or 0
                best = { net = math.floor(price * (1 - cut)), via = "ah", price = price, latest = latest,
                    typical = number(ah.typical), t = tonumber(ah.t), variant = ah.variant == true,
                    priceSrc = ah.src, rate = number(ah.rate) }
            end
        end
    end
    local vendor = ctx.vendorSell and number(ctx.vendorSell(itemID))
    if vendor and (not best or vendor > best.net) then best = { net = vendor, via = "vendor", price = vendor } end
    if best and best.via == "ah" then best.crashed, best.inflated, best.thin, best.crowded = crashed, inflated, thin, crowded end
    return best
end

-- Sube habilidad: naranja, amarilla o verde y aún no gris con la habilidad actual.
local function skillsUp(recipe, skill)
    if recipe.u ~= true then return false end
    if skill and tonumber(recipe.t) and skill >= tonumber(recipe.t) then return false end
    local difficulty = tonumber(recipe.d)
    return difficulty == nil or difficulty <= 2
end

local function quantityOf(recipe)
    local quantity = tonumber(recipe.q) or 1
    local quantityMax = tonumber(recipe.qm)
    if quantityMax and quantityMax > quantity then return (quantity + quantityMax) / 2 end
    return quantity
end

-- Coste unitario de fabricar itemID con la mejor receta del personaje: { unit, id, name, skillUp,
-- quantity, reagents, t }. `depth` limita las capas de fabricación recursivas.
craftUnit = function(itemID, ctx, depth, visiting)
    local makers = ctx.makers and ctx.makers[itemID]
    if not makers or visiting[itemID] then return nil end
    visiting[itemID] = true
    local best
    for _, maker in ipairs(makers) do
        local recipe = maker.recipe
        if type(recipe) == "table" and type(recipe.r) == "table" then
            local cost, valid, oldest = 0, true, nil
            local reagents = {}
            for _, slot in ipairs(recipe.r) do
                local chosen
                for _, id in ipairs(slot.ids) do
                    local price = reagentPrice(id, ctx, slot.q)
                    if price and (not chosen or price.unit < chosen.unit) then
                        chosen = { itemID = id, unit = price.unit, source = price.source, t = price.t }
                    end
                    if depth < Crafting.CRAFT_DEPTH then
                        local sub = craftUnit(id, ctx, depth + 1, visiting)
                        if sub and (not chosen or sub.unit < chosen.unit) then
                            chosen = { itemID = id, unit = sub.unit, source = "craft", t = sub.t, sub = sub }
                        end
                    end
                end
                if not chosen then
                    valid = false
                    break
                end
                local quantity = tonumber(slot.q) or 1
                cost = cost + chosen.unit * quantity
                local owned = math.max(0, tonumber(ctx.have and ctx.have(chosen.itemID)) or 0)
                reagents[#reagents + 1] = { itemID = chosen.itemID, quantity = quantity, unit = chosen.unit,
                    source = chosen.source, sub = chosen.sub, t = chosen.t, owned = owned,
                    have = math.min(quantity, owned) }
                if chosen.t and (not oldest or chosen.t < oldest) then oldest = chosen.t end
            end
            if valid then
                local quantity = quantityOf(recipe)
                local unit = cost / quantity
                if not best or unit < best.unit then
                    best = { unit = unit, id = maker.id, name = recipe.n, skillUp = skillsUp(recipe, maker.skill),
                        quantity = quantity, reagents = reagents, t = oldest }
                end
            end
        end
    end
    visiting[itemID] = nil
    return best
end

-- Valora una receta. ctx: cut, ah(itemID) -> { min, p50 }, vendorBuy(itemID), vendorSell(itemID),
-- have(itemID) -> unidades en bolsas, skill.
function Crafting.evaluate(id, recipe, ctx)
    local skill, t = tonumber(ctx.skill), tonumber(recipe.t)
    local skillUp = skillsUp(recipe, skill)
    local result = { id = id, name = recipe.n, output = recipe.o, quantity = quantityOf(recipe),
        difficulty = recipe.d, skillUp = skillUp, reagents = {}, missing = {} }
    local catalogRecipe = type(ctx.catalog) == "table" and (ctx.catalog[id] or ctx.catalog[tostring(id)]) or nil
    if recipe.req ~= nil or recipe.y ~= nil or recipe.g ~= nil or recipe.gr ~= nil or catalogRecipe then
        local function threshold(first, second)
            local value = tonumber(recipe[first])
            if value == nil and second then value = tonumber(recipe[second]) end
            if value == nil and type(catalogRecipe) == "table" then
                value = tonumber(catalogRecipe[first])
                if value == nil and second then value = tonumber(catalogRecipe[second]) end
            end
            return value
        end
        result.req = threshold("req")
        result.yellow = threshold("y", "yellow")
        result.green = threshold("g", "green")
        result.gray = threshold("gr", "gray")
    end
    if skillUp then result.chance = Crafting.CHANCE[tonumber(recipe.d)] or 0.75 end
    if t then result.trivial = t end
    if t and skill then result.pointsLeft = math.max(0, t - skill) end
    local cost, costOwned, oldest = 0, 0, nil
    local visiting = {}
    if recipe.o then visiting[tonumber(recipe.o) or recipe.o] = true end
    for _, slot in ipairs(recipe.r) do
        local chosen = slotCost(slot, ctx, visiting)
        if not chosen then
            result.missing[#result.missing + 1] = slot.ids[1]
        else
            local owned = math.max(0, tonumber(ctx.have and ctx.have(chosen.itemID)) or 0)
            local have = math.min(slot.q, owned)
            cost = cost + chosen.unit * slot.q
            costOwned = costOwned + chosen.unit * (slot.q - have)
            local short = chosen.source == "ah" and chosen.qty ~= nil and chosen.qty < slot.q - have
            if short then result.short = true end
            local limited = chosen.source == "vendor" and chosen.limited == true
            if limited then result.limited = true end
            local bait = chosen.source == "ah" and chosen.p50 ~= nil and chosen.unit < chosen.p50 * Crafting.BAIT
            if bait then result.bait = true end
            if chosen.source == "craft" then result.usesCraft = true end
            result.reagents[#result.reagents + 1] = { itemID = chosen.itemID, quantity = slot.q,
                unit = chosen.unit, source = chosen.source, have = have, owned = owned, t = chosen.t,
                short = short or nil, limited = limited or nil, bait = bait or nil, sub = chosen.sub }
            if chosen.t and (not oldest or chosen.t < oldest) then oldest = chosen.t end
        end
    end
    local product = productValue(recipe.o, ctx)
    if not product then result.noProduct = true end
    if #result.missing > 0 or not product then
        result.status = "nodata"
        return result
    end
    local quantity = result.quantity
    result.status = "ok"
    result.cost, result.costOwned = cost, costOwned
    result.income, result.via, result.crashed = math.floor(product.net * quantity), product.via, product.crashed
    result.unitPrice, result.variant = product.price, product.variant
    result.latest, result.typical = product.latest, product.typical
    result.inflated, result.thin, result.crowded = product.inflated, product.thin, product.crowded
    result.priceSrc, result.rate = product.priceSrc, product.rate
    if product.t and (not oldest or product.t < oldest) then oldest = product.t end
    result.oldest, result.productT = oldest, product.t
    result.profit = result.income - cost
    result.profitOwned = result.income - costOwned
    if result.rate and result.rate > 0 and result.profit > 0 then
        result.dailyProfit = math.floor(result.profit * result.rate)
    end
    if result.via == "ah" and result.profit > 0 then
        local vendorSell = ctx.vendorSell and number(ctx.vendorSell(recipe.o))
        local depositRate = number(ctx.depositRate)
        if vendorSell and depositRate then
            local deposit = math.floor(vendorSell * depositRate * Crafting.RELISTS * quantity)
            if deposit > result.profit then result.depositRisk, result.deposit = true, deposit end
        end
    end
    if skillUp then result.perPoint = math.floor(result.profit / result.chance) end
    return result
end

-- Reactivos de subasta que faltan para fabricar `crafts` veces: { itemID, qty, max } con el
-- precio máximo por unidad ya con margen. Los que ya se tienen de sobra no entran. Con
-- `keepOwned` devuelve las unidades brutas y guarda en `owned` lo que se tiene de cada itemID.
function Crafting.shoppingNeeds(item, crafts, keepOwned)
    local result, byItem = {}, {}
    local function add(itemID, qty, unit, owned)
        local entry = byItem[itemID]
        local max = math.ceil(unit * Crafting.SHOP_MARGIN)
        if entry then
            entry.qty = entry.qty + qty
            if max > entry.max then entry.max = max end
            if owned and owned > (entry.owned or 0) then entry.owned = owned end
        else
            entry = { itemID = itemID, qty = qty, max = max }
            if owned and owned > 0 then entry.owned = owned end
            byItem[itemID] = entry
            result[#result + 1] = entry
        end
    end
    local function collect(reagents, times)
        for _, reagent in ipairs(reagents or {}) do
            local owned = tonumber(reagent.owned) or tonumber(reagent.have) or 0
            local qty = (tonumber(reagent.quantity) or 0) * times
            if not keepOwned then qty = qty - owned end
            if reagent.source == "ah" then
                local unit = tonumber(reagent.unit)
                if qty > 0 and reagent.itemID and unit then
                    add(reagent.itemID, qty, unit, keepOwned and owned or nil)
                end
            elseif reagent.source == "craft" and reagent.sub and qty > 0 then
                local subQuantity = tonumber(reagent.sub.quantity) or 1
                if subQuantity <= 0 then subQuantity = 1 end
                local subCrafts = math.ceil(qty / subQuantity)
                if subCrafts > 0 then collect(reagent.sub.reagents, subCrafts) end
            end
        end
    end
    collect(item and item.reagents, tonumber(crafts) or 1)
    return result
end

-- Fabricaciones hasta que la receta se vuelva gris (1 si no sube habilidad o no quedan puntos).
function Crafting.craftsToGray(item)
    local pointsLeft = tonumber(item and item.pointsLeft) or 0
    local chance = tonumber(item and item.chance)
    if item and item.skillUp and pointsLeft > 0 and chance and chance > 0 then
        return math.ceil(pointsLeft / chance)
    end
    return 1
end

-- Todas las recetas de una profesión guardada: primero las que dan oro (de más a menos), luego las
-- que no (pérdida menor primero) y al final las que no se pueden valorar por falta de datos.
function Crafting.analyze(recipes, ctx)
    local list = {}
    for id, recipe in pairs(recipes or {}) do
        if type(recipe) == "table" and type(recipe.r) == "table" and tonumber(recipe.o) then
            list[#list + 1] = Crafting.evaluate(id, recipe, ctx)
        end
    end
    table.sort(list, function(a, b)
        if (a.status == "ok") ~= (b.status == "ok") then return a.status == "ok" end
        if a.status == "ok" and a.profit ~= b.profit then return a.profit > b.profit end
        return a.id < b.id
    end)
    return list
end

-- Recetas que suben habilidad, de menor a mayor coste por punto (o mayor ganancia por punto):
-- para subir de nivel gastando lo menos posible.
function Crafting.skillList(list)
    local result = {}
    for _, item in ipairs(list) do
        if item.skillUp and item.status == "ok" then result[#result + 1] = item end
    end
    table.sort(result, function(a, b)
        if a.perPoint ~= b.perPoint then return a.perPoint > b.perPoint end
        return a.id < b.id
    end)
    return result
end

-- Plan de subida: qué recetas fabricar y cuántas veces para llegar de `skill` a `target`
-- gastando lo menos posible. Cada receta se usa hasta que se vuelve gris y se pasa a la
-- siguiente por mejor perPoint. Aproximación: dentro de cada tramo se supone que el color
-- (y por tanto la probabilidad de subir) no cambia.
function Crafting.plan(list, skill, target)
    skill = tonumber(skill) or 0
    target = tonumber(target) or skill
    local candidates = {}
    for _, item in ipairs(list or {}) do
        local trivial = tonumber(item and item.trivial)
        if item and item.status == "ok" and item.skillUp and trivial and trivial > skill then
            candidates[#candidates + 1] = item
        end
    end
    local s = skill
    local steps, needs, needsByItem, used = {}, {}, {}, {}
    local total, crafts = 0, 0
    while s < target do
        local chosen
        for _, item in ipairs(candidates) do
            if not used[item] and tonumber(item.trivial) > s then
                if not chosen then
                    chosen = item
                else
                    local perPoint, bestPerPoint = tonumber(item.perPoint) or 0, tonumber(chosen.perPoint) or 0
                    if perPoint > bestPerPoint or (perPoint == bestPerPoint and item.id < chosen.id) then
                        chosen = item
                    end
                end
            end
        end
        if not chosen then break end
        local trivial = tonumber(chosen.trivial)
        local points = math.min(target, trivial) - s
        local chance = tonumber(chosen.chance) or 0.75
        if chance <= 0 then chance = 0.75 end
        local count = math.ceil(points / chance)
        local profit = (tonumber(chosen.profit) or 0) * count
        steps[#steps + 1] = { item = chosen, from = s, to = s + points, crafts = count, profit = profit }
        total = total + profit
        crafts = crafts + count
        for _, need in ipairs(Crafting.shoppingNeeds(chosen, count, true)) do
            local entry = needsByItem[need.itemID]
            local owned = need.owned or 0
            if entry then
                entry.qty = entry.qty + need.qty
                if need.max > entry.max then entry.max = need.max end
                if owned > (entry.owned or 0) then entry.owned = owned end
            else
                entry = { itemID = need.itemID, qty = need.qty, max = need.max }
                if owned > 0 then entry.owned = owned end
                needsByItem[need.itemID] = entry
                needs[#needs + 1] = entry
            end
        end
        s = s + points
        used[chosen] = true
    end
    local missing = {}
    for _, entry in ipairs(needs) do
        local qty = entry.qty - (entry.owned or 0)
        if qty > 0 then missing[#missing + 1] = { itemID = entry.itemID, qty = qty, max = entry.max } end
    end
    return { steps = steps, reached = s, target = target, blocked = s < target, total = total,
        crafts = crafts, needs = missing }
end

local function planOptimalValid(item, s)
    if type(item) ~= "table" or item.status ~= "ok" then return false end
    local req = tonumber(item.req) or 0
    local gray = tonumber(item.gray) or tonumber(item.trivial)
    if not gray then return false end
    return req <= s and s < gray
end

local function planOptimalChance(item, s)
    local req = tonumber(item.req) or 0
    local yellow, gray = tonumber(item.yellow), tonumber(item.gray)
    if yellow and gray then
        local green = tonumber(item.green) or yellow
        return Crafting.skillChance(s, req, yellow, green, gray)
    end
    return tonumber(item.chance) or 0.75
end

-- Plan óptimo punto a punto: en cada nivel de habilidad elige la receta válida que más aporta,
-- resolviendo la ruta por programación dinámica desde el objetivo hasta la habilidad actual.
function Crafting.planOptimal(candidates, skill, target, opts)
    skill = tonumber(skill) or 0
    target = tonumber(target) or skill
    local includeUnlearned = type(opts) == "table" and opts.includeUnlearned == true
    if target <= skill then
        return { steps = {}, reached = skill, target = target, blocked = skill < target,
            needs = {}, usedUnlearned = {}, acquireTotal = 0, total = 0, crafts = 0 }
    end
    local list = {}
    for _, item in ipairs(candidates or {}) do
        if type(item) == "table" and item.status == "ok" then list[#list + 1] = item end
    end
    local function baseAllowed(item)
        if item.learned ~= false then return true end
        if not includeUnlearned then return false end
        return (tonumber(item.acquireCost) or 0) <= 0
    end
    local function solve(isAllowed)
        local choice, dp = {}, {}
        dp[target] = { reached = target, total = 0 }
        for s = target - 1, skill, -1 do
            local nextState = dp[s + 1] or { reached = target, total = 0 }
            local bestItem, bestTotal, bestP
            for _, item in ipairs(list) do
                if isAllowed(item) and planOptimalValid(item, s) then
                    local p = planOptimalChance(item, s)
                    if p and p > 0 then
                        local expectedCrafts = 1 / p
                        local profit = tonumber(item.profit) or 0
                        local stepScore
                        if profit >= 0 then stepScore = profit * math.min(expectedCrafts, 4)
                        else stepScore = profit * expectedCrafts end
                        local total = stepScore + nextState.total
                        if not bestItem or total > bestTotal
                            or (total == bestTotal and tostring(item.id) < tostring(bestItem.id)) then
                            bestItem, bestTotal, bestP = item, total, p
                        end
                    end
                end
            end
            if bestItem then
                choice[s] = { item = bestItem, p = bestP }
                dp[s] = { reached = nextState.reached, total = bestTotal }
            else
                dp[s] = { reached = s, total = 0 }
            end
        end
        local steps = {}
        local current
        local s = skill
        while s < target do
            local entry = choice[s]
            if not entry then break end
            local item, inv = entry.item, 1 / entry.p
            if current and current.item == item then
                current.to, current.sumInv = s + 1, current.sumInv + inv
            else
                if current then steps[#steps + 1] = current end
                current = { item = item, from = s, to = s + 1, sumInv = inv }
            end
            s = s + 1
        end
        if current then steps[#steps + 1] = current end
        local used, usedUnlearned, acquireTotal, total, crafts = {}, {}, 0, 0, 0
        for _, step in ipairs(steps) do
            local item = step.item
            local acquire = 0
            if item.learned == false then
                local cost = tonumber(item.acquireCost) or 0
                if not used[item] then
                    used[item] = true
                    usedUnlearned[#usedUnlearned + 1] = item
                    acquireTotal = acquireTotal + cost
                    acquire = cost
                end
            end
            step.crafts = math.ceil(step.sumInv)
            step.profit = math.floor((tonumber(item.profit) or 0) * step.crafts)
            step.acquireCost = acquire
            step.sumInv = nil
            total = total + step.profit
            crafts = crafts + step.crafts
        end
        local needs, needsByItem = {}, {}
        for _, step in ipairs(steps) do
            for _, need in ipairs(Crafting.shoppingNeeds(step.item, step.crafts, true)) do
                local entry = needsByItem[need.itemID]
                local owned = need.owned or 0
                if entry then
                    entry.qty = entry.qty + need.qty
                    if need.max > entry.max then entry.max = need.max end
                    if owned > (entry.owned or 0) then entry.owned = owned end
                else
                    entry = { itemID = need.itemID, qty = need.qty, max = need.max }
                    if owned > 0 then entry.owned = owned end
                    needsByItem[need.itemID] = entry
                    needs[#needs + 1] = entry
                end
            end
        end
        local missing = {}
        for _, entry in ipairs(needs) do
            local qty = entry.qty - (entry.owned or 0)
            if qty > 0 then missing[#missing + 1] = { itemID = entry.itemID, qty = qty, max = entry.max } end
        end
        return { steps = steps, reached = s, target = target, blocked = s < target,
            needs = missing, usedUnlearned = usedUnlearned, acquireTotal = acquireTotal,
            total = total - acquireTotal, crafts = crafts }
    end
    local function better(candidate, current)
        if not current then return true end
        if candidate.reached ~= current.reached then return candidate.reached > current.reached end
        return candidate.total > current.total
    end
    local best = solve(baseAllowed)
    if includeUnlearned then
        local expensive = {}
        for _, item in ipairs(list) do
            if item.learned == false and (tonumber(item.acquireCost) or 0) > 0 then
                expensive[#expensive + 1] = item
            end
        end
        for _, extra in ipairs(expensive) do
            local candidate = solve(function(item) return baseAllowed(item) or item == extra end)
            if better(candidate, best) then best = candidate end
        end
        if #expensive > 1 then
            local candidate = solve(function() return true end)
            if better(candidate, best) then best = candidate end
        end
    end
    return best
end

-- Equipo: la subasta lo guarda por variante («id:bonus»), no por el id a secas. Para un producto de
-- receta se toma la variante más barata (la valoración prudente) y se marca como variante.
local variantCache
local function variantPrices(db, houseKey, wanted, now, maxAge)
    local house = type(db.prices) == "table" and db.prices[houseKey]
    if type(house) ~= "table" then return {} end
    local stamp = type(db.scan) == "table" and db.scan.t or 0
    local ids = {}
    for itemID in pairs(wanted) do ids[#ids + 1] = itemID end
    local parts = {}
    for index, itemID in ipairs(ids) do parts[index] = tostring(itemID) end
    table.sort(parts)
    local signature = table.concat(parts, ",")
    local version = addon.Prices.version or 0
    if variantCache and variantCache.house == house and variantCache.stamp == stamp
        and variantCache.signature == signature and variantCache.version == version then
        return variantCache.map
    end
    local map = {}
    for key in pairs(house) do
        if type(key) == "string" then
            local itemID = tonumber(string.match(key, "^(%d+):"))
            if itemID and wanted[itemID] then
                local observed = addon.Prices.get(db, houseKey, key)
                if observed and (not now or not tonumber(observed.t) or now - tonumber(observed.t) <= maxAge) then
                    local best = map[itemID]
                    local qty = tonumber(observed.qty) or 0
                    if not best then
                        best = { min = observed.min, p50 = observed.p50, t = observed.t, qty = 0, variant = true }
                        map[itemID] = best
                    end
                    best.qty = best.qty + qty
                    if number(observed.min) and (not number(best.min) or observed.min < best.min) then
                        best.min, best.p50, best.t = observed.min, observed.p50, observed.t
                    end
                end
            end
        end
    end
    variantCache = { house = house, stamp = stamp, signature = signature, version = version, map = map }
    return map
end

local function bagCount(db, characterName, itemID)
    local char = type(db.chars) == "table" and db.chars[characterName]
    if type(char) ~= "table" then return 0 end
    local total = 0
    local prefix = tostring(itemID) .. ":"
    for _, inventory in ipairs({ char.bags, char.bank }) do
        if type(inventory) == "table" then
            total = total + (tonumber(inventory[itemID]) or 0)
            for key, quantity in pairs(inventory) do
                if type(key) == "string" and string.sub(key, 1, #prefix) == prefix then
                    total = total + (tonumber(quantity) or 0)
                end
            end
        end
    end
    return total
end

-- Precio de compra al vendedor: primero lo observado al abrir mercaderes y, si no hay dato,
-- el catálogo oficial de reactivos de vendedor.
local function vendorBuyPrice(itemID)
    if addon.MerchantPrices and type(addon.MerchantPrices.price) == "function" then
        local price, unlimited, stamp = addon.MerchantPrices.price(itemID)
        if price ~= nil then return price, unlimited, stamp end
    end
    local entry = addon.RecipesCatalog and addon.RecipesCatalog.vendorReagents
        and addon.RecipesCatalog.vendorReagents[tonumber(itemID)]
    if type(entry) == "table" then return entry.p, entry.u == true, nil end
end

local function savedRecipes(db, characterName)
    local char = type(db.chars) == "table" and db.chars[characterName]
    if type(char) == "table" and type(char.recipes) == "table" then return char.recipes end
    return addon.Recipes and addon.Recipes.saved(characterName) or {}
end

local function catalogEntry(root, key)
    if type(root) ~= "table" then return nil end
    if key ~= nil and root[key] ~= nil then return root[key] end
    if key ~= nil and root[tostring(key)] ~= nil then return root[tostring(key)] end
    local numeric = tonumber(key)
    if numeric and root[numeric] ~= nil then return root[numeric] end
end

local function pricingContext(db, houseKey, characterName, now, options)
    db = type(db) == "table" and db or {}
    local sellMode = type(options) == "table" and options.sellMode == "vendor" and "vendor" or "best"
    local house = type(db.houses) == "table" and db.houses[houseKey]
    local cut = type(house) == "table" and tonumber(house.cut) or addon.Sell and addon.Sell.CUT or 0.05
    local maxAge = 14 * 86400
    local appPrices = not addon.Settings or addon.Settings.get("appPrices") ~= false
    local function costForQty(itemID, qty)
        qty = tonumber(qty) or 1
        if qty < 1 then return nil end
        local scanner = addon.Scanner
        local scannerHouse = scanner and scanner.house and scanner.house(houseKey)
        if type(scannerHouse) ~= "table" or type(scannerHouse.byItem) ~= "table" then return nil end
        if now and scannerHouse.t and scannerHouse.t ~= 0 and now - scannerHouse.t > maxAge then return nil end
        local list = scannerHouse.byItem[itemID]
        if type(list) ~= "table" or #list < 2 then return nil end
        local tiers = {}
        for index = 1, #list - 1, 2 do
            local price, units = tonumber(list[index]), tonumber(list[index + 1])
            if price and price > 0 and units and units > 0 then tiers[#tiers + 1] = { price, units } end
        end
        if #tiers == 0 then return nil end
        table.sort(tiers, function(a, b) return a[1] < b[1] end)
        local total, covered = 0, 0
        for _, tier in ipairs(tiers) do
            local take = math.min(tier[2], qty - covered)
            total = total + take * tier[1]
            covered = covered + take
            if covered >= qty then break end
        end
        if covered <= 0 then return nil end
        return total, covered
    end
    local function auction(itemID)
        local observed = addon.Prices and addon.Prices.get(db, houseKey, itemID)
        local validObserved = observed and number(observed.min) and true or false
        if validObserved and now and tonumber(observed.t) and now - tonumber(observed.t) > maxAge then
            validObserved = false
        end
        local ext = appPrices and addon.Market and type(addon.Market.get) == "function"
            and addon.Market.get(houseKey, itemID) or nil
        local extValid = ext and (number(ext.min) or number(ext.p50))
            and (not now or not tonumber(ext.t) or now - tonumber(ext.t) <= maxAge)
        local extNewer = extValid and validObserved and tonumber(ext.t) and tonumber(observed.t)
            and tonumber(ext.t) > tonumber(observed.t)
        if extValid and (not validObserved or extNewer) then
            return { min = number(ext.min) or number(ext.p50), p50 = number(ext.p50) or number(ext.min),
                qty = tonumber(ext.qty), t = tonumber(ext.t), src = "EXT", rate = number(ext.rate) }
        end
        if not validObserved then return nil end
        -- Lo habitual: mediana del mínimo de los últimos 7 días guardados (sin el de hoy).
        local today = now and math.floor(now / 86400)
        local mins = {}
        for _, entry in ipairs(addon.Prices.history(db, houseKey, itemID).daily) do
            if (not today or entry[1] < today) and number(entry[2]) then mins[#mins + 1] = { entry[1], entry[2] } end
        end
        table.sort(mins, function(a, b) return a[1] > b[1] end)
        local values = {}
        for index = 1, math.min(7, #mins) do values[#values + 1] = mins[index][2] end
        local typical
        if #values >= 2 then
            table.sort(values)
            typical = values[math.floor((#values + 1) / 2)]
        end
        return { min = observed.min, p50 = observed.p50, qty = observed.qty, t = observed.t, typical = typical,
            src = "OBS", rate = ext and number(ext.rate) or nil }
    end
    local saved = savedRecipes(db, characterName)
    local wanted, makers = {}, {}
    for _, profession in pairs(saved) do
        local skill = tonumber(profession.skill)
        for id, recipe in pairs(type(profession.list) == "table" and profession.list or {}) do
            if type(recipe) == "table" and tonumber(recipe.o) then
                local output = tonumber(recipe.o)
                wanted[output] = true
                local list = makers[output]
                if not list then list = {}; makers[output] = list end
                list[#list + 1] = { id = id, recipe = recipe, skill = skill }
            end
        end
    end
    for _, list in pairs(makers) do
        table.sort(list, function(a, b)
            if type(a.id) == "number" and type(b.id) == "number" then return a.id < b.id end
            return tostring(a.id) < tostring(b.id)
        end)
    end
    local variants = variantPrices(db, houseKey, wanted, now, maxAge)
    local plain = auction
    auction = function(itemID)
        local direct = plain(itemID)
        if direct then return direct end
        local variant = variants[itemID]
        if variant and (not now or not tonumber(variant.t) or now - tonumber(variant.t) <= maxAge) then return variant end
        return nil
    end
    local duration = addon.Settings and addon.Settings.get("auctionDuration") or 1
    local depositRate = addon.DepositRates and addon.DepositRates.rate(duration) or nil
    local base = {
        cut = cut, ah = auction, sellMode = sellMode, depositRate = depositRate,
        vendorBuy = vendorBuyPrice,
        vendorSell = function(itemID)
            local vendor = addon.Valuation.vendor(itemID)
            return vendor and vendor.price
        end,
        have = function(itemID) return bagCount(db, characterName, itemID) end,
        makers = makers, costForQty = costForQty,
    }
    return base, saved
end

local function contextWithSkill(base, skill)
    local ctx = {}
    for key, value in pairs(base) do ctx[key] = value end
    ctx.skill = skill
    return ctx
end

-- Conecta el cálculo con los datos reales: precios observados de la subasta, precios de los
-- vendedores, bolsas y comisión de la casa. Devuelve { [clave de profesión] = { name, skill, max,
-- t, list } } para el personaje.
function Crafting.build(db, houseKey, characterName, now, options)
    local base, saved = pricingContext(db, houseKey, characterName, now, options)
    local output = {}
    for key, profession in pairs(saved) do
        local ctx = contextWithSkill(base, tonumber(profession.skill))
        output[key] = { name = profession.name, skill = profession.skill, max = profession.max,
            t = profession.t, list = Crafting.analyze(profession.list, ctx) }
    end
    return output
end

local function playerFaction(options)
    local value = type(options) == "table" and options.faction or nil
    if value == nil then
        local ok, team = addon.Compat.call("UnitFactionGroup", "player")
        if ok then value = team end
    end
    if value == "Alliance" or value == "A" then return "A" end
    if value == "Horde" or value == "H" then return "H" end
    return "N"
end

local function factionCompatible(entry, faction)
    local f = type(entry) == "table" and entry.f or nil
    return f == "N" or f == faction
end

local function chooseVendor(recipe, faction)
    local best, bestPrice
    for _, vendor in ipairs(type(recipe.v) == "table" and recipe.v or {}) do
        if type(vendor) == "table" and factionCompatible(vendor, faction) then
            local price = tonumber(vendor.p)
            if not best then best, bestPrice = vendor, price end
            if price and price > 0 and (not bestPrice or bestPrice <= 0 or price < bestPrice) then
                best, bestPrice = vendor, price
            end
        end
    end
    return best
end

local function chooseTrainer(profKey, req, faction)
    local catalog = addon.RecipesCatalog
    local list = catalogEntry(catalog and catalog.trainers, profKey)
    if type(list) ~= "table" then return nil end
    req = tonumber(req) or 0
    local best, bestMax
    for _, trainer in ipairs(list) do
        if type(trainer) == "table" and factionCompatible(trainer, faction) then
            local max = tonumber(trainer.max) or 0
            if max >= req and (not best or max > bestMax) then best, bestMax = trainer, max end
        end
    end
    if best then return best end
    for _, trainer in ipairs(list) do
        if type(trainer) == "table" and factionCompatible(trainer, faction) then
            local max = tonumber(trainer.max) or 0
            if not best or max > bestMax then best, bestMax = trainer, max end
        end
    end
    return best
end

-- Recetas de la profesión que el personaje aún no ha aprendido, con cómo y cuánto cuesta
-- conseguirlas (vendedor, instructor, plano en subasta o botín) y su rentabilidad.
function Crafting.missingRecipes(db, houseKey, characterName, profKey, now, options)
    options = type(options) == "table" and options or {}
    local catalog = addon.RecipesCatalog
    local recipes = catalogEntry(catalog and catalog.recipes, profKey)
    if type(recipes) ~= "table" then return {} end
    local base, saved = pricingContext(db, houseKey, characterName, now, options)
    local profession = catalogEntry(saved, profKey)
    local learned = type(profession) == "table" and type(profession.list) == "table" and profession.list or {}
    local skill = tonumber(profession and profession.skill) or tonumber(options.skill) or 0
    local faction = playerFaction(options)
    local window = tonumber(options.skillWindow) or 50
    local limit
    if options.all ~= true then limit = skill + window end
    local ctx = contextWithSkill(base, skill)
    local list = {}
    for id, recipe in pairs(recipes) do
        if type(recipe) == "table" then
            local numericID = tonumber(id)
            local already = learned[id] ~= nil or learned[tostring(id)] ~= nil
                or (numericID and (learned[numericID] ~= nil or learned[tostring(numericID)] ~= nil))
            local req = tonumber(recipe.req) or 0
            if not already and (limit == nil or req <= limit) then
                local result = Crafting.evaluate(id, recipe, ctx)
                local gray = tonumber(recipe.gr) or tonumber(recipe.gray) or 0
                local profit = tonumber(result.profit) or 0
                if not (gray <= skill and profit <= 0) then
                    local acquireVia, acquireCost, vendor, trainer
                    if recipe.src == "V" then
                        vendor = chooseVendor(recipe, faction)
                        if vendor then
                            acquireVia = "vendor"
                            acquireCost = tonumber(vendor.p) or tonumber(recipe.bp) or 0
                        elseif recipe.plan then
                            acquireVia = "ah"
                            local planAh = base.ah and base.ah(recipe.plan)
                            acquireCost = planAh and planAh.min or nil
                        else
                            acquireVia, acquireCost = "drop", nil
                        end
                    elseif recipe.src == "T" then
                        acquireVia, acquireCost = "trainer", 0
                        trainer = chooseTrainer(profKey, req, faction)
                    elseif recipe.src == "A" then
                        acquireVia = "ah"
                        local planAh = recipe.plan and base.ah and base.ah(recipe.plan)
                        acquireCost = planAh and planAh.min or nil
                    else
                        acquireVia, acquireCost = "drop", nil
                    end
                    result.learned = false
                    result.src = recipe.src
                    result.plan = recipe.plan
                    result.acquireVia = acquireVia
                    result.acquireCost = acquireCost
                    result.vendor = vendor
                    result.trainer = trainer
                    result.req = tonumber(recipe.req) or 0
                    result.yellow = tonumber(recipe.y)
                    result.green = tonumber(recipe.g)
                    result.gray = tonumber(recipe.gr) or tonumber(recipe.gray)
                    result.canLearnNow = skill >= result.req
                    local skillUseful = result.req <= skill + 25 and (result.gray or 0) > skill
                    if profit > 0 and skillUseful then result.roiReason = "both"
                    elseif profit > 0 then result.roiReason = "gold"
                    else result.roiReason = "skill" end
                    if profit > 0 and acquireCost and acquireCost > 0 then
                        result.breakEven = math.ceil(acquireCost / profit)
                    end
                    if result.status == "ok" and (result.gray or 0) > skill then
                        local chance = Crafting.skillChance(math.max(skill, result.req), result.req,
                            result.yellow or result.req, result.green or result.yellow or result.req, result.gray)
                        if chance > 0 then
                            result.chance = chance
                            result.perPoint = math.floor(profit / chance)
                        end
                    end
                    list[#list + 1] = result
                end
            end
        end
    end
    table.sort(list, function(a, b)
        local aok, bok = a.status == "ok", b.status == "ok"
        if aok ~= bok then return aok end
        if aok then
            local ag = a.canLearnNow and (tonumber(a.profit) or 0) > 0
            local bg = b.canLearnNow and (tonumber(b.profit) or 0) > 0
            if ag ~= bg then return ag end
            if ag then
                local ap, bp = tonumber(a.profit) or 0, tonumber(b.profit) or 0
                if ap ~= bp then return ap > bp end
            else
                local askill = (tonumber(a.req) or 0) <= skill + 25 and (tonumber(a.gray) or 0) > skill
                local bskill = (tonumber(b.req) or 0) <= skill + 25 and (tonumber(b.gray) or 0) > skill
                if askill ~= bskill then return askill end
                if askill then
                    local ap, bp = tonumber(a.perPoint) or -math.huge, tonumber(b.perPoint) or -math.huge
                    if ap ~= bp then return ap > bp end
                else
                    local ap, bp = tonumber(a.req) or 0, tonumber(b.req) or 0
                    if ap ~= bp then return ap < bp end
                end
            end
        else
            local ap, bp = tonumber(a.req) or 0, tonumber(b.req) or 0
            if ap ~= bp then return ap < bp end
        end
        return tostring(a.id) < tostring(b.id)
    end)
    return list
end

return Crafting
