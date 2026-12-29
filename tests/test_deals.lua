local function find(list, id)
    for _, deal in ipairs(list) do if deal.itemID == id then return deal end end
end

local function setup(addon, mock)
    UnitFactionGroup = function() return "Alliance" end
    GetTime = function() return 100 end
    GetMoney = function() return 10000000 end
    C_AuctionHouse = {
        MakeItemKey = function(id) return { itemID = id } end,
        GetItemKeyInfo = function(key) return { isCommodity = key.itemID == 2589 } end,
        SendSearchQuery = function() end,
    }
    mock.items = {
        [2589] = { name = "Lino", sell = 22, stack = 20, class = 0 },
        [2770] = { name = "Cobre", sell = 10, stack = 10, class = 0 },
        [2592] = { name = "Lana", sell = 33, stack = 20, class = 0 },
        [1001] = { name = "Espada", sell = 300, stack = 1, class = 2 },
    }
    GoldPilotDB = { settings = { minMargin = 0, minProfit = 1 } }
    addon.Modules:enableAll()
end

return {
    ["deals analiza lo que está bajo el vendedor y calcula la compra de un clic"] = function(addon, mock)
        setup(addon, mock)
        local deals = addon.Deals
        local record = deals.analyze({ 20, 20, 20, 20, 50, 10 }, 22)
        assert(record and record.min == 20 and record.belowQty == 40)
        assert(record.belowCost == 800 and record.belowProfit == 80 and record.perUnit == 2)
        assert(deals.analyze({ 22, 5 }, 22) == nil, "igual al vendedor no es ganga")
        assert(deals.analyze({ 10, 5 }, 0) == nil, "el mercader no lo compra")
        local qty, cost, profit = deals.buyable(record, 200, 250, true)
        assert(qty == 12 and cost == 240 and profit == 24, "commodity limitada por el oro")
        qty, cost, profit = deals.buyable({ below = { 250, 1 }, vendor = 300 }, 200, nil, false, nil)
        assert(qty == 1 and cost == 250 and profit == 50, "equipo: anuncio entero")
        qty = deals.buyable({ below = { 250, 1 }, vendor = 300 }, 200, 200, false, nil)
        assert(qty == 0, "equipo sin oro suficiente")
        qty = deals.buyable({ below = { 250, 1 }, vendor = 300 }, 200, nil, false, 249)
        assert(qty == 0, "equipo fuera del margen")
    end,

    ["deals explica por qué cada objeto está o no en la lista"] = function(addon, mock)
        setup(addon, mock)
        local deals, house = addon.Deals, addon.Scanner.house("Alliance")
        house.byItem[2589] = { 20, 20 }           -- ganga
        house.byItem[2592] = { 31, 50 }           -- ganga con poco margen
        house.byItem[2770] = { 12, 5 }            -- no es ganga (vendedor 10)
        house.byItem[1001] = { 250, 1 }           -- ganga de equipo
        addon.Settings.set("minMargin", 10)       -- 2589 (20 de 22) y 2592 (31 de 33) quedan fuera; 1001 (250 de 300) dentro
        for _, id in ipairs({ 2589, 2592, 2770, 1001 }) do deals.evaluate(id) end
        addon.Vendor.markUnsellable(2770)
        house.byItem[2770] = { 5, 5 }
        deals.evaluate(2770)
        local report = deals.funnel()
        assert(report.total == 4)
        assert(report.counts.margin == 2 and report.counts.shown == 1 and report.counts.blacklist == 1,
            "margen, lista y lista negra: " .. tostring(report.counts.margin) .. "/" .. tostring(report.counts.shown))
        assert(report.samples.blacklist[1].itemID == 2770)
    end,

    ["deals lista, respeta ganancia y margen y guarda lo evaluado"] = function(addon, mock)
        setup(addon, mock)
        local deals, scanner, settings = addon.Deals, addon.Scanner, addon.Settings
        local house = scanner.house("Alliance")
        house.byItem[2589] = { 20, 20, 20, 20, 50, 10 }
        house.byItem[2592] = { 31, 50 }
        deals.evaluate(2589)
        deals.evaluate(2592)
        local list = deals.list()
        local linen, wool = find(list, 2589), find(list, 2592)
        assert(linen and linen.buyQty == 40 and linen.buyCost == 800 and linen.buyProfit == 80)
        assert(wool and wool.buyProfit == 100, "lana bajo vendedor")
        assert(GoldPilotDB.deals.Alliance.items[2589] ~= nil, "gangas guardadas en SavedVariables")

        settings.set("minProfit", 101)
        assert(find(deals.list(), 2592) == nil, "ganancia menor que el mínimo: fuera")
        settings.set("minProfit", 1)
        assert(find(deals.list(), 2592) ~= nil, "con mínimo bajo vuelve")

        settings.set("minMargin", 10)
        assert(find(deals.list(), 2592) == nil, "31c sobre 33c no deja el 10 %")
        house.byItem[2592] = { 20, 10, 31, 50 }
        deals.evaluate(2592)
        wool = find(deals.list(), 2592)
        assert(wool and wool.buyQty == 10 and wool.buyCost == 200, "solo las unidades con margen")
        settings.set("minMargin", 0)
    end,

    ["deals limita lo que nunca se ha vendido al vendedor y lo marca sin probar"] = function(addon, mock)
        setup(addon, mock)
        local deals, settings = addon.Deals, addon.Settings
        addon.Scanner.house("Alliance").byItem[2589] = { 20, 20, 20, 20, 50, 10 }
        deals.evaluate(2589)
        local linen = find(deals.list(), 2589)
        assert(linen and linen.untested == true and linen.buyQty == 40)

        settings.set("maxUntested", 300)
        linen = find(deals.list(), 2589)
        assert(linen and linen.buyQty == 15 and linen.buyCost == 300 and linen.untested == true,
            "sin probar: la compra no pasa del tope")
        settings.set("maxUntested", 0)
        assert(find(deals.list(), 2589) == nil, "tope cero: no se compra nada sin probar")

        settings.set("maxUntested", 300)
        deals.markVendorOK(2589)
        linen = find(deals.list(), 2589)
        assert(linen and linen.untested == false and linen.buyQty == 40 and linen.buyCost == 800,
            "probado con el vendedor: sin tope")
    end,

    ["deals descuenta del tope lo ya invertido en un objeto sin probar"] = function(addon, mock)
        setup(addon, mock)
        local deals, settings = addon.Deals, addon.Settings
        addon.Scanner.house("Alliance").byItem[2589] = { 20, 500 }
        deals.evaluate(2589)
        settings.set("maxUntested", 10000)
        local linen = find(deals.list(), 2589)
        assert(linen and linen.buyQty == 200 and linen.buyCost == 4000, "tope completo sin invertir")

        addon.Profit.bought(2589, 20, 8000)
        linen = find(deals.list(), 2589)
        assert(linen and linen.buyQty == 100 and linen.buyCost == 2000,
            "solo queda el margen que falta hasta el tope")

        addon.Profit.bought(2589, 20, 2000)
        assert(find(deals.list(), 2589) == nil, "sin margen no se ofrece compra")
    end,

    ["deals muestra solo lo que puedo pagar"] = function(addon, mock)
        setup(addon, mock)
        local deals = addon.Deals
        local house = addon.Scanner.house("Alliance")
        house.byItem[2589] = { 20, 40 }
        house.byItem[1001] = { 250, 1 }
        deals.markVendorOK(2589)
        deals.evaluate(2589)
        deals.evaluate(1001)
        GetMoney = function() return 200 end
        local linen = find(deals.list(), 2589)
        assert(linen and linen.buyCost <= 200 and linen.buyQty == 10, "lino limitado a lo pagable")
        assert(find(deals.list(), 1001) == nil, "espada de 250c con 200c: no cabe")
        GetMoney = function() return 1000 end
        assert(find(deals.list(), 1001) ~= nil, "con oro suficiente aparece la espada")
    end,

    ["deals retira lo que deja de ser ganga"] = function(addon, mock)
        setup(addon, mock)
        local deals = addon.Deals
        local house = addon.Scanner.house("Alliance")
        house.byItem[2592] = { 31, 50 }
        deals.evaluate(2592)
        assert(deals.items[2592] ~= nil)
        house.byItem[2592] = { 33, 50 }
        deals.evaluate(2592)
        assert(deals.items[2592] == nil and house.byItem[2592] == nil,
            "sin unidades bajo vendedor sale de memoria")
        local usesReagent = addon.Crafting.usesReagent
        addon.Crafting.usesReagent = function(id) return id == 2592 end
        house.byItem[2592] = { 33, 50 }
        deals.evaluate(2592)
        addon.Crafting.usesReagent = usesReagent
        assert(deals.items[2592] == nil and house.byItem[2592] ~= nil, "un material de tus recetas conserva su precio")
        assert(GoldPilotDB.deals.Alliance.items[2592] == nil)
    end,

    ["deals restaura las gangas guardadas tras recargar"] = function(addon, mock)
        setup(addon, mock)
        local deals, scanner = addon.Deals, addon.Scanner
        GoldPilotDB = { settings = { minMargin = 0 },
            deals = { Alliance = { t = 1234, items = { [2589] = { 20, 20, 20, 20, 50, 10 } } } } }
        deals.items = {}
        scanner.market.Alliance = { t = 0, byItem = {} }
        deals.restore()
        assert(scanner.house("Alliance").t == 1234)
        assert(scanner.house("Alliance").byItem[2589] ~= nil, "vuelve al mercado en memoria")
        local linen = find(deals.list(), 2589)
        assert(linen and linen.buyQty == 40 and linen.untested == true)
    end,
}
