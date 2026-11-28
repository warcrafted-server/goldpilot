local _, addon = ...

local Routes = {}
addon.Routes = Routes

Routes.defaults = { merge = 0.008, maxStops = 24,
    maxPoints = 600, aspect = 1.5, speed = 7, gatherSeconds = 3, reachYards = 45, cellYards = 60,
    minSeconds = 300, maxSeconds = 900, keepRate = 0.9, seeds = 5, densityYards = 150,
    seedGapYards = 300, nominalWidth = 4000 }

local kindCache

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if not ok then return nil end
    return value
end

local function sortedKeys(t)
    local keys = {}
    for key in pairs(t or {}) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b)
        local an, bn = tonumber(a), tonumber(b)
        if an and bn and an ~= bn then return an < bn end
        if an and not bn then return true end
        if bn and not an then return false end
        return tostring(a) < tostring(b)
    end)
    return keys
end

local function aspectOf(opts)
    local aspect = tonumber(opts and opts.aspect) or Routes.defaults.aspect
    if aspect <= 0 then return Routes.defaults.aspect end
    return aspect
end

local function classifyItems(items, classify)
    if type(classify) ~= "function" or type(items) ~= "table" then return nil end
    for _, key in ipairs(sortedKeys(items)) do
        local kind = call(classify, key)
        if kind == "herb" or kind == "ore" then return kind end
    end
    return nil
end

local function objectKind(object, node, seed, kinds, classify)
    local known = kinds[object]
    if known and known.kind then return known.kind end
    if seed and (seed.kind == "herb" or seed.kind == "ore") then return seed.kind end
    if node then return classifyItems(node.items, classify) end
    return nil
end

local function perGather(node, itemID, unit)
    if type(node) == "table" and type(node.items) == "table"
        and (tonumber(node.gathers) or 0) > 0 then
        local total, any = 0, false
        for _, key in ipairs(sortedKeys(node.items)) do
            local amount = tonumber(node.items[key]) or 0
            if amount > 0 then
                any = true
                local price = tonumber(call(unit, key))
                if price then total = total + price * amount end
            end
        end
        if not any then return nil end
        return total / node.gathers
    end
    if not itemID then return nil end
    return tonumber(call(unit, itemID))
end

local function allowed(kind, skill, skills)
    if type(skills) ~= "table" or skills.known ~= true then return true end
    local level = tonumber(skills[kind])
    if skill then return level ~= nil and level >= skill end
    return level ~= nil
end

local function parseSeed(value)
    local points = {}
    if type(value) ~= "string" then return points end
    for pair in string.gmatch(value, "[^;]+") do
        local x, y = string.match(pair, "^%s*([^,]+),([^,]+)%s*$")
        x, y = tonumber(x), tonumber(y)
        if x and y then points[#points + 1] = { x = x / 10000, y = y / 10000 } end
    end
    return points
end

local function merged(own, object, x, y, aspect, merge)
    local list = own[object]
    if not list then return false end
    for _, point in ipairs(list) do
        local dx, dy = point.x - x, (point.y - y) / aspect
        if dx * dx + dy * dy <= merge * merge then return true end
    end
    return false
end

function Routes.kinds()
    if kindCache then return kindCache end
    kindCache = {}
    local seeds = addon.DataNodeSeeds
    if type(seeds) ~= "table" then return kindCache end
    for _, line in ipairs(seeds) do
        if type(line) == "string" then
            local tipo, object, item = string.match(line, "^([^;]*);([^;]*);([^;]*)")
            local kind = tipo == "hierba" and "herb" or tipo == "mineral" and "ore" or nil
            object = tonumber(object)
            if kind and object and object > 0 and object == math.floor(object) then
                local entry = kindCache[object]
                if not entry then
                    entry = { kind = kind }
                    kindCache[object] = entry
                end
                item = tonumber(item)
                if not entry.itemID and item and item > 0 then entry.itemID = item end
            end
        end
    end
    return kindCache
end

function Routes.points(db, mapID, opts)
    opts = opts or {}
    local stats = { own = 0, seed = 0, unpriced = 0, skill = 0 }
    local aspect = aspectOf(opts)
    local merge = Routes.defaults.merge
    local kinds = Routes.kinds()
    local id = tonumber(mapID)
    local nodes = type(db) == "table" and type(db.nodes) == "table" and id
        and (db.nodes[id] or db.nodes[tostring(id)]) or nil
    local seedMap = type(opts.spots) == "table" and id
        and (opts.spots[id] or opts.spots[tostring(id)]) or nil
    local points, own = {}, {}
    local sequence = 0

    local function add(point)
        sequence = sequence + 1
        point._sequence = sequence
        point._rank = point.source == "own" and 1 or 2
        points[#points + 1] = point
        if point.source == "own" then
            own[point.object] = own[point.object] or {}
            table.insert(own[point.object], point)
        end
    end

    for _, key in ipairs(sortedKeys(nodes)) do
        local node = nodes[key]
        local object = tonumber(key) or key
        if type(node) == "table" then
            local seed = seedMap and (seedMap[object] or seedMap[key]) or nil
            local kind = objectKind(object, node, seed, kinds, opts.classify)
            if kind and (not opts.kind or opts.kind == kind) then
                local spots = node.spots or {}
                if allowed(kind, tonumber(seed and seed.skill), opts.skills) then
                    local value = perGather(node, kinds[object] and kinds[object].itemID, opts.unit)
                    if value and value > 0 then
                        for _, spot in ipairs(spots) do
                            local x, y = tonumber(spot.x), tonumber(spot.y)
                            if x and y then
                                local px, py = x / 10000, y / 10000
                                local factor = tonumber(call(opts.factor, px, py)) or 1
                                add({ x = px, y = py, object = object, kind = kind, weight = value * factor,
                                    n = tonumber(spot.n) or 1, source = "own" })
                            end
                        end
                    else
                        stats.unpriced = stats.unpriced + #spots
                    end
                else
                    stats.skill = stats.skill + #spots
                end
            end
        end
    end

    for _, key in ipairs(sortedKeys(seedMap)) do
        local seed = seedMap[key]
        local object = tonumber(key) or key
        if type(seed) == "table" then
            local node = nodes and (nodes[object] or nodes[key]) or nil
            local kind = objectKind(object, node, seed, kinds, opts.classify)
            if kind and (not opts.kind or opts.kind == kind) then
                local list = parseSeed(seed.p)
                if allowed(kind, tonumber(seed.skill), opts.skills) then
                    local value = perGather(node, kinds[object] and kinds[object].itemID, opts.unit)
                    if value and value > 0 then
                        for _, point in ipairs(list) do
                            if not merged(own, object, point.x, point.y, aspect, merge) then
                                local factor = tonumber(call(opts.factor, point.x, point.y)) or 1
                                add({ x = point.x, y = point.y, object = object, kind = kind,
                                    weight = value * factor, n = 1, source = "seed" })
                            end
                        end
                    else
                        stats.unpriced = stats.unpriced + #list
                    end
                else
                    stats.skill = stats.skill + #list
                end
            end
        end
    end

    local function before(a, b)
        if a.weight ~= b.weight then return a.weight > b.weight end
        if a._rank ~= b._rank then return a._rank < b._rank end
        local ao, bo = tostring(a.object), tostring(b.object)
        if ao ~= bo then return ao < bo end
        if a.x ~= b.x then return a.x < b.x end
        if a.y ~= b.y then return a.y < b.y end
        return a._sequence < b._sequence
    end
    table.sort(points, before)
    while #points > Routes.defaults.maxPoints do table.remove(points) end
    for _, point in ipairs(points) do
        if point.source == "own" then stats.own = stats.own + 1 else stats.seed = stats.seed + 1 end
    end
    table.sort(points, function(a, b)
        if a._rank ~= b._rank then return a._rank < b._rank end
        local ao, bo = tostring(a.object), tostring(b.object)
        if ao ~= bo then return ao < bo end
        if a.x ~= b.x then return a.x < b.x end
        if a.y ~= b.y then return a.y < b.y end
        return a._sequence < b._sequence
    end)
    for _, point in ipairs(points) do
        point._rank, point._sequence = nil, nil
    end
    return points, stats
end

function Routes.build(points, opts)
    opts = opts or {}
    if type(points) ~= "table" then return nil end
    local list = {}
    for _, point in ipairs(points) do
        if type(point) == "table" then
            local x, y, weight = tonumber(point.x), tonumber(point.y), tonumber(point.weight)
            if x and y and weight then
                list[#list + 1] = { x = x, y = y, weight = weight, object = point.object, kind = point.kind }
            end
        end
    end
    if #list < 3 then return nil end
    local defaults = Routes.defaults
    local aspect = aspectOf(opts)
    local width = tonumber(opts.width)
    if not width or width <= 0 then width = defaults.nominalWidth end
    local speed = tonumber(opts.speed)
    if not speed or speed <= 0 then speed = defaults.speed end
    local height = width / aspect
    local walked = type(opts.walked) == "table" and next(opts.walked) and opts.walked or nil
    for _, point in ipairs(list) do point.X, point.Y = point.x * width, point.y * height end

    local buckets, rows = {}, {}
    local cellSize = defaults.cellYards
    for _, point in ipairs(list) do
        local col, row = math.floor(point.X / cellSize), math.floor(point.Y / cellSize)
        local key = col .. ":" .. row
        local cell = buckets[key]
        if not cell then
            cell = { col = col, row = row, weight = 0, count = 0, objects = {}, points = {}, pointWeights = {}, X = 0, Y = 0 }
            buckets[key] = cell
            rows[#rows + 1] = cell
        end
        cell.weight, cell.count = cell.weight + point.weight, cell.count + 1
        cell.X, cell.Y = cell.X + point.X * point.weight, cell.Y + point.Y * point.weight
        if point.object ~= nil then cell.objects[point.object] = (cell.objects[point.object] or 0) + 1 end
        cell.points[#cell.points + 1] = { x = point.x, y = point.y, object = point.object, kind = point.kind }
        cell.pointWeights[#cell.pointWeights + 1] = point.weight
    end
    table.sort(rows, function(a, b) if a.row ~= b.row then return a.row < b.row end return a.col < b.col end)
    for _, cell in ipairs(rows) do
        if cell.weight ~= 0 then
            cell.X, cell.Y = cell.X / cell.weight, cell.Y / cell.weight
        else
            cell.X, cell.Y = 0, 0
            for _, point in ipairs(cell.points) do
                cell.X, cell.Y = cell.X + point.x * width / cell.count, cell.Y + point.y * height / cell.count
            end
        end
    end
    local function distance(a, b)
        local dx, dy = a.X - b.X, a.Y - b.Y
        return math.sqrt(dx * dx + dy * dy)
    end
    local penalizedDistance = distance
    if walked then
        local cache = {}
        penalizedDistance = function(a, b)
            local first, second = a.routeIndex, b.routeIndex
            if first > second then first, second = second, first end
            local row = cache[first]
            if not row then row = {}; cache[first] = row end
            local cached = row[second]
            if cached then return cached end
            local actual = distance(a, b)
            local steps = math.max(1, math.ceil(actual / (width / 100)))
            local unknown = 0
            for sample = 0, steps do
                local t = sample / steps
                local x = a.X + (b.X - a.X) * t
                local y = a.Y + (b.Y - a.Y) * t
                local col = math.min(99, math.max(0, math.floor(x / width * 100)))
                local rowIndex = math.min(99, math.max(0, math.floor(y / height * 100)))
                if not walked[rowIndex * 100 + col] then unknown = unknown + 1 end
            end
            cached = actual * (1 + 0.5 * unknown / (steps + 1))
            row[second] = cached
            return cached
        end
    end
    for index, cell in ipairs(rows) do cell.routeIndex = index end
    local densityRadius2 = defaults.densityYards * defaults.densityYards
    local seeds = {}
    for i, cell in ipairs(rows) do
        local density = 0
        for _, other in ipairs(rows) do
            local dx, dy = cell.X - other.X, cell.Y - other.Y
            if dx * dx + dy * dy <= densityRadius2 then density = density + other.weight end
        end
        seeds[#seeds + 1] = { index = i, density = density }
    end
    table.sort(seeds, function(a, b)
        if math.abs(a.density - b.density) > 1e-12 then return a.density > b.density end
        return a.index < b.index
    end)
    local selected = {}
    for _, candidate in ipairs(seeds) do
        local separated = true
        for _, index in ipairs(selected) do
            if distance(rows[candidate.index], rows[index]) < defaults.seedGapYards then separated = false; break end
        end
        if separated then
            selected[#selected + 1] = candidate.index
            if #selected >= defaults.seeds then break end
        end
    end

    local function measured(order, edgeDistance)
        local total = 0
        for i = 1, #order do total = total + edgeDistance(rows[order[i]], rows[order[i % #order + 1]]) end
        return total
    end
    local function twoOpt(order)
        local count = #order
        for _ = 1, 50 do
            local bestDelta, bestI, bestJ = -1e-9
            for i = 1, count do
                for j = i + 1, count do
                    if not (i == 1 and j == count) then
                        local prev, first = rows[order[(i - 2) % count + 1]], rows[order[i]]
                        local last, following = rows[order[j]], rows[order[j % count + 1]]
                        local change = penalizedDistance(prev, last) + penalizedDistance(first, following)
                            - penalizedDistance(prev, first) - penalizedDistance(last, following)
                        if change < bestDelta then bestDelta, bestI, bestJ = change, i, j end
                    end
                end
            end
            if not bestI then break end
            while bestI < bestJ do order[bestI], order[bestJ] = order[bestJ], order[bestI]; bestI, bestJ = bestI + 1, bestJ - 1 end
        end
        return order
    end

    local bestRoute
    for _, seed in ipairs(selected) do
        local order, included, nodeCount, weight, length = { seed }, { [seed] = true }, rows[seed].count,
            rows[seed].weight, 0
        while #order < defaults.maxStops do
            local candidates = {}
            for index, cell in ipairs(rows) do
                if not included[index] then
                    local bestDelta, bestPosition
                    if #order == 0 then bestDelta, bestPosition = 0, 1
                    else
                        for position = 1, #order + 1 do
                            local previous = rows[order[(position - 2) % #order + 1]]
                            local following = rows[order[(position - 1) % #order + 1]]
                            local delta = penalizedDistance(previous, cell) + penalizedDistance(cell, following)
                                - penalizedDistance(previous, following)
                            if not bestDelta or delta < bestDelta - 1e-12 then bestDelta, bestPosition = delta, position end
                        end
                    end
                    local deltaTime = bestDelta / speed
                        + defaults.gatherSeconds * cell.count
                    local rate = cell.weight / deltaTime
                    candidates[#candidates + 1] = { index = index, position = bestPosition, delta = bestDelta,
                        rate = rate, deltaTime = deltaTime }
                end
            end
            table.sort(candidates, function(a, b)
                if math.abs(a.rate - b.rate) > 1e-12 then return a.rate > b.rate end
                return a.index < b.index
            end)
            local chosen
            for _, candidate in ipairs(candidates) do
                local cell = rows[candidate.index]
                local newLength = length + candidate.delta
                local newWeight = weight + cell.weight
                local newNodes = nodeCount + cell.count
                local time = newLength / speed + defaults.gatherSeconds * newNodes
                local oldRate = weight / math.max(length / speed
                    + defaults.gatherSeconds * nodeCount, defaults.minSeconds)
                local newRate = newWeight / math.max(time, defaults.minSeconds)
                if #order < 3 or (time <= defaults.maxSeconds and newRate >= defaults.keepRate * oldRate) then
                    chosen = candidate
                    break
                end
            end
            if not chosen then break end
            table.insert(order, chosen.position, chosen.index)
            included[chosen.index] = true
            local cell = rows[chosen.index]
            length, weight, nodeCount = length + chosen.delta, weight + cell.weight, nodeCount + cell.count
        end
        if #order >= 3 then
            twoOpt(order)
            length = measured(order, distance)
            local choiceLength = measured(order, penalizedDistance)
            local covered, coveredWeight, coveredCount = {}, 0, 0
            for _, index in ipairs(order) do
                covered[index] = true
                coveredWeight, coveredCount = coveredWeight + rows[index].weight, coveredCount + rows[index].count
            end
            local function pointDistance(px, py, a, b)
                local dx, dy = b.X - a.X, b.Y - a.Y
                local t = 0
                local denom = dx * dx + dy * dy
                if denom > 0 then t = math.max(0, math.min(1, ((px - a.X) * dx + (py - a.Y) * dy) / denom)) end
                local ex, ey = px - (a.X + t * dx), py - (a.Y + t * dy)
                return math.sqrt(ex * ex + ey * ey)
            end
            local extraTime = 0
            for index, cell in ipairs(rows) do
                if not covered[index] then
                    for pointIndex, point in ipairs(cell.points) do
                        local px, py, nearest = point.x * width, point.y * height, math.huge
                        for i = 1, #order do
                            local d = pointDistance(px, py, rows[order[i]], rows[order[i % #order + 1]])
                            if d < nearest then nearest = d end
                        end
                        if nearest <= defaults.reachYards then
                            coveredWeight = coveredWeight + cell.pointWeights[pointIndex]
                            coveredCount = coveredCount + 1
                            extraTime = extraTime + defaults.gatherSeconds + 2 * nearest / speed
                        end
                    end
                end
            end
            local time = length / speed + defaults.gatherSeconds * nodeCount + extraTime
            local choiceTime = choiceLength / speed + defaults.gatherSeconds * nodeCount + extraTime
            local score = coveredWeight / math.max(walked and choiceTime or time, defaults.minSeconds)
            if not bestRoute or score > bestRoute.score + 1e-12 then
                local output = {}
                for _, index in ipairs(order) do
                    local cell = rows[index]
                    output[#output + 1] = { x = cell.X / width, y = cell.Y / height, weight = cell.weight,
                        count = cell.count, objects = cell.objects, points = cell.points }
                end
                bestRoute = { score = score, stops = output, length = length / width, weight = coveredWeight,
                    points = coveredCount, minutes = time / 60,
                    goldPerHour = coveredWeight / math.max(time, defaults.minSeconds) * 3600 }
            end
        end
    end
    return bestRoute
end
