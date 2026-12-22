local function setup()
    time = function() return 100000 end
    UnitFactionGroup = function() return "Horde" end
    GetRealmName = function() return "Forever" end
    IsShiftKeyDown = function() return false end
    UnitName = function() return "Player" end
    GetCoinTextureString = nil
    C_Container = nil
end

local function withMarket(data, callback)
    local previous = GoldPilotMarket
    GoldPilotMarket = data
    local ok, err = pcall(callback)
    GoldPilotMarket = previous
    if not ok then error(err) end
end

local function find(lines, text)
    for _, line in ipairs(lines) do if string.find(line, text, 1, true) then return true end end
end

local function tooltip()
    local frame = { lines = {} }
    function frame:AddLine(line) self.lines[#self.lines + 1] = line end
    function frame:GetItem() return "Item", "item:25" end
    function frame:HookScript(event, callback) self.hook = callback end
    return frame
end

local function observation(extra)
    local obs = { last = { t = 99900, min = 80, p50 = 100, qty = 12, src = "OBS" } }
    for key, value in pairs(extra or {}) do obs[key] = value end
    return obs
end

return {
    ["tooltip compacto muestra cantidades y precio; Mayus anade detalle y desglose"] = function(addon, mock)
        setup()
        mock.items[25] = { sell = 7, class = 7 }
        GoldPilotDB = { houses = { Horde = {} }, prices = { Horde = { [25] = observation() } },
            chars = { Player = { bags = { [25] = 3 }, bank = { [25] = 2 } } } }
        addon.Modules:enableAll()
        local frame = tooltip()
        addon.Tooltip:add(frame, { id = 25 })
        assert(#frame.lines == 3)
        assert(frame.lines[1] == "You have: 5 (bank 2)")
        assert(string.find(frame.lines[2], "Auction: 0g 1s 0c", 1, true))
        assert(string.find(frame.lines[3], "Best option: ", 1, true))
        assert(not find(frame.lines, "Vendor"), "el precio de vendedor ya lo pone el juego")
        assert(not find(frame.lines, "GoldPilot") and not find(frame.lines, "Last seen"))
        local expanded = tooltip()
        IsShiftKeyDown = function() return true end
        addon.Tooltip:add(expanded, { id = 25 })
        assert(expanded.lines[1] == "You have: 5 (bank 2)")
        assert(expanded.lines[2] == "Player: Bags 3 · Bank 2")
        assert(string.find(expanded.lines[3], "Auction: 0g 1s 0c", 1, true))
        assert(string.find(expanded.lines[4], "Best option: ", 1, true) and find(expanded.lines, "GoldPilot"))
        assert(find(expanded.lines, "Vendor: 0g 0s 7c"))
        assert(find(expanded.lines, "Last seen: 0g 0s 80c"))
        assert(find(expanded.lines, "Median: 0g 1s 0c"))
        assert(find(expanded.lines, "Best option") and find(expanded.lines, "Auction"))
        assert(find(expanded.lines, "For sale: 12 units"))
    end,
    ["tooltip compacto solo personaje actual sin banco ni cuenta"] = function(addon, mock)
        setup()
        mock.items[25] = { sell = 7, class = 7 }
        GoldPilotDB = { houses = { Horde = {} }, prices = { Horde = { [25] = observation() } },
            chars = { Player = { bags = { [25] = 3 } } } }
        addon.Modules:enableAll()
        local frame = tooltip()
        addon.Tooltip:add(frame, { id = 25 })
        assert(#frame.lines == 3 and frame.lines[1] == "You have: 3")
        assert(not find(frame.lines, "bank") and not find(frame.lines, "Account"))
    end,
    ["tooltip compacto con banco"] = function(addon, mock)
        setup()
        mock.items[25] = { sell = 7, class = 7 }
        GoldPilotDB = { houses = { Horde = {} }, prices = { Horde = { [25] = observation() } },
            chars = { Player = { bags = { [25] = 3 }, bank = { [25] = 2 } } } }
        addon.Modules:enableAll()
        local frame = tooltip()
        addon.Tooltip:add(frame, { id = 25 })
        assert(#frame.lines == 3 and frame.lines[1] == "You have: 5 (bank 2)")
        assert(not find(frame.lines, "Account"))
    end,
    ["tooltip compacto con alts muestra cuenta y desglose por personaje con Mayus"] = function(addon, mock)
        setup()
        mock.items[25] = { sell = 7, class = 7 }
        GoldPilotDB = { houses = { Horde = {} }, prices = { Horde = { [25] = observation() } },
            chars = {
                Player = { bags = { [25] = 1 }, bank = { [25] = 1 } },
                Alt = { bags = { [25] = 2 }, bank = { [25] = 3 } },
            } }
        addon.Modules:enableAll()
        local frame = tooltip()
        addon.Tooltip:add(frame, { id = 25 })
        assert(#frame.lines == 4 and frame.lines[1] == "You have: 2 (bank 1)" and frame.lines[2] == "Account: 7")
        local expanded = tooltip()
        IsShiftKeyDown = function() return true end
        addon.Tooltip:add(expanded, { id = 25 })
        assert(expanded.lines[1] == "You have: 2 (bank 1)" and expanded.lines[2] == "Account: 7")
        assert(expanded.lines[3] == "Alt: Bags 2 · Bank 3")
        assert(expanded.lines[4] == "Player: Bags 1 · Bank 1")
        assert(string.find(expanded.lines[5], "Auction: 0g 1s 0c", 1, true))
        assert(find(expanded.lines, "GoldPilot"))
    end,
    ["tooltip compacto sin ejemplares no muestra linea de cantidades"] = function(addon, mock)
        setup()
        mock.items[25] = { sell = 7, class = 7 }
        GoldPilotDB = { houses = { Horde = {} }, prices = { Horde = { [25] = observation() } } }
        addon.Modules:enableAll()
        local frame = tooltip()
        addon.Tooltip:add(frame, { id = 25 })
        assert(not find(frame.lines, "You have") and not find(frame.lines, "Account"))
    end,
    ["tooltip compacto sin ejemplares propios pero con alt muestra cero y cuenta"] = function(addon, mock)
        setup()
        mock.items[25] = { sell = 7, class = 7 }
        GoldPilotDB = { houses = { Horde = {} }, prices = { Horde = { [25] = observation() } },
            chars = { Alt = { bags = { [25] = 4 } } } }
        addon.Modules:enableAll()
        local frame = tooltip()
        addon.Tooltip:add(frame, { id = 25 })
        assert(#frame.lines == 4 and frame.lines[1] == "You have: 0" and frame.lines[2] == "Account: 4")
        local expanded = tooltip()
        IsShiftKeyDown = function() return true end
        addon.Tooltip:add(expanded, { id = 25 })
        assert(find(expanded.lines, "Alt: Bags 4 · Bank 0"))
        assert(not find(expanded.lines, "Player ·"))
    end,
    ["tooltip respeta las lineas desactivadas en ajustes"] = function(addon, mock)
        setup()
        GoldPilotDB = { settings = { tooltipFields = { vendor = false, median = false, advice = false } },
            houses = { Horde = {} }, prices = { Horde = { [25] = observation() } } }
        addon.Modules:enableAll()
        local frame = tooltip()
        addon.Tooltip:add(frame, { id = 25 })
        assert(#frame.lines == 1 and find(frame.lines, "Auction: 0g 0s 80c"))
        assert(not find(frame.lines, "Vendor") and not find(frame.lines, "Best option"))
        GoldPilotDB.settings.tooltipFields.last = false
        local none = tooltip()
        addon.Tooltip:add(none, { id = 25 })
        assert(#none.lines == 0)
    end,
    ["tooltip de equipo sin variante en el enlace usa la variante más barata de la subasta"] = function(addon, mock)
        setup()
        mock.items[25] = { sell = 7, class = 4 }
        GoldPilotDB = { houses = { Horde = {} }, prices = { Horde = {
            ["25:3524"] = { last = { t = 99900, min = 1580, p50 = 1700, qty = 107, src = "OBS" } },
            ["25:3600"] = { last = { t = 99900, min = 2500, p50 = 2600, qty = 2, src = "OBS" } } } } }
        addon.Modules:enableAll()
        local frame = tooltip()
        addon.Tooltip:add(frame, { id = 25 })
        assert(find(frame.lines, "0g 17s 0c"), "muestra la variante más barata")
        assert(not find(frame.lines, "no observed"))
        IsShiftKeyDown = function() return true end
        local expanded = tooltip()
        addon.Tooltip:add(expanded, { id = 25 })
        assert(find(expanded.lines, "Last seen") and find(expanded.lines, "0g 15s 80c"))
    end,

    ["tooltip de equipo con enlace de variante usa el precio guardado por id a secas"] = function(addon, mock)
        setup()
        mock.items[25] = { sell = 7, class = 4 }
        GoldPilotDB = { houses = { Horde = {} }, prices = { Horde = {
            [25] = { last = { t = 99900, min = 3749, p50 = 3749, qty = 69, src = "OBS" } } } } }
        addon.Modules:enableAll()
        local frame = tooltip()
        addon.Tooltip:add(frame, { id = 25, hyperlink = "item:25::::::::::::1:777" })
        assert(find(frame.lines, "0g 37s 49c"), "usa el precio del id a secas")
    end,
    ["tooltip usa lineas dobles cuando existen"] = function(addon, mock)
        setup()
        mock.items[25] = { sell = 7, class = 7 }
        GoldPilotDB = { houses = { Horde = {} }, prices = { Horde = { [25] = observation() } } }
        addon.Modules:enableAll()
        IsShiftKeyDown = function() return true end
        local frame = tooltip()
        frame.doubles = {}
        function frame:AddDoubleLine(left, right) self.doubles[#self.doubles + 1] = { left, right } end
        addon.Tooltip:add(frame, { id = 25 })
        assert(frame.doubles[1][1] == "Auction" and frame.doubles[2][1] == "Best option")
        assert(frame.doubles[3][1] == "GoldPilot" and string.find(frame.doubles[3][2], "ago", 1, true))
        assert(frame.doubles[4][1] == "Vendor" and frame.doubles[5][1] == "Last seen")
        assert(#frame.lines == 1 and frame.lines[1] == " ", "solo la línea en blanco que separa el detalle")
    end,
    ["tooltip muestra antiguedad en gris y ausencia de observacion"] = function(addon, mock)
        setup()
        time = function() return 300000 end
        GoldPilotDB = { prices = { Horde = { [25] = { last = { t = 1, min = 5, p50 = 6, qty = 3, src = "OBS" } } } } }
        local old = tooltip()
        addon.Tooltip:add(old, { id = 25 })
        assert(find(old.lines, "|cff8a8a8a0g 0s 6c|r"))
        IsShiftKeyDown = function() return true end
        local expanded = tooltip()
        addon.Tooltip:add(expanded, { id = 25 })
        assert(find(expanded.lines, "old data"))
        IsShiftKeyDown = function() return false end
        GoldPilotDB = nil
        local none = tooltip()
        addon.Tooltip:add(none, { id = 25 })
        assert(#none.lines == 0)
    end,
    ["tooltip no actua en combate"] = function(addon, mock)
        setup()
        mock.combat = true
        local frame = tooltip()
        addon.Tooltip:add(frame, { id = 25 })
        assert(#frame.lines == 0)
    end,
    ["hover encola con prioridad solo durante subasta y sin observación reciente"] = function(addon, mock)
        setup()
        for _, itemID in ipairs({ 25, 35, 36 }) do mock.items[itemID] = { sell = 1, stack = 1, class = 7, bind = 0 } end
        C_AuctionHouse = {
            MakeItemKey = function(id) return { itemID = id } end,
            SendSearchQuery = function() end,
            GetNumItemSearchResults = function() return 0 end,
        }
        GoldPilotDB = { watch = { [35] = true }, prices = { Horde = {
            [25] = { last = { t = 99950, min = 1, p50 = 1, qty = 1 } },
            [36] = { last = { t = 90000, min = 1, p50 = 1, qty = 1 } },
        } } }
        addon.Bags.scan = function() return {} end
        addon.Modules:enableAll()
        mock.fire("AUCTION_HOUSE_SHOW")
        addon.Tooltip:add(tooltip(), { id = 25 })
        addon.Tooltip:add(tooltip(), { id = 36 })
        assert(addon.AuctionHouse:status().current == 35)
        mock.fire("ITEM_SEARCH_RESULTS_UPDATED", 35)
        assert(addon.AuctionHouse:status().current == 36)
        mock.fire("ITEM_SEARCH_RESULTS_UPDATED", 36)
        assert(addon.AuctionHouse:status().current == nil)
        mock.fire("AUCTION_HOUSE_CLOSED")
        addon.Tooltip:add(tooltip(), { id = 36 })
        assert(addon.AuctionHouse:status().current == nil)
    end,
    ["tooltip busca el precio de la variante indicada por data.hyperlink"] = function(addon, mock)
        setup()
        mock.items[25] = { class = 2 }
        GoldPilotDB = { houses = { Horde = {} }, prices = { Horde = {
            ["25:111"] = { last = { t = 99900, min = 80, p50 = 100, qty = 1, src = "OBS" } },
        } } }
        addon.Modules:enableAll()
        local first = tooltip()
        addon.Tooltip:add(first, { id = 25, hyperlink = "item:25::::::::::::1:111" })
        assert(find(first.lines, "Auction: 0g 1s 0c"))
        local other = tooltip()
        addon.Tooltip:add(other, { id = 25, hyperlink = "item:25::::::::::::1:222" })
        -- Una variante no vista (enlaces de recetas con otros bonus) muestra la más barata, atenuada.
        assert(find(other.lines, "|cff8a8a8a0g 1s 0c|r"), "variante sin datos: se atenúa")
        assert(not find(first.lines, "|cff8a8a8a0g 1s 0c|r"), "la variante exacta no se atenúa")
        IsShiftKeyDown = function() return true end
        local expanded = tooltip()
        addon.Tooltip:add(expanded, { id = 25, hyperlink = "item:25::::::::::::1:111" })
        assert(find(expanded.lines, "Last seen: 0g 0s 80c"))
    end,
    ["tooltip ligado muestra vendedor y consejo en una linea compacta y detalle con Mayus"] = function(addon, mock)
        setup()
        ITEM_SOULBOUND = "Soulbound"
        mock.items[25] = { sell = 7, stack = 1, class = 0, bind = 0 }
        GoldPilotDB = { houses = { Horde = {} }, prices = { Horde = {
            [25] = { last = { t = 99900, min = 80, p50 = 100, qty = 1 } },
        } } }
        addon.Modules:enableAll()
        local frame = tooltip()
        addon.Tooltip:add(frame, { id = 25, lines = { { leftText = "Soulbound" } } })
        assert(#frame.lines == 0, "ligado y sin ejemplares: el juego ya pone el precio de vendedor")
        assert(addon.AuctionHouse:status().pending == 0)
        IsShiftKeyDown = function() return true end
        local expanded = tooltip()
        addon.Tooltip:add(expanded, { id = 25, lines = { { leftText = "Soulbound" } } })
        assert(find(expanded.lines, "GoldPilot") and find(expanded.lines, "Vendor: 0g 0s 7c")
            and find(expanded.lines, "Best option") and not find(expanded.lines, "Last seen"))
        IsShiftKeyDown = function() return false end
        mock.items[25] = { class = 0, bind = 0 }
        mock.fire("GET_ITEM_INFO_RECEIVED", 25, true)
        local noVendor = tooltip()
        addon.Tooltip:add(noVendor, { id = 25, lines = { { leftText = "Soulbound" } } })
        assert(#noVendor.lines == 0)
        mock.items = {}
        GoldPilotDB = { houses = { Horde = {} } }
        local unknown = tooltip()
        addon.Tooltip:add(unknown, { id = 2973, lines = { { leftText = "Soulbound" } } })
        assert(#unknown.lines == 0)
        ITEM_SOULBOUND = nil
    end,
    ["tooltip muestra precio de subasta para objeto nunca visto"] = function(addon, mock)
        setup()
        mock.items = {}
        GoldPilotDB = { houses = { Horde = {} }, prices = { Horde = {
            [2973] = { last = { t = 99900, min = 400, p50 = 500, qty = 2 } },
        } } }
        local frame = tooltip()
        addon.Tooltip:add(frame, { id = 2973 })
        assert(find(frame.lines, "Auction: 0g 5s 0c"))
    end,
    ["comando bags imprime el resumen"] = function(addon, mock)
        setup()
        C_Container = {
            GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end,
            GetContainerItemInfo = function() return { itemID = 25, stackCount = 4 } end,
        }
        NUM_BAG_SLOTS = 0
        GoldPilotDB = {
            houses = { Horde = { cut = 0.05 } },
            prices = { Horde = { [25] = { last = { t = 99900, min = 80, p50 = 100, qty = 12, src = "OBS" } } } },
        }
        SlashCmdList.GOLDPILOT("bags")
        assert(#mock.output == 1 and string.find(mock.output[1], "Bags:", 1, true))
        assert(string.find(mock.output[1], "3s 80c", 1, true))
    end,
    ["tooltip con Mayus añade la tendencia diaria"] = function(addon, mock)
        setup()
        GoldPilotDB = { houses = { Horde = {} }, prices = { Horde = { [25] = {
            last = { t = 99900, min = 80, p50 = 112, qty = 12, src = "OBS" }, d = "0:70:100:10" } } } }
        addon.Modules:enableAll()
        IsShiftKeyDown = function() return true end
        local frame = tooltip()
        addon.Tooltip:add(frame, { id = 25 })
        assert(find(frame.lines, "For sale: 12 units") and find(frame.lines, "+12%"))
    end,
    ["tooltip muestra precio de la aplicación sin observación"] = function(addon, mock)
        setup()
        mock.items[25] = { sell = 7, class = 7 }
        addon.Modules:enableAll()
        withMarket({ format = 1, houses = { Horde = { t = 99950, items = { [25] = "90:120:3:1:2:3" } } } }, function()
            for _, vendor in ipairs({ true, false }) do
                mock.items[25] = vendor and { sell = 7, class = 7 } or { class = 7 }
                local frame = tooltip()
                addon.Tooltip:add(frame, { id = 25 })
                assert(find(frame.lines, "Auction: 0g 1s 20c"))
                assert(not find(frame.lines, "Last seen") and not find(frame.lines, "no auction"))
                IsShiftKeyDown = function() return true end
                local expanded = tooltip()
                addon.Tooltip:add(expanded, { id = 25 })
                assert(find(expanded.lines, "Median: 0g 1s 20c") and find(expanded.lines, addon.L.SELL_CONF_EXT))
                assert(not find(expanded.lines, "For sale: no data"))
                IsShiftKeyDown = function() return false end
            end
        end)
    end,
    ["tooltip prefiere aplicación vigente sobre observación antigua y observación reciente sobre aplicación"] = function(addon, mock)
        setup()
        time = function() return 300000 end
        mock.items[25] = { class = 7 }
        addon.Modules:enableAll()
        IsShiftKeyDown = function() return true end
        withMarket({ format = 1, houses = { Horde = { t = 299950, items = { [25] = "90:120:3:1:2:3" } } } }, function()
            GoldPilotDB = { prices = { Horde = { [25] = { last = { t = 1, min = 80, p50 = 100, qty = 1 } } } } }
            local old = tooltip()
            addon.Tooltip:add(old, { id = 25 })
            assert(find(old.lines, "Median: 0g 1s 20c") and find(old.lines, addon.L.SELL_CONF_EXT) and find(old.lines, "Last seen"))
            GoldPilotDB.prices.Horde[25].last = { t = 299990, min = 80, p50 = 200, qty = 1 }
            local recent = tooltip()
            addon.Tooltip:add(recent, { id = 25 })
            assert(find(recent.lines, "Median: 0g 2s 0c") and not find(recent.lines, addon.L.SELL_CONF_EXT))
        end)
    end,
    ["tooltip atenúa precio antiguo de la aplicación y appPrices false conserva ausencia de datos"] = function(addon, mock)
        setup()
        time = function() return 300000 end
        mock.items[25] = { class = 7 }
        addon.Modules:enableAll()
        IsShiftKeyDown = function() return true end
        withMarket({ format = 1, houses = { Horde = { t = 1, items = { [25] = "90:120:3:1:2:3" } } } }, function()
            GoldPilotDB = nil
            local old = tooltip()
            addon.Tooltip:add(old, { id = 25 })
            assert(find(old.lines, "|cff8a8a8a0g 1s 20c|r"))
            assert(find(old.lines, "old data") and find(old.lines, addon.L.SELL_CONF_EXT))
            GoldPilotDB = { settings = { appPrices = false } }
            local disabled = tooltip()
            addon.Tooltip:add(disabled, { id = 25 })
            assert(#disabled.lines == 0)
        end)
    end,
    ["tooltip recomienda sobre la variante más barata cuando falta la variante del enlace"] = function(addon, mock)
        setup()
        mock.items[25] = { sell = 7, class = 4 }
        GoldPilotDB = { houses = { Horde = { cut = 0.05 } }, prices = { Horde = {
            ["25:3524"] = { last = { t = 99900, min = 1580, p50 = 1700, qty = 107, src = "OBS" } },
            ["25:3600"] = { last = { t = 99900, min = 2500, p50 = 2600, qty = 2, src = "OBS" } } } } }
        addon.Modules:enableAll()
        IsShiftKeyDown = function() return true end
        local frame = tooltip()
        addon.Tooltip:add(frame, { id = 25, hyperlink = "item:25::::::::::::1:9999" })
        assert(find(frame.lines, "0g 17s 0c"), "la linea compacta usa la variante encontrada")
        assert(find(frame.lines, "Best option"), "muestra recomendación con la variante encontrada")
        assert(find(frame.lines, "0g 15s 80c"))
    end,
}
