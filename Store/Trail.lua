local _, addon = ...

local Trail = {}
addon.Trail = Trail

Trail.size = 100
local EMPTY = string.rep("0", 2500)
local hex = "0123456789abcdef"

local function mapKey(value)
    value = tonumber(value)
    if value and value > 0 and value == math.floor(value) then return value end
    return nil
end

function Trail.cell(x, y)
    x, y = tonumber(x), tonumber(y)
    if not x or not y or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    local col, row = math.min(99, math.floor(x * 100)), math.min(99, math.floor(y * 100))
    return col, row
end

local function read(map)
    if type(map) ~= "string" or #map ~= 2500 or not string.match(map, "^[0-9a-f]+$") then
        return EMPTY
    end
    return map
end

function Trail.mark(db, mapID, x, y, prevX, prevY)
    mapID = mapKey(mapID)
    local col, row = Trail.cell(x, y)
    if not mapID or not col or type(db) ~= "table" then return 0 end
    local cells = { { col, row } }
    local oldCol, oldRow = Trail.cell(prevX, prevY)
    if oldCol then
        local dx, dy = col - oldCol, row - oldRow
        local distance = math.max(math.abs(dx), math.abs(dy))
        if distance >= 2 and distance <= 5 then
            for step = 1, distance - 1 do
                cells[#cells + 1] = { oldCol + math.floor(dx * step / distance + 0.5),
                    oldRow + math.floor(dy * step / distance + 0.5) }
            end
        end
    end
    db.trail = type(db.trail) == "table" and db.trail or {}
    local original = db.trail[mapID]
    local map = read(original)
    local chars, changed = {}, 0
    for i = 1, #map do chars[i] = string.sub(map, i, i) end
    for _, cell in ipairs(cells) do
        local index = cell[2] * 100 + cell[1]
        local position, bit = math.floor(index / 4) + 1, 2 ^ (index % 4)
        local value = tonumber(chars[position], 16)
        if math.floor(value / bit) % 2 == 0 then
            value = value + bit
            chars[position] = string.sub(hex, value + 1, value + 1)
            changed = changed + 1
        end
    end
    if changed > 0 or original ~= map then db.trail[mapID] = table.concat(chars) end
    return changed
end

function Trail.walked(db, mapID)
    mapID = mapKey(mapID)
    local maps = type(db) == "table" and type(db.trail) == "table" and db.trail or nil
    local map = maps and maps[mapID]
    if type(map) ~= "string" or #map ~= 2500 or not string.match(map, "^[0-9a-f]+$") then return nil end
    local result
    for position = 1, 2500 do
        local value = tonumber(string.sub(map, position, position), 16)
        if value ~= 0 then
            result = result or {}
            local base = (position - 1) * 4
            for bit = 0, 3 do
                if math.floor(value / (2 ^ bit)) % 2 == 1 then result[base + bit] = true end
            end
        end
    end
    return result
end

return Trail
