local function withGlobals(values, callback)
    local old = {}
    for name, value in pairs(values) do
        old[name] = _G[name]
        _G[name] = value
    end
    local ok, err = pcall(callback)
    for name in pairs(values) do _G[name] = old[name] end
    if not ok then error(err) end
end

return {
    ["deposit rates aprende la tarifa real e ignora datos no validos"] = function(addon)
        local DepositRates = addon.DepositRates
        assert(GoldPilotDB == nil)
        assert(DepositRates.rate(1) == nil)
        assert(DepositRates.learn(2, 50, 1000, 1) == 0.05)
        local entry = GoldPilotDB.depositRates[2]
        assert(entry.r == 50 / 1000 and entry.t == 200000)
        assert(DepositRates.rate(2) == 0.05 and DepositRates.rate(1) == nil)
        assert(DepositRates.learn(2, 90, 100, 3) == 0.3)
        assert(DepositRates.rate(2) == 0.3)
        assert(DepositRates.learn(1, 0, 100, 1) == nil)
        assert(DepositRates.learn(1, -5, 100, 1) == nil)
        assert(DepositRates.learn(1, 10, 0, 1) == nil)
        assert(DepositRates.learn(1, 10, -2, 1) == nil)
        assert(DepositRates.learn(1, 10, 100, 0) == nil)
        assert(DepositRates.learn(1, "x", 100, 1) == nil)
        assert(DepositRates.learn(4, 10, 100, 1) == nil)
        assert(DepositRates.learn(nil, 10, 100, 1) == nil)
        assert(DepositRates.rate(1) == nil and GoldPilotDB.depositRates[1] == nil)
        assert(DepositRates.rate(2) == 0.3, "los datos no validos no pisan la tarifa buena")
        assert(DepositRates.learn(3, 99, 100, 1, 100) == nil)
        assert(DepositRates.rate(3) == nil)
        assert(DepositRates.learn(3, 100, 100, 1, 100) == 1)
        assert(DepositRates.rate(3) == 1)
        assert(DepositRates.percent(0.05) == "5" and DepositRates.percent(0.025) == "2.5")
    end,

    ["al abrir la subasta mide las tres duraciones con el objeto apilable de mayor valor por ranura"] = function(addon, mock)
        mock.items = {
            [11] = { name = "Ligado", sell = 50, stack = 20, bind = 1 },
            [12] = { name = "Equipo", sell = 100, stack = 1 },
            [13] = { name = "Sin precio", sell = 0, stack = 20 },
            [14] = { name = "Mineral", sell = 200, stack = 20 },
            [16] = { name = "Tela", sell = 60, stack = 20 },
        }
        withGlobals({
            C_Container = {
                GetContainerNumSlots = function(bag) return bag == 0 and 5 or 0 end,
                GetContainerItemInfo = function(bag, slot)
                    if bag ~= 0 then return nil end
                    local items = {
                        { itemID = 11, stackCount = 5, isBound = true },
                        { itemID = 12, stackCount = 1, isBound = false },
                        { itemID = 13, stackCount = 5, isBound = false },
                        { itemID = 14, stackCount = 5, isBound = false },
                        { itemID = 16, stackCount = 20, isBound = false },
                    }
                    return items[slot]
                end,
            },
            C_AuctionHouse = {
                CalculateCommodityDeposit = function(itemID, duration, quantity)
                    assert(itemID == 16 and quantity == 20)
                    return ({ [1] = 100, [2] = 200, [3] = 300 })[duration]
                end,
            },
        }, function()
            addon.Modules:enableAll()
            mock.fire("AUCTION_HOUSE_SHOW")
            assert(addon.DepositRates.rate(1) == nil, "se mide con un pequeno retardo")
            mock.flushTimers()
            assert(GoldPilotDB.depositRates[1].r == 100 / (60 * 20))
            assert(GoldPilotDB.depositRates[2].r == 200 / (60 * 20))
            assert(GoldPilotDB.depositRates[3].r == 300 / (60 * 20))
            assert(GoldPilotDB.depositRates[1].t == 200000)
        end)
    end,

    ["la medicion no aprende depositos menores de 100 cobres"] = function(addon, mock)
        mock.items = { [15] = { name = "Mineral", sell = 200, stack = 20 } }
        withGlobals({
            C_Container = {
                GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
                GetContainerItemInfo = function() return { itemID = 15, stackCount = 5, isBound = false } end,
            },
            C_AuctionHouse = {
                CalculateCommodityDeposit = function(itemID, duration, quantity)
                    assert(itemID == 15 and quantity == 5)
                    return ({ [1] = 99, [2] = 100, [3] = 150 })[duration]
                end,
            },
        }, function()
            addon.Modules:enableAll()
            mock.fire("AUCTION_HOUSE_SHOW")
            mock.flushTimers()
            assert(GoldPilotDB.depositRates[1] == nil)
            assert(GoldPilotDB.depositRates[2].r == 100 / (200 * 5))
            assert(GoldPilotDB.depositRates[3].r == 150 / (200 * 5))
        end)
    end,

    ["la medicion no falla sin objetos ni si la API de deposito falla"] = function(addon, mock)
        mock.items = {}
        local container = {
            GetContainerNumSlots = function() return 0 end,
            GetContainerItemInfo = function() end,
        }
        withGlobals({
            C_Container = container,
            C_AuctionHouse = { CalculateCommodityDeposit = function() error("fallo") end },
        }, function()
            addon.Modules:enableAll()
            mock.fire("AUCTION_HOUSE_SHOW")
            mock.flushTimers()
            assert(GoldPilotDB == nil or GoldPilotDB.depositRates == nil)
            mock.items = { [15] = { name = "Mineral", sell = 200, stack = 20 } }
            container.GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end
            container.GetContainerItemInfo = function() return { itemID = 15, stackCount = 5, isBound = false } end
            mock.fire("AUCTION_HOUSE_SHOW")
            mock.flushTimers()
            assert(GoldPilotDB == nil or GoldPilotDB.depositRates == nil, "si la API falla no aprende ni lanza error")
        end)
    end,

    ["diag de subasta incluye las tarifas medidas"] = function(addon, mock)
        GoldPilotDB = { depositRates = { [2] = { r = 0.05, t = 123 } } }
        withGlobals({
            InCombatLockdown = function() return false end,
            time = function() return 500 end,
            C_AuctionHouse = { GetAuctionHouseCut = function() return 0.05 end },
        }, function()
            addon.Modules:enableAll()
            mock.fire("AUCTION_HOUSE_SHOW")
            local report = GoldPilotDB.diag.auction
            assert(report and report.tarifas[2].r == 0.05 and report.tarifas[2].t == 123)
        end)
    end,

    ["el asistente de venta aprende el deposito real con la duracion"] = function(addon, mock)
        local oldAuction, oldHook, oldAPI = _G.AuctionHouseFrame, hooksecurefunc, C_AuctionHouse
        local oldGetItemID, oldValue, oldDB = C_Item.GetItemID, addon.Valuation.value, GoldPilotDB
        local ok, err = pcall(function()
            local auction = CreateFrame("Frame")
            local display = CreateFrame("Button")
            display.GetItem = function(self) return self.item end
            display.SetItem = function(self, item) self.item = item end
            local sell = CreateFrame("Frame")
            sell.ItemDisplay = display
            sell.PriceInput = { SetAmount = function() end }
            local duration = CreateFrame("Frame")
            duration.GetDuration = function() return 2 end
            sell.Duration = duration
            local quantity = CreateFrame("Frame")
            quantity.GetQuantity = function() return 3 end
            sell.QuantityInput = quantity
            auction.CommoditiesSellFrame = sell
            auction.ItemSellFrame = CreateFrame("Frame")
            auction.ItemSellFrame:Hide()
            auction.SetPostItem = function() end
            _G.AuctionHouseFrame = auction
            hooksecurefunc = function(object, method, callback)
                local original = object[method]
                object[method] = function(self, ...)
                    local result = original(self, ...)
                    callback()
                    return result
                end
            end
            C_Item.GetItemID = function(item) return type(item) == "table" and item.itemID or item end
            C_AuctionHouse = {
                GetNumCommoditySearchResults = function() return 0 end,
                CalculateCommodityDeposit = function(itemID, d, q)
                    assert(itemID == 123 and d == 2 and q == 3)
                    return 120
                end,
            }
            GoldPilotDB = {}
            addon.Valuation.value = function()
                return { ref = { price = 100, class = "OBS" }, vendor = { price = 200, class = "GAME" } }
            end
            addon.Modules:enableAll()
            mock.fire("AUCTION_HOUSE_SHOW")
            display:SetItem({ itemID = 123 })
            mock.flushTimers()
            assert(GoldPilotDB.depositRates and GoldPilotDB.depositRates[2], "aprende el deposito del asistente")
            assert(math.abs(GoldPilotDB.depositRates[2].r - 120 / (200 * 3)) < 1e-9)
            GoldPilotDB = {}
            C_AuctionHouse.CalculateCommodityDeposit = function() return 99 end
            mock.fire("AUCTION_HOUSE_SHOW")
            assert(GoldPilotDB.depositRates == nil, "no aprende depositos por debajo de 100 cobres")
        end)
        _G.AuctionHouseFrame, hooksecurefunc, C_AuctionHouse = oldAuction, oldHook, oldAPI
        C_Item.GetItemID, addon.Valuation.value, GoldPilotDB = oldGetItemID, oldValue, oldDB
        assert(ok, err)
    end,

    ["Fabricar usa la tarifa medida de la duracion elegida y no avisa sin ella"] = function(addon, mock)
        mock.items = {
            [500] = { name = "Producto", sell = 100, stack = 1, class = 4 },
            [4234] = { name = "Reactivo", sell = 5, stack = 20, class = 7 },
        }
        local function recipeDB(rates)
            return {
                houses = { h = { cut = 0 } },
                prices = { h = {
                    [4234] = { last = { t = 100, min = 100, p50 = 100, qty = 10 } },
                    [500] = { last = { t = 100, min = 150, p50 = 150, qty = 2 } },
                } },
                chars = { Player = { bags = {}, recipes = { ["165"] = { name = "Prueba", skill = 1, max = 75, t = 1,
                    list = { [10] = { n = "Producto", o = 500, q = 1, d = 1, u = true, t = 200,
                        r = { { q = 1, ids = { 4234 } } } } } } } } },
                depositRates = rates,
            }
        end
        GoldPilotDB = recipeDB({ [1] = { r = 0.3, t = 100 }, [2] = { r = 0.2, t = 100 } })
        assert(addon.Settings.get("auctionDuration") == 1)
        local first = addon.Crafting.build(GoldPilotDB, "h", "Player", 200)["165"].list[1]
        assert(first.status == "ok" and first.via == "ah" and first.profit == 50)
        assert(first.depositRisk == true and first.deposit == 60 and first.profit == 50)
        assert(addon.Settings.set("auctionDuration", 2) == true)
        assert(GoldPilotDB.settings.auctionDuration == 2)
        local second = addon.Crafting.build(GoldPilotDB, "h", "Player", 200)["165"].list[1]
        assert(second.profit == 50 and second.depositRisk == nil and second.deposit == nil,
            "con la duracion 2 la tarifa es menor y no hay riesgo")
        GoldPilotDB.depositRates[2] = nil
        local none = addon.Crafting.build(GoldPilotDB, "h", "Player", 200)["165"].list[1]
        assert(none.profit == 50 and none.depositRisk == nil and none.deposit == nil, "sin tarifa medida no avisa")
    end,

    ["Ajustes muestra el selector de duracion y la tarifa medida"] = function(addon, mock)
        mock.combat = false
        local oldOne, oldTwo, oldThree = _G.AUCTION_DURATION_ONE, _G.AUCTION_DURATION_TWO, _G.AUCTION_DURATION_THREE
        _G.AUCTION_DURATION_ONE, _G.AUCTION_DURATION_TWO, _G.AUCTION_DURATION_THREE = nil, nil, nil
        local ok, err = pcall(function()
            GoldPilotDB = { depositRates = { [1] = { r = 0.05, t = 100 }, [2] = { r = 0.025, t = 100 } } }
            addon.Main:show()
            addon.Main.tabsBar:select("settings")
            local page = addon.Main.pages.settings
            assert(page.selectPage("auction"))
            local row = page.rows.auctionDuration
            assert(row and row.selector and row.rate)
            assert(addon.Settings.get("auctionDuration") == 1)
            assert(row.selector:GetText() == addon.L.DEPOSIT_DURATION_ONE and row.selector:GetText() == "Short")
            assert(row.rate:GetText() == string.format(addon.L.SETTING_DEPOSIT_RATE, "5"))
            local click = row.selector.scripts.OnClick
            click(row.selector)
            assert(addon.Settings.get("auctionDuration") == 2 and GoldPilotDB.settings.auctionDuration == 2)
            assert(row.selector:GetText() == "Medium")
            assert(row.rate:GetText() == string.format(addon.L.SETTING_DEPOSIT_RATE, "2.5"))
            click(row.selector)
            assert(addon.Settings.get("auctionDuration") == 3)
            assert(row.selector:GetText() == "Long")
            assert(row.rate:GetText() == addon.L.SETTING_DEPOSIT_RATE_NONE)
            click(row.selector)
            assert(addon.Settings.get("auctionDuration") == 1)
            assert(row.selector:GetText() == "Short")
            _G.AUCTION_DURATION_ONE = "Game short"
            row.refresh()
            assert(row.selector:GetText() == "Game short", "usa la cadena global si existe")
        end)
        _G.AUCTION_DURATION_ONE, _G.AUCTION_DURATION_TWO, _G.AUCTION_DURATION_THREE = oldOne, oldTwo, oldThree
        assert(ok, err)
    end,
}
