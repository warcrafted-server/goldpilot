return {
    ["live checker serializes visible searches and stores auction results"] = function(addon, mock)
        local oldAuction, oldFrame, oldDB, oldTime, oldCombat, oldFaction = C_AuctionHouse, _G.AuctionHouseFrame,
            GoldPilotDB, time, InCombatLockdown, UnitFactionGroup
        local sent, notified = {}, {}
        local commodityCount = 2
        local now = 200000
        local frame = CreateFrame("Frame")
        frame:Show()
        _G.AuctionHouseFrame = frame
        time = function() return now end
        InCombatLockdown = function() return mock.combat == true end
        UnitFactionGroup = function() return "Alliance" end
        GoldPilotDB = {}
        C_AuctionHouse = {
            MakeItemKey = function(id) return { itemID = id } end,
            SendSearchQuery = function(key) sent[#sent + 1] = key.itemID end,
            IsThrottledMessageSystemReady = function() return true end,
            GetNumCommoditySearchResults = function() return commodityCount end,
            GetCommoditySearchResultInfo = function(_, index)
                if index == 1 then return { unitPrice = 100, quantity = 5, numOwnerItems = 0 } end
                return { unitPrice = 150, quantity = 5, numOwnerItems = 0 }
            end,
        }
        local ok, err = pcall(function()
            addon.Modules:enableAll()
            mock.fire("AUCTION_HOUSE_SHOW")
            addon.Events:subscribe("live-check-test", "GOLDPILOT_LIVE_PRICE", function(id) notified[#notified + 1] = id end)
            addon.LiveCheck.watch({ 11, 12, 13, 11, "bad" })
            assert(#sent == 1 and sent[1] == 11)
            assert(addon.LiveCheck.pending == 11)
            mock.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 11)
            assert(addon.LiveCheck.results[11].min == 100 and addon.LiveCheck.results[11].next == 150)
            assert(notified[1] == 11 and addon.LiveCheck.pending == nil)
            mock.flushTimers()
            assert(#sent == 2 and sent[2] == 12)
            commodityCount = 0
            mock.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 12)
            assert(addon.LiveCheck.results[12].gone == true)
            mock.flushTimers()
            assert(#sent == 3 and sent[3] == 13)

            addon.LiveCheck.pending = nil
            addon.LiveCheck.watch({ 11 })
            assert(#sent == 3)
            now = now + 20
            addon.LiveCheck:pump()
            assert(#sent == 4 and sent[4] == 11)
            now = now + 61
            assert(addon.LiveCheck.get(11, now) == nil)

            mock.combat = true
            addon.LiveCheck.pending = nil
            addon.LiveCheck.watch({ 21 })
            assert(#sent == 4)
            mock.combat = false

            local buy = CreateFrame("Frame"); buy:Show(); frame.CommoditiesBuyFrame = buy
            addon.LiveCheck:pump()
            assert(#sent == 4)
            buy:Hide()

            addon.AuctionHouse.scanning = true
            addon.LiveCheck:pump()
            assert(#sent == 4)
            addon.AuctionHouse.scanning = false
            mock.flushTimers()
            assert(#sent == 5 and addon.LiveCheck.pending == 21)
            mock.flushTimers()
            assert(addon.LiveCheck.pending == nil and addon.LiveCheck.results[21].min == nil)

            mock.fire("AUCTION_HOUSE_CLOSED")
            assert(#addon.LiveCheck.wanted == 0 and addon.LiveCheck.pending == nil)
        end)
        C_AuctionHouse, _G.AuctionHouseFrame, GoldPilotDB, time, InCombatLockdown, UnitFactionGroup =
            oldAuction, oldFrame, oldDB, oldTime, oldCombat, oldFaction
        if not ok then error(err) end
    end,
    ["live checker goes before the background price queue and waits for the throttle"] = function(addon, mock)
        local oldAuction, oldFrame, oldDB, oldTime, oldFaction = C_AuctionHouse, _G.AuctionHouseFrame,
            GoldPilotDB, time, UnitFactionGroup
        local sent, ready = {}, true
        local now = 300000
        local frame = CreateFrame("Frame")
        frame:Show()
        _G.AuctionHouseFrame = frame
        time = function() return now end
        UnitFactionGroup = function() return "Alliance" end
        GoldPilotDB = {}
        C_AuctionHouse = {
            MakeItemKey = function(id) return { itemID = id } end,
            SendSearchQuery = function(key) sent[#sent + 1] = key.itemID end,
            IsThrottledMessageSystemReady = function() return ready end,
            GetNumCommoditySearchResults = function() return 1 end,
            GetCommoditySearchResultInfo = function() return { unitPrice = 100, quantity = 5, numOwnerItems = 0 } end,
        }
        local ok, err = pcall(function()
            addon.Modules:enableAll()
            mock.fire("AUCTION_HOUSE_SHOW")
            mock.flushTimers()
            sent = {}
            addon.LiveCheck.results, addon.LiveCheck.pending = {}, nil
            addon.LiveCheck.watch({ 31 })
            assert(#sent == 1 and sent[1] == 31, "el comprobador sale primero")
            addon.AuctionHouse:enqueue(501, true)
            assert(#sent == 1, "la cola de fondo espera mientras hay una comprobación en curso")
            mock.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 31)
            mock.flushTimers()
            assert(sent[2] == 501, "sin comprobaciones pendientes la cola sigue")
            mock.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 501)
            ready = false
            addon.LiveCheck.watch({ 32 })
            assert(sent[#sent] ~= 32, "no busca sin permiso del limitador")
            ready = true
            mock.flushTimers()
            assert(sent[#sent] == 32)
            mock.fire("AUCTION_HOUSE_CLOSED")
        end)
        C_AuctionHouse, _G.AuctionHouseFrame, GoldPilotDB, time, UnitFactionGroup =
            oldAuction, oldFrame, oldDB, oldTime, oldFaction
        if not ok then error(err) end
    end,
    ["live checker groups equipment listings by variant"] = function(addon)
        local oldApi = C_AuctionHouse
        local key = { itemID = 60 }
        C_AuctionHouse = {
            GetNumItemSearchResults = function() return 3 end,
            GetItemSearchResultInfo = function(_, index)
                if index == 1 then return { buyoutAmount = 200, quantity = 1, containsOwnerItem = false, itemLink = "|Hitem:60::::::::::::1:111|h[Gear]|h" } end
                if index == 2 then return { buyoutAmount = 150, quantity = 1, containsOwnerItem = false, itemLink = "|Hitem:60::::::::::::1:222|h[Gear]|h" } end
                return { buyoutAmount = 150, quantity = 1, containsOwnerItem = true, itemLink = "|Hitem:60::::::::::::1:111|h[Gear]|h" }
            end,
        }
        local ok, err = pcall(function()
            local current, nextPrice, variants = addon.LiveCheck.read(60, false, key)
            assert(current == 150 and nextPrice == 200)
            assert(variants["60:111"].min == 200 and variants["60:111"].next == nil)
            assert(variants["60:222"].min == 150)
        end)
        C_AuctionHouse = oldApi
        if not ok then error(err) end
    end,
}
