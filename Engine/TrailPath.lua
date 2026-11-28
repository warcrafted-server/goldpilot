local _, addon = ...

local TrailPath = {}
addon.TrailPath = TrailPath

local SIZE = 100

local function cell(x, y)
    x, y = tonumber(x), tonumber(y)
    if not x or not y or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    return math.min(99, math.floor(x * SIZE)), math.min(99, math.floor(y * SIZE))
end

local function distance(dx, dy, cellWidth, cellHeight)
    dx, dy = dx * cellWidth, dy * cellHeight
    return math.sqrt(dx * dx + dy * dy)
end

local function heapLess(a, b)
    if a.f ~= b.f then return a.f < b.f end
    if a.h ~= b.h then return a.h < b.h end
    return a.index < b.index
end

local function push(heap, value)
    local index = #heap + 1
    heap[index] = value
    while index > 1 do
        local parent = math.floor(index / 2)
        if not heapLess(heap[index], heap[parent]) then break end
        heap[index], heap[parent] = heap[parent], heap[index]
        index = parent
    end
end

local function pop(heap)
    local first = heap[1]
    local last = table.remove(heap)
    if #heap > 0 then
        heap[1] = last
        local index = 1
        while true do
            local left, right = index * 2, index * 2 + 1
            local best = index
            if left <= #heap and heapLess(heap[left], heap[best]) then best = left end
            if right <= #heap and heapLess(heap[right], heap[best]) then best = right end
            if best == index then break end
            heap[index], heap[best] = heap[best], heap[index]
            index = best
        end
    end
    return first
end

local function route(startCol, startRow, endCol, endRow, walked, cellWidth, cellHeight)
    local startIndex, endIndex = startRow * SIZE + startCol, endRow * SIZE + endCol
    if startIndex == endIndex then return { startIndex } end
    local minCol, maxCol = math.max(0, math.min(startCol, endCol) - 20), math.min(99, math.max(startCol, endCol) + 20)
    local minRow, maxRow = math.max(0, math.min(startRow, endRow) - 20), math.min(99, math.max(startRow, endRow) + 20)
    local g, came, closed = { [startIndex] = 0 }, {}, {}
    local function heuristic(index)
        local col, row = index % SIZE, math.floor(index / SIZE)
        return distance(endCol - col, endRow - row, cellWidth, cellHeight)
    end
    local heap = {}
    local firstH = heuristic(startIndex)
    push(heap, { index = startIndex, f = firstH, h = firstH })
    local offsets = { -1, -1, 0, -1, 1, -1, -1, 0, 1, 0, -1, 1, 0, 1, 1, 1 }
    while #heap > 0 do
        local current = pop(heap)
        local index = current.index
        if not closed[index] then
            if index == endIndex then
                local result = { endIndex }
                while result[#result] ~= startIndex do result[#result + 1] = came[result[#result]] end
                local reversed = {}
                for i = #result, 1, -1 do reversed[#reversed + 1] = result[i] end
                return reversed
            end
            closed[index] = true
            local col, row = index % SIZE, math.floor(index / SIZE)
            for offset = 1, #offsets, 2 do
                local nextCol, nextRow = col + offsets[offset], row + offsets[offset + 1]
                if nextCol >= minCol and nextCol <= maxCol and nextRow >= minRow and nextRow <= maxRow then
                    local nextIndex = nextRow * SIZE + nextCol
                    if not closed[nextIndex] then
                        local step = distance(nextCol - col, nextRow - row, cellWidth, cellHeight)
                        local multiplier = walked[index] and walked[nextIndex] and 1 or 3
                        local tentative = g[index] + step * multiplier
                        if g[nextIndex] == nil or tentative < g[nextIndex] - 1e-9 then
                            g[nextIndex], came[nextIndex] = tentative, index
                            local h = heuristic(nextIndex)
                            push(heap, { index = nextIndex, h = h, f = tentative + h })
                        end
                    end
                end
            end
        end
    end
    return { startIndex, endIndex }
end

local function segments(stops, cells, walked, cellWidth, cellHeight)
    local points = { { x = stops[1].x, y = stops[1].y, cell = cells[1] } }
    for index = 2, #cells - 1 do
        local cellIndex = cells[index]
        points[#points + 1] = { x = (cellIndex % SIZE + 0.5) / SIZE,
            y = (math.floor(cellIndex / SIZE) + 0.5) / SIZE, cell = cellIndex }
    end
    points[#points + 1] = { x = stops[2].x, y = stops[2].y, cell = cells[#cells] }
    local output, run = {}, nil
    for index = 1, #points - 1 do
        local first, last = points[index], points[index + 1]
        local col1, row1 = first.cell % SIZE, math.floor(first.cell / SIZE)
        local col2, row2 = last.cell % SIZE, math.floor(last.cell / SIZE)
        local dx, dy = col2 - col1, row2 - row1
        local divisor = math.max(math.abs(dx), math.abs(dy))
        if divisor > 0 then dx, dy = dx / divisor, dy / divisor end
        local isWalked = walked[first.cell] == true and walked[last.cell] == true
        local same = run and run.dx == dx and run.dy == dy and run.walked == isWalked
        if same then
            run.x2, run.y2 = last.x, last.y
        else
            run = { x1 = first.x, y1 = first.y, x2 = last.x, y2 = last.y,
                walked = isWalked, dx = dx, dy = dy }
            output[#output + 1] = run
        end
    end
    local yards, unknownYards = 0, 0
    for _, segment in ipairs(output) do
        local length = distance(segment.x2 - segment.x1, segment.y2 - segment.y1,
            cellWidth * SIZE, cellHeight * SIZE)
        yards = yards + length
        if not segment.walked then unknownYards = unknownYards + length end
        segment.dx, segment.dy = nil, nil
    end
    return output, yards, unknownYards
end

function TrailPath.legs(stops, walked, opts)
    local result = {}
    if type(stops) ~= "table" or #stops < 2 then return result end
    opts = opts or {}
    local width = tonumber(opts.width) or 4000
    if width <= 0 then width = 4000 end
    local height = tonumber(opts.height) or width / 1.5
    if height <= 0 then height = width / 1.5 end
    walked = type(walked) == "table" and walked or {}
    local cellWidth, cellHeight = width / SIZE, height / SIZE
    for index, stop in ipairs(stops) do
        local following = stops[index % #stops + 1]
        local x1, y1, x2, y2 = tonumber(stop.x), tonumber(stop.y), tonumber(following.x), tonumber(following.y)
        local col1, row1 = cell(x1, y1)
        local col2, row2 = cell(x2, y2)
        if col1 and col2 then
            local cells = route(col1, row1, col2, row2, walked, cellWidth, cellHeight)
            local lines, yards, unknownYards = segments({ { x = x1, y = y1 }, { x = x2, y = y2 } },
                cells, walked, cellWidth, cellHeight)
            result[#result + 1] = { segments = lines, yards = yards, unknownYards = unknownYards,
                unknown = unknownYards > 100 }
        end
    end
    return result
end

return TrailPath
