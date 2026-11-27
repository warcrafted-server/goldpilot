local _, addon = ...

local Market = {}
addon.Market = Market
Market.staleAfter = 10800

local function read(root, key)
    local ok, value = pcall(function() return root[key] end)
    if ok then return value end
end

local function countItems(items)
    if type(items) ~= "table" then return 0 end
    local count = 0
    local ok = pcall(function() for _ in pairs(items) do count = count + 1 end end)
    if not ok then return 0 end
    return count
end

function Market.status()
    local data = read(_G, "GoldPilotMarket")
    local result = { loaded = type(data) == "table", valid = false, houses = {} }
    if not result.loaded then return result end
    result.format = read(data, "format")
    result.generated = tonumber(read(data, "generated"))
    result.valid = result.format == 1
    if not result.valid then return result end
    local houses = read(data, "houses")
    if type(houses) ~= "table" then return result end
    for _, key in ipairs({ "Alliance", "Horde" }) do
        local house = read(houses, key)
        local t = type(house) == "table" and tonumber(read(house, "t")) or nil
        if t ~= nil then result.houses[key] = { t = t, items = countItems(read(house, "items")) } end
    end
    return result
end

function Market.age(houseKey, now)
    if addon.Settings and addon.Settings.get("appPrices") == false then return nil end
    local status = Market.status()
    local house = status.valid and status.houses[houseKey]
    if not house then return nil end
    local current = tonumber(now)
    if not current then
        local ok, value = addon.Compat.call("time")
        if not ok then return nil end
        current = tonumber(value)
    end
    return math.max(0, current - house.t)
end

function Market.reload()
    local ok, combat = addon.Compat.call("InCombatLockdown")
    if ok and combat then addon.Log:info(addon.L.COMBAT_BLOCKED); return false end
    if addon.Compat.has("C_UI.Reload") then return addon.Compat.call("C_UI.Reload") end
    return addon.Compat.call("ReloadUI")
end

function Market.get(houseKey, itemKey)
    if addon.Settings and addon.Settings.get("appPrices") == false then return nil end
    local data = read(_G, "GoldPilotMarket")
    if type(data) ~= "table" or read(data, "format") ~= 1 then return nil end
    local houses = read(data, "houses")
    local house = type(houses) == "table" and read(houses, houseKey) or nil
    if type(house) ~= "table" then return nil end
    local timestamp = tonumber(read(house, "t"))
    if not timestamp then return nil end
    local items = read(house, "items")
    if type(items) ~= "table" then return nil end
    local key = itemKey
    if type(key) == "string" and string.match(key, "^%d+$") then key = tonumber(key) end
    local encoded = read(items, key)
    if type(encoded) ~= "string" then return nil end
    local fields = {}
    for value in string.gmatch(encoded .. ":", "(.-):") do fields[#fields + 1] = value end
    if #fields ~= 6 then return nil end
    local min, p50, qty, d7, rate, cover = unpack(fields)
    if not string.match(min, "^%d+$") or not string.match(p50, "^%d+$")
        or not string.match(qty, "^%d+$") or not string.match(d7, "^%d+$")
        or not string.match(rate, "^%d+%.?%d*$") or not string.match(cover, "^%d+$") then return nil end
    min, p50, qty, d7, rate, cover = tonumber(min), tonumber(p50), tonumber(qty), tonumber(d7), tonumber(rate), tonumber(cover)
    if not min or not p50 or p50 <= 0 or not qty or not d7 or not rate or not cover then return nil end
    return { t = timestamp, min = min, p50 = p50, qty = qty, d7 = d7, rate = rate, cover = cover }
end
