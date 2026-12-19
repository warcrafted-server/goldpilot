local function price(t, p50, qty)
    return { last = { t = t, p50 = p50, min = p50, qty = qty } }
end

local function inventoryDB(bags, prices, bank, chars)
    return {
        chars = chars or { A = { bags = bags or {}, bank = bank or {} } },
        prices = { h = prices or {} },
    }
end

local function card(result, id, where, char)
    for _, value in ipairs(result.cards) do
        if value.id == id and (where == nil or value.where == where)
            and (char == nil or value.char == char) then return value end
    end
end

return {
    ["consejos de subasta, correo, otros sitios y totales"] = function(addon, mock)
        mock.items = {
            [1] = { sell = 10, stack = 1, class = 0, bind = 0 },
            [2] = { sell = 20, stack = 1, class = 4, bind = 1 },
        }
        local db = inventoryDB({ [1] = 2, [2] = 1 }, { [1] = price(99990, 1000, 10) }, { [1] = 1 })
        db.chars.A.bound = { [2] = 1 }
        db.chars.A.seen = 80
        db.mailPending = { A = { t = 995, money = 500, items = 2 } }
        local inv = addon.Inventory.build(db, "h", "A", 1000, { where = "bags" })
        assert(#inv.rows == 2)
        local result = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = 1000 })
        local auction, mail, bank = card(result, "auction"), card(result, "mail"), card(result, "elsewhere", "bank", "A")
        assert(auction and mail and bank)
        assert(mail.count == 2 and mail.gain == 500 and mail.confidence == 0.95)
        assert(bank.where == "bank" and bank.char == "A" and bank.seen == 80)
        assert(auction.items[1].forSale == 10 and db.chars.A.bags[1] == 2)
        assert(result.totals.now == auction.gain + mail.gain)
    end,
    ["inventario filtra sitio y timestamp"] = function(addon)
        local db = inventoryDB({ [1] = 1 }, { [1] = price(900, 1000, 10) }, { [1] = 2 })
        local bags = addon.Inventory.build(db, "h", "A", 1000, { where = "bags" })
        local bank = addon.Inventory.build(db, "h", "A", 1000, { where = "bank" })
        assert(#bags.rows == 1 and bags.rows[1].qty == 1 and bags.rows[1].t == 900)
        assert(#bank.rows == 1 and bank.rows[1].qty == 2 and bank.rows[1].t == 900)
    end,
    ["vendedor excluye ligados y sin precio vigente e incluye calidad cero"] = function(addon, mock)
        mock.items = {
            [1] = { sell = 100, stack = 1, class = 0 },
            [2] = { sell = 200, stack = 1, class = 0 },
            [3] = { sell = 300, stack = 1, class = 0 },
        }
        addon.Valuation.registerVendor(function(key) return ({ [1] = 100, [2] = 200, [3] = 300 })[key] end)
        local db = inventoryDB({ [1] = 2, [2] = 1, [3] = 1 }, {
            [1] = price(999, 100, 1), [2] = price(1, 1000, 1),
        })
        db.chars.A.bound = { [1] = 2 }
        local result = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = 1000,
            quality = function(key) if key == 3 then return 0 end end })
        local vendor = card(result, "vendor")
        assert(vendor and vendor.count == 1 and vendor.gain == 300)
        assert(vendor.confidence == 1 and vendor.items[1].key == 3 and vendor.oldest == nil)
    end,
    ["dato caducado no genera subasta"] = function(addon, mock)
        mock.items[1] = { sell = 0, stack = 1, class = 0 }
        local db = inventoryDB({ [1] = 1 }, { [1] = price(1, 1000, 25) })
        local result = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = 200000 })
        assert(card(result, "auction") == nil)
    end,
    ["orden por ganancia ponderada y minimo de ganancia"] = function(addon, mock)
        mock.items[1] = { sell = 1, stack = 1, class = 0 }
        mock.items[2] = { sell = 600, stack = 1, class = 0 }
        addon.Valuation.registerVendor(function(key) if key == 2 then return 600 end end)
        local db = inventoryDB({ [1] = 1, [2] = 1 }, { [1] = price(999, 1000, 1) })
        local result = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = 1000,
            quality = function(key) if key == 2 then return 0 end end })
        assert(result.cards[1].id == "vendor" and result.cards[2].id == "auction")
        local low = inventoryDB({ [1] = 1 }, { [1] = price(999, 100, 1) })
        local hidden = addon.Advice.build({ db = low, houseKey = "h", char = "A", now = 1000,
            opts = { minGain = 1000 } })
        assert(card(hidden, "auction") == nil and hidden.totals.now == 0)
    end,
    ["refresh primero y despues de acciones"] = function(addon, mock)
        mock.items[1] = { sell = 1, stack = 1, class = 0 }
        mock.items[2] = { sell = 1, stack = 1, class = 0 }
        mock.items[3] = { sell = 1, stack = 1, class = 0 }
        local db = inventoryDB({ [1] = 1, [2] = 1, [3] = 1 }, {
            [1] = price(100000, 1000, 10), [2] = price(110000, 1000, 10), [3] = price(190000, 1000, 10),
        })
        local first = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = 200000 })
        assert(first.cards[1].id == "refresh" and first.cards[1].count == 2 and first.cards[1].oldest == 100000)
        db.prices.h[1] = price(99990, 1000, 10)
        db.prices.h[2] = price(99995, 1000, 10)
        db.prices.h[3] = price(1, 1000, 10)
        local later = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = 100000 })
        assert(later.cards[1].id == "auction" and later.cards[#later.cards].id == "refresh")
    end,
    ["limite de sitios conserva el total completo"] = function(addon, mock)
        mock.items[1] = { sell = 1, stack = 1, class = 0 }
        local chars = {
            A = { bags = {}, bank = { [1] = 1 } },
            B = { bags = { [1] = 2 }, bank = { [1] = 3 } },
            C = { bags = { [1] = 4 }, bank = {} },
        }
        local db = inventoryDB({}, { [1] = price(999, 1000, 10) }, nil, chars)
        local result = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = 1000,
            opts = { maxPlaces = 1 } })
        assert(result.totals.elsewhere == 9500)
        local count = 0
        for _, value in ipairs(result.cards) do if value.id == "elsewhere" then count = count + 1 end end
        assert(count == 1)
    end,
    ["correo solo con oro y correo de otro personaje"] = function(addon)
        local db = { mailPending = {
            A = { t = 10, money = 50, items = 0 }, B = { t = 9, money = 70, items = 0 },
        } }
        local result = addon.Advice.build({ db = db, char = "A", now = 100 })
        assert(card(result, "mail") and card(result, "mail").count == 0)
        assert(card(result, "mail_other", nil, "B") and card(result, "mail_other").gain == 70)
        assert(result.totals.now == 50 and result.totals.mail == 120)
    end,
    ["ámbito actual excluye otros y conserva banco propio"] = function(addon, mock)
        mock.items[1] = { sell = 1, stack = 1, class = 0 }
        local db = inventoryDB({}, { [1] = price(999, 1000, 10) }, nil, {
            A = { bags = {}, bank = { [1] = 1 } }, B = { bags = { [1] = 2 }, bank = { [1] = 3 } },
        })
        db.mailPending = { A = { money = 10, items = 0 }, B = { money = 20, items = 0 } }
        local current = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = 1000, account = false })
        assert(not card(current, "mail_other") and not card(current, "elsewhere", "bags", "B"))
        assert(card(current, "elsewhere", "bank", "A"))
        assert(current.totals.mail == 10 and current.totals.elsewhere == 950,
            tostring(current.totals.mail) .. ":" .. tostring(current.totals.elsewhere))
        local account = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = 1000, account = true })
        local default = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = 1000 })
        assert(card(account, "mail_other", nil, "B") and card(account, "elsewhere", "bags", "B"))
        assert(account.totals.mail == 30 and account.totals.elsewhere == 5700)
        assert(default.totals.mail == account.totals.mail and default.totals.elsewhere == account.totals.elsewhere)
    end,
    ["bolsas propias no aparecen en otros sitios"] = function(addon, mock)
        mock.items[1] = { sell = 1, stack = 1, class = 0 }
        local db = inventoryDB({ [1] = 4 }, { [1] = price(999, 1000, 10) }, nil)
        for _, account in ipairs({ false, true }) do
            local result = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = 1000,
                account = account })
            assert(not card(result, "elsewhere", "bags", "A"))
            assert(result.totals.elsewhere == 0)
        end
        local result = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = 1000 })
        assert(not card(result, "elsewhere", "bags", "A"))
        assert(result.totals.elsewhere == 0)
    end,
    ["tendencias usan unidades en venta y valor del cambio"] = function(addon, mock)
        mock.items[1] = { sell = 1, stack = 1, class = 0 }
        mock.items[2] = { sell = 1, stack = 1, class = 0 }
        mock.items[3] = { sell = 1, stack = 1, class = 0 }
        local now = 10 * 86400 + 100
        local db = inventoryDB({ [1] = 1, [2] = 1, [3] = 1 }, {})
        for key, values in pairs({ [1] = { 120, 20 }, [2] = { 80, 25 }, [3] = { 150, 19 } }) do
            local current, qty = values[1], values[2]
            addon.Prices.record(db, "h", key, { min = 100, p50 = 100, qty = qty }, now - 2 * 86400)
            addon.Prices.record(db, "h", key, { min = current, p50 = current, qty = qty }, now)
        end
        local result = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = now })
        local up, down = card(result, "trend_up"), card(result, "trend_down")
        assert(up and up.count == 1 and up.gain == 20 and up.oldest == now)
        assert(up.items[1].value == 20 and up.items[1].percent == 20 and up.items[1].forSale == 20)
        assert(down and down.count == 1 and down.gain == -20)
        assert(down.items[1].value == -20 and down.items[1].percent == -20 and down.items[1].forSale == 25)
    end,
    ["consejos vacios y correo expirado"] = function(addon)
        local empty = addon.Advice.build({ db = {}, char = "A", now = 1000 })
        assert(#empty.cards == 0 and empty.totals.now == 0 and empty.totals.mail == 0)
        local expired = addon.Advice.build({ db = { mailPending = {
            A = { t = 1, money = 100, items = 1, expires = 999 },
        } }, char = "A", now = 1000 })
        assert(#expired.cards == 0 and expired.totals.mail == 0)
    end,
    ["no muta la base de datos"] = function(addon, mock)
        mock.items[1] = { sell = 1, stack = 1, class = 0 }
        local db = inventoryDB({ [1] = 2 }, { [1] = price(999, 1000, 10) })
        local beforeT, beforeBags = db.prices.h[1].last.t, db.chars.A.bags[1]
        addon.Advice.build({ db = db, houseKey = "h", char = "A", now = 1000 })
        assert(db.prices.h[1].last.t == beforeT and db.chars.A.bags[1] == beforeBags)
    end,
    ["foto del buzón" ] = function(addon, mock)
        local oldCount, oldHeader = GetInboxNumItems, GetInboxHeaderInfo
        local oldTime, oldUnit = time, UnitName
        local mails = {
            { money = 25, hasItem = 1, cod = 0, daysLeft = 2 },
            { money = 0, hasItem = 1, cod = 50, daysLeft = 1 },
        }
        GetInboxNumItems = function() return #mails, 8 end
        GetInboxHeaderInfo = function(i)
            local m = mails[i]
            return nil, nil, "S", "Asunto", m.money, m.cod, m.daysLeft, m.hasItem
        end
        time = function() return 1000 end
        UnitName = function() return "A" end
        GoldPilotDB = {}
        addon.Modules:enableAll()
        mock.fire("MAIL_SHOW")
        mock.fire("MAIL_INBOX_UPDATE")
        assert(GoldPilotDB.mailPending.A.money == 25 and GoldPilotDB.mailPending.A.items == 1)
        local listed = GoldPilotDB.mailPending.A
        assert(listed.counted == 1 and #listed.list == 1)
        assert(listed.list[1].name == "Asunto" and listed.list[1].money == 25)
        assert(GoldPilotDB.mailPending.A.total == 8 and GoldPilotDB.mailPending.A.expires == 173800)
        mock.fire("MAIL_CLOSED")
        mails[1].money = 99
        mock.fire("MAIL_INBOX_UPDATE")
        assert(GoldPilotDB.mailPending.A.money == 25)
        GetInboxNumItems, GetInboxHeaderInfo, time, UnitName = oldCount, oldHeader, oldTime, oldUnit
    end,
    ["consejo de zona con la sesión en curso y el ámbito"] = function(addon, mock)
        mock.items[1] = { sell = 1, stack = 1, class = 0 }
        local db = inventoryDB({}, { [1] = price(199000, 1000, 10) })
        db.sessions = {
            { char = "A", maps = { [5] = { active = 3600, coin = 0, items = { [1] = 1 } } } },
            { char = "B", maps = { [6] = { active = 7200, coin = 0, items = { [1] = 4 } } } },
        }
        local character = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = 200000, account = false })
        local zone = card(character, "zone")
        assert(zone and zone.count == 1 and zone.mapID == 5)
        assert(zone.gain == 950 and zone.confidence == 0.9 and zone.active == 3600)
        assert(zone.kind == "info" and zone.per == "hour" and zone.class == "OBS")
        assert(#zone.items == 1 and zone.items[1].mapID == 5 and zone.items[1].value == 950)
        assert(character.totals.now == 0)
        local account = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = 200000, account = true })
        local all = card(account, "zone")
        assert(all.count == 2 and all.mapID == 6 and all.gain == 1900)
        assert(all.items[1].mapID == 6 and all.items[1].value == 1900 and all.items[2].mapID == 5)
        local current = { char = "A", last = 199000, lastMap = 8,
            maps = { [8] = { active = 1100, coin = 0, items = { [1] = 3 } } } }
        local live = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = 200000,
            account = true, session = current })
        local best = card(live, "zone")
        assert(best.count == 3 and best.mapID == 8 and best.active == 1280)
        assert(best.gain == addon.Sessions.rate(2850, 1280) and best.confidence == 0.6)
        assert(current.maps[8].active == 1100)
    end,
    ["la zona va tras las acciones y antes de las tendencias y necesita veinte minutos"] = function(addon, mock)
        mock.items[1] = { sell = 1, stack = 1, class = 0 }
        local now = 10 * 86400 + 100
        local db = inventoryDB({ [1] = 1 }, {})
        addon.Prices.record(db, "h", 1, { min = 100, p50 = 100, qty = 25 }, now - 2 * 86400)
        addon.Prices.record(db, "h", 1, { min = 120, p50 = 120, qty = 25 }, now)
        db.sessions = { { char = "A", maps = { [5] = { active = 3600, coin = 0, items = { [1] = 1 } } } } }
        local result = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = now })
        local ids = {}
        for _, value in ipairs(result.cards) do ids[#ids + 1] = value.id end
        assert(ids[1] == "auction" and ids[2] == "zone" and ids[#ids] == "trend_up")
        assert(card(result, "zone").items[1].mapID == 5)
        db.sessions[1].maps[5].active = 1199
        local short = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = now })
        assert(card(short, "zone") == nil)
    end,
    ["tarjetas de vender ahora o esperar usan solo bolsas y datos vigentes de la aplicación"] = function(addon, mock)
        local original = GoldPilotMarket
        local ok, err = pcall(function()
            mock.items = { [1] = { sell = 1, stack = 1, class = 0 }, [2] = { sell = 1, stack = 1, class = 0 } }
            local now = 500000
            local db = inventoryDB({ [1] = 3 }, { [1] = price(now, 100, 20) }, { [2] = 10 })
            local absent = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = now })
            assert(card(absent, "sell_now") == nil and card(absent, "sell_wait") == nil)
            GoldPilotMarket = { format = 1, houses = { h = { t = now, items = {
                [1] = "100:120:5:100:0:0", [2] = "100:120:5:100:0:0",
            } } } }
            local up = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = now })
            local sell = card(up, "sell_now")
            assert(sell and sell.gain == 60 and sell.count == 1 and sell.items[1].percent == 20)
            assert(sell.items[1].qty == 3 and sell.oldest == now)
            GoldPilotMarket.houses.h.items[2] = nil
            GoldPilotMarket.houses.h.items[1] = "100:80:5:100:0:0"
            local down = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = now })
            sell = card(down, "sell_wait")
            assert(sell and sell.gain == -60 and sell.items[1].percent == -20)
            local values = { "100:120:5:0:0:0", "100:120:4:100:0:0", "100:120:5:100:0:0" }
            for index, encoded in ipairs(values) do
                GoldPilotMarket.houses.h.items[1] = encoded
                if index == 3 then GoldPilotMarket.houses.h.t = now - 10801 end
                local ignored = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = now })
                assert(card(ignored, "sell_now") == nil and card(ignored, "sell_wait") == nil)
            end
            GoldPilotMarket.houses.h.t = now
            GoldPilotMarket.houses.h.items[1] = "100:110:5:100:0:0"
            local flat = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = now })
            assert(card(flat, "sell_now") == nil and card(flat, "sell_wait") == nil)
            GoldPilotMarket.houses.h.items[1] = "100:85:5:100:0:0"
            local rounded = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = now })
            assert(card(rounded, "sell_wait").items[1].percent == -15)
        end)
        GoldPilotMarket = original
        assert(ok, err)
    end,
    ["tarjeta de fabricar con las recetas rentables y sus cinco mejores"] = function(addon, mock)
        UnitName = function() return "A" end
        mock.items = {
            [500] = { name = "Capa", sell = 0, stack = 1, class = 4 },
            [501] = { name = "Otra", sell = 0, stack = 1, class = 4 },
            [502] = { name = "Perdida", sell = 0, stack = 1, class = 4 },
            [4234] = { name = "Cuero", sell = 5, stack = 20, class = 7 },
            [2320] = { name = "Hilo", sell = 1, stack = 20, class = 7 },
        }
        local db = {
            houses = { h = { cut = 0 } },
            vendorBuy = { [2320] = { p = 50, t = 190 } },
            prices = { h = {
                [4234] = price(199, 300, 20),
                [500] = price(199, 2000, 20),
                [501] = price(199, 1000, 1),
            } },
            chars = { A = { bags = {}, bank = {}, recipes = { ["165"] = { name = "Peletería", skill = 148, max = 225, t = 1, list = {
                [10] = { n = "Capa", o = 500, q = 1, d = 1, u = true, t = 200,
                    r = { { q = 5, ids = { 4234 } }, { q = 2, ids = { 2320 } } } },
                [11] = { n = "Otra", o = 501, q = 1, d = 1, u = true, t = 200,
                    r = { { q = 1, ids = { 4234 } } } },
                [12] = { n = "Perdida", o = 502, q = 1, d = 1, u = true, t = 200,
                    r = { { q = 9, ids = { 4234 } } } },
            } } } } },
        }
        GoldPilotDB = db
        local result = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = 200 })
        local craft = card(result, "craft")
        assert(craft and craft.kind == "info" and craft.class == "OBS")
        assert(craft.count == 2 and craft.gain == 700)
        assert(craft.confidence == 0.6, "la mejor receta tiene poco stock y baja la confianza")
        assert(craft.profession == "Peletería")
        assert(#craft.items == 2)
        assert(craft.items[1].itemID == 501 and craft.items[1].key == 501 and craft.items[1].qty == 1)
        assert(craft.items[1].value == 700 and craft.items[1].name == "Otra")
        assert(craft.items[2].itemID == 500 and craft.items[2].value == 400 and craft.items[2].name == "Capa")
        local limited = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = 200, opts = { minGain = 600 } })
        assert(card(limited, "craft").count == 1 and card(limited, "craft").gain == 700)
        local none = addon.Advice.build({ db = db, houseKey = "h", char = "A", now = 200, opts = { minGain = 1000 } })
        assert(card(none, "craft") == nil)
    end,
}
