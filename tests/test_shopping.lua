return {
    ["shopping validates, updates, sorts and evaluates observations"] = function(addon)
        local db = {}
        assert(not addon.Shopping.add(db, 0, 10))
        assert(not addon.Shopping.add(db, 1, 0))
        assert(addon.Shopping.add(db, 9, 200) and addon.Shopping.add(db, 3, 100))
        assert(addon.Shopping.add(db, 9, 250))
        assert(addon.Shopping.get(db, 9).max == 250)
        local list = addon.Shopping.list(db)
        assert(#list == 2 and list[1].itemID == 3 and list[2].itemID == 9)
        assert(addon.Shopping.evaluate({ max = 100 }, { min = 90, t = 1000 }, 1000).state == "buy")
        assert(addon.Shopping.evaluate({ max = 100 }, { min = 110, t = 1000 }, 1000).state == "wait")
        assert(addon.Shopping.evaluate({ max = 100 }, { min = 90, t = 1 }, 5000).state == "unknown")
        assert(addon.Shopping.remove(db, 3) and not addon.Shopping.get(db, 3))
    end,
    ["shopping UI saves copper, preserves edits, marks and removes items, alerts once and never buys"] = function(addon, mock)
        local oldAuction, oldApi, oldDB, oldCharDB = _G.AuctionHouseFrame, C_AuctionHouse, GoldPilotDB, GoldPilotCharDB
        local auction, buy = CreateFrame("Frame"), CreateFrame("Frame")
        buy:Show(); auction.CommoditiesBuyFrame = buy
        auction.SelectBrowseResult = function(self, value) self.selected = value end
        _G.AuctionHouseFrame = auction
        local bought = 0
        C_AuctionHouse = {
            MakeItemKey = function(id) return { itemID = id } end,
            GetItemKeyInfo = function(key) return { itemName = "Item " .. key.itemID, isCommodity = true } end,
            GetNumCommoditySearchResults = function() return 1 end,
            GetCommoditySearchResultInfo = function() return { unitPrice = 12000, quantity = 1 } end,
            PlaceBid = function() bought = bought + 1 end,
            StartCommoditiesPurchase = function() bought = bought + 1 end,
            ConfirmCommoditiesPurchase = function() bought = bought + 1 end,
        }
        local house = addon.AuctionHouse.houseKey()
        GoldPilotDB = { shopping = { [77] = { itemID = 77, max = 12345 } }, prices = { [house] = { [77] = "199999:12000:12000:1||" } } }
        GoldPilotCharDB = { dealsView = "list" }
        addon.Modules:enableAll(); mock.fire("AUCTION_HOUSE_SHOW"); mock.flushTimers()
        local panel = addon.DealsUI.frame
        mock.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 77)
        assert(addon.DealsUI.activeItem == 77, "el resultado activo debe identificar el objeto abierto")
        assert(panel.editor and panel.editor.itemID == 77 and panel.editor.boxes[1]:GetText() == "1", table.concat(mock.output, " | "))
        panel.editor.boxes[3]:SetText("9")
        panel.editor.boxes[3].scripts.OnTextChanged(panel.editor.boxes[3])
        mock.fire("COMMODITY_SEARCH_RESULTS_UPDATED", 77)
        assert(panel.editor.boxes[3]:GetText() == "9", "el redibujado conserva lo escrito")
        assert(panel.editor.action.template == "UIPanelButtonTemplate", "sin plantilla el botón no se ve en el juego")
        panel.editor.action.scripts.OnClick()
        assert(GoldPilotDB.shopping[77].max == 12309)
        assert(#panel.shopping.rows > 0 and panel.shopping.rows[1].now.color[2] > 0.8)
        panel.viewDeals.scripts.OnClick(panel.viewDeals)
        assert(panel.shopping.rows[1].name.hidden and not panel.checkbox.hidden)
        panel.viewList.scripts.OnClick(panel.viewList)
        assert(not panel.shopping.rows[1].name.hidden and panel.checkbox.hidden)
        local function alertCount()
            local count = 0
            for _, line in ipairs(mock.output) do if line:find("My list: Item 77", 1, true) then count = count + 1 end end
            return count
        end
        assert(alertCount() == 1, "avisa al abrir con un precio fresco")
        mock.fire("GOLDPILOT_SCAN_PROGRESS", nil)
        assert(alertCount() == 1, "debe salir un aviso por objeto y apertura")
        panel.shopping.rows[1].button.scripts.OnClick()
        assert(auction.selected and auction.selected.itemKey.itemID == 77)
        panel.shopping.rows[1].remove.scripts.OnClick(panel.shopping.rows[1].remove)
        assert(not addon.Shopping.get(GoldPilotDB, 77))
        local view = panel.shopping
        assert(view.rows[1].name.hidden and view.rows[1].remove.hidden and view.rows[1].now.hidden, "no quedan restos de la fila quitada")
        assert(view.now.hidden and not view.empty.hidden, "lista vacía sin cabeceras")
        assert(bought == 0)
        addon.Shopping.add(GoldPilotDB, 77, 12345)
        mock.fire("AUCTION_HOUSE_CLOSED"); mock.fire("AUCTION_HOUSE_SHOW"); mock.flushTimers()
        assert(alertCount() == 2, "un nuevo uso de la subasta permite volver a avisar")
        GoldPilotDB, GoldPilotCharDB = oldDB, oldCharDB
        _G.AuctionHouseFrame, C_AuctionHouse = oldAuction, oldApi
    end,
    ["shopping check prefers recent own prices and accepts app prices for two hours"] = function(addon)
        local old = { db = GoldPilotDB, market = _G.GoldPilotMarket }
        local ok, err = pcall(function()
            local now, house = time(), addon.AuctionHouse.houseKey()
            GoldPilotDB = { settings = { appPrices = true }, prices = { [house] = {
                [77] = tostring(now - 3599) .. ":90:90:1||",
                [78] = tostring(now - 7201) .. ":90:90:1||",
            } } }
            _G.GoldPilotMarket = { format = 1, houses = { [house] = { t = now - 100,
                items = { [77] = "80:80:1:0:0:1", [78] = "80:80:1:0:0:1", [79] = "70:70:1:0:0:1" } } } }
            local own = addon.Shopping.check(GoldPilotDB, house, { itemID = 77, max = 100 }, now)
            assert(own.state == "buy" and own.source == "own" and own.price == 90)
            local app = addon.Shopping.check(GoldPilotDB, house, { itemID = 78, max = 75 }, now)
            assert(app.state == "wait" and app.source == "app" and app.t == now - 100 and app.price == 80)
            assert(addon.Shopping.check(GoldPilotDB, house, { itemID = 79, max = 75 }, now).source == "app")
            local stale = addon.Shopping.check(GoldPilotDB, house, { itemID = 79, max = 100 }, now + 7201)
            assert(stale.state == "unknown")
            GoldPilotDB.settings.appPrices = false
            local disabled = addon.Shopping.check(GoldPilotDB, house, { itemID = 79, max = 100 }, now)
            assert(disabled.state == "unknown" and disabled.source == "own")
        end)
        GoldPilotDB, _G.GoldPilotMarket = old.db, old.market
        if not ok then error(err) end
    end,
    ["shopping view marks app prices, shows their age, and keeps buy rows first"] = function(addon)
        local old = { db = GoldPilotDB, charDB = GoldPilotCharDB, market = _G.GoldPilotMarket,
            api = C_AuctionHouse, auction = _G.AuctionHouseFrame }
        local ok, err = pcall(function()
            local now, house = time(), addon.AuctionHouse.houseKey()
            local auction, browse = CreateFrame("Frame"), CreateFrame("Frame")
            browse:Show(); auction.BrowseResultsFrame = browse
            _G.AuctionHouseFrame = auction
            GoldPilotCharDB = { dealsView = "list" }
            C_AuctionHouse = {
                MakeItemKey = function(id) return { itemID = id } end,
                GetItemKeyInfo = function(key) return { itemName = "Item " .. key.itemID } end,
            }
            GoldPilotDB = { settings = { appPrices = true }, shopping = {
                [1] = { itemID = 1, max = 50 }, [2] = { itemID = 2, max = 75 }, [3] = { itemID = 3, max = 100 },
            }, prices = { [house] = { [1] = tostring(now) .. ":80:80:1||", [3] = tostring(now) .. ":70:70:1||" } } }
            _G.GoldPilotMarket = { format = 1, houses = { [house] = { t = now - 3600,
                items = { [2] = "90:90:1:0:0:1" } } } }
            local panel = CreateFrame("Frame")
            addon.ShoppingView.render(panel, 0, function() end)
            local view = panel.shopping
            assert(view.rows[1].name:GetText() == "Item 3", "a tu precio sale primero: " .. view.rows[1].name:GetText())
            assert(view.rows[3].now:GetText():sub(-2) == " *")
            assert(not view.appLegend.hidden and view.appLegend:GetText() ==
                string.format(addon.L.SHOP_APP_LEGEND, addon.Theme.age(3600)))

            GoldPilotDB.shopping = { [1] = { itemID = 1, max = 50 } }
            _G.GoldPilotMarket.houses[house].items = {}
            addon.ShoppingView.render(panel, 0, function() end)
            assert(not view.rows[1].now:GetText():find("%s%*$"))
            assert(view.appLegend.hidden)
            addon.ShoppingView.hide(panel)
            assert(view.appLegend.hidden)
        end)
        GoldPilotDB, GoldPilotCharDB, _G.GoldPilotMarket, C_AuctionHouse, _G.AuctionHouseFrame =
            old.db, old.charDB, old.market, old.api, old.auction
        if not ok then error(err) end
    end,
    ["shopping alerts distinguish app prices from own observations"] = function(addon, mock)
        local old = { db = GoldPilotDB, charDB = GoldPilotCharDB, auction = _G.AuctionHouseFrame,
            api = C_AuctionHouse, market = _G.GoldPilotMarket, logInfo = addon.Log.info }
        local ok, err = pcall(function()
            local auction, now = CreateFrame("Frame"), time()
            _G.AuctionHouseFrame = auction
            C_AuctionHouse = {
                MakeItemKey = function(id) return { itemID = id } end,
                GetItemKeyInfo = function(key) return { itemName = "Item " .. key.itemID, isCommodity = true } end,
            }
            local house = addon.AuctionHouse.houseKey()
            GoldPilotDB = { settings = { appPrices = true }, shopping = { [77] = { itemID = 77, max = 100 } },
                prices = { [house] = {} } }
            _G.GoldPilotMarket = { format = 1, houses = { [house] = { t = now - 100,
                items = { [77] = "90:90:1:0:0:1" } } } }
            local messages = {}
            addon.Log.info = function(_, message) messages[#messages + 1] = message end
            addon.Modules:enableAll()
            mock.fire("AUCTION_HOUSE_SHOW"); mock.flushTimers()
            local appMessage = string.format(addon.L.SHOP_ALERT_APP, "Item 77", addon.Theme.money(90),
                addon.Theme.age(100), addon.Theme.money(100))
            local appIndex
            for index, message in ipairs(messages) do if message == appMessage then appIndex = index end end
            assert(appIndex, table.concat(messages, " | ") .. " / " .. appMessage)

            GoldPilotDB.prices[house][77] = tostring(now) .. ":80:80:1||"
            mock.fire("AUCTION_HOUSE_CLOSED"); mock.fire("AUCTION_HOUSE_SHOW"); mock.flushTimers()
            local ownMessage = string.format(addon.L.SHOP_ALERT, "Item 77", addon.Theme.money(80), addon.Theme.money(100))
            local ownFound
            for index = (appIndex or 0) + 1, #messages do if messages[index] == ownMessage then ownFound = true end end
            assert(ownFound, table.concat(messages, " | ") .. " / " .. ownMessage)
        end)
        GoldPilotDB, GoldPilotCharDB, _G.AuctionHouseFrame, C_AuctionHouse, _G.GoldPilotMarket =
            old.db, old.charDB, old.auction, old.api, old.market
        addon.Log.info = old.logInfo
        if not ok then error(err) end
    end,
}
