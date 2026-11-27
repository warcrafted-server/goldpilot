return {
    ["ledger item activity matches item identity and recent auction records"] = function(addon)
        local recent = 2000000000
        local db = {
            itemNames = { Learned = 42 },
            ledger = {
                [2026] = {
                    { t = recent, kind = "sell", itemID = 42, name = "Sword", qty = 3 },
                    { t = recent, kind = "return", name = "Sword", qty = 2 },
                    { t = recent, kind = "sell", name = "Learned", qty = 4 },
                    { t = recent, kind = "sell", itemID = 99, name = "Sword", qty = 20 },
                    { t = recent, kind = "sell", itemID = 42, venue = "vendor", name = "Sword", qty = 30 },
                    { t = recent - 1, kind = "sell", itemID = 42, name = "Sword", qty = 40 },
                },
            },
        }
        local result = addon.Ledger.itemActivity(db, 42, "Sword", recent)
        assert(result.sold == 7 and result.returned == 2)
        assert(addon.Ledger.itemActivity(nil, 42, "Sword", recent).sold == 0)
        assert(addon.Ledger.itemActivity({ ledger = "bad" }, 42, nil, recent).returned == 0)
        assert(addon.Ledger.itemActivity({ itemNames = "bad", ledger = { { { t = recent,
            kind = "return", name = "Unknown", qty = 5 } } } }, 42, nil, recent).returned == 0)
    end,
    ["deals item activity and observed quantity lines appear only when applicable"] = function(addon, mock)
        local old = { auction = _G.AuctionHouseFrame, api = C_AuctionHouse, db = GoldPilotDB,
            charDB = GoldPilotCharDB, money = _G.GetMoney, faction = _G.UnitFactionGroup }
        local ok, err = pcall(function()
            local auction, browse = CreateFrame("Frame"), CreateFrame("Frame")
            browse:Show(); auction.BrowseResultsFrame = browse
            _G.AuctionHouseFrame = auction
            _G.GetMoney = function() return 100000 end
            _G.UnitFactionGroup = function() return "Alliance" end
            C_AuctionHouse = { MakeItemKey = function(id) return { itemID = id } end,
                GetItemKeyInfo = function(key) return { itemName = "Activity " .. key.itemID, isCommodity = true } end }
            local house, now = addon.AuctionHouse.houseKey(), time()
            GoldPilotDB = { settings = { deals = true, dealsAffordable = false },
                prices = { [house] = { [42] = tostring(now) .. ":50:80:5||" } },
                ledger = { [2026] = { { t = now, kind = "sell", itemID = 42, name = "Activity 42", qty = 3 } } } }
            addon.Modules:enableAll(); addon.Events:send("GOLDPILOT_SCAN_PROGRESS", nil)
            mock.fire("AUCTION_HOUSE_SHOW"); mock.flushTimers()
            local panel = addon.DealsUI.frame
            addon.DealsUI.activeItem = 42; addon.DealsUI:refresh()
            assert(not panel.itemActivityLine.hidden and panel.itemActivityLine:GetText():find("3 sold", 1, true))
            assert(not panel.itemMarketLine.hidden and panel.itemMarketLine:GetText():find("5 units", 1, true))
            GoldPilotDB.ledger = nil; addon.DealsUI:refresh()
            assert(panel.itemActivityLine.hidden and not panel.itemMarketLine.hidden)
            GoldPilotDB.prices[house] = nil; addon.DealsUI:refresh()
            assert(panel.itemActivityLine.hidden and panel.itemMarketLine.hidden)
            GoldPilotDB.ledger = { [2026] = { { t = now, kind = "return", itemID = 42, qty = 1 } } }
            addon.DealsUI:refresh()
            assert(not panel.itemActivityLine.hidden and panel.itemMarketLine.hidden)
            addon.DealsUI.activeItem = nil; addon.DealsUI:refresh()
            assert(panel.itemActivityLine.hidden and panel.itemMarketLine.hidden)
        end)
        _G.AuctionHouseFrame, C_AuctionHouse, GoldPilotDB, GoldPilotCharDB = old.auction, old.api, old.db, old.charDB
        _G.GetMoney, _G.UnitFactionGroup = old.money, old.faction
        if not ok then error(err) end
    end,
}
