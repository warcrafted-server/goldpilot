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
}
