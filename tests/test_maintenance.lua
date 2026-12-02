return {
    ["maintenance poda los enlaces viejos y conserva los que siguen en el inventario"] = function(addon)
        local now = 200 * 86400
        local db = {
            chars = {
                Player = { bags = { [25] = 2, ["100:222"] = 1 }, bank = { [35] = 1 } },
                Other = { bags = { [40] = 1 } },
            },
            links = {
                ["100:222"] = "item:100::::::::::::1:222",
                ["200:333"] = "item:200::::::::::::1:333",
                ["300:444"] = "item:300::::::::::::1:444",
            },
            linkSeen = {
                ["200:333"] = now - 29 * 86400,
                ["300:444"] = now - 31 * 86400,
            },
        }
        assert(addon.Maintenance.pruneLinks(db, now) == 1)
        assert(db.links["100:222"] and db.links["200:333"], "bolsas o visto hace menos de 30 días")
        assert(db.links["300:444"] == nil, "viejo y sin bolsas: fuera")
        assert(db.linkSeen["300:444"] == nil and db.linkSeen["200:333"] ~= nil)
    end,

    ["maintenance conserva y fecha los enlaces antiguos que aún no tienen fecha"] = function(addon)
        local now = 200 * 86400
        local db = {
            chars = { Player = { bags = {} } },
            links = { ["500:666"] = "item:500::::::::::::1:666" },
        }
        assert(addon.Maintenance.pruneLinks(db, now) == 0)
        assert(db.links["500:666"], "sin fecha no se borra en la primera poda")
        assert(db.linkSeen["500:666"] == now, "se le asigna la fecha actual")
    end,

    ["maintenance conserva los enlaces viejos que siguen en stock, gangas o lista de la compra"] = function(addon)
        local now = 200 * 86400
        local db = {
            chars = { Player = { bags = {} } },
            links = {
                [600] = "item:600::::::::::::1:0",
                [700] = "item:700::::::::::::1:0",
                [800] = "item:800::::::::::::1:0",
                [900] = "item:900::::::::::::1:0",
            },
            linkSeen = {
                [600] = now - 31 * 86400,
                [700] = now - 31 * 86400,
                [800] = now - 31 * 86400,
                [900] = now - 31 * 86400,
            },
            profit = { stock = { ["Player-Realm"] = { [600] = { qty = 1, cost = 100 } } } },
            deals = { Alliance = { items = { [700] = true } } },
            shopping = { [800] = true },
        }
        assert(addon.Maintenance.pruneLinks(db, now) == 1)
        assert(db.links[600] and db.links[700] and db.links[800], "aún se usan en el addon")
        assert(db.links[900] == nil, "viejo y sin uso: fuera")
    end,

    ["maintenance limita vendorPrices y no toca los objetos que siguen en bolsas"] = function(addon)
        local db = { chars = { Player = { bags = { [10] = 1 } } }, vendorPrices = {} }
        for itemID = 1, 6000 do db.vendorPrices[itemID] = itemID end
        db.vendorPrices[10] = 7
        assert(addon.Maintenance.pruneVendorPrices(db) == 1000)
        local count = 0
        for _ in pairs(db.vendorPrices) do count = count + 1 end
        assert(count == 5000 and db.vendorPrices[10] == 7, "tope de 5000 y el de bolsas se conserva")
    end,
}
