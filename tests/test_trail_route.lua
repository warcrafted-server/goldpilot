local function sameRoute(a, b)
    assert(a and b and #a.stops == #b.stops)
    assert(a.length == b.length and a.minutes == b.minutes and a.weight == b.weight
        and a.points == b.points and a.goldPerHour == b.goldPerHour)
    for index, stop in ipairs(a.stops) do
        assert(stop.x == b.stops[index].x and stop.y == b.stops[index].y)
    end
end

local function makePoints()
    local points = {}
    for cluster = 0, 1 do
        local base = cluster == 0 and 0.15 or 0.65
        for i = 0, 4 do
            points[#points + 1] = { x = base + i * 0.008, y = 0.45 + (i % 2) * 0.008, weight = 100 }
        end
    end
    return points
end

return {
    ["Routes mantiene exactamente el resultado si el terreno recorrido está vacío"] = function(addon)
        local points = makePoints()
        sameRoute(addon.Routes.build(points, { width = 4000 }), addon.Routes.build(points,
            { width = 4000, walked = {} }))
    end,
    ["Routes prefiere el grupo recorrido y no penaliza las métricas publicadas"] = function(addon)
        local points = makePoints()
        local walked = {}
        for row = 44, 46 do
            for col = 15, 19 do walked[row * 100 + col] = true end
        end
        local route = addon.Routes.build(points, { width = 4000, aspect = 1, walked = walked })
        assert(route and #route.stops >= 3)
        local meanX = 0
        for _, stop in ipairs(route.stops) do meanX = meanX + stop.x end
        assert(meanX / #route.stops < 0.35)
        local yards = 0
        for index, stop in ipairs(route.stops) do
            local nextStop = route.stops[index % #route.stops + 1]
            local dx, dy = (stop.x - nextStop.x) * 4000, (stop.y - nextStop.y) * 4000
            yards = yards + math.sqrt(dx * dx + dy * dy)
        end
        assert(math.abs(route.length * 4000 - yards) < 1e-6)
    end,
    ["Routes procesa 600 puntos con terreno recorrido en menos de 1,5 segundos"] = function(addon)
        local points, walked = {}, {}
        for index = 1, 600 do
            points[index] = { x = ((index * 37) % 997) / 1000, y = ((index * 61) % 991) / 1000,
                weight = index % 9 + 1 }
        end
        for index = 0, 9999 do walked[index] = true end
        local start = os.clock()
        assert(addon.Routes.build(points, { width = 4000, walked = walked }))
        assert(os.clock() - start < 1.5)
    end,
    ["RoutePlan adjunta tramos y calcula yardas a partir de estos"] = function(addon)
        local saved = { points = addon.Routes.points, build = addon.Routes.build,
            walked = addon.Trail.walked, legs = addon.TrailPath.legs }
        local oldMap, oldDB = C_Map, GoldPilotDB
        local ok, err = pcall(function()
            local seenWalked
            addon.Routes.points = function() return { { x = 0.1, y = 0.1, weight = 1 },
                { x = 0.5, y = 0.5, weight = 1 }, { x = 0.9, y = 0.9, weight = 1 } }, {} end
            addon.Routes.build = function(_, opts)
                seenWalked = opts.walked
                return { stops = {}, length = 99 }
            end
            addon.Trail.walked = function() return { [1] = true } end
            addon.TrailPath.legs = function(_, walked, opts)
                assert(walked == seenWalked and opts.width == 2000 and opts.height == 1000)
                return { { yards = 120.4 }, { yards = 80.4 } }
            end
            C_Map = { GetMapWorldSize = function() return 2000, 1000 end }
            GoldPilotDB = {}
            local plan = addon.RoutePlan.compute(7)
            assert(plan.route.legs and plan.yards == 201)
            addon.Trail.walked = function() return nil end
            plan = addon.RoutePlan.compute(7)
            assert(plan.route.legs == nil and plan.yards == 198000)
        end)
        addon.Routes.points, addon.Routes.build = saved.points, saved.build
        addon.Trail.walked, addon.TrailPath.legs = saved.walked, saved.legs
        C_Map, GoldPilotDB = oldMap, oldDB
        assert(ok, err)
    end,
    ["RouteMap colorea segmentos y oculta los sobrantes al quitar los tramos"] = function(addon, mock)
        local oldWorld = WorldMapFrame
        local ok, err = pcall(function()
            local canvas = CreateFrame("Frame", nil, UIParent)
            canvas:SetSize(1000, 500)
            local world = CreateFrame("Frame", "WorldMapFrame", UIParent)
            function world:GetCanvas() return canvas end
            function world:GetMapID() return 7 end
            mock.worldMap = world
            local route = { stops = { { x = 0.1, y = 0.1 }, { x = 0.5, y = 0.5 }, { x = 0.9, y = 0.9 } },
                legs = { { segments = { { x1 = 0.1, y1 = 0.1, x2 = 0.3, y2 = 0.3, walked = true },
                    { x1 = 0.3, y1 = 0.3, x2 = 0.5, y2 = 0.5, walked = false },
                    { x1 = 0.5, y1 = 0.5, x2 = 0.7, y2 = 0.7, walked = true },
                    { x1 = 0.7, y1 = 0.7, x2 = 0.9, y2 = 0.9, walked = false } } } } }
            addon.RoutePlan.active = { mapID = 7, route = route }
            assert(addon.RouteMap:refresh() and #addon.RouteMap.lines == 4)
            assert(addon.RouteMap.lines[1].color[1] == 1 and addon.RouteMap.lines[1].color[2] == 0.82)
            assert(addon.RouteMap.lines[2].color[1] == 1 and addon.RouteMap.lines[2].color[2] == 0.4)
            route.legs = nil
            route.stops = { route.stops[1], route.stops[2] }
            assert(addon.RouteMap:refresh())
            assert(#addon.RouteMap.lines == 4 and addon.RouteMap.lines[2].hidden == false)
            assert(addon.RouteMap.lines[3].hidden == true and addon.RouteMap.lines[4].hidden == true)
            addon.RoutePlan:clear()
        end)
        addon.RoutePlan.active = nil
        WorldMapFrame = oldWorld
        assert(ok, err)
    end,
    ["Zones muestra el estado recorrido y la nota localizados"] = function(addon)
        local lines = {}
        addon.RoutePlan.active = { mapID = 8, route = { stops = {}, legs = {
            { unknown = true }, { unknown = false } } } }
        addon.ZonesUI:routeLines(lines, 8)
        local joined = {}
        for _, line in ipairs(lines) do joined[#joined + 1] = line.text end
        joined = table.concat(joined, " ")
        assert(joined:find(string.format(addon.L.ZONES_ROUTE_UNWALKED, 1, 2), 1, true))
        assert(joined:find(addon.L.ZONES_ROUTE_TRAIL_NOTE, 1, true))
        addon.RoutePlan.active = { mapID = 8, route = { stops = {}, legs = { { unknown = false } } } }
        lines = {}
        addon.ZonesUI:routeLines(lines, 8)
        local joined = {}
        for _, line in ipairs(lines) do joined[#joined + 1] = line.text end
        assert(table.concat(joined, " "):find(addon.L.ZONES_ROUTE_WALKED, 1, true))
        addon.RoutePlan.active = nil
    end,
}
