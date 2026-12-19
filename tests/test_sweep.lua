local function setup(addon, mock)
    UnitFactionGroup = function() return "Alliance" end
    local clock = 500000
    time = function() return clock end
    local timers, seq = {}, 0
    C_Timer.After = function(seconds, fn)
        seq = seq + 1
        timers[#timers + 1] = { at = clock + (tonumber(seconds) or 0), seq = seq, fn = fn }
    end
    local function advance(seconds)
        local target = clock + seconds
        local guard = 0
        while true do
            guard = guard + 1
            assert(guard < 5000, "bucle de temporizadores")
            table.sort(timers, function(a, b)
                if a.at ~= b.at then return a.at < b.at end
                return a.seq < b.seq
            end)
            local timer = timers[1]
            if not timer or timer.at > target then break end
            table.remove(timers, 1)
            clock = math.max(clock, timer.at)
            timer.fn()
        end
        clock = target
    end
    mock.items = {
        [2589] = { name = "Lino", sell = 22, stack = 20, class = 0 },
        [2770] = { name = "Cobre", sell = 10, stack = 10, class = 0 },
        [2592] = { name = "Lana", sell = 33, stack = 20, class = 0 },
        [1001] = { name = "Espada", sell = 300, stack = 1, class = 2 },
    }
    -- Otros archivos de prueba dejan las bolsas simuladas en globales; sin esto, al abrir la
    -- subasta la cola de fondo pediría objetos y ensuciaría las pruebas con consultas ajenas.
    C_Container = nil
    GetInventoryItemID = nil
    NUM_TOTAL_EQUIPPED_BAG_SLOTS = nil
    NUM_BANKBAGSLOTS = nil
    GoldPilotDB = { settings = { minMargin = 0, minProfit = 1, fullScan = false }, scan = { t = clock } }
    addon.Tabs = { anyShown = function() return true end }
    local state = { browse = 0, more = 0, searches = {}, items = {}, results = {}, loaded = 0 }
    C_AuctionHouse = {
        MakeItemKey = function(id, level) return { itemID = id, itemLevel = level or 0 } end,
        GetItemKeyInfo = function() return { isCommodity = false } end,
        GetAuctionHouseCut = function() return 0.05 end,
        IsThrottledMessageSystemReady = function() return true end,
        SendSearchQuery = function(key) state.searches[#state.searches + 1] = key.itemID end,
        SendBrowseQuery = function()
            state.browse = state.browse + 1
            state.loaded = math.min(2, #state.results)
            C_Timer.After(0.2, function() mock.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end)
        end,
        RequestMoreBrowseResults = function()
            state.more = state.more + 1
            state.loaded = math.min(state.loaded + 2, #state.results)
            C_Timer.After(0.2, function() mock.fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED") end)
        end,
        HasFullBrowseResults = function() return state.loaded >= #state.results end,
        GetBrowseResults = function()
            local results = {}
            for i = 1, state.loaded do
                results[i] = {
                    itemKey = { itemID = state.results[i][1] }, minPrice = state.results[i][2], totalQuantity = 1,
                }
            end
            return results
        end,
        GetNumItemSearchResults = function(key) return #(state.items[key.itemID] or {}) end,
        GetItemSearchResultInfo = function(key, index)
            local entry = state.items[key.itemID][index]
            return { buyoutAmount = entry[1], quantity = entry[2], auctionID = key.itemID * 1000 + index }
        end,
    }
    addon.Modules:enableAll()
    mock.fire("AUCTION_HOUSE_SHOW")
    return { state = state, advance = advance, now = function() return clock end }
end

return {
    ["sweep pide la búsqueda urgente del mínimo y no lista hasta confirmarla"] = function(addon, mock)
        local h = setup(addon, mock)
        h.state.results = { { 2592, 20 } }
        addon.Sweep:start()
        h.advance(1)
        assert(addon.Sweep.round >= 1 and h.state.browse >= 1, "la ronda se lanza")
        assert(h.state.searches[#h.state.searches] == 2592, "el mínimo bajo vendedor pide la búsqueda urgente")
        assert(addon.Deals.items[2592] == nil, "el mínimo del resumen no se lista sin confirmarlo")
        h.state.items[2592] = { { 20, 5 } }
        mock.fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 2592 })
        assert(addon.Deals.items[2592] and addon.Deals.items[2592].min == 20, "confirmado el precio, se lista")
        addon.Sweep:stop()
    end,

    ["sweep retira o corrige la ganga cuando el mínimo del resumen sube"] = function(addon, mock)
        local h = setup(addon, mock)
        local house = addon.Scanner.house("Alliance")
        house.byItem[2770] = { 1, 1 }
        addon.Deals.evaluate(2770)
        assert(addon.Deals.items[2770] and addon.Deals.items[2770].min == 1)

        -- El mínimo real (9) ya no deja nada de lo guardado por debajo: se retira.
        h.state.results = { { 2770, 9 } }
        addon.Sweep:start()
        h.advance(1)
        assert(addon.Deals.items[2770] == nil, "una puja más alta que lo guardado retira la ganga")
        addon.Sweep:stop()
        addon.Scanner:release(2770)

        -- Con una lista que conserva algo por encima del mínimo, la ganga se corrige.
        house.byItem[2770] = { 1, 1, 9, 1 }
        addon.Deals.evaluate(2770)
        assert(addon.Deals.items[2770].min == 1)
        h.state.results = { { 2770, 5 } }
        addon.Sweep:start()
        h.advance(1)
        assert(addon.Deals.items[2770] and addon.Deals.items[2770].min == 9, "la ganga se corrige al mínimo real")
        addon.Sweep:stop()
    end,

    ["sweep no borra gangas si una ronda ve muchísimos menos objetos que la anterior"] = function(addon, mock)
        local h = setup(addon, mock)
        addon.Scanner.house("Alliance").byItem[1001] = { 250, 1 }
        addon.Deals.evaluate(1001)
        local full = {}
        for i = 1, 60 do full[i] = { 100000 + i, 5000 + i } end
        h.state.results = full
        addon.Sweep:start()
        h.advance(60)
        assert(addon.Sweep.fullChecked == 60, "la ronda entera fiable ve los 60 objetos")
        assert(addon.Deals.items[1001] == nil, "sin anomalía, lo que no aparece se retira")
        addon.Scanner.house("Alliance").byItem[1001] = { 250, 1 }
        addon.Deals.evaluate(1001)
        -- Respuesta ajena (una sola página con pocos objetos) leída como ronda entera.
        h.state.results = { { 100001, 5001 } }
        addon.Sweep:stop()
        addon.Sweep.round = 5
        addon.Sweep:start()
        h.advance(60)
        assert(addon.Deals.items[1001] ~= nil, "una ronda anómala no borra gangas")
        assert((addon.Sweep.anomalies or 0) >= 1)
        addon.Sweep:stop()
    end,

    ["sweep retira al acabar la ronda las gangas que no ha visto"] = function(addon, mock)
        local h = setup(addon, mock)
        addon.Scanner.house("Alliance").byItem[1001] = { 250, 1 }
        addon.Deals.evaluate(1001)
        assert(addon.Deals.items[1001] ~= nil)
        h.state.results = {}
        addon.Sweep:start()
        h.advance(1)
        assert(addon.Deals.items[1001] == nil, "lo vendido desaparece al cerrar la ronda")
        assert(addon.Scanner.house("Alliance").byItem[1001] == nil)
        addon.Sweep:stop()
    end,

    ["sweep corta la ronda por encima del vendedor más alto conocido"] = function(addon, mock)
        local h = setup(addon, mock)
        h.state.results = { { 2592, 33 } }
        addon.Sweep:start()
        h.advance(1)
        assert(h.state.more == 0, "la primera ronda es entera")
        assert(addon.Sweep.round == 1)

        -- Segunda ronda (ya se puede cortar por precio): dos páginas pendientes y un mínimo
        -- por encima del vendedor más alto visto (33).
        h.state.results = { { 2592, 20 }, { 3000, 400 }, { 2592, 20 }, { 2592, 20 } }
        h.advance(0.5)
        assert(addon.Sweep.round >= 2)
        assert(h.state.more == 0, "no pide más páginas: el precio ya supera cualquier ganga")
        assert(not addon.Sweep.running, "la ronda se da por terminada")
        addon.Sweep:stop()
    end,

    ["sweep sin pestaña a la vista no consulta la subasta"] = function(addon, mock)
        local h = setup(addon, mock)
        addon.Tabs.anyShown = function() return false end
        addon.Sweep:start()
        h.advance(5)
        assert(h.state.browse == 0, "pestaña oculta: no se envía el resumen")
        assert(not addon.Sweep:watching())

        addon.Tabs = nil
        addon.Sweep:start()
        h.advance(5)
        assert(h.state.browse == 0, "sin pestañas de GoldPilot tampoco")
    end,

    ["sweep no envía el resumen durante el primer minuto del escaneo completo"] = function(addon, mock)
        local h = setup(addon, mock)
        GoldPilotDB.settings.fullScan = true
        addon.Scanner.inProgress = true
        addon.Scanner.waitingSince = h.now()
        assert(addon.Scanner:scanDue(), "hay un escaneo completo en marcha")
        addon.Sweep:start()
        h.advance(5)
        assert(h.state.browse == 0, "la vigilancia deja paso al escaneo")

        addon.Scanner.inProgress = false
        h.advance(2)
        assert(h.state.browse >= 1, "pasado el minuto, la vigilancia vuelve")
        addon.Sweep:stop()
    end,

    ["sweep consulta el resumen por Scanner:browse y Scanner:browseMore"] = function(addon, mock)
        local h = setup(addon, mock)
        h.state.results = { { 2589, 30 }, { 2770, 10 }, { 2592, 33 }, { 1001, 300 } }
        local saw = { browse = 0, more = 0 }
        local browse, browseMore = addon.Scanner.browse, addon.Scanner.browseMore
        addon.Scanner.browse = function(self, query)
            saw.browse = saw.browse + 1
            return browse(self, query)
        end
        addon.Scanner.browseMore = function(self)
            saw.more = saw.more + 1
            return browseMore(self)
        end
        addon.Sweep:start()
        h.advance(1)
        assert(saw.browse >= 1 and saw.browse == h.state.browse, "el resumen se pide por el Scanner")
        assert(saw.more >= 1 and saw.more == h.state.more, "las páginas siguientes también")
        addon.Sweep:stop()
    end,

    ["sweep al cortar por precio conserva las gangas cuyo mínimo no ha llegado a ver"] = function(addon, mock)
        local h = setup(addon, mock)
        -- Primera ronda entera: la vigilancia aprende el vendedor de 1001 (300).
        h.state.results = { { 1001, 300 } }
        addon.Sweep:start()
        h.advance(0.5)
        assert(addon.Sweep.round == 1 and not addon.Sweep.running, "la primera ronda termina entera")
        addon.Sweep:stop()

        -- Segunda ronda: se corta en 400, por encima del vendedor conocido (300). Las gangas
        -- inyectadas después de empezar simulan lo que ha aparecido durante la ronda.
        h.state.results = { { 1001, 300 }, { 3000, 400 }, { 2592, 20 }, { 2592, 20 } }
        addon.Sweep:start()
        addon.Deals.items[2001] = { itemID = 2001, min = 500, vendor = 600, below = { 500, 1 },
            belowQty = 1, belowProfit = 100, belowCost = 500, perUnit = 100, percent = 16 }
        addon.Deals.items[2002] = { itemID = 2002, min = 250, vendor = 300, below = { 250, 1 },
            belowQty = 1, belowProfit = 50, belowCost = 250, perUnit = 50, percent = 16 }
        h.advance(0.5)
        assert(addon.Sweep.round == 2 and not addon.Sweep.running, "la segunda ronda se corta por precio")
        assert(addon.Deals.items[2001] ~= nil, "la ganga de mínimo 500 no se ha podido ver y se queda")
        assert(addon.Deals.items[2002] == nil, "la de mínimo 250 se retira")
        addon.Sweep:stop()
    end,

    ["sweep no corta por precio por debajo del vendedor de una ganga conocida"] = function(addon, mock)
        local h = setup(addon, mock)
        addon.Scanner.house("Alliance").byItem[1001] = { 250, 1 }
        addon.Deals.evaluate(1001)
        assert(addon.Deals.items[1001] and addon.Deals.items[1001].vendor == 300, "ganga conocida")

        h.state.results = { { 2592, 33 } }
        addon.Sweep:start()
        h.advance(0.5)
        assert(addon.Sweep.round == 1 and not addon.Sweep.running, "la primera ronda termina entera")
        addon.Sweep:stop()

        -- El mínimo (40) supera el vendedor visto (33) pero no el de la ganga conocida (300):
        -- la ronda sigue y pide la página siguiente.
        h.state.results = { { 2592, 33 }, { 3000, 40 }, { 2592, 20 }, { 2592, 20 } }
        addon.Sweep:start()
        h.advance(0.5)
        assert(addon.Sweep.round == 2 and h.state.more >= 1,
            "el vendedor de la ganga conocida retrasa el corte por precio")
        addon.Sweep:stop()
    end,

    ["sweep reprograma el paso si el cliente rechaza la página siguiente"] = function(addon, mock)
        local h = setup(addon, mock)
        h.state.results = { { 2592, 33 }, { 3000, 40 }, { 2592, 20 }, { 2592, 20 } }
        local calls = 0
        addon.Scanner.browseMore = function()
            calls = calls + 1
            return false
        end
        addon.Sweep:start()
        h.advance(1.2)
        assert(calls >= 2, "un browseMore que falla reintenta el paso en vez de esperar al STALL")
        addon.Sweep:stop()
    end,

    ["sweep recalcula el corte al quitar un objeto caro de GP Compras y al cerrar la subasta"] = function(addon, mock)
        local h = setup(addon, mock)
        h.state.results = { { 2592, 33 } }
        addon.Sweep:start()
        h.advance(0.5)
        assert(addon.Sweep.round == 1 and not addon.Sweep.running)
        addon.Sweep:stop()

        GoldPilotDB.shopping = { [2770] = { max = 400, qty = 1 } }
        h.state.results = { { 2592, 33 }, { 3000, 40 }, { 2592, 20 }, { 2592, 20 } }
        addon.Sweep:start()
        h.advance(0.5)
        assert(addon.Sweep.round == 2 and h.state.more >= 1,
            "con un maximo alto en GP Compras el corte por precio no salta en 40")
        addon.Sweep:stop()

        GoldPilotDB.shopping = {}
        local more = h.state.more
        h.state.results = { { 2592, 33 }, { 3000, 40 }, { 2592, 20 }, { 2592, 20 } }
        addon.Sweep:start()
        h.advance(0.5)
        assert(addon.Sweep.round == 3 and h.state.more == more and not addon.Sweep.running,
            "sin el objeto caro el corte vuelve al vendedor visto en la siguiente ronda")
        addon.Sweep:stop()

        addon.Events:send("GOLDPILOT_AH_CLOSED")
        h.state.results = { { 3000, 40 }, { 3000, 40 }, { 3000, 40 }, { 3000, 40 } }
        addon.Sweep:start()
        h.advance(0.5)
        assert(addon.Sweep.round == 4 and h.state.more > more,
            "al cerrar la subasta se olvida el vendedor visto y deja de cortar en 40")
        addon.Sweep:stop()
    end,
}
