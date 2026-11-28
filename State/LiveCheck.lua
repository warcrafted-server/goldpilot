local _, addon = ...

addon.LiveCheck = { REFRESH = 20, FRESH = 60, TIMEOUT = 8, wanted = {}, results = {}, pending = nil }
local LiveCheck = addon.LiveCheck
local OWNER = "live-check"
local ticket = 0

local function now()
    local ok, value = addon.Compat.call("time")
    return ok and tonumber(value) or 0
end

local function api(path, ...)
    local ok, value = addon.Compat.call(path, ...)
    if ok then return value end
end

function LiveCheck.read(itemID, isCommodity, itemKey)
    local listings = {}
    if isCommodity then
        local countValue = api("C_AuctionHouse.GetNumCommoditySearchResults", itemID)
        local count = math.min(50, tonumber(countValue or 0) or 0)
        for i = 1, count do
            local info = api("C_AuctionHouse.GetCommoditySearchResultInfo", itemID, i)
            if type(info) == "table" then listings[#listings + 1] = { price = info.unitPrice, qty = info.quantity, own = info.numOwnerItems } end
        end
        return addon.Deals.market(listings, isCommodity)
    end
    local countValue = api("C_AuctionHouse.GetNumItemSearchResults", itemKey)
    local count = math.min(50, tonumber(countValue or 0) or 0)
    local groups = {}
    for i = 1, count do
        local info = api("C_AuctionHouse.GetItemSearchResultInfo", itemKey, i)
        if type(info) == "table" then
            local listing = { price = info.buyoutAmount, qty = info.quantity, own = info.containsOwnerItem }
            listings[#listings + 1] = listing
            local variant = info.itemLink and addon.ItemKey.fromLink(info.itemLink, true)
            if type(variant) == "string" and string.find(variant, ":", 1, true) then
                groups[variant] = groups[variant] or {}
                groups[variant][#groups[variant] + 1] = listing
            end
        end
    end
    local current, nextPrice = addon.Deals.market(listings, isCommodity)
    local variants
    for variant, group in pairs(groups) do
        local min, nextMin = addon.Deals.market(group, false)
        if min then
            variants = variants or {}
            variants[variant] = { min = min, next = nextMin }
        end
    end
    return current, nextPrice, variants
end

function LiveCheck.get(itemID, at)
    local result = LiveCheck.results[tonumber(itemID)]
    at = tonumber(at) or now()
    if result and at - result.t <= LiveCheck.FRESH then return result end
end

local function later(delay)
    addon.Timer.cancelAll(OWNER)
    addon.Timer.after(delay, function() LiveCheck.completed = nil; LiveCheck:pump() end, OWNER)
end

function LiveCheck:candidate(at)
    local candidate, oldest
    for _, id in ipairs(self.wanted) do
        local result = self.results[id]
        if not result then return id end
        if at - result.t >= self.REFRESH and (not oldest or result.t < oldest) then candidate, oldest = id, result.t end
    end
    return candidate
end

-- Lo que el jugador tiene a la vista va antes que la cola de precios de fondo.
function LiveCheck:due()
    return self.pending ~= nil or (#self.wanted > 0 and self:candidate(now()) ~= nil)
end

function LiveCheck:pump()
    if self.pending or #self.wanted == 0 then return end
    local house = addon.AuctionHouse
    local status = house:status()
    if not house:isOpen() then return end
    if (InCombatLockdown and InCombatLockdown()) or house:busy() or house.scanning
        or status.current ~= nil then later(1); return end
    local throttleOK, ready = addon.Compat.call("C_AuctionHouse.IsThrottledMessageSystemReady")
    if throttleOK and ready == false then later(1); return end
    local candidate = self:candidate(now())
    if not candidate then later(2); return end
    local at = now()
    local key = api("C_AuctionHouse.MakeItemKey", candidate)
    if not key then self.results[candidate] = { t = at }; later(0.3); return end
    self.pending = candidate
    ticket = ticket + 1
    local currentTicket = ticket
    local sent = addon.Compat.call("C_AuctionHouse.SendSearchQuery", key, {}, false)
    if not sent then
        self.results[candidate] = { t = at }
        self.pending = nil
        later(0.3)
        return
    end
    addon.Timer.after(self.TIMEOUT, function()
        if self.pending ~= candidate or ticket ~= currentTicket then return end
        self.results[candidate] = { t = now() }
        self.pending = nil
        later(0.3)
    end, OWNER)
end

function LiveCheck.watch(ids)
    local wanted, seen = {}, {}
    for _, value in ipairs(ids or {}) do
        local id = type(value) == "number" and value or nil
        if id and id > 0 and id == math.floor(id) and not seen[id] and #wanted < 25 then
            seen[id] = true
            wanted[#wanted + 1] = id
        end
    end
    LiveCheck.wanted = wanted
    LiveCheck:pump()
end

local function receive(id, key, commodity)
    id = tonumber(id)
    if not id then return end
    local wanted = false
    for _, value in ipairs(LiveCheck.wanted) do if value == id then wanted = true; break end end
    if not wanted then return end
    local current, nextPrice, variants = LiveCheck.read(id, commodity, key)
    local result = current and { t = now(), min = current, next = nextPrice, variants = variants } or { t = now(), gone = true }
    LiveCheck.results[id] = result
    addon.Events:send("GOLDPILOT_LIVE_PRICE", id)
    if LiveCheck.pending == id then
        LiveCheck.pending = nil
        LiveCheck.completed = id
        ticket = ticket + 1
        addon.Timer.cancelAll(OWNER)
        later(0.3)
    elseif not LiveCheck.pending then
        later(0.3)
    else
        addon.Timer.after(0.3, function() LiveCheck:pump() end, OWNER)
    end
end

addon.Modules:register("live-check", { onEnable = function()
    addon.Events:subscribe("live-check", "COMMODITY_SEARCH_RESULTS_UPDATED", function(id) receive(id, nil, true) end)
    addon.Events:subscribe("live-check", "ITEM_SEARCH_RESULTS_UPDATED", function(key)
        receive(type(key) == "table" and key.itemID or key, key, false)
    end)
    addon.Events:subscribe("live-check", "AUCTION_HOUSE_CLOSED", function()
        LiveCheck.wanted, LiveCheck.pending, LiveCheck.completed = {}, nil, nil
        ticket = ticket + 1
        addon.Timer.cancelAll(OWNER)
    end)
end })

return LiveCheck
