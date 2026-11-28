local function withGlobals(values, keys, callback)
    local old = {}
    for _, key in ipairs(keys) do
        old[key] = _G[key]
        if values[key] == false then _G[key] = nil else _G[key] = values[key] end
    end
    local ok, err = pcall(callback)
    for _, key in ipairs(keys) do _G[key] = old[key] end
    if not ok then error(err) end
end

return {
    ["Market.age calcula antiguedad y respeta ajuste y casa"] = function(addon)
        withGlobals({ GoldPilotMarket = { format = 1, houses = { Alliance = { t = 100, items = {} } } },
            GoldPilotDB = { settings = { appPrices = true } } }, { "GoldPilotMarket", "GoldPilotDB" }, function()
            assert(addon.Market.age("Alliance", 160) == 60)
            assert(addon.Market.age("Missing", 160) == nil)
            GoldPilotMarket.format = 9
            assert(addon.Market.age("Alliance", 160) == nil)
            GoldPilotMarket.format = 1
            GoldPilotDB.settings.appPrices = false
            assert(addon.Market.age("Alliance", 160) == nil)
        end)
    end,
    ["Market.reload bloquea combate y usa las APIs disponibles"] = function(addon, mock)
        withGlobals({ ReloadUI = function() end, C_UI = false }, { "ReloadUI", "C_UI" }, function()
            local oldLog, oldCombat = addon.Log.info, mock.combat
            local calls, messages = 0, 0
            _G.ReloadUI = function() calls = calls + 1 end
            addon.Log.info = function() messages = messages + 1 end
            mock.combat = true
            assert(addon.Market.reload() == false and calls == 0 and messages == 1)
            mock.combat = false
            addon.Market.reload(); assert(calls == 1)
            _G.C_UI = { Reload = function() calls = calls + 10 end }
            addon.Market.reload(); assert(calls == 11)
            addon.Log.info, mock.combat = oldLog, oldCombat
        end)
    end,
    ["Ajustes ofrece actualizar solo con datos y Gangas redibuja al cambiar el ajuste"] = function(addon)
        local currentHouse = addon.AuctionHouse.houseKey()
        withGlobals({ UnitFactionGroup = function() return "Alliance" end,
            GoldPilotMarket = { format = 1, houses = { Alliance = { t = time(), items = {} } } },
            GoldPilotDB = { settings = { appPrices = true } } },
            { "UnitFactionGroup", "GoldPilotMarket", "GoldPilotDB" }, function()
            addon.Main:show(); addon.Main.selectTab("settings")
            local page = addon.Main.pages.settings
            assert(page.marketAge and page.marketReload and not page.marketReload.hidden)
            assert(page.marketAge.value:find(addon.L.MARKET_PRICES_LABEL, 1, true))
            assert(page.marketSource and page.marketSource.value == addon.L.SETTING_APP_PRICES_SOURCE)
            GoldPilotMarket.houses.Alliance.t = time() - 31 * 86400
            addon.Main.selectTab("settings")
            assert(page.marketAge.value == addon.L.MARKET_PRICES_LABEL .. ": " .. addon.L.MARKET_EXPIRED)
            local reloads = 0
            withGlobals({ C_UI = { Reload = function() reloads = reloads + 1 end } }, { "C_UI" }, function()
                page.marketReload.scripts.OnClick()
                assert(reloads == 1)
            end)
            GoldPilotMarket = nil; addon.Main.selectTab("settings")
            assert(page.marketReload.hidden)
            assert(page.marketAge.value == addon.L.MARKET_PRICES_LABEL .. ": " .. addon.L.SETTING_APP_PRICES_NONE)
            GoldPilotMarket = { format = 1, houses = { Alliance = { t = time(), items = {} } } }
            addon.Main.selectTab("now")
            assert(addon.NowUI.marketWarning.hidden)
            local warningPoint = addon.NowUI.marketWarning.point
            assert(warningPoint[1] == "LEFT" and warningPoint[2] == addon.NowUI.scopeButton
                and warningPoint[3] == "RIGHT" and warningPoint[4] == 10 and warningPoint[5] == 0)
            assert(addon.NowUI.marketWarning.justify == "LEFT")
            GoldPilotMarket = { format = 1, houses = { Alliance = { t = time() - 10801, items = {} } } }
            addon.NowUI:refresh()
            assert(not addon.NowUI.marketWarning.hidden)
            addon.Main:hide()
        end)
    end,
    ["Gangas muestra la antigüedad y recarga cuando hay datos de mercado"] = function(addon, mock)
        local old = { auction = _G.AuctionHouseFrame, api = C_AuctionHouse, db = GoldPilotDB,
            charDB = GoldPilotCharDB, market = _G.GoldPilotMarket, faction = _G.UnitFactionGroup,
            money = _G.GetMoney }
        local ok, err = pcall(function()
            local auction, browse = CreateFrame("Frame"), CreateFrame("Frame")
            browse:Show(); auction.BrowseResultsFrame = browse
            _G.AuctionHouseFrame = auction
            _G.UnitFactionGroup = function() return "Alliance" end
            _G.GetMoney = function() return 100000 end
            C_AuctionHouse = { MakeItemKey = function(id) return { itemID = id } end,
                GetItemKeyInfo = function(key) return { itemName = "Item " .. key.itemID, isCommodity = true } end,
                SendSearchQuery = function() end, GetNumCommoditySearchResults = function() return 0 end }
            local house, now = addon.AuctionHouse.houseKey(), time()
            GoldPilotDB = { settings = { appPrices = true, deals = true }, prices = { [house] = {} } }
            GoldPilotCharDB = {}
            _G.GoldPilotMarket = { format = 1, houses = { [house] = { t = now - 60, items = {} } } }
            addon.Modules:enableAll(); addon.Events:send("GOLDPILOT_SCAN_PROGRESS", nil)
            mock.fire("AUCTION_HOUSE_SHOW"); mock.flushTimers()
            local panel = addon.DealsUI.frame
            assert(panel and panel:GetWidth() == 466)
            assert(not panel.marketReload.hidden and not panel.marketAge.hidden)
            assert(panel.marketAge:GetText() == string.format(addon.L.DEALS_MARKET_AGE, addon.Theme.age(60)))
            assert(panel.marketReload.point[5] == -(panel.contentTop + 18))
            GoldPilotCharDB.dealsView = "list"; addon.DealsUI:refresh()
            assert(not panel.marketReload.hidden and not panel.marketAge.hidden)
            local reloads = 0
            withGlobals({ C_UI = { Reload = function() reloads = reloads + 1 end } }, { "C_UI" }, function()
                panel.marketReload.scripts.OnClick()
                assert(reloads == 1)
            end)
            addon.Settings.set("appPrices", false)
            assert(panel.marketReload.hidden and panel.marketAge.hidden)
        end)
        _G.AuctionHouseFrame, C_AuctionHouse, GoldPilotDB, GoldPilotCharDB, _G.GoldPilotMarket,
            _G.UnitFactionGroup, _G.GetMoney = old.auction, old.api, old.db, old.charDB, old.market, old.faction, old.money
        if not ok then error(err) end
    end,
}
