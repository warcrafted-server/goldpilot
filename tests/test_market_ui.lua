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
}
