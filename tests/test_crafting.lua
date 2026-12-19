local function ctxWith(prices, extra)
    local ctx = {
        cut = 0.05,
        ah = function(id) return prices.ah and prices.ah[id] end,
        vendorBuy = function(id) return prices.buy and prices.buy[id] end,
        vendorSell = function(id) return prices.sell and prices.sell[id] end,
        have = function(id) return prices.have and prices.have[id] or 0 end,
        skill = 148,
    }
    for key, value in pairs(extra or {}) do ctx[key] = value end
    return ctx
end

-- La capa de montañero del ejemplo: 5 cueros pesados (3 plata) + 2 hilos (50 cobres).
local CAPE = { n = "Capa de montañero", o = 500, q = 1, d = 1, u = true, t = 200,
    r = { { q = 5, ids = { 4234 } }, { q = 2, ids = { 2320 } } } }

return {
    ["crafting: el ejemplo de la capa descuenta la comisión de la casa"] = function(addon)
        local prices = { ah = { [4234] = { min = 300 }, [500] = { min = 1700 } }, buy = { [2320] = 50 } }
        local result = addon.Crafting.evaluate(10, CAPE, ctxWith(prices))
        assert(result.status == "ok" and result.cost == 1600, "5 × 300 + 2 × 50 = 16 plata")
        assert(result.income == 1615 and result.profit == 15, "vender a 17 deja 16,15: ganancia 0,15, no 1")
        assert(result.via == "ah" and result.skillUp == true, "sube habilidad")
        assert(result.reagents[2].source == "vendor" and result.reagents[1].source == "ah")
    end,

    ["crafting: lo que ya tienes en bolsas baja el coste de bolsillo pero no el valor"] = function(addon)
        local prices = { ah = { [4234] = { min = 300 }, [500] = { min = 2000 } }, buy = { [2320] = 50 }, have = { [4234] = 3, [2320] = 9 } }
        local result = addon.Crafting.evaluate(10, CAPE, ctxWith(prices))
        assert(result.cost == 1600 and result.costOwned == 600, "faltan 2 cueros y ningún hilo: 2 × 300")
        assert(result.profit == 300 and result.profitOwned == 1300)
    end,

    ["crafting: reactivo alternativo más barato, vendedor frente a subasta y producto al vendedor"] = function(addon)
        local recipe = { o = 600, q = 2, d = 0, u = true, r = { { q = 1, ids = { 1, 2 } } } }
        local prices = { ah = { [1] = { min = 100 }, [2] = { min = 80 } }, buy = { [1] = 60 }, sell = { [600] = 500 } }
        local result = addon.Crafting.evaluate(1, recipe, ctxWith(prices))
        assert(result.status == "ok" and result.cost == 60 and result.reagents[1].itemID == 1 and result.reagents[1].source == "vendor",
            "el vendedor (60) gana a las dos opciones de subasta")
        assert(result.via == "vendor" and result.income == 1000, "2 unidades al vendedor, sin comisión")
    end,

    ["crafting: sin precios no se puntúa, y un precio hundido se avisa"] = function(addon)
        local nodata = addon.Crafting.evaluate(10, CAPE, ctxWith({ ah = { [500] = { min = 1700 } } }))
        assert(nodata.status == "nodata" and #nodata.missing == 2 and nodata.profit == nil)
        local noProduct = addon.Crafting.evaluate(10, CAPE, ctxWith({ ah = { [4234] = { min = 1 } }, buy = { [2320] = 1 } }))
        assert(noProduct.status == "nodata" and noProduct.noProduct == true)
        local crashed = addon.Crafting.evaluate(10, CAPE, ctxWith({
            ah = { [4234] = { min = 100 }, [500] = { min = 1000, p50 = 3000 } }, buy = { [2320] = 50 } }))
        assert(crashed.status == "ok" and crashed.crashed == true, "mínimo muy por debajo de lo habitual")
    end,

    ["crafting: una unidad suelta a precio de fantasía no cuenta; se valora a lo habitual"] = function(addon)
        -- Caso real: quedan 1 unidad a 4 de oro, pero los últimos días el mínimo era de ~70 cobres.
        local prices = { ah = { [4234] = { min = 20, qty = 100 }, [500] = { min = 40000, p50 = 40000, typical = 70, qty = 1 } },
            buy = { [2320] = 50 } }
        local result = addon.Crafting.evaluate(10, CAPE, ctxWith(prices))
        assert(result.status == "ok" and result.inflated == true and result.thin == true)
        assert(result.unitPrice == 70 and result.latest == 40000, "se usa lo habitual y se guarda el precio actual")
        assert(result.income == math.floor(70 * 0.95) and result.profit < 0, "con 70 cobres la receta pierde, no gana 38 000")
        -- Un precio actual normal no se toca, aunque haya pocas unidades.
        prices.ah[500] = { min = 100, p50 = 100, typical = 90, qty = 1 }
        result = addon.Crafting.evaluate(10, CAPE, ctxWith(prices))
        assert(result.inflated == false and result.unitPrice == 100 and result.thin == true)
    end,

    ["crafting: avisa si en la subasta no hay unidades suficientes del reactivo"] = function(addon)
        local prices = { ah = { [4234] = { min = 20, qty = 3 }, [500] = { min = 1700 } }, buy = { [2320] = 50 } }
        local result = addon.Crafting.evaluate(10, CAPE, ctxWith(prices))
        assert(result.short == true and result.reagents[1].short == true and result.reagents[2].short == nil)
        prices.have = { [4234] = 3 }
        result = addon.Crafting.evaluate(10, CAPE, ctxWith(prices))
        assert(result.short == nil, "con lo que tienes en bolsas basta")
    end,

    ["crafting: la habilidad extra no cambia el orden por oro y la receta gris no sube"] = function(addon)
        local recipes = {
            [1] = { n = "A", o = 10, q = 1, d = 3, u = true, t = 100, r = { { q = 1, ids = { 1 } } } },  -- gris con 148
            [2] = { n = "B", o = 11, q = 1, d = 1, u = true, t = 300, r = { { q = 1, ids = { 1 } } } },  -- amarilla
            [3] = { n = "C", o = 12, q = 1, d = 2, u = nil, t = 300, r = { { q = 1, ids = { 1 } } } },   -- verde
            [4] = { n = "D", o = 13, q = 1, d = 0, u = true, t = 300, r = { { q = 1, ids = { 99 } } } }, -- sin precio
        }
        local prices = { ah = { [1] = { min = 100 }, [10] = { min = 1000 }, [11] = { min = 400 }, [12] = { min = 300 }, [13] = { min = 9999 } } }
        local list = addon.Crafting.analyze(recipes, ctxWith(prices, { cut = 0 }))
        assert(list[1].id == 1 and list[2].id == 2 and list[3].id == 3 and list[4].id == 4 and list[4].status == "nodata",
            "por ganancia, y lo no valorable al final")
        assert(list[1].skillUp == false, "gris con la habilidad actual")
        local up = addon.Crafting.skillList(list)
        assert(#up == 1 and up[1].id == 2)
    end,

    ["crafting.build conecta recetas guardadas, precios, vendedor y bolsas"] = function(addon, mock)
        UnitName = function() return "Player" end
        mock.items = { [500] = { name = "Capa", sell = 0, stack = 1, class = 4 }, [4234] = { name = "Cuero", sell = 5, stack = 20, class = 7 } }
        GoldPilotDB = {
            houses = { h = { cut = 0.1 } },
            vendorBuy = { [2320] = { p = 50, t = 120 } },
            prices = { h = { [4234] = { last = { t = 100, min = 300, p50 = 300, qty = 9 } },
                [500] = { last = { t = 100, min = 1700, p50 = 1700, qty = 2 } } } },
            chars = { Player = { bags = { [4234] = 5 }, recipes = { ["165"] = { name = "Peletería", skill = 148, max = 225, t = 1, list = { [10] = CAPE } } } } },
        }
        local built = addon.Crafting.build(GoldPilotDB, "h", "Player", 200)
        local item = built["165"].list[1]
        assert(built["165"].name == "Peletería" and item.status == "ok")
        assert(item.cost == 1600 and item.costOwned == 100, "5 cueros ya en bolsas: solo los 2 hilos")
        assert(item.income == math.floor(1700 * 0.9), "comisión real de la casa (10 %)")
        -- Lo habitual sale de la mediana de los mínimos de los últimos días guardados.
        GoldPilotDB.prices.h[500] = { last = { t = 100, min = 9000, p50 = 9000, qty = 1 }, d = "1:60:60:5;2:80:80:5;3:70:70:5" }
        GoldPilotDB.prices.h[500].last.t = 4 * 86400
        local thin = addon.Crafting.build(GoldPilotDB, "h", "Player", 4 * 86400 + 100)["165"].list[1]
        assert(thin.inflated == true and thin.unitPrice == 70 and thin.typical == 70, "mediana de 60, 80 y 70")
        GoldPilotDB.prices.h[500] = { last = { t = 100, min = 1700, p50 = 1700, qty = 2 } }
        -- Equipo guardado solo por variante: se toma la variante más barata y se marca.
        GoldPilotDB.prices.h[500] = nil
        GoldPilotDB.prices.h["500:12720"] = { last = { t = 100, min = 2500, p50 = 2500, qty = 1 } }
        GoldPilotDB.prices.h["500:12721"] = { last = { t = 100, min = 1800, p50 = 1800, qty = 1 } }
        addon.Prices.version = (addon.Prices.version or 0) + 1
        local variant = addon.Crafting.build(GoldPilotDB, "h", "Player", 200)["165"].list[1]
        assert(variant.status == "ok" and variant.variant == true and variant.unitPrice == 1800)
        assert(variant.oldest == 100, "la antigüedad es la del dato más viejo usado")
        local stale = addon.Crafting.build(GoldPilotDB, "h", "Player", 100 + 15 * 86400)
        assert(stale["165"].list[1].status == "nodata", "precios de más de 14 días no valen")
    end,

    ["crafting.build cuenta bolsas y banco, tambien por variante"] = function(addon, mock)
        UnitName = function() return "Player" end
        mock.items = { [500] = { name = "Capa", sell = 0, stack = 1, class = 4 }, [4234] = { name = "Cuero", sell = 5, stack = 20, class = 7 } }
        local recipe = { n = "Capa", o = 500, q = 1, r = { { q = 5, ids = { 4234 } } } }
        GoldPilotDB = {
            houses = { h = { cut = 0.1 } },
            prices = { h = {
                [4234] = { last = { t = 100, min = 300, p50 = 300, qty = 10 } },
                [500] = { last = { t = 100, min = 1700, p50 = 1700, qty = 2 } },
            } },
            chars = { Player = {
                bags = { [4234] = 1, ["4234:222"] = 2 },
                bank = { [4234] = 1, ["4234:333"] = 1, ["4234:999"] = 0 },
                recipes = { ["165"] = { name = "Peletería", skill = 148, max = 225, t = 1, list = { [10] = recipe } } },
            } },
        }
        local built = addon.Crafting.build(GoldPilotDB, "h", "Player", 200)
        local item = built["165"].list[1]
        assert(item.status == "ok" and item.reagents[1].have == 5, "1+2 en bolsas y 1+1 en el banco")
        assert(item.costOwned == 0, "con 5 unidades guardadas no hay que comprar ninguna")
    end,

    ["crafting: un producto ligado al recoger se valora solo al vendedor"] = function(addon)
        local prices = { ah = { [4234] = { min = 100 }, [500] = { min = 9999 } },
            buy = { [2320] = 50 }, sell = { [500] = 400 } }
        local ahCalls = 0
        local ctx = ctxWith(prices)
        local baseAh = ctx.ah
        ctx.ah = function(itemID)
            if itemID == 500 then ahCalls = ahCalls + 1 end
            return baseAh(itemID)
        end
        local original = addon.ItemData.auctionable
        addon.ItemData.auctionable = function(itemID) if itemID == 500 then return false end return true end
        local result = addon.Crafting.evaluate(10, CAPE, ctx)
        addon.ItemData.auctionable = original
        assert(result.status == "ok" and result.via == "vendor" and result.unitPrice == 400 and result.income == 400,
            "solo cuenta el precio de vendedor")
        assert(ahCalls == 0, "ni siquiera se consulta la subasta del producto")
        local saved = addon.ItemData
        addon.ItemData = nil
        local normal = addon.Crafting.evaluate(10, CAPE, ctxWith({ ah = { [4234] = { min = 100 }, [500] = { min = 1000 } }, buy = { [2320] = 50 } }))
        addon.ItemData = saved
        assert(normal.status == "ok" and normal.via == "ah" and normal.unitPrice == 1000, "sin ItemData no falla")
    end,

    ["crafting.build no reutiliza variantes de otra lista con el mismo numero de productos"] = function(addon, mock)
        UnitName = function() return "Player" end
        mock.items = { [500] = { name = "Capa", sell = 0, stack = 1, class = 4 },
            [501] = { name = "Guantes", sell = 0, stack = 1, class = 4 }, [4234] = { name = "Cuero", sell = 5, stack = 20, class = 7 } }
        GoldPilotDB = {
            houses = { h = { cut = 0 } },
            prices = { h = {
                [4234] = { last = { t = 100, min = 10, p50 = 10, qty = 10 } },
                ["500:1"] = { last = { t = 100, min = 1000, p50 = 1000, qty = 1 } },
                ["501:2"] = { last = { t = 100, min = 2000, p50 = 2000, qty = 1 } },
            } },
            chars = { Player = { bags = {}, recipes = { ["165"] = { name = "Peletería", skill = 148, max = 225, t = 1,
                list = { [10] = { n = "Capa", o = 500, q = 1, r = { { q = 1, ids = { 4234 } } } } } } } } },
        }
        local first = addon.Crafting.build(GoldPilotDB, "h", "Player", 200)["165"].list[1]
        assert(first.status == "ok" and first.variant == true and first.unitPrice == 1000)
        GoldPilotDB.chars.Player.recipes["165"].list = { [11] = { n = "Guantes", o = 501, q = 1, r = { { q = 1, ids = { 4234 } } } } }
        local second = addon.Crafting.build(GoldPilotDB, "h", "Player", 200)["165"].list[1]
        assert(second.status == "ok" and second.variant == true and second.unitPrice == 2000,
            "la caché no confunde listas con el mismo número de productos")
    end,

    ["crafting: verde sube habilidad, gris no, y perPoint usa la probabilidad"] = function(addon)
        local prices = { ah = { [1] = { min = 100 }, [10] = { min = 200 } } }
        local ctx = ctxWith(prices, { cut = 0, skill = 148 })
        assert(addon.Crafting.CHANCE[0] == 1 and addon.Crafting.CHANCE[1] == 0.75 and addon.Crafting.CHANCE[2] == 0.25)
        local green = { n = "Verde", o = 10, q = 1, d = 2, u = true, t = 200, r = { { q = 1, ids = { 1 } } } }
        local greenResult = addon.Crafting.evaluate(1, green, ctx)
        assert(greenResult.skillUp == true and greenResult.chance == 0.25, "una verde sube habilidad")
        assert(greenResult.profit == 100 and greenResult.perPoint == math.floor(100 / 0.25), "perPoint = profit / chance")
        local gray = { n = "Gris", o = 10, q = 1, d = 3, u = true, t = 200, r = { { q = 1, ids = { 1 } } } }
        local grayResult = addon.Crafting.evaluate(2, gray, ctx)
        assert(grayResult.skillUp == false and grayResult.chance == nil and grayResult.perPoint == nil, "una gris no sube")
        local oldGreen = { n = "Verde vieja", o = 10, q = 1, d = 2, u = true, t = 148, r = { { q = 1, ids = { 1 } } } }
        assert(addon.Crafting.evaluate(3, oldGreen, ctx).skillUp == false, "ya es gris por habilidad")
        local unknown = { n = "Sin dificultad", o = 10, q = 1, u = true, t = 200, r = { { q = 1, ids = { 1 } } } }
        local unknownResult = addon.Crafting.evaluate(4, unknown, ctx)
        assert(unknownResult.skillUp == true and unknownResult.chance == 0.75, "d desconocido usa 0.75")
        local yellow = { n = "Amarilla", o = 10, q = 1, d = 1, u = true, t = 200, r = { { q = 1, ids = { 1 } } } }
        assert(addon.Crafting.evaluate(5, yellow, ctx).perPoint == math.floor(100 / 0.75))
    end,

    ["crafting: skillList ordena por perPoint y pointsLeft cuenta hasta gris"] = function(addon)
        local recipes = {
            [1] = { n = "Naranja cara", o = 11, q = 1, d = 0, u = true, t = 200, r = { { q = 1, ids = { 1 } } } },
            [2] = { n = "Verde rentable", o = 10, q = 1, d = 2, u = true, t = 200, r = { { q = 1, ids = { 1 } } } },
            [3] = { n = "Amarilla", o = 12, q = 1, d = 1, u = true, t = 150, r = { { q = 1, ids = { 1 } } } },
        }
        local prices = { ah = { [1] = { min = 100 }, [10] = { min = 200 }, [11] = { min = 220 }, [12] = { min = 190 } } }
        local ctx = ctxWith(prices, { cut = 0, skill = 148 })
        local list = addon.Crafting.analyze(recipes, ctx)
        local byId = {}
        for _, item in ipairs(list) do byId[item.id] = item end
        assert(byId[1].perPoint == 120 and byId[2].perPoint == 400 and byId[3].perPoint == math.floor(90 / 0.75))
        assert(byId[1].pointsLeft == 52 and byId[3].pointsLeft == 2, "puntos que quedan hasta gris")
        local up = addon.Crafting.skillList(list)
        assert(#up == 3 and up[1].id == 2 and up[2].id == 1 and up[3].id == 3,
            "la verde rentable va delante de la naranja cara ordenando por punto")
        local gray = addon.Crafting.evaluate(10, { o = 10, q = 1, d = 2, u = true, t = 148, r = { { q = 1, ids = { 1 } } } }, ctx)
        assert(gray.pointsLeft == 0 and gray.skillUp == false)
        local noSkill = ctxWith(prices, { cut = 0 })
        noSkill.skill = nil
        assert(addon.Crafting.evaluate(11, recipes[1], noSkill).pointsLeft == nil, "sin habilidad no hay puntos restantes")
    end,

    ["crafting: qm valora la cantidad media y redondea el ingreso"] = function(addon)
        local prices = { ah = { [1] = { min = 100 }, [10] = { min = 101 } } }
        local frac = { o = 10, q = 1, qm = 2, d = 0, u = true, t = 200, r = { { q = 1, ids = { 1 } } } }
        local result = addon.Crafting.evaluate(1, frac, ctxWith(prices, { cut = 0 }))
        assert(result.quantity == 1.5 and result.income == math.floor(101 * 1.5) and result.profit == 51,
            "con qm se usa la media de unidades y se redondea el ingreso")
    end,

    ["crafting: sellMode vendedor valora solo al vendedor"] = function(addon)
        local prices = { ah = { [4234] = { min = 300 }, [2320] = { min = 40 }, [500] = { min = 2000 } },
            sell = { [500] = 600 } }
        local ctx = ctxWith(prices, { sellMode = "vendor" })
        local productCalls = 0
        local baseAh = ctx.ah
        ctx.ah = function(itemID)
            if itemID == 500 then productCalls = productCalls + 1 end
            return baseAh(itemID)
        end
        local result = addon.Crafting.evaluate(10, CAPE, ctx)
        assert(result.status == "ok" and result.via == "vendor" and result.unitPrice == 600,
            "con sellMode vendor el producto se valora solo al vendedor")
        assert(result.income == 600 and productCalls == 0, "ni siquiera se consulta la subasta del producto")
        prices.sell = {}
        local none = addon.Crafting.evaluate(10, CAPE, ctxWith(prices, { sellMode = "vendor" }))
        assert(none.status == "nodata" and none.noProduct == true, "sin precio de vendedor el producto queda sin precio")
    end,

    ["crafting: owned guarda todas las unidades y shoppingNeeds descuenta y aplica margen"] = function(addon)
        local prices = { ah = { [4234] = { min = 300 }, [500] = { min = 1700 } }, buy = { [2320] = 50 },
            have = { [4234] = 7, [2320] = 99 } }
        local result = addon.Crafting.evaluate(10, CAPE, ctxWith(prices))
        assert(result.reagents[1].have == 5 and result.reagents[1].owned == 7, "have con tope de la ranura; owned sin tope")
        assert(result.reagents[2].have == 2 and result.reagents[2].owned == 99)
        local needs = addon.Crafting.shoppingNeeds(result, 2)
        assert(#needs == 1 and needs[1].itemID == 4234, "solo reactivos de subasta y con faltas")
        assert(needs[1].qty == 3, "5 × 2 - 7 unidades propias")
        assert(needs[1].max == math.ceil(300 * 1.2) and addon.Crafting.SHOP_MARGIN == 1.2, "margen del 20 %")
        assert(#addon.Crafting.shoppingNeeds(result, 1) == 0, "con una fabricación ya sobran unidades")
        local rounded = addon.Crafting.shoppingNeeds({ reagents = {
            { itemID = 1, quantity = 1, unit = 101, source = "ah", owned = 0 } } }, 1)
        assert(rounded[1].max == math.ceil(101 * 1.2) and rounded[1].max == 122, "el máximo se redondea hacia arriba")
    end,

    ["crafting: craftsToGray con naranja, verde y receta que no sube"] = function(addon)
        assert(addon.Crafting.craftsToGray({ skillUp = true, pointsLeft = 10, chance = 1 }) == 10, "naranja")
        assert(addon.Crafting.craftsToGray({ skillUp = true, pointsLeft = 10, chance = 0.75 }) == 14, "amarilla")
        assert(addon.Crafting.craftsToGray({ skillUp = true, pointsLeft = 52, chance = 0.25 }) == 208, "verde")
        assert(addon.Crafting.craftsToGray({ skillUp = false, pointsLeft = 52, chance = 0.25 }) == 1,
            "receta que ya no sube habilidad")
        assert(addon.Crafting.craftsToGray({ skillUp = true, pointsLeft = 0, chance = 0.25 }) == 1,
            "sin puntos hasta gris")
    end,

    ["crafting.build pasa sellMode al contexto"] = function(addon, mock)
        UnitName = function() return "Player" end
        mock.items = { [500] = { name = "Capa", sell = 400, stack = 1, class = 4 }, [4234] = { name = "Cuero", sell = 5, stack = 20, class = 7 } }
        GoldPilotDB = {
            houses = { h = { cut = 0.1 } },
            vendorBuy = { [2320] = { p = 50, t = 120 } },
            prices = { h = {
                [4234] = { last = { t = 100, min = 300, p50 = 300, qty = 10 } },
                [500] = { last = { t = 100, min = 1700, p50 = 1700, qty = 2 } },
            } },
            chars = { Player = { bags = {}, recipes = { ["165"] = { name = "Peletería", skill = 148, max = 225, t = 1, list = { [10] = CAPE } } } } },
        }
        local best = addon.Crafting.build(GoldPilotDB, "h", "Player", 200)["165"].list[1]
        assert(best.via == "ah" and best.unitPrice == 1700)
        local vendor = addon.Crafting.build(GoldPilotDB, "h", "Player", 200, { sellMode = "vendor" })["165"].list[1]
        assert(vendor.via == "vendor" and vendor.unitPrice == 400 and vendor.income == 400,
            "sellMode vendor ignora la subasta del producto")
    end,

    ["crafting: reactivo de vendedor con stock limitado marca limited"] = function(addon)
        local base = { ah = { [4234] = { min = 300 }, [500] = { min = 1700 } } }
        local function withVendor(vendor)
            local ctx = ctxWith(base)
            ctx.vendorBuy = vendor
            return addon.Crafting.evaluate(10, CAPE, ctx)
        end
        local limited = withVendor(function(id) if id == 2320 then return 50, false, 120 end end)
        assert(limited.status == "ok" and limited.limited == true)
        assert(limited.reagents[2].limited == true and limited.reagents[1].limited == nil, "solo el reactivo del vendedor")
        local unlimited = withVendor(function(id) if id == 2320 then return 50, true, 120 end end)
        assert(unlimited.limited == nil and unlimited.reagents[2].limited == nil, "stock ilimitado no avisa")
        local auction = addon.Crafting.evaluate(10, CAPE, ctxWith({
            ah = { [4234] = { min = 300 }, [2320] = { min = 40 }, [500] = { min = 1700 } } }, {
                vendorBuy = function(id) if id == 2320 then return 50, false, 120 end end,
            }))
        assert(auction.limited == nil and auction.reagents[2].source == "ah", "si gana la subasta no hay stock limitado")
    end,

    ["crafting: producto apilable saturado con 150 unidades y no con 50"] = function(addon)
        local prices = { ah = { [4234] = { min = 300, qty = 20 }, [500] = { min = 1700, qty = 150 } },
            buy = { [2320] = 50 } }
        local result = addon.Crafting.evaluate(10, CAPE, ctxWith(prices))
        assert(addon.Crafting.CROWDED == 100 and result.crowded == true and result.thin == false)
        prices.ah[500].qty = 50
        result = addon.Crafting.evaluate(10, CAPE, ctxWith(prices))
        assert(result.crowded == false, "con 50 unidades no está saturado")
    end,

    ["crafting.build suma las unidades de las variantes del equipo y lo marca saturado"] = function(addon, mock)
        UnitName = function() return "Player" end
        mock.items = { [500] = { name = "Capa", sell = 0, stack = 1, class = 4 }, [4234] = { name = "Cuero", sell = 5, stack = 20, class = 7 } }
        GoldPilotDB = {
            houses = { h = { cut = 0 } },
            prices = { h = {
                [4234] = { last = { t = 100, min = 300, p50 = 300, qty = 10 } },
                ["500:1"] = { last = { t = 100, min = 1000, p50 = 1000, qty = 6 } },
                ["500:2"] = { last = { t = 100, min = 1200, p50 = 1200, qty = 6 } },
            } },
            chars = { Player = { bags = {}, recipes = { ["165"] = { name = "Peletería", skill = 148, max = 225, t = 1,
                list = { [10] = { n = "Capa", o = 500, q = 1, r = { { q = 1, ids = { 4234 } } } } } } } } },
        }
        local item = addon.Crafting.build(GoldPilotDB, "h", "Player", 200)["165"].list[1]
        assert(addon.Crafting.CROWDED_GEAR == 10 and item.variant == true and item.unitPrice == 1000)
        assert(item.crowded == true and item.thin == false, "6 + 6 unidades de equipo suman 12 y superan el umbral")
    end,

    ["crafting: deposito en riesgo con la tarifa medida y sin aviso sin tarifa"] = function(addon)
        local prices = { ah = { [4234] = { min = 300 }, [500] = { min = 1700 } }, buy = { [2320] = 50 },
            sell = { [500] = 400 } }
        local ctx = ctxWith(prices)
        assert(addon.Crafting.DEPOSIT == nil and addon.Crafting.RELISTS == 2)
        local noRate = addon.Crafting.evaluate(10, CAPE, ctx)
        assert(noRate.status == "ok" and noRate.profit == 15)
        assert(noRate.depositRisk == nil and noRate.deposit == nil, "sin tarifa medida no se avisa")
        ctx.depositRate = 0.05
        local small = addon.Crafting.evaluate(10, CAPE, ctx)
        local expected = math.floor(400 * 0.05 * addon.Crafting.RELISTS * 1)
        assert(small.status == "ok" and small.via == "ah" and small.profit == 15)
        assert(small.depositRisk == true and small.deposit == expected, "40 de depósito frente a 15 de ganancia")
        assert(small.profit == 15, "la ganancia no cambia por el depósito")
        prices.ah[500] = { min = 4000 }
        local large = addon.Crafting.evaluate(10, CAPE, ctx)
        assert(large.status == "ok" and large.profit == math.floor(4000 * 0.95) - 1600)
        assert(large.depositRisk == nil and large.deposit == nil, "con ganancia grande no hay riesgo")
    end,

    ["crafting: una barra fabricada con mineral barato gana a la barra de subasta y abarata la receta final"] = function(addon, mock)
        UnitName = function() return "Player" end
        mock.items = {
            [100] = { name = "Barra", sell = 0, stack = 20, class = 7 },
            [200] = { name = "Mineral", sell = 1, stack = 20, class = 7 },
            [500] = { name = "Producto", sell = 0, stack = 1, class = 4 },
        }
        GoldPilotDB = {
            houses = { h = { cut = 0 } },
            prices = { h = {
                [200] = { last = { t = 50, min = 100, p50 = 100, qty = 20 } },
                [100] = { last = { t = 100, min = 500, p50 = 500, qty = 20 } },
                [500] = { last = { t = 100, min = 2000, p50 = 2000, qty = 20 } },
            } },
            chars = { Player = { bags = {}, recipes = {
                ["164"] = { name = "Herrería", skill = 100, max = 150, t = 1, list = {
                    [20] = { n = "Barra", o = 100, q = 1, d = 1, u = true, t = 300,
                        r = { { q = 2, ids = { 200 } } } },
                } },
                ["165"] = { name = "Peletería", skill = 148, max = 225, t = 1, list = {
                    [10] = { n = "Producto", o = 500, q = 1, d = 1, u = true, t = 300,
                        r = { { q = 1, ids = { 100 } } } },
                } },
            } } },
        }
        local item = addon.Crafting.build(GoldPilotDB, "h", "Player", 200)["165"].list[1]
        assert(item.status == "ok" and item.usesCraft == true, "usa el intermedio de otra profesión del personaje")
        assert(item.cost == 200 and item.reagents[1].source == "craft" and item.reagents[1].unit == 200,
            "2 minerales de 100 = 200, más barato que la barra de subasta (500)")
        assert(item.reagents[1].itemID == 100 and item.reagents[1].sub.id == 20
            and item.reagents[1].sub.name == "Barra" and item.reagents[1].sub.skillUp == true,
            "guarda el desglose del maker elegido")
        assert(item.reagents[1].sub.reagents[1].itemID == 200 and item.reagents[1].sub.reagents[1].source == "ah")
        assert(item.reagents[1].sub.reagents[1].owned == 0 and item.reagents[1].sub.reagents[1].have == 0)
        assert(item.oldest == 50, "la fecha más antigua cuenta los subreactivos")
    end,

    ["crafting: si fabricar el intermedio sale más caro o igual, se compra"] = function(addon)
        local prices = { ah = { [200] = { min = 150 }, [100] = { min = 150 }, [500] = { min = 2000 } } }
        local ctx = ctxWith(prices, { cut = 0, makers = {
            [100] = { { id = 20, recipe = { n = "Barra", o = 100, q = 1, d = 1, u = true, t = 300,
                r = { { q = 2, ids = { 200 } } } }, skill = 100 } },
        } })
        local recipe = { n = "Producto", o = 500, q = 1, d = 1, u = true, t = 300, r = { { q = 1, ids = { 100 } } } }
        local result = addon.Crafting.evaluate(10, recipe, ctx)
        assert(result.status == "ok" and result.usesCraft == nil)
        assert(result.cost == 150 and result.reagents[1].source == "ah" and result.reagents[1].unit == 150,
            "la barra de subasta (150) gana a fabricarla (300)")
        prices.ah[200] = { min = 75 }
        result = addon.Crafting.evaluate(10, recipe, ctx)
        assert(result.cost == 150 and result.reagents[1].source == "ah" and result.usesCraft == nil,
            "en empate (150) se compra: fabricar solo gana si es estrictamente más barato")
    end,

    ["crafting: un ciclo A<->B no se cuelga ni cuenta doble"] = function(addon)
        local makers = {
            [300] = { { id = 1, recipe = { n = "A", o = 300, q = 1, r = { { q = 1, ids = { 301 } } } }, skill = 100 } },
            [301] = { { id = 2, recipe = { n = "B", o = 301, q = 1, r = { { q = 1, ids = { 300 } } } }, skill = 100 } },
        }
        local prices = { ah = { [300] = { min = 50 }, [301] = { min = 1000 } } }
        local ctx = ctxWith(prices, { cut = 0, makers = makers })
        local resultA = addon.Crafting.evaluate(1, makers[300][1].recipe, ctx)
        assert(resultA.status == "ok" and resultA.cost == 50 and resultA.usesCraft == true,
            "B se fabrica con A comprada a 50; no vuelve a fabricar A")
        assert(resultA.reagents[1].sub.id == 2 and resultA.reagents[1].sub.reagents[1].source == "ah",
            "el ciclo se corta con la subasta")
        local resultB = addon.Crafting.evaluate(2, makers[301][1].recipe, ctx)
        assert(resultB.status == "ok" and resultB.cost == 50 and resultB.reagents[1].source == "ah",
            "al valorar B, A se compra y B no se cuenta dos veces")
    end,

    ["crafting: profundidad 2 no expande la tercera capa"] = function(addon)
        local makers = {
            [1] = { { id = 11, recipe = { n = "Mineral refinado", o = 1, q = 1, r = { { q = 1, ids = { 9 } } } }, skill = 100 } },
            [2] = { { id = 12, recipe = { n = "Barra", o = 2, q = 1, r = { { q = 2, ids = { 1 } } } }, skill = 100 } },
            [3] = { { id = 13, recipe = { n = "Pieza", o = 3, q = 1, r = { { q = 2, ids = { 2 } } } }, skill = 100 } },
        }
        local prices = { ah = {
            [1] = { min = 100 }, [9] = { min = 1 }, [2] = { min = 9999 }, [3] = { min = 9999 }, [500] = { min = 9999 },
        } }
        local ctx = ctxWith(prices, { cut = 0, makers = makers })
        local product = { n = "Producto", o = 500, q = 1, r = { { q = 1, ids = { 3 } } } }
        local result = addon.Crafting.evaluate(20, product, ctx)
        assert(result.status == "ok" and result.usesCraft == true)
        assert(result.cost == 400, "2 barras de 2 minerales a 100 = 400; el mineral no se fabrica a 1")
        local sub = result.reagents[1].sub
        assert(sub.id == 13 and sub.reagents[1].sub.id == 12)
        assert(sub.reagents[1].sub.reagents[1].source == "ah" and sub.reagents[1].sub.reagents[1].itemID == 1,
            "la pieza usa barras y las barras compran el mineral; la receta del mineral no se expande")
    end,

    ["crafting: shoppingNeeds expande el intermedio a sus minerales y descuenta lo que se tiene"] = function(addon, mock)
        UnitName = function() return "Player" end
        mock.items = { [100] = { name = "Barra", class = 7 }, [200] = { name = "Mineral", class = 7 },
            [500] = { name = "Producto", class = 4 } }
        GoldPilotDB = {
            houses = { h = { cut = 0 } },
            prices = { h = {
                [200] = { last = { t = 100, min = 100, p50 = 100, qty = 20 } },
                [100] = { last = { t = 100, min = 500, p50 = 500, qty = 20 } },
                [500] = { last = { t = 100, min = 2000, p50 = 2000, qty = 20 } },
            } },
            chars = { Player = { bags = { [100] = 1, [200] = 1 }, recipes = {
                ["164"] = { name = "Herrería", skill = 100, max = 150, t = 1, list = {
                    [20] = { n = "Barra", o = 100, q = 1, d = 1, u = true, t = 300,
                        r = { { q = 2, ids = { 200 } } } },
                } },
                ["165"] = { name = "Peletería", skill = 148, max = 225, t = 1, list = {
                    [10] = { n = "Producto", o = 500, q = 1, d = 1, u = true, t = 300,
                        r = { { q = 3, ids = { 100 } } } },
                } },
            } } },
        }
        local item = addon.Crafting.build(GoldPilotDB, "h", "Player", 200)["165"].list[1]
        assert(item.reagents[1].source == "craft" and item.reagents[1].owned == 1)
        local needs = addon.Crafting.shoppingNeeds(item, 1)
        assert(#needs == 1 and needs[1].itemID == 200)
        assert(needs[1].qty == 3, "faltan 2 barras -> 2 fabricaciones -> 4 minerales - 1 que tienes = 3")
        assert(needs[1].max == math.ceil(100 * 1.2))
        local twice = addon.Crafting.shoppingNeeds(item, 2)
        assert(#twice == 1 and twice[1].qty == 9, "3*2 - 1 = 5 barras -> 10 minerales - 1 = 9")
        local merged = addon.Crafting.shoppingNeeds({ reagents = {
            { itemID = 200, quantity = 2, unit = 100, source = "ah", owned = 0 },
            { itemID = 200, quantity = 3, unit = 100, source = "ah", owned = 0 },
        } }, 1)
        assert(#merged == 1 and merged[1].itemID == 200 and merged[1].qty == 5 and merged[1].max == 120,
            "el mismo itemID se suma en una sola entrada")
    end,

    ["crafting: reactivo de subasta con anuncio suelto muy barato marca cebo"] = function(addon)
        local prices = { ah = { [4234] = { min = 10, p50 = 100 }, [500] = { min = 1700 } }, buy = { [2320] = 50 } }
        local result = addon.Crafting.evaluate(10, CAPE, ctxWith(prices))
        assert(addon.Crafting.BAIT == 0.7 and result.bait == true)
        assert(result.reagents[1].bait == true and result.reagents[2].bait == nil, "solo el reactivo de subasta con cebo")
        prices.ah[4234] = { min = 80, p50 = 100 }
        local normal = addon.Crafting.evaluate(10, CAPE, ctxWith(prices))
        assert(normal.bait == nil and normal.reagents[1].bait == nil, "80 no es menos del 70 % de 100")
    end,

    ["crafting: plan elige por perPoint, agota cada receta hasta gris y fusiona reactivos"] = function(addon)
        local list = {
            { id = 3, name = "C", o = 503, q = 1, d = 0, status = "ok", skillUp = true, trivial = 115, chance = 1, perPoint = 20, profit = -5,
                reagents = { { itemID = 20, quantity = 1, unit = 50, source = "ah", owned = 0 } } },
            { id = 1, name = "A", o = 501, q = 1, d = 1, status = "ok", skillUp = true, trivial = 105, chance = 1, perPoint = 100, profit = 10,
                reagents = { { itemID = 10, quantity = 1, unit = 100, source = "ah", owned = 0 } } },
            { id = 2, name = "B", o = 502, q = 1, d = 2, status = "ok", skillUp = true, trivial = 110, chance = 0.25, perPoint = 50, profit = -2,
                reagents = { { itemID = 10, quantity = 2, unit = 200, source = "ah", owned = 0 } } },
            { id = 4, name = "Sin precio", o = 504, q = 1, d = 0, status = "nodata", skillUp = true, trivial = 200, chance = 1, perPoint = 999, profit = 1000,
                reagents = {} },
            { id = 5, name = "Gris", o = 505, q = 1, d = 3, status = "ok", skillUp = false, trivial = 90, chance = 1, perPoint = 999, profit = 1000,
                reagents = {} },
        }
        local plan = addon.Crafting.plan(list, 100, 115)
        assert(#plan.steps == 3 and plan.steps[1].item.id == 1 and plan.steps[2].item.id == 2 and plan.steps[3].item.id == 3,
            "primero la de mejor perPoint hasta gris y después la siguiente")
        assert(plan.steps[1].from == 100 and plan.steps[1].to == 105 and plan.steps[1].crafts == 5 and plan.steps[1].profit == 50)
        assert(plan.steps[2].from == 105 and plan.steps[2].to == 110 and plan.steps[2].crafts == 20 and plan.steps[2].profit == -40)
        assert(plan.steps[3].from == 110 and plan.steps[3].to == 115 and plan.steps[3].crafts == 5 and plan.steps[3].profit == -25)
        assert(plan.reached == 115 and plan.target == 115 and plan.blocked == false)
        assert(plan.crafts == 30 and plan.total == -15)
        assert(#plan.needs == 2 and plan.needs[1].itemID == 10 and plan.needs[1].qty == 45 and plan.needs[1].max == 240,
            "el mismo reactivo se fusiona sumando unidades y conservando el máximo mayor")
        assert(plan.needs[2].itemID == 20 and plan.needs[2].qty == 5 and plan.needs[2].max == 60)
        local priced = addon.Crafting.evaluate(10, CAPE, ctxWith({
            ah = { [4234] = { min = 300 }, [500] = { min = 1700 } }, buy = { [2320] = 50 } }))
        assert(priced.trivial == 200, "evaluate guarda el nivel en que la receta se vuelve gris")
    end,

    ["crafting: plan con verde calcula 12 fabricaciones para 3 puntos"] = function(addon)
        local plan = addon.Crafting.plan({
            { id = 1, status = "ok", skillUp = true, trivial = 103, chance = 0.25, perPoint = -100, profit = -4, reagents = {} },
        }, 100, 103)
        assert(#plan.steps == 1 and plan.steps[1].from == 100 and plan.steps[1].to == 103)
        assert(plan.steps[1].crafts == 12 and plan.steps[1].profit == -48, "3 / 0,25 = 12 fabricaciones")
        assert(plan.reached == 103 and plan.blocked == false)
    end,

    ["crafting: plan descuenta lo que se tiene una sola vez por reactivo"] = function(addon)
        local list = {
            { id = 1, status = "ok", skillUp = true, trivial = 101, chance = 1, perPoint = 100, profit = 0,
                reagents = { { itemID = 30, quantity = 5, unit = 100, source = "ah", owned = 4 } } },
            { id = 2, status = "ok", skillUp = true, trivial = 102, chance = 1, perPoint = 50, profit = 0,
                reagents = { { itemID = 30, quantity = 5, unit = 100, source = "ah", owned = 4 } } },
        }
        local plan = addon.Crafting.plan(list, 100, 102)
        assert(#plan.steps == 2 and plan.steps[1].crafts == 1 and plan.steps[2].crafts == 1)
        assert(#plan.needs == 1 and plan.needs[1].itemID == 30 and plan.needs[1].qty == 6,
            "5 + 5 brutos menos 4 en bolsas descontados una sola vez = 6, no 2")
    end,

    ["crafting: plan avisa blocked si no llega al objetivo y vacío sin candidatas"] = function(addon)
        local blocked = addon.Crafting.plan({
            { id = 1, status = "ok", skillUp = true, trivial = 110, chance = 1, perPoint = 5, profit = 0, reagents = {} },
        }, 100, 200)
        assert(blocked.blocked == true and blocked.reached == 110 and blocked.target == 200)
        assert(#blocked.steps == 1 and blocked.steps[1].crafts == 10)
        local empty = addon.Crafting.plan({
            { id = 1, status = "nodata", skillUp = true, trivial = 200, chance = 1, perPoint = 10, profit = 0, reagents = {} },
            { id = 2, status = "ok", skillUp = false, trivial = 200, chance = 1, perPoint = 10, profit = 0, reagents = {} },
            { id = 3, status = "ok", skillUp = true, trivial = 100, chance = 1, perPoint = 10, profit = 0, reagents = {} },
        }, 100, 110)
        assert(#empty.steps == 0 and empty.reached == 100 and empty.blocked == true)
        assert(empty.total == 0 and empty.crafts == 0 and #empty.needs == 0, "sin candidatas no hay pasos")
        local none = addon.Crafting.plan({}, 100, 110)
        assert(#none.steps == 0 and none.reached == 100 and none.blocked == true)
    end,

    ["crafting: la curva de oferta valora comprar varias unidades"] = function(addon)
        local prices = { ah = { [4234] = { min = 100, qty = 1 }, [500] = { min = 3000 } }, buy = { [2320] = 50 } }
        local ctx = ctxWith(prices, {
            costForQty = function(itemID, qty)
                if itemID == 4234 then
                    if qty == 5 then return 900, 5 end
                    return 500, 1
                end
            end,
        })
        local result = addon.Crafting.evaluate(10, CAPE, ctx)
        assert(result.status == "ok" and result.reagents[1].unit == 180 and result.cost == 5 * 180 + 2 * 50,
            "5 cueros a coste real medio 180 + hilos 50")
        assert(result.reagents[1].source == "ah")
        ctx.costForQty = function() return 500, 1 end
        local partial = addon.Crafting.evaluate(10, CAPE, ctx)
        assert(partial.reagents[1].unit == 100 and partial.cost == 5 * 100 + 2 * 50,
            "si la curva no cubre las unidades se mantiene el minimo")
    end,

    ["crafting.build usa la curva de oferta en memoria del Scanner"] = function(addon, mock)
        UnitName = function() return "Player" end
        mock.items = { [500] = { name = "Capa", sell = 0, stack = 1, class = 4 }, [4234] = { name = "Cuero", sell = 5, stack = 20, class = 7 } }
        GoldPilotDB = {
            houses = { h = { cut = 0 } },
            vendorBuy = { [2320] = { p = 50, t = 120 } },
            prices = { h = {
                [4234] = { last = { t = 190, min = 300, p50 = 300, qty = 10 } },
                [500] = { last = { t = 190, min = 2000, p50 = 2000, qty = 2 } },
            } },
            chars = { Player = { bags = {}, recipes = { ["165"] = { name = "Peletería", skill = 148, max = 225, t = 1, list = { [10] = CAPE } } } } },
        }
        local house = addon.Scanner.house("h")
        house.byItem[4234] = { 250, 1, 300, 10, 200, 2 }
        local item = addon.Crafting.build(GoldPilotDB, "h", "Player", 200)["165"].list[1]
        assert(item.status == "ok" and item.reagents[1].unit == 250 and item.cost == 1250 + 100,
            "2 a 200 + 1 a 250 + 2 a 300 = 1250 por los 5 cueros")
        house.byItem[4234] = { 200, 2, 250, 1 }
        item = addon.Crafting.build(GoldPilotDB, "h", "Player", 200)["165"].list[1]
        assert(item.reagents[1].unit == 300 and item.cost == 1600,
            "si no hay unidades suficientes se mantiene el minimo observado")
    end,

    ["crafting.build integra la aplicacion y calcula la ganancia diaria"] = function(addon, mock)
        UnitName = function() return "Player" end
        mock.items = { [500] = { name = "Capa", sell = 0, stack = 1, class = 4 }, [4234] = { name = "Cuero", sell = 5, stack = 20, class = 7 } }
        GoldPilotDB = {
            houses = { h = { cut = 0.05 } },
            vendorBuy = { [2320] = { p = 50, t = 120 } },
            prices = { h = { [4234] = { last = { t = 195, min = 300, p50 = 300, qty = 10 } } } },
            chars = { Player = { bags = {}, recipes = { ["165"] = { name = "Peletería", skill = 148, max = 225, t = 1, list = { [10] = CAPE } } } } },
        }
        local originalGet = addon.Market.get
        local ext = { [500] = { t = 196, min = 1800, p50 = 1900, qty = 5, rate = 2.5 } }
        addon.Market.get = function(houseKey, itemID) return houseKey == "h" and ext[itemID] or nil end
        local ok, err = pcall(function()
            local item = addon.Crafting.build(GoldPilotDB, "h", "Player", 200)["165"].list[1]
            assert(item.status == "ok" and item.priceSrc == "EXT" and item.unitPrice == 1800,
                "sin observado usa la aplicacion")
            assert(item.rate == 2.5 and item.profit == math.floor(1800 * 0.95) - 1600
                and item.dailyProfit == math.floor(item.profit * 2.5))
            assert(item.perPoint == math.floor(item.profit / 0.75), "la probabilidad de subida no cambia")
            GoldPilotDB.prices.h[500] = { last = { t = 199, min = 1700, p50 = 1700, qty = 2 } }
            item = addon.Crafting.build(GoldPilotDB, "h", "Player", 200)["165"].list[1]
            assert(item.priceSrc == "OBS" and item.unitPrice == 1700 and item.rate == 2.5)
            assert(item.profit == 15 and item.dailyProfit == math.floor(15 * 2.5))
            GoldPilotDB.prices.h[500] = { last = { t = 190, min = 1700, p50 = 1700, qty = 2 } }
            item = addon.Crafting.build(GoldPilotDB, "h", "Player", 200)["165"].list[1]
            assert(item.priceSrc == "EXT" and item.unitPrice == 1800 and item.profit == 110 and item.dailyProfit == 275,
                "una aplicacion mas reciente gana al observado")
        end)
        addon.Market.get = originalGet
        if not ok then error(err) end
    end,

    ["crafting.build respeta el ajuste appPrices"] = function(addon, mock)
        UnitName = function() return "Player" end
        mock.items = { [500] = { name = "Capa", sell = 0, stack = 1, class = 4 }, [4234] = { name = "Cuero", sell = 5, stack = 20, class = 7 } }
        GoldPilotDB = {
            settings = { appPrices = false },
            houses = { h = { cut = 0.05 } },
            vendorBuy = { [2320] = { p = 50, t = 120 } },
            prices = { h = { [4234] = { last = { t = 195, min = 300, p50 = 300, qty = 10 } },
                [500] = { last = { t = 195, min = 1700, p50 = 1700, qty = 2 } } } },
            chars = { Player = { bags = {}, recipes = { ["165"] = { name = "Peletería", skill = 148, max = 225, t = 1, list = { [10] = CAPE } } } } },
        }
        local originalGet = addon.Market.get
        local queried = 0
        addon.Market.get = function()
            queried = queried + 1
            return { t = 199, min = 1000, p50 = 1000, qty = 5, rate = 4 }
        end
        local ok, err = pcall(function()
            local item = addon.Crafting.build(GoldPilotDB, "h", "Player", 200)["165"].list[1]
            assert(queried == 0 and item.priceSrc == "OBS" and item.unitPrice == 1700)
            assert(item.rate == nil and item.dailyProfit == nil)
            GoldPilotDB.prices.h[500] = nil
            item = addon.Crafting.build(GoldPilotDB, "h", "Player", 200)["165"].list[1]
            assert(item.status == "nodata" and item.noProduct == true)
        end)
        addon.Market.get = originalGet
        if not ok then error(err) end
    end,

    ["crafting: skillChance reparte la probabilidad por umbrales"] = function(addon)
        local f = addon.Crafting.skillChance
        assert(f(50, 100, 120, 140, 160) == 0, "por debajo del requisito")
        assert(f(160, 100, 120, 140, 160) == 0 and f(170, 100, 120, 140, 160) == 0, "gris o más")
        assert(f(100, 100, 120, 140, 160) == 1, "naranja o amarilla")
        assert(f(119, 100, 120, 140, 160) == 1)
        assert(f(120, 100, 120, 140, 160) == 1, "en el umbral amarillo todavía 1")
        assert(f(130, 100, 120, 140, 160) == (160 - 130) / (160 - 120))
        assert(f(150, 100, 120, 140, 160) == 0.25)
        assert(f(999, 1, 1, 1, 1000) == 0.01, "suelo del 1 %")
        assert(f(100, 100, 200, 200, 200) == 1, "amarilla en gris")
    end,

    ["crafting.build usa los reactivos oficiales de vendedor si no hay precio observado"] = function(addon, mock)
        UnitName = function() return "Player" end
        mock.items = {
            [500] = { name = "Capa", sell = 0, stack = 1, class = 4 },
            [3371] = { name = "Frasco", sell = 1, stack = 20, class = 7 },
            [765] = { name = "Hierba", sell = 1, stack = 20, class = 7 },
        }
        local recipe = { n = "Capa", o = 500, q = 1, d = 1, u = true, t = 200,
            r = { { q = 2, ids = { 3371 } }, { q = 1, ids = { 765 } } } }
        GoldPilotDB = {
            houses = { h = { cut = 0 } }, vendorBuy = {},
            prices = { h = { [500] = { last = { t = 190, min = 1000, p50 = 1000, qty = 10 } } } },
            chars = { Player = { bags = {}, recipes = { ["165"] = { name = "Peletería", skill = 148, max = 225, t = 1,
                list = { [10] = recipe } } } } },
        }
        local catalog = addon.RecipesCatalog.vendorReagents
        assert(catalog[3371].p == 18 and catalog[3371].u == true)
        assert(catalog[765].p == 40 and catalog[765].u == false)
        local item = addon.Crafting.build(GoldPilotDB, "h", "Player", 200)["165"].list[1]
        assert(item.status == "ok" and item.reagents[1].source == "vendor" and item.reagents[1].unit == 18)
        assert(item.reagents[2].source == "vendor" and item.reagents[2].unit == 40)
        assert(item.cost == 2 * 18 + 40 and item.profit == 1000 - 76)
        assert(item.limited == true and item.reagents[2].limited == true and item.reagents[1].limited == nil,
            "solo el reactivo de stock limitado avisa")
        GoldPilotDB.vendorBuy[3371] = { p = 5, t = 195, u = false }
        local observed = addon.Crafting.build(GoldPilotDB, "h", "Player", 200)["165"].list[1]
        assert(observed.reagents[1].unit == 5 and observed.reagents[1].source == "vendor", "manda lo observado")
        assert(observed.cost == 5 * 2 + 40 and observed.limited == true)
    end,

    ["crafting: evaluate rellena los umbrales de la receta o del catálogo sin tocar la probabilidad"] = function(addon)
        local prices = { ah = { [1] = { min = 100 }, [10] = { min = 200 } } }
        local ctx = ctxWith(prices, { cut = 0, skill = 148 })
        local recipe = { n = "Umbrales", o = 10, q = 1, d = 1, u = true, t = 200, req = 100, y = 120, g = 140, gr = 160,
            r = { { q = 1, ids = { 1 } } } }
        local result = addon.Crafting.evaluate(1, recipe, ctx)
        assert(result.req == 100 and result.yellow == 120 and result.green == 140 and result.gray == 160)
        assert(result.chance == 0.75 and result.perPoint == math.floor(100 / 0.75),
            "chance y perPoint siguen como antes")
        local plain = { n = "Sin umbrales", o = 10, q = 1, d = 1, u = true, t = 200, r = { { q = 1, ids = { 1 } } } }
        local before = addon.Crafting.evaluate(2, plain, ctx)
        assert(before.req == nil and before.yellow == nil and before.green == nil and before.gray == nil)
        local fromCatalog = addon.Crafting.evaluate(2, plain, ctxWith(prices, { cut = 0, skill = 148,
            catalog = { [2] = { req = 1, y = 10, g = 20, gr = 30 } } }))
        assert(fromCatalog.req == 1 and fromCatalog.yellow == 10 and fromCatalog.green == 20 and fromCatalog.gray == 30)
        assert(fromCatalog.chance == 0.75, "la probabilidad de evaluate no cambia")
    end,

    ["crafting: planOptimal elige la ruta óptima punto a punto y agrupa pasos"] = function(addon)
        local A = { id = 1, name = "A", o = 501, q = 1, status = "ok", learned = true, profit = 50,
            req = 100, yellow = 100, green = 100, gray = 101,
            reagents = { { itemID = 10, quantity = 2, unit = 50, source = "ah", owned = 1 } } }
        local B = { id = 2, name = "B", o = 502, q = 1, status = "ok", learned = true, profit = 20,
            req = 100, yellow = 100, green = 100, gray = 110,
            reagents = { { itemID = 10, quantity = 1, unit = 50, source = "ah", owned = 1 } } }
        local plan = addon.Crafting.planOptimal({ A, B }, 100, 103)
        assert(plan.reached == 103 and plan.target == 103 and plan.blocked == false)
        assert(#plan.steps == 2 and plan.steps[1].item == A)
        assert(plan.steps[1].from == 100 and plan.steps[1].to == 101)
        assert(plan.steps[1].crafts == 1 and plan.steps[1].profit == 50)
        assert(plan.steps[2].item == B and plan.steps[2].from == 101 and plan.steps[2].to == 103)
        assert(plan.steps[2].crafts == 3 and plan.steps[2].profit == 60,
            "B: 1/0.9 + 1/0.8 = 2.36 -> 3 fabricaciones")
        assert(plan.crafts == 4 and plan.total == 110)
        assert(#plan.needs == 1 and plan.needs[1].itemID == 10 and plan.needs[1].qty == 4 and plan.needs[1].max == 60,
            "2 + 3 brutos menos 1 propio = 4")
        assert(#plan.usedUnlearned == 0 and plan.acquireTotal == 0)
        local blocked = addon.Crafting.planOptimal({
            { id = 9, status = "ok", learned = true, profit = 10, req = 100, yellow = 100, gray = 102, green = 100 },
        }, 100, 105)
        assert(blocked.reached == 102 and blocked.target == 105 and blocked.blocked == true)
        local noGray = addon.Crafting.planOptimal({ { id = 9, status = "ok", profit = 10 } }, 100, 105)
        assert(noGray.reached == 100 and #noGray.steps == 0 and noGray.blocked == true,
            "sin gray ni trivial no se usa")
    end,

    ["crafting: planOptimal soporta no aprendidas con coste de adquisición una sola vez"] = function(addon)
        local learned = { id = 1, name = "Sabida", o = 501, q = 1, status = "ok", learned = true, profit = 10,
            req = 100, yellow = 100, green = 100, gray = 102, reagents = {} }
        local fresh = { id = 2, name = "Nueva", o = 502, q = 1, status = "ok", learned = false, acquireCost = 50,
            profit = 100, req = 100, yellow = 100, green = 100, gray = 103, reagents = {} }
        local base = addon.Crafting.planOptimal({ learned, fresh }, 100, 103)
        assert(base.reached == 102 and base.blocked == true, "sin includeUnlearned no usa la no aprendida")
        assert(#base.steps == 1 and base.steps[1].item == learned and base.steps[1].crafts == 3 and base.total == 30)
        local plan = addon.Crafting.planOptimal({ learned, fresh }, 100, 103, { includeUnlearned = true })
        assert(plan.reached == 103 and plan.blocked == false and #plan.steps == 1)
        assert(plan.steps[1].item == fresh and plan.steps[1].from == 100 and plan.steps[1].to == 103)
        assert(plan.steps[1].crafts == 6 and plan.steps[1].profit == 600 and plan.steps[1].acquireCost == 50)
        assert(#plan.usedUnlearned == 1 and plan.usedUnlearned[1] == fresh and plan.acquireTotal == 50)
        assert(plan.total == 550 and plan.crafts == 6)
        local free = { id = 4, name = "Gratis", o = 504, q = 1, status = "ok", learned = false, acquireCost = 0,
            profit = 100, req = 100, yellow = 100, green = 100, gray = 103, reagents = {} }
        local withFree = addon.Crafting.planOptimal({ learned, free }, 100, 103, { includeUnlearned = true })
        assert(#withFree.steps == 1 and withFree.steps[1].item == free and withFree.acquireTotal == 0,
            "las gratuitas cuentan en el DP base")
        local solid = { id = 1, name = "Sabida", o = 501, q = 1, status = "ok", learned = true, profit = 100,
            req = 100, yellow = 100, green = 100, gray = 110, reagents = {} }
        local costly = { id = 3, name = "Cara", o = 503, q = 1, status = "ok", learned = false, acquireCost = 500,
            profit = 10, req = 100, yellow = 100, green = 100, gray = 110, reagents = {} }
        local choose = addon.Crafting.planOptimal({ solid, costly }, 100, 102, { includeUnlearned = true })
        assert(#choose.steps == 1 and choose.steps[1].item == solid and choose.acquireTotal == 0,
            "si la no aprendida no compensa, se queda la aprendida")
    end,

    ["crafting: missingRecipes filtra por facción y calcula vendedor, instructor, AH y break-even"] = function(addon, mock)
        addon.RecipesCatalog = {
            vendorReagents = { [10] = { p = 20, u = true } },
            trainers = { ["165"] = {
                { n = "Instructora Alianza", z = "Z", f = "A", m = 1, x = 1, y = 1, max = 150 },
                { n = "Instructor Horda", z = "Z", f = "H", m = 2, x = 1, y = 1, max = 225 },
                { n = "Instructor Neutral", z = "Z", f = "N", m = 3, x = 1, y = 1, max = 75 },
            } },
            recipes = { ["165"] = {
                [101] = { o = 500, q = 1, req = 100, y = 120, g = 140, gr = 160, src = "V", plan = 900, bp = 999,
                    v = { { n = "Vendedor A", f = "A", p = 300 }, { n = "Vendedor H", f = "H", p = 100 },
                        { n = "Vendedor N", f = "N", p = 500 } }, r = { { q = 2, ids = { 10 } } } },
                [102] = { o = 501, q = 1, req = 110, y = 130, g = 150, gr = 170, src = "T", r = { { q = 1, ids = { 10 } } } },
                [103] = { o = 502, q = 1, req = 120, y = 140, g = 160, gr = 180, src = "A", plan = 901,
                    r = { { q = 1, ids = { 10 } } } },
                [104] = { o = 503, q = 1, req = 130, y = 150, g = 170, gr = 190, src = "D", r = { { q = 1, ids = { 10 } } } },
                [105] = { o = 504, q = 1, req = 200, y = 220, g = 240, gr = 260, src = "V",
                    v = { { n = "Vendedor A", f = "A", p = 10 } }, r = { { q = 1, ids = { 10 } } } },
                [106] = { o = 505, q = 1, req = 100, y = 120, g = 140, gr = 160, src = "V", plan = 902,
                    v = { { n = "Vendedor H", f = "H", p = 50 } }, r = { { q = 1, ids = { 10 } } } },
                [107] = { o = 506, q = 1, req = 100, y = 120, g = 140, gr = 160, src = "A", plan = 903,
                    r = { { q = 1, ids = { 10 } } } },
                [108] = { o = 507, q = 1, req = 100, y = 120, g = 140, gr = 160, src = "T", r = { { q = 1, ids = { 10 } } } },
                [109] = { o = 508, q = 1, req = 100, y = 120, g = 140, gr = 160, src = "A", plan = 904,
                    r = { { q = 1, ids = { 10 } } } },
                [110] = { o = 509, q = 1, req = 100, y = 120, g = 140, gr = 100, src = "V",
                    v = { { n = "Vendedor N", f = "N", p = 10 } }, r = { { q = 1, ids = { 10 } } } },
            } },
        }
        local function priced(value, qty)
            return { last = { t = 199, min = value, p50 = value, qty = qty or 10 } }
        end
        local db = {
            houses = { h = { cut = 0 } }, vendorBuy = {},
            prices = { h = {
                [500] = priced(500), [501] = priced(300), [502] = priced(200), [503] = priced(100),
                [504] = priced(500), [505] = priced(400), [506] = priced(300), [507] = priced(300),
                [508] = priced(250), [509] = priced(10),
                [901] = priced(250), [902] = priced(230), [903] = priced(180), [904] = priced(90),
            } },
            chars = { Ana = { bags = {}, bank = {}, recipes = { ["165"] = { name = "Peletería", skill = 115, max = 225, t = 1,
                list = { [109] = { n = "Aprendida", o = 508, q = 1, r = { { q = 1, ids = { 10 } } } } } } } } },
        }
        GoldPilotDB = db
        local miss = addon.Crafting.missingRecipes(db, "h", "Ana", "165", 200, { faction = "A" })
        local byId = {}
        for _, item in ipairs(miss) do byId[item.id] = item end
        assert(byId[109] == nil, "las ya aprendidas no salen")
        assert(byId[105] == nil, "fuera de la ventana de habilidad")
        assert(byId[110] == nil, "gris y sin ganancia no sale")
        assert(miss[1].id == 101, "primero la receta aprendible con más ganancia")
        local vendor = byId[101]
        assert(vendor and vendor.acquireVia == "vendor" and vendor.acquireCost == 300)
        assert(vendor.vendor.n == "Vendedor A" and vendor.breakEven == 1 and vendor.learned == false)
        assert(vendor.src == "V" and vendor.plan == 900 and vendor.canLearnNow == true)
        assert(vendor.req == 100 and vendor.yellow == 120 and vendor.green == 140 and vendor.gray == 160)
        assert(vendor.profit == 460 and vendor.roiReason == "both")
        local trainer = byId[102]
        assert(trainer and trainer.acquireVia == "trainer" and trainer.acquireCost == 0)
        assert(trainer.trainer and trainer.trainer.n == "Instructora Alianza" and trainer.breakEven == nil)
        local ah = byId[103]
        assert(ah and ah.acquireVia == "ah" and ah.acquireCost == 250 and ah.vendor == nil)
        assert(ah.breakEven == 2, "250 / 180 se recupera con 2 fabricaciones")
        local drop = byId[104]
        assert(drop and drop.acquireVia == "drop" and drop.acquireCost == nil and drop.breakEven == nil)
        local hordeFallback = byId[106]
        assert(hordeFallback and hordeFallback.acquireVia == "ah" and hordeFallback.acquireCost == 230,
            "sin vendedor de tu facción recurre al plano en subasta")
        assert(byId[107].acquireVia == "ah" and byId[107].acquireCost == 180)
        assert(byId[108].acquireVia == "trainer" and byId[108].trainer.n == "Instructora Alianza")
        local all = addon.Crafting.missingRecipes(db, "h", "Ana", "165", 200, { faction = "A", all = true })
        local allById = {}
        for _, item in ipairs(all) do allById[item.id] = item end
        assert(allById[105] and allById[105].req == 200 and allById[105].canLearnNow == false)
        local horde = addon.Crafting.missingRecipes(db, "h", "Ana", "165", 200, { faction = "H" })
        local hBy = {}
        for _, item in ipairs(horde) do hBy[item.id] = item end
        assert(hBy[101].acquireVia == "vendor" and hBy[101].vendor.n == "Vendedor H" and hBy[101].acquireCost == 100)
        assert(hBy[101].breakEven == 1)
        assert(hBy[106].acquireVia == "vendor" and hBy[106].acquireCost == 50 and hBy[106].vendor.n == "Vendedor H")
        assert(hBy[102].acquireVia == "trainer" and hBy[102].trainer.n == "Instructor Horda")
        assert(hBy[108].acquireVia == "trainer" and hBy[108].trainer.n == "Instructor Horda")
        assert(hBy[107].acquireVia == "ah" and hBy[107].acquireCost == 180, "un plano de subasta sirve a cualquier facción")
    end,
}
