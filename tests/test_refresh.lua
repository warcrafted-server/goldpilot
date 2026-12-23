return {
    ["un refresco sin cambios no recalcula la fuente y admite invalidaciÃ³n explÃ­cita"] = function(addon)
        local calls = 0
        local function build() calls = calls + 1; return calls end
        assert(addon.Refresh.cached("test", "source", "first", build) == 1)
        assert(addon.Refresh.cached("test", "source", "same", build) == 1)
        assert(calls == 1)
        addon.Refresh.invalidate("test")
        assert(addon.Refresh.cached("test", "source", "changed", build) == 2)
        assert(GoldPilotDB.diag.refreshes.test.first == 1)
        assert(GoldPilotDB.diag.refreshes.test.changed == 1)
    end,
    ["Refresh agrupa eventos seguidos en una pasada"] = function(addon, mock)
        local calls, cause = 0, nil
        addon.Refresh.schedule("test", "bags", function(value) calls = calls + 1; cause = value end)
        addon.Refresh.schedule("test", "items", function(value) calls = calls + 1; cause = value end)
        mock.flushTimers()
        assert(calls == 1 and cause == "items")
    end,
    ["los objetos fallidos o ya cargados no solicitan otro refresco"] = function(addon, mock)
        local calls = 0
        addon.Events:subscribe("test-items", "GOLDPILOT_ITEMS_LOADED", function() calls = calls + 1 end)
        addon.ItemData:received(3045, false)
        assert(#mock.timers == 0)
        addon.ItemData:received(3045, true)
        addon.ItemData:received(3045, true)
        addon.ItemData:received(5530, true)
        assert(#mock.timers == 1 and calls == 0)
        mock.flushTimers()
        assert(calls == 1)
        addon.ItemData:received(5530, true)
        assert(#mock.timers == 0 and calls == 1)
    end,
}
