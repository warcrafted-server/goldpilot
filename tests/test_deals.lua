return {
    ["deals rotation classifies coverage and daily sales"] = function(addon)
        local rotation = addon.Deals.rotation
        assert(rotation(1, 3) == "unknown")
        assert(rotation(1, 4) == "low")
        assert(rotation(1, 12) == "low")
        assert(rotation(0, 12) == "none")
        assert(rotation(0.1, 12) == "low")
        assert(rotation(3, 12) == "medium")
        assert(rotation(20, 12) == "high")
        assert(rotation("bad", 12) == "unknown")
        assert(rotation(1, "bad") == "unknown")
        assert(rotation(nil, 12) == "unknown")
    end,
    ["deals evaluate vendor and resale, thresholds and max pay"] = function(addon)
        local day, now = 100, 100 * 86400 + 100
        local function item(overrides)
            local value = { itemID = 7, min = 700, p50 = 1000, qty = 5, t = now,
                history = { { day - 2, 900, 1000, 5 }, { day - 1, 800, 1000, 5 }, { day, 500, 500, 5 } } }
            for key, entry in pairs(overrides or {}) do value[key] = entry end
            return value
        end
        local vendor = addon.Deals.evaluate(item({ min = 50, vendor = 100, history = {} }), { now = now })
        assert(vendor.kind == "vendor" and vendor.profit == 50 and vendor.ref == 100 and vendor.maxPay == 50)
        local tiny = item({ min = 90, vendor = 112, history = {} })
        assert(not addon.Deals.evaluate(tiny, { now = now }))
        assert(addon.Deals.evaluate(tiny, { now = now, small = true }).profit == 22)
        local resale = addon.Deals.evaluate(item(), { now = now })
        assert(resale.kind == "resale" and resale.ref == 1000 and resale.profit == 250 and resale.maxPay == 700)
        local app = addon.Deals.evaluate(item({ d7 = 1200, p50 = 1300, history = {}, source = "app" }), { now = now })
        assert(app and app.ref == 1200 and app.source == "app")
        app = addon.Deals.evaluate(item({ d7 = 1200, p50 = 1100, history = {}, source = "app" }), { now = now })
        assert(app and app.ref == 1100 and app.source == "app")
        assert(not addon.Deals.evaluate(item({ d7 = 1200, qty = 2, history = {} }), { now = now }))
        local check = addon.Deals.check(vendor, 40)
        assert(check.good and check.gain == 60 and check.price == 40)
        check = addon.Deals.check(vendor, 51)
        assert(not check.good and check.gain == 49)
        assert(not addon.Deals.evaluate(item({ history = { { day - 1, 800, 1000, 5 } } }), { now = now }))
        assert(not addon.Deals.evaluate(item({ t = now - 3601 }), { now = now }))
        local small = addon.Deals.find({ tiny, item({ itemID = 9 }), item({ itemID = 8 }) }, { now = now, small = true, limit = 1 })
        assert(#small.vendor == 1 and #small.resale == 1 and small.resale[1].itemID == 8)
    end,
    ["deals names truncate without splitting UTF-8 characters"] = function(addon)
        local name = "Espada larga esquelética"
        assert(addon.Widgets.truncate(name, 22):sub(-3) == "…")
        local long = name .. " con filo antiguo"
        local truncated = addon.Widgets.truncate(long, 22)
        assert(truncated:sub(-3) == "…")
        assert(not truncated:find("\195$"))
        assert(addon.Widgets.truncate("corto", 23) == "corto")
    end,
    ["deals UI shows sections, toggles small profits, and checks live prices without buying"] = function(addon, mock)
        local oldAuction, oldApi, oldDB, oldMoney = _G.AuctionHouseFrame, C_AuctionHouse, GoldPilotDB, _G.GetMoney
        local oldVendor = addon.Valuation.vendor
        local auction, browse = CreateFrame("Frame"), CreateFrame("Frame")
        browse:Show(); auction.BrowseResultsFrame = browse; auction.SelectBrowseResult = function(self, value) self.selected = value end
        _G.AuctionHouseFrame = auction
        _G.GetMoney = function() return 80 end
        local bought, searched, livePrice = 0, nil, 100
        C_AuctionHouse = {
            MakeItemKey = function(id) return { itemID = id } end,
            GetItemKeyInfo = function(key) return { itemName = "Bargain " .. key.itemID, isCommodity = true } end,
            PlaceBid = function() bought = bought + 1 end,
            SendSearchQuery = function(key) searched = key.itemID end,
            StartCommoditiesPurchase = function() bought = bought + 1 end,
            ConfirmCommoditiesPurchase = function() bought = bought + 1 end,
            GetNumCommoditySearchResults = function() return 1 end,
            GetCommoditySearchResultInfo = function() return { unitPrice = livePrice, quantity = 1, numOwnerItems = 0 } end,
        }
        addon.Valuation.vendor = function(id) if id == 42 then return { price = 100 } elseif id == 43 then return { price = 112 } end end
        local house = addon.AuctionHouse.houseKey()
        GoldPilotDB = { prices = { [house] = {
            [42] = "199999:50:80:5||", [43] = "199999:90:100:5||",
        } } }
        addon.Modules:enableAll()
        addon.Events:send("GOLDPILOT_SCAN_PROGRESS", nil)
        mock.fire("AUCTION_HOUSE_SHOW"); mock.flushTimers()
        local panel = addon.DealsUI.frame
        assert(panel:IsShown() and panel.sections.resale and panel.sections.vendor)
        assert(panel:GetWidth() == 400 and panel.sections.vendor.rotationColumn.hidden)
        assert(panel.sections.vendor.title:GetText() == addon.L.DEALS_SECTION_VENDOR)
        assert(addon.Settings.get("dealsAffordable") and #addon.DealsUI.results.vendor == 1)
        panel.checkbox:SetChecked(true); panel.checkbox.scripts.OnClick(panel.checkbox)
        assert(addon.Settings.get("dealsSmall") and #addon.DealsUI.results.vendor == 1)
        panel.affordableCheckbox:SetChecked(false); panel.affordableCheckbox.scripts.OnClick(panel.affordableCheckbox)
        assert(#addon.DealsUI.results.vendor == 2)
        panel.affordableCheckbox:SetChecked(true); panel.affordableCheckbox.scripts.OnClick(panel.affordableCheckbox)
        _G.GetMoney = function() return 100 end
        mock.fire("PLAYER_MONEY")
        assert(#addon.DealsUI.results.vendor == 2)
        local button = panel.sections.vendor.rows[1].button
        button.scripts.OnClick()
        assert(auction.selected and auction.selected.itemKey.itemID == 42 and bought == 0)
        assert(searched == 42, "al abrir el objeto se piden sus precios")
        mock.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 42)
        assert(panel.live:GetText():find("not a bargain", 1, true))
        livePrice = 40
        mock.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 42)
        assert(panel.live:GetText():find("now", 1, true) and bought == 0)
        browse:Hide(); auction.CommoditiesSellFrame = CreateFrame("Frame"); auction.CommoditiesSellFrame:Show()
        mock.flushTimers(); assert(not panel:IsShown())
        browse:Show(); addon.Settings.set("deals", false); mock.flushTimers(); assert(not panel:IsShown())
        _G.AuctionHouseFrame, C_AuctionHouse, GoldPilotDB, _G.GetMoney = oldAuction, oldApi, oldDB, oldMoney
        addon.Valuation.vendor = oldVendor
    end,
    ["resale uses today's market and the next competitor"] = function(addon)
        local day, now = 100, 100 * 86400 + 100
        local item = { itemID = 7, min = 1950000, p50 = 1950000, qty = 8, t = now,
            history = { { day - 2, 3499998, 3499998, 5 }, { day - 1, 2000000, 3500000, 1 } } }
        assert(not addon.Deals.evaluate(item, { now = now }), "el mercado ya está en el precio bajo")
        item.p50 = 3400000
        local deal = addon.Deals.evaluate(item, { now = now })
        assert(deal and deal.ref == 3400000)
        local current, nextPrice = addon.Deals.market({ { price = 1960000, qty = 1, own = false },
            { price = 1950000, qty = 1, own = false }, { price = 100, qty = 1, own = true } }, false)
        assert(current == 1950000 and nextPrice == 1960000)
        local result = addon.Deals.check(deal, current, nextPrice)
        assert(not result.good and result.rival == 1960000 and result.gain < 0)
        assert(addon.Deals.check(deal, current, 3000000).good)
        local first, same = addon.Deals.market({ { price = 50, qty = 2, own = false } }, false)
        assert(first == 50 and same == 50)
        local low, higher = addon.Deals.market({ { price = 50, qty = 5, own = 0 }, { price = 90, qty = 1, own = 0 } }, true)
        assert(low == 50 and higher == 90)
    end,
    ["deals UI tolerates absent auction frame"] = function(addon, mock)
        local old = _G.AuctionHouseFrame; _G.AuctionHouseFrame = nil
        addon.Modules:enableAll(); mock.fire("AUCTION_HOUSE_SHOW"); mock.flushTimers()
        _G.AuctionHouseFrame = old
    end,
    ["deals UI shows optional turnover only for current valid house data"] = function(addon, mock)
        local old = { auction = _G.AuctionHouseFrame, api = C_AuctionHouse, db = GoldPilotDB, charDB = GoldPilotCharDB,
            market = _G.GoldPilotMarket, money = _G.GetMoney, vendor = addon.Valuation.vendor,
            faction = _G.UnitFactionGroup }
        local ok, err = pcall(function()
            local auction, browse = CreateFrame("Frame"), CreateFrame("Frame")
            browse:Show(); auction.BrowseResultsFrame = browse
            _G.AuctionHouseFrame = auction
            _G.UnitFactionGroup = function() return "Alliance" end
            _G.GetMoney = function() return 100000 end
            C_AuctionHouse = {
                MakeItemKey = function(id) return { itemID = id } end,
                GetItemKeyInfo = function(key) return { itemName = "Bargain " .. key.itemID, isCommodity = true } end,
                SendSearchQuery = function() end,
                GetNumCommoditySearchResults = function() return 0 end,
            }
            addon.Valuation.vendor = function(id) if id == 42 then return { price = 100 } end end
            local house, now = addon.AuctionHouse.houseKey(), time()
            GoldPilotDB = { settings = { appPrices = true, deals = true, dealsAffordable = false },
                prices = { [house] = { [42] = tostring(now) .. ":50:80:5||" } } }
            _G.GoldPilotMarket = { format = 1, houses = { [house] = { t = now,
                items = { [42] = "50:80:5:20:3:12" } } } }
            addon.Modules:enableAll(); addon.Events:send("GOLDPILOT_SCAN_PROGRESS", nil)
            mock.fire("AUCTION_HOUSE_SHOW"); mock.flushTimers()
            local panel = addon.DealsUI.frame
            assert(panel:GetWidth() == 466, "house=" .. tostring(house) .. " width=" .. tostring(panel:GetWidth()))
            assert(panel.sections.vendor.rotationColumn:GetText() == addon.L.DEALS_COL_ROTATION)
            assert(panel.sections.vendor.rows[1].rotation:GetText() == addon.L.DEALS_ROTATION_MEDIUM)
            addon.DealsUI.activeItem = 42; addon.DealsUI:refresh()
            assert(panel.rotationLine:GetText() == string.format(addon.L.DEALS_ROTATION_LINE_RATE, "3.0", 12))
            _G.GoldPilotMarket.houses[house].items[42] = nil
            addon.DealsUI:refresh()
            assert(panel.sections.vendor.rows[1].rotation:GetText() == addon.L.DEALS_ROTATION_UNKNOWN)
            _G.GoldPilotMarket.houses[house].items[42] = "50:80:5:0:0:12"
            addon.DealsUI:refresh()
            assert(panel.rotationLine:GetText() == string.format(addon.L.DEALS_ROTATION_LINE_NONE, 12))
            _G.GoldPilotMarket.houses[house].items[42] = "50:80:5:0:0:3"
            addon.DealsUI:refresh()
            assert(panel.rotationLine:GetText() == string.format(addon.L.DEALS_ROTATION_LINE_UNKNOWN, 3))
            _G.GoldPilotMarket.houses[house].t = now - addon.Valuation.maxAge - 1
            addon.DealsUI:refresh()
            assert(panel.sections.vendor.rows[1].rotation:GetText() == addon.L.DEALS_ROTATION_UNKNOWN)
            GoldPilotDB.settings.appPrices = false; addon.DealsUI:refresh()
            assert(panel:GetWidth() == 400 and panel.sections.vendor.rotationColumn.hidden)
        end)
        _G.AuctionHouseFrame, C_AuctionHouse, GoldPilotDB, GoldPilotCharDB, _G.GoldPilotMarket, _G.GetMoney, _G.UnitFactionGroup =
            old.auction, old.api, old.db, old.charDB, old.market, old.money, old.faction
        addon.Valuation.vendor = old.vendor
        if not ok then error(err) end
    end,
    ["deals UI uses and caches app prices without loading item data"] = function(addon, mock)
        local old = { auction = _G.AuctionHouseFrame, api = C_AuctionHouse, db = GoldPilotDB,
            charDB = GoldPilotCharDB, market = _G.GoldPilotMarket, money = _G.GetMoney,
            faction = _G.UnitFactionGroup, request = C_Item.RequestLoadItemDataByID,
            marketGet = addon.Market.get, ui = {} }
        for key, value in pairs(addon.DealsUI) do old.ui[key] = value end
        local ok, err = pcall(function()
            local auction, browse = CreateFrame("Frame"), CreateFrame("Frame")
            browse:Show(); auction.BrowseResultsFrame = browse
            _G.AuctionHouseFrame = auction
            _G.UnitFactionGroup = function() return "Alliance" end
            _G.GetMoney = function() return 100000000 end
            C_AuctionHouse = {
                MakeItemKey = function(id) return { itemID = id } end,
                GetItemKeyInfo = function(key) return { itemName = "Bargain " .. key.itemID, isCommodity = true } end,
                SendSearchQuery = function() end,
                GetNumCommoditySearchResults = function() return 0 end,
            }
            local requests = 0
            C_Item.RequestLoadItemDataByID = function() requests = requests + 1 end
            mock.items[42] = { sell = 0 }
            local house, now = addon.AuctionHouse.houseKey(), time()
            local appItems = { [42] = "100:1000:5:1000:3:12" }
            GoldPilotDB = { settings = { appPrices = true, deals = true, dealsAffordable = false }, prices = { [house] = {} } }
            _G.GoldPilotMarket = { format = 1, houses = { [house] = { t = now, items = appItems } } }
            addon.Modules:enableAll(); addon.Events:send("GOLDPILOT_SCAN_PROGRESS", nil)
            mock.fire("AUCTION_HOUSE_SHOW"); mock.flushTimers()
            addon.DealsUI.cacheTime = 0; addon.DealsUI:refresh()
            local panel = addon.DealsUI.frame
            assert(#addon.DealsUI.results.resale == 1 and addon.DealsUI.results.resale[1].itemID == 42)
            assert(panel.sections.resale.rows[1].name.color[1] == 0.65
                and panel.sections.resale.rows[1].name.color[2] == 0.65
                and panel.sections.resale.rows[1].name.color[3] == 0.65)
            assert(not panel.appLegend.hidden and panel.appLegend:GetText() ==
                string.format(addon.L.DEALS_APP_LEGEND, addon.Theme.age(now - now)))
            assert(requests == 0)

            local today = math.floor(now / 86400)
            GoldPilotDB.prices[house][42] = string.format("%.0f:120:1000:5|%d:900:1000:5;%d:800:1000:5|", now, today - 2, today - 1)
            addon.DealsUI.cacheTime = 0; addon.DealsUI:refresh()
            assert(#addon.DealsUI.results.resale == 1 and addon.DealsUI.results.resale[1].source == nil)
            assert(panel.appLegend.hidden)

            GoldPilotDB.prices[house] = {}
            appItems[42] = "100:1000:2:1000:3:12"
            appItems[43] = "100:1000:5:0:3:12"
            _G.GoldPilotMarket.houses[house].t = now + 1
            addon.DealsUI.cacheTime = 0; addon.DealsUI:refresh()
            assert(#addon.DealsUI.results.resale == 0)
            appItems[42] = "100:1000:5:1000:3:12"
            _G.GoldPilotMarket.houses[house].t = now - 7201
            addon.DealsUI.cacheTime = 0; addon.DealsUI:refresh()
            assert(#addon.DealsUI.results.resale == 0)
            _G.GoldPilotMarket.houses[house].t = now
            appItems[42] = "100:1000:5:1000:3:12"
            addon.DealsUI.cacheTime = 0; GoldPilotDB.settings.appPrices = false; addon.DealsUI:refresh()
            assert(#addon.DealsUI.results.resale == 0)
            GoldPilotDB.settings.appPrices = true

            local gets = 0
            addon.Market.get = function(...) gets = gets + 1; return old.marketGet(...) end
            appItems[42] = "100:1000:5:1000:3:12"
            addon.DealsUI.cacheTime = 0; addon.DealsUI:refresh()
            local initialGets = gets
            addon.DealsUI.cacheTime = 0; addon.DealsUI:refresh()
            assert(gets - initialGets < 20, "se reutilizan los candidatos de la misma foto")
            _G.GoldPilotMarket.houses[house].t = now + 1
            addon.DealsUI.cacheTime = 0; addon.DealsUI:refresh()
            assert(gets - initialGets > 0, "una fecha nueva vuelve a calcular candidatos")

            local many = {}
            for id = 100000, 132999 do many[id] = "100:1000:5:1000:3:12" end
            _G.GoldPilotMarket.houses[house] = { t = now, items = many }
            addon.DealsUI.marketCandidates = nil
            local started = os.clock()
            addon.DealsUI.cacheTime = 0; addon.DealsUI:refresh()
            assert(os.clock() - started < 1, "33 000 objetos se procesan en menos de un segundo")
        end)
        _G.AuctionHouseFrame, C_AuctionHouse, GoldPilotDB, GoldPilotCharDB, _G.GoldPilotMarket, _G.GetMoney, _G.UnitFactionGroup =
            old.auction, old.api, old.db, old.charDB, old.market, old.money, old.faction
        C_Item.RequestLoadItemDataByID = old.request
        addon.Market.get = old.marketGet
        for key in pairs(addon.DealsUI) do addon.DealsUI[key] = nil end
        for key, value in pairs(old.ui) do addon.DealsUI[key] = value end
        if not ok then error(err) end
    end,
    ["deals buy cap is two days of sales minus what is owned"] = function(addon)
        assert(addon.Deals.buyCap(6.5, 12, 4) == 9)
        assert(addon.Deals.buyCap(6.5, 3, 0) == nil)
        assert(addon.Deals.buyCap(1, 12, 10) == 0)
        assert(addon.Deals.buyCap(0, 12, 0) == 0)
        assert(addon.Deals.buyCap(nil, 12, 0) == nil)
        assert(addon.Deals.buyCap("bad", 12, 0) == nil)
    end,
    ["deals UI caps resale units by turnover and what the account already owns"] = function(addon, mock)
        local old = { auction = _G.AuctionHouseFrame, api = C_AuctionHouse, db = GoldPilotDB, charDB = GoldPilotCharDB,
            market = _G.GoldPilotMarket, money = _G.GetMoney, vendor = addon.Valuation.vendor,
            faction = _G.UnitFactionGroup, ui = {} }
        for key, value in pairs(addon.DealsUI) do old.ui[key] = value end
        local ok, err = pcall(function()
            local auction, browse = CreateFrame("Frame"), CreateFrame("Frame")
            browse:Show(); auction.BrowseResultsFrame = browse
            _G.AuctionHouseFrame = auction
            _G.UnitFactionGroup = function() return "Alliance" end
            _G.GetMoney = function() return 100000000 end
            C_AuctionHouse = {
                MakeItemKey = function(id) return { itemID = id } end,
                GetItemKeyInfo = function(key) return { itemName = "Bargain " .. key.itemID, isCommodity = true } end,
                SendSearchQuery = function() end,
                GetNumCommoditySearchResults = function() return 0 end,
            }
            addon.Valuation.vendor = function(id) if id == 43 then return { price = 100 } end end
            local house, now, today = addon.AuctionHouse.houseKey(), time(), math.floor(time() / 86400)
            GoldPilotDB = { settings = { appPrices = true, deals = true, dealsAffordable = false },
                prices = { [house] = {
                    [43] = tostring(now) .. ":50:80:5||",
                    [45] = string.format("%.0f:120:1000:5|%d:900:1000:5;%d:800:1000:5|", now, today - 2, today - 1) } },
                chars = { Uno = { bags = { [42] = 10 }, bank = { [42] = 10 } },
                    Dos = { bags = { [42] = 5, [44] = 3 }, bank = {} } } }
            _G.GoldPilotMarket = { format = 1, houses = { [house] = { t = now, items = {
                [42] = "50:1000:5:1000:10:12", [43] = "50:1000:5:1000:20:12",
                [44] = "50:1000:5:1000:10:12", [45] = "50:1000:5:1000:6.5:12" } } } }
            addon.Modules:enableAll(); addon.Events:send("GOLDPILOT_SCAN_PROGRESS", nil)
            mock.fire("AUCTION_HOUSE_SHOW"); mock.flushTimers()
            local panel = addon.DealsUI.frame
            assert(panel:GetWidth() == 466)
            assert(#addon.DealsUI.results.resale == 3, "el tope no toca los resultados guardados")
            local resale = panel.sections.resale
            assert(resale.rows[1].name:GetText():find("Bargain 44", 1, true), "con 25 unidades la ganga no sale y entra la siguiente")
            assert(resale.rows[1].rotation:GetText() == string.format(addon.L.DEALS_CAP, 17))
            assert(resale.rows[2].rotation:GetText() == string.format(addon.L.DEALS_CAP, 13))
            assert(resale.rows[3].name.hidden, "solo quedan dos reventas")
            local vendor = panel.sections.vendor
            assert(vendor.rows[1].rotation:GetText() == addon.L.DEALS_ROTATION_HIGH, "las de vendedor no tienen tope")
            addon.DealsUI.activeItem = 44; addon.DealsUI:refresh()
            assert(panel.capLine:GetText() == string.format(addon.L.DEALS_CAP_LINE, 17, "10", 3))
            assert(not panel.capLine.hidden)
            addon.DealsUI.activeItem = 43; addon.DealsUI:refresh()
            assert(panel.capLine.hidden, "sin tope no hay línea")
            addon.DealsUI.activeItem = 45
            GoldPilotDB.settings.appPrices = false
            addon.DealsUI.cacheTime = 0; addon.DealsUI:refresh()
            assert(panel:GetWidth() == 400 and panel.sections.resale.rotationColumn.hidden)
            assert(panel.capLine.hidden)
            GoldPilotDB.settings.appPrices = true
            GoldPilotDB.chars = nil
            _G.GoldPilotMarket.houses[house].items = { [42] = "50:1000:5:1000:10:12", [43] = "50:1000:5:1000:20:12",
                [44] = "50:1000:5:1000:10:12" }
            addon.DealsUI.cacheTime = 0; addon.DealsUI:refresh()
            resale = panel.sections.resale
            assert(resale.rows[1].rotation:GetText() == string.format(addon.L.DEALS_CAP, 20))
            assert(resale.rows[3].rotation:GetText() == addon.L.DEALS_ROTATION_UNKNOWN, "sin datos de la aplicación, como antes")
            addon.DealsUI:refresh()
            assert(panel.capLine.hidden)
        end)
        _G.AuctionHouseFrame, C_AuctionHouse, GoldPilotDB, GoldPilotCharDB, _G.GoldPilotMarket, _G.GetMoney, _G.UnitFactionGroup =
            old.auction, old.api, old.db, old.charDB, old.market, old.money, old.faction
        addon.Valuation.vendor = old.vendor
        for key in pairs(addon.DealsUI) do addon.DealsUI[key] = nil end
        for key, value in pairs(old.ui) do addon.DealsUI[key] = value end
        if not ok then error(err) end
    end,
}
