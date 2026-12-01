return {
    ["migración 4 marca vendorOK desde el libro y borra los ajustes de gangas antiguos"] = function(addon)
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
        assert(db.schema == 5)
        assert(db.vendorOK[2589] == true and db.vendorOK[2592] == true)
        assert(db.vendorOK[999] == true, "lo ya probado se conserva")
        assert(db.vendorOK[1001] == nil and db.vendorOK[2770] == nil)
        assert(db.settings.deals == nil and db.settings.dealsSmall == nil and db.settings.dealsAffordable == nil)
        assert(db.settings.tooltip == false)
    end,

    ["migración 4 no falla sin libro ni ajustes"] = function(addon)
        local db = { schema = 3 }
        assert(addon.Migrations:run(db))
        assert(db.schema == 5 and type(db.vendorOK) == "table")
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
        assert(db.schema == 5)
        assert(db.shopping[2589].max == 150 and db.shopping[2589].qty == 200 and db.shopping[2589].bought == 0)
        assert(db.shopping[2592].qty == 8 and db.shopping[2592].bought == 2)
        assert(db.shopping[2770] == nil and db.shopping[1001] == nil and db.shopping[1002] == nil)
    end,

    ["migración 5 no falla sin lista de la compra"] = function(addon)
        local db = { schema = 4 }
        assert(addon.Migrations:run(db) and db.schema == 5)
    end,
}
