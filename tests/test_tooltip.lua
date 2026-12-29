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
        assert(#frame.lines == 3 and frame.lines[2] == " ", "las cantidades, aparte")
        assert(string.find(frame.lines[1], "Auction: 0g 1s 0c", 1, true), "la subasta va primero, junto al precio de venta del juego")
        assert(frame.lines[3] == "You have: 5 (bank 2)")
        assert(not find(frame.lines, "Vendor") and not find(frame.lines, "Best option"), "el precio de venta ya lo pone el juego")
        assert(not find(frame.lines, "GoldPilot") and not find(frame.lines, "Last seen"))
        local expanded = tooltip()
        IsShiftKeyDown = function() return true end
        addon.Tooltip:add(expanded, { id = 25 })
        assert(string.find(expanded.lines[1], "Auction: 0g 1s 0c", 1, true))
        assert(string.find(expanded.lines[2], "Last seen: 0g 0s 80c", 1, true))
        assert(expanded.lines[4] == "You have: 5 (bank 2)")
        assert(expanded.lines[5] == "Player: Bags 3 · Bank 2")
        assert(not find(expanded.lines, "GoldPilot") and not find(expanded.lines, "For sale"))
    end,
    ["tooltip compacto solo personaje actual sin banco ni cuenta"] = function(addon, mock)
        setup()
        mock.items[25] = { sell = 7, class = 7 }
        GoldPilotDB = { houses = { Horde = {} }, prices = { Horde = { [25] = observation() } },
            chars = { Player = { bags = { [25] = 3 } } } }
        addon.Modules:enableAll()
        local frame = tooltip()
        addon.Tooltip:add(frame, { id = 25 })
        assert(#frame.lines == 3 and frame.lines[3] == "You have: 3")
        assert(not find(frame.lines, "bank") and not find(frame.lines, "Account"))
    end,
    ["tooltip con PocketBank no repite las cantidades"] = function(addon, mock)
        setup()
        mock.items[25] = { sell = 7, class = 7 }
        GoldPilotDB = { houses = { Horde = {} }, prices = { Horde = { [25] = observation() } },
            chars = { Player = { bags = { [25] = 3 } } } }
        addon.Modules:enableAll()
        PocketBankDB = { settings = {} }
        local frame = tooltip()
        addon.Tooltip:add(frame, { id = 25 })
        assert(#frame.lines == 1 and not find(frame.lines, "You have"))
        PocketBankDB.settings.tooltip = false
        local off = tooltip()
        addon.Tooltip:add(off, { id = 25 })
        assert(find(off.lines, "You have: 3"), "con el recuadro de PocketBank apagado, las enseña GoldPilot")
        PocketBankDB = nil
    end,
    ["tooltip compacto con banco"] = function(addon, mock)
        setup()
        mock.items[25] = { sell = 7, class = 7 }
        GoldPilotDB = { houses = { Horde = {} }, prices = { Horde = { [25] = observation() } },
            chars = { Player = { bags = { [25] = 3 }, bank = { [25] = 2 } } } }
        addon.Modules:enableAll()
        local frame = tooltip()
        addon.Tooltip:add(frame, { id = 25 })
        assert(#frame.lines == 3 and frame.lines[3] == "You have: 5 (bank 2)")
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
        assert(#frame.lines == 4 and frame.lines[3] == "You have: 2 (bank 1)" and frame.lines[4] == "Account: 7")
        local expanded = tooltip()
        IsShiftKeyDown = function() return true end
        addon.Tooltip:add(expanded, { id = 25 })
        assert(expanded.lines[4] == "You have: 2 (bank 1)" and expanded.lines[5] == "Account: 7")
        assert(expanded.lines[6] == "Alt: Bags 2 · Bank 3")
        assert(expanded.lines[7] == "Player: Bags 1 · Bank 1")
        assert(find(expanded.lines, "Auction: 0g 1s 0c"))
        assert(not find(expanded.lines, "GoldPilot"), "sin cabecera")
    end,
    ["tooltip enseña precios por unidad y con Mayus el total de la pila bajo el ratón"] = function(addon, mock)
        setup()
        mock.items[25] = { sell = 7, class = 7 }
        GoldPilotDB = { houses = { Horde = {} }, prices = { Horde = { [25] = observation() } } }
        addon.Modules:enableAll()
        C_Container = { GetContainerItemInfo = function(bag, slot)
            if bag == 1 and slot == 3 then return { itemID = 25, stackCount = 20 } end
        end }
        local function withOwner(bag, slot)
            local frame = tooltip()
            local parent = { GetID = function() return bag end }
            local owner = { GetID = function() return slot end, GetParent = function() return parent end }
            function frame:GetOwner() return owner end
            return frame
        end
        local stack = withOwner(1, 3)
        addon.Tooltip:add(stack, { id = 25 })
        assert(find(stack.lines, "Auction: 0g 1s 0c") and not find(stack.lines, "×"), "por unidad, sin total")
        IsShiftKeyDown = function() return true end
        local full = withOwner(1, 3)
        addon.Tooltip:add(full, { id = 25 })
        assert(find(full.lines, "Auction: 0g 1s 0c") and find(full.lines, "Auction ×20: 0g 20s 0c"))
        assert(find(full.lines, "Vendor ×20: 0g 1s 40c"), "7 cobres por 20 unidades")
        IsShiftKeyDown = function() return false end
        local single = withOwner(1, 4)
        addon.Tooltip:add(single, { id = 25 })
        assert(find(single.lines, "Auction: 0g 1s 0c") and not find(single.lines, "×"))
        C_Container = nil
    end,
    ["tooltip pasa el precio de venta del juego de la pila a precio por unidad"] = function(addon, mock)
        setup()
        mock.items[25] = { sell = 7, class = 7 }
        GoldPilotDB = { houses = { Horde = {} }, prices = { Horde = { [25] = observation() } } }
        addon.Modules:enableAll()
        SELL_PRICE = "Sell Price"
        C_Container = { GetContainerItemInfo = function() return { itemID = 25, stackCount = 20 } end }
        local frame = tooltip()
        local owner = { GetID = function() return 1 end, GetParent = function() return { GetID = function() return 0 end } end }
        function frame:GetOwner() return owner end
        function frame:GetName() return "StackTip" end
        function frame:NumLines() return 1 end
        local leftText = "Sell Price: 1g 40s 0c"
        StackTipTextLeft1 = { GetText = function() return leftText end, SetText = function(_, text) leftText = text end,
            GetStringWidth = function() return #leftText * 5 end }
        local right = { SetText = function(self, text) self.text = text end, SetTextColor = function() end, Show = function() end,
            GetStringWidth = function(self) return #(self.text or "") * 5 end }
        StackTipTextRight1 = right
        frame.shown = 0
        function frame:Show() self.shown = self.shown + 1 end
        addon.Tooltip:add(frame, { id = 25 })
        assert(leftText:match("^Sell Price: *$") and string.find(right.text, "0g 0s 7c", 1, true), "7 cobres por unidad, no el total de la pila")
        assert(frame.shown >= 1, "se vuelve a medir el cuadro para que el precio no pise el texto")
        assert(#leftText > #"Sell Price:" + 8 and leftText:sub(1, 11) == "Sell Price:" and leftText:match("^Sell Price: *$"), "el texto de la izquierda reserva ancho para el precio")
        StackTipTextLeft1, StackTipTextRight1, C_Container, SELL_PRICE = nil, nil, nil, nil
    end,
    ["tooltip colorea el nombre de cada personaje con el color de su clase"] = function(addon, mock)
        setup()
        mock.items[25] = { sell = 7, class = 7 }
        RAID_CLASS_COLORS = { PALADIN = { r = 0.96, g = 0.55, b = 0.73 }, PRIEST = { r = 1, g = 1, b = 1 } }
        GoldPilotDB = { houses = { Horde = {} }, prices = { Horde = { [25] = observation() } },
            chars = {
                Player = { class = "PALADIN", bags = { [25] = 1 } },
                Alt = { class = "PRIEST", bags = { [25] = 2 } },
                Nuevo = { bags = { [25] = 1 } },
            } }
        addon.Modules:enableAll()
        IsShiftKeyDown = function() return true end
        local frame = tooltip()
        addon.Tooltip:add(frame, { id = 25 })
        assert(find(frame.lines, "|cfff58cbaPlayer|r: Bags 1"), "paladín rosa")
        assert(find(frame.lines, "|cffffffffAlt|r: Bags 2"), "sacerdote blanco")
        assert(find(frame.lines, "Nuevo: Bags 1") and not find(frame.lines, "|r: Bags 1 · Bank 0|cff"), "sin clase conocida, sin color")
        RAID_CLASS_COLORS = nil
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
        assert(#frame.lines == 4 and frame.lines[3] == "You have: 0" and frame.lines[4] == "Account: 4")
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
    ["tooltip pone los precios en la columna derecha y recoloca el precio de venta del juego"] = function(addon, mock)
        setup()
        mock.items[25] = { sell = 7, class = 7 }
        GoldPilotDB = { houses = { Horde = {} }, prices = { Horde = { [25] = observation() } } }
        addon.Modules:enableAll()
        IsShiftKeyDown = function() return true end
        SELL_PRICE = "Sell Price"
        local frame = tooltip()
        frame.doubles = {}
        function frame:AddDoubleLine(left, right) self.doubles[#self.doubles + 1] = { left, right } end
        function frame:GetName() return "FakeTip" end
        function frame:NumLines() return 2 end
        frame.shownMoneyFrames = 1
        local right = { text = "" }
        function right:SetText(text) self.text = text end
        function right:SetTextColor() end
        function right:Show() self.shown = true end
        FakeTipTextLeft1 = { GetText = function() return "Item" end }
        FakeTipTextLeft2 = { GetText = function() return "Sell Price:" end }
        FakeTipTextRight1, FakeTipTextRight2 = { SetText = function() end }, right
        FakeTipMoneyFrame1 = { staticMoney = 50, IsShown = function() return true end, Hide = function(self) self.hidden = true end }
        addon.Tooltip:add(frame, { id = 25 })
        assert(string.find(right.text, "0g 0s 50c", 1, true) and right.shown and FakeTipMoneyFrame1.hidden)
        assert(frame.doubles[1][1] == "Auction:" and string.find(frame.doubles[1][2], "0g 1s 0c   ", 1, true))
        assert(frame.doubles[2][1] == "Last seen:" and #frame.lines == 0)
        -- Sin marco de dinero: el precio viene como texto con las monedas dentro y se parte en dos.
        frame.shownMoneyFrames = 0
        FakeTipMoneyFrame1 = nil
        local leftText = "Sell Price: 50 |TInterface\\\\Coin:0|t"
        FakeTipTextLeft2 = { GetText = function() return leftText end, SetText = function(_, text) leftText = text end }
        right.text, right.shown = "", nil
        addon.Tooltip:add(tooltip(), { id = 25 })
        local inline = tooltip()
        inline.GetName, inline.NumLines, inline.shownMoneyFrames = frame.GetName, frame.NumLines, 0
        addon.Tooltip:add(inline, { id = 25 })
        assert(leftText:match("^Sell Price: *$") and string.find(right.text, "50 |TInterface", 1, true) and right.shown)
        FakeTipTextLeft1, FakeTipTextLeft2, FakeTipTextRight1, FakeTipTextRight2, FakeTipMoneyFrame1 = nil, nil, nil, nil, nil
        SELL_PRICE = nil
    end,
    ["tooltip muestra antiguedad en gris y ausencia de observacion"] = function(addon, mock)
        setup()
        time = function() return 300000 end
        GoldPilotDB = { prices = { Horde = { [25] = { last = { t = 1, min = 5, p50 = 6, qty = 3, src = "OBS" } } } } }
        local old = tooltip()
        addon.Tooltip:add(old, { id = 25 })
        assert(find(old.lines, "|cff8a8a8a0g 0s 6c|r"))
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
    ["tooltip ligado no muestra precios de subasta"] = function(addon, mock)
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
                assert(find(expanded.lines, "Auction: 0g 1s 20c"))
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
            assert(find(old.lines, "Auction: 0g 1s 20c") and find(old.lines, "Last seen"))
            GoldPilotDB.prices.Horde[25].last = { t = 299990, min = 80, p50 = 200, qty = 1 }
            local recent = tooltip()
            addon.Tooltip:add(recent, { id = 25 })
            assert(find(recent.lines, "Auction: 0g 2s 0c"))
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
    end,
}
