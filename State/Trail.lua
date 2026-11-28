local _, addon = ...

local TrailRecorder = { previous = nil }
addon.TrailRecorder = TrailRecorder

local function now()
    local ok, value = addon.Compat.call("time")
    return ok and tonumber(value) or nil
end

local function enabled()
    return not addon.Settings or addon.Settings.get("trail") ~= false
end

-- Solo se registra recolectando: con sesión reciente o siguiendo una ruta.
function TrailRecorder:wanted()
    if not enabled() then return false end
    if addon.RouteFollow and addon.RouteFollow.plan ~= nil then return true end
    local current = now()
    local session = GoldPilotCharDB and GoldPilotCharDB.session
    return current ~= nil and type(session) == "table" and tonumber(session.last) ~= nil
        and current - tonumber(session.last) <= addon.Sessions.defaults.idle
end

-- El temporizador solo existe mientras hay algo que registrar; el botín y las rutas lo despiertan.
function TrailRecorder:wake()
    if (self.timer and self.timer:active()) or not self:wanted() then return false end
    self.timer = addon.Timer.every(2, function()
        self:sample()
        if not self:wanted() then self.timer = nil; return false end
    end, "trail")
    return true
end

function TrailRecorder:sample()
    local current = now()
    if not self:wanted() then self.previous = nil; return false end
    local taxiOK, taxi = addon.Compat.call("UnitOnTaxi", "player")
    local deadOK, dead = addon.Compat.call("UnitIsDeadOrGhost", "player")
    if (taxiOK and taxi) or (deadOK and dead) then self.previous = nil; return false end
    local mapOK, mapID = addon.Compat.call("C_Map.GetBestMapForUnit", "player")
    mapID = mapOK and tonumber(mapID) or nil
    if not mapID then self.previous = nil; return false end
    local pointOK, point = addon.Compat.call("C_Map.GetPlayerMapPosition", mapID, "player")
    if not pointOK or point == nil then self.previous = nil; return false end
    local x, y
    local methodOK, method = pcall(function() return point.GetXY end)
    if methodOK and type(method) == "function" then
        local called, px, py = pcall(method, point)
        if called then x, y = tonumber(px), tonumber(py) end
    end
    if x == nil then
        local okX, px = pcall(function() return point.x end)
        local okY, py = pcall(function() return point.y end)
        if okX and okY then x, y = tonumber(px), tonumber(py) end
    end
    if not x or not y or not addon.Trail.cell(x, y) then self.previous = nil; return false end
    local previous = self.previous
    local prevX, prevY
    if previous and previous.mapID == mapID and current and current - previous.time <= 5 then
        prevX, prevY = previous.x, previous.y
    end
    GoldPilotDB = GoldPilotDB or {}
    addon.Trail.mark(GoldPilotDB, mapID, x, y, prevX, prevY)
    self.previous = { mapID = mapID, x = x, y = y, time = current }
    return true
end

addon.Modules:register("trail", {
    onEnable = function()
        TrailRecorder:wake()
    end,
})

return TrailRecorder
