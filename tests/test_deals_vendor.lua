local function withDeals(addon, mock, fn)
    local old = { auction = _G.AuctionHouseFrame, api = C_AuctionHouse, db = GoldPilotDB,
        charDB = GoldPilotCharDB, market = _G.GoldPilotMarket, money = _G.GetMoney,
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
        fn()
    end)
    _G.AuctionHouseFrame, C_AuctionHouse, GoldPilotDB, GoldPilotCharDB, _G.GoldPilotMarket, _G.GetMoney, _G.UnitFactionGroup =
        old.auction, old.api, old.db, old.charDB, old.market, old.money, old.faction
    for key in pairs(addon.DealsUI) do addon.DealsUI[key] = nil end
    for key, value in pairs(old.ui) do addon.DealsUI[key] = value end
    if not ok then error(err) end
end

local function openDeals(addon, mock, house, items, vendorPrices)
    GoldPilotDB = { settings = { appPrices = true, deals = true, dealsAffordable = false }, prices = { [house] = {} },
        vendorPrices = vendorPrices }
    _G.GoldPilotMarket = { format = 1, houses = { [house] = { t = time(), items = items } } }
    addon.Modules:enableAll(); addon.Events:send("GOLDPILOT_SCAN_PROGRESS", nil)
    mock.fire("AUCTION_HOUSE_SHOW"); mock.flushTimers()
end

return {
    ["deals vendor ofrece las subastas del programa que no valen para revender"] = function(addon, mock)
        withDeals(addon, mock, function()
            mock.items[42] = { sell = 120 }
            local house = addon.AuctionHouse.houseKey()
            openDeals(addon, mock, house, { [42] = "50:1000:5:0:3:12" })
            local rows = addon.DealsUI.results
            assert(#rows.vendor == 1 and rows.vendor[1].itemID == 42, "la subasta del programa sale como vendedor")
            assert(rows.vendor[1].profit == 70)
            assert(#rows.resale == 0, "sin rotación no hay reventa")
        end)
    end,
    ["deals vendor guarda el precio de vendedor y lo reutiliza sin pedir datos"] = function(addon, mock)
        withDeals(addon, mock, function()
            local requests = 0
            C_Item.RequestLoadItemDataByID = function() requests = requests + 1 end
            mock.items[42] = { sell = 120 }
            local house, now = addon.AuctionHouse.houseKey(), time()
            openDeals(addon, mock, house, { [42] = "50:1000:5:0:3:12" })
            assert(GoldPilotDB.vendorPrices and GoldPilotDB.vendorPrices[42] == 120, "el precio queda guardado")
            assert(requests == 0)

            mock.items[42] = nil
            addon.ItemData.cache = {}
            addon.ItemData.requested = {}
            _G.GoldPilotMarket.houses[house].t = now + 1
            addon.DealsUI.cacheTime = 0; addon.DealsUI:refresh()
            local rows = addon.DealsUI.results
            assert(#rows.vendor == 1 and rows.vendor[1].ref == 120, "se reutiliza el precio guardado")
            assert(requests == 0, "con el precio guardado no se pide nada al servidor")
        end)
    end,
    ["deals vendor pide como mucho MAX_REQUESTS por cálculo y reintenta después"] = function(addon, mock)
        withDeals(addon, mock, function()
            local requests, loaded = {}, {}
            C_Item.RequestLoadItemDataByID = function(id) requests[#requests + 1] = id end
            C_Item.IsItemDataCachedByID = function(id) return loaded[id] == true end
            local items = {}
            for id = 42, 101 do
                mock.items[id] = { sell = 200 }
                items[id] = id == 42 and "1:1000:5:0:3:12" or "10:1000:5:0:3:12"
            end
            local house = addon.AuctionHouse.houseKey()
            openDeals(addon, mock, house, items)
            assert(#requests == 50, "como mucho MAX_REQUESTS peticiones por cálculo")
            assert(#addon.DealsUI.marketCandidates.pending == 60, "lo que aún no está cargado sigue pendiente")

            addon.DealsUI.cacheTime = 0; addon.DealsUI:refresh()
            local before = #requests
            assert(before == 60, "los pendientes sin datos se piden en cálculos siguientes")
            addon.DealsUI.cacheTime = 0; addon.DealsUI:refresh()
            assert(#requests == before, "un objeto ya pedido no se vuelve a pedir")
            assert(#addon.DealsUI.marketCandidates.pending == 60, "sin datos sigue pendiente para el siguiente cálculo")

            for id = 42, 101 do loaded[id] = true end
            addon.DealsUI.cacheTime = 0; addon.DealsUI:refresh()
            assert(#requests == before, "los objetos ya cargados no se vuelven a pedir")
            assert(#addon.DealsUI.marketCandidates.pending == 0, "cuando ya están en caché entran en otro cálculo")
            local vendor = addon.DealsUI.results.vendor
            assert(#vendor == 15 and vendor[1].itemID == 42, "las ofertas al vendedor se ordenan por ganancia")
        end)
    end,
    ["deals vendor revisa en un cálculo todos los precios de vendedor ya guardados"] = function(addon, mock)
        withDeals(addon, mock, function()
            local requests = 0
            C_Item.RequestLoadItemDataByID = function() requests = requests + 1 end
            local items, prices = {}, {}
            for id = 1000, 1199 do
                mock.items[id] = { sell = 500 }
                items[id] = "10:1000:5:0:3:12"
                prices[id] = 500
            end
            local house = addon.AuctionHouse.houseKey()
            openDeals(addon, mock, house, items, prices)
            assert(#addon.DealsUI.marketCandidates.vendor == 200, "un solo cálculo revisa los 200 precios guardados")
            assert(requests == 0, "los precios guardados no piden datos al servidor")
        end)
    end,
    ["deals vendor no ofrece objetos cuyo precio de vendedor es cero"] = function(addon, mock)
        withDeals(addon, mock, function()
            mock.items[42] = { sell = 0 }
            local house = addon.AuctionHouse.houseKey()
            openDeals(addon, mock, house, { [42] = "10:1000:5:0:3:12" })
            local rows = addon.DealsUI.results
            assert(#rows.vendor == 0 and #rows.resale == 0, "un precio de vendedor cero no genera oferta")
            assert(GoldPilotDB.vendorPrices == nil or GoldPilotDB.vendorPrices[42] == nil, "el precio cero no se guarda")
        end)
    end,
}
