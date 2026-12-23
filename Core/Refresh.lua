local _, addon = ...

local Refresh = { cache = {}, pending = {} }
addon.Refresh = Refresh

local function clock()
    local ok, value = addon.Compat.call("time")
    return ok and tonumber(value) or 0
end

function Refresh.invalidate(tab)
    if tab then Refresh.cache[tab] = nil else Refresh.cache = {} end
end

function Refresh.cached(tab, key, cause, build)
    local entries = Refresh.cache[tab]
    if not entries then entries = {}; Refresh.cache[tab] = entries end
    local entry, now = entries[key], clock()
    if entry and now - entry.time < 60 then return entry.value end
    local value = build()
    entries[key] = { time = now, value = value }
    GoldPilotDB = GoldPilotDB or {}
    if type(GoldPilotDB.diag) ~= "table" then GoldPilotDB.diag = {} end
    local stats = GoldPilotDB.diag.refreshes
    if type(stats) ~= "table" then stats = {}; GoldPilotDB.diag.refreshes = stats end
    local tabStats = stats[tab]
    if type(tabStats) ~= "table" then tabStats = {}; stats[tab] = tabStats end
    cause = tostring(cause or "refresh")
    if tabStats[cause] == nil then
        local count = 0
        for _ in pairs(tabStats) do count = count + 1 end
        if count >= 12 then cause = "other" end
    end
    tabStats[cause] = (tonumber(tabStats[cause]) or 0) + 1
    return value
end

function Refresh.schedule(tab, cause, callback)
    local pending = Refresh.pending[tab]
    if pending then pending:cancel() end
    Refresh.pending[tab] = addon.Timer.after(0.1, function()
        Refresh.pending[tab] = nil
        callback(cause)
    end, "refresh-" .. tab)
end

return Refresh
