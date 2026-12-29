return {
    ["migraciones 4 y 6: vendorOK vacío (el libro antiguo no es fiable) y sin ajustes de gangas antiguos"] = function(addon)
        local db = {
            schema = 3,
            settings = { deals = {}, dealsSmall = true, dealsAffordable = false, tooltip = false },
            itemNames = { Wool = 2592 },
            vendorOK = { [999] = true },
            ledger = { [1970] = {
                { kind = "sell", venue = "vendor", itemID = 2589, name = "Linen", qty = 1 },
                { kind = "sell", venue = "vendor", name = "Wool", qty = 2 },
                { kind = "sell", venue = "auction", itemID = 1001, name = "Sword", qty = 1 },
                { kind = "buy", itemID = 2770, name = "Copper", qty = 5 },
            } },
        }
        assert(addon.Migrations:run(db))
        assert(db.schema == 6)
        assert(next(db.vendorOK) == nil, "cada objeto se vuelve a probar con su primera venta real")
        assert(db.settings.deals == nil and db.settings.dealsSmall == nil and db.settings.dealsAffordable == nil)
        assert(db.settings.tooltip == false and db.settings.affordable == false)
    end,

    ["migración 4 no falla sin libro ni ajustes"] = function(addon)
        local db = { schema = 3 }
        assert(addon.Migrations:run(db))
        assert(db.schema == 6 and type(db.vendorOK) == "table")
    end,

    ["migración 5 da cantidad a la Mi lista antigua y borra lo que no tiene máximo"] = function(addon)
        local db = { schema = 4, shopping = {
            [2589] = { itemID = 2589, max = 150 },
            [2592] = { itemID = 2592, max = 300, qty = 8, bought = 2 },
            [2770] = { itemID = 2770, max = 0 },
            [1001] = { itemID = 1001 },
            [1002] = "basura",
        } }
        assert(addon.Migrations:run(db))
        assert(db.schema == 6)
        assert(db.shopping[2589].max == 150 and db.shopping[2589].qty == 200 and db.shopping[2589].bought == 0)
        assert(db.shopping[2592].qty == 8 and db.shopping[2592].bought == 2)
        assert(db.shopping[2770] == nil and db.shopping[1001] == nil and db.shopping[1002] == nil)
    end,

    ["migración 5 no falla sin lista de la compra"] = function(addon)
        local db = { schema = 4 }
        assert(addon.Migrations:run(db) and db.schema == 6)
    end,

    ["migración 6 vacía la lista de probados y deja la lista negra"] = function(addon)
        local db = { schema = 5, vendorOK = { [5530] = true }, unsellable = { [814] = true } }
        assert(addon.Migrations:run(db) and db.schema == 6)
        assert(db.vendorOK[5530] == nil and db.unsellable[814] == true)
    end,

    ["migración 2 no falla si una sección ya tiene un valor que no es tabla"] = function(addon)
        local db = {
            schema = 1,
            houses = { ["Alliance-unknown"] = { lastSeen = 30 }, Alliance = "basura" },
            chars = { ["Warren-unknown"] = { seen = 10 }, Warren = 5 },
        }
        assert(addon.Migrations:run(db) and db.schema == 6)
        assert(db.houses.Alliance == "basura" and db.chars.Warren == 5)
        assert(db.houses["Alliance-unknown"] == nil and db.chars["Warren-unknown"] == nil)
    end,

    ["migración fallida guarda la copia profunda con el contenido anterior"] = function(addon)
        local original = addon.Migrations.steps[3]
        addon.Migrations.steps[3] = function(db)
            db.prices.h[1] = "mutado"
            db.prices.extra = { [1] = "nuevo" }
            error("fallo")
        end
        local db = { schema = 2, prices = { h = { [1] = "antes" } }, keep = true }
        db.prices.loop = db.prices
        local ok = addon.Migrations:run(db)
        addon.Migrations.steps[3] = original
        assert(not ok and addon.safeMode)
        assert(db.backup.keep and db.backup.prices.h[1] == "antes")
        assert(db.backup.prices.extra == nil and db.backup.prices ~= db.prices)
        assert(db.backup.prices.loop == db.backup.prices)
    end,
}
