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
        assert(db.schema == 4)
        assert(db.vendorOK[2589] == true and db.vendorOK[2592] == true)
        assert(db.vendorOK[999] == true, "lo ya probado se conserva")
        assert(db.vendorOK[1001] == nil and db.vendorOK[2770] == nil)
        assert(db.settings.deals == nil and db.settings.dealsSmall == nil and db.settings.dealsAffordable == nil)
        assert(db.settings.tooltip == false)
    end,

    ["migración 4 no falla sin libro ni ajustes"] = function(addon)
        local db = { schema = 3 }
        assert(addon.Migrations:run(db))
        assert(db.schema == 4 and type(db.vendorOK) == "table")
    end,
}
