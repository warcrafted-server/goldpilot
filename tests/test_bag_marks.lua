local function withGlobals(values, callback)
    local old = {}
    for name, value in pairs(values) do
        old[name] = _G[name]
        _G[name] = value
    end
    local ok, err = pcall(callback)
    for name in pairs(values) do _G[name] = old[name] end
    if not ok then error(err, 0) end
end

local function enableBagMarks(addon)
    for _, module in ipairs(addon.Modules.registered) do
        if module.name == "bag-marks" then
            assert(type(module.onEnable) == "function")
            module.onEnable()
            return true
        end
    end
    error("falta el modulo bag-marks")
end

local function database()
    return {
        chars = { Player = { bags = { [10] = 1, [11] = 1, ["100:222"] = 1, ["100:333"] = 1 } } },
        prices = { Alliance = {
            [10] = { last = { t = 199000, p50 = 1000, min = 900, qty = 5 } },
            ["100:222"] = { last = { t = 199000, p50 = 2000, min = 1800, qty = 5 } },
        } },
    }
end

local function makeButton(bag, slot)
    local button = CreateFrame("Button")
    function button:GetBagID() return bag end
    function button:GetID() return slot end
    return button
end

local function makeBagFrame(name, buttons)
    local frame = CreateFrame("Frame", name)
    frame.buttons = buttons
    frame.EnumerateValidItems = function(self) return ipairs(self.buttons) end
    frame.Update = function(self) self.updated = true end
    return frame
end

local function setupBags(mock, opened, closed)
    mock.items = {
        [10] = { sell = 10, stack = 1, class = 0, bind = 0 },
        [11] = { sell = 500, stack = 1, class = 0, bind = 0 },
        [100] = { sell = 5, stack = 1, class = 4, bind = 0 },
    }
    local slots = {
        [1] = { itemID = 10, hyperlink = "item:10" },
        [2] = { itemID = 11, hyperlink = "item:11" },
        [3] = { itemID = 100, hyperlink = "item:100::::::::::::1:222" },
        [4] = { itemID = 100, hyperlink = "item:100::::::::::::1:333" },
    }
    local b10, b11 = makeButton(0, 1), makeButton(0, 2)
    local gearGood, gearBad = makeButton(0, 3), makeButton(0, 4)
    local frame = makeBagFrame("ContainerFrame1", { b10, b11 })
    local combined = makeBagFrame("ContainerFrameCombinedBags", { gearGood, gearBad })
    return {
        slots = slots, frame = frame, combined = combined,
        b10 = b10, b11 = b11, gearGood = gearGood, gearBad = gearBad,
        globals = {
            C_Container = {
                GetContainerItemInfo = function(bag, slot)
                    if bag ~= 0 then return nil end
                    return slots[slot]
                end,
            },
            OpenAllBags = function() opened.count = opened.count + 1 end,
            CloseAllBags = function() closed.count = closed.count + 1 end,
            UnitFactionGroup = function() return "Alliance", "Alliance" end,
            NUM_CONTAINER_FRAMES = 1,
            ContainerFrame1 = frame,
            ContainerFrameCombinedBags = combined,
        },
    }
end

return {
    ["worth solo incluye filas auction con unidades subastables"] = function(addon)
        local worth = addon.BagMarks.worth({
            { key = "100:222", itemID = 100, action = "auction", qtyAuction = 2 },
            { key = 11, itemID = 11, action = "vendor", qtyAuction = 3 },
            { key = 12, itemID = 12, action = "auction", qtyAuction = 0 },
            { key = 13, itemID = 13, action = "auction" },
            { key = 14, itemID = 14, action = "auction", qtyAuction = 1 },
            { action = "auction", qtyAuction = 1 },
        })
        assert(worth["100:222"] == true and worth[100] == true)
        assert(worth[14] == true)
        assert(worth[11] == nil and worth[12] == nil and worth[13] == nil)
        assert(addon.BagMarks.worth(nil)[14] == nil)
    end,

    ["al abrir la subasta se abren las bolsas, se marcan solo los objetos que conviene subastar y al cerrarla se quitan"] = function(addon, mock)
        mock.combat = false
        local opened, closed = { count = 0 }, { count = 0 }
        local env = setupBags(mock, opened, closed)
        GoldPilotDB = database()
        withGlobals(env.globals, function()
            enableBagMarks(addon)
            mock.fire("AUCTION_HOUSE_SHOW")
            assert(opened.count == 1, "abre las bolsas al abrir la subasta")
            local mark = env.b10.goldPilotMark
            assert(mark and not mark.hidden, "marca el objeto que conviene subastar")
            assert(mark.texture == "Interface\\MoneyFrame\\UI-GoldIcon")
            assert(mark.width == 14 and mark.height == 14)
            assert(mark.point[1] == "TOPRIGHT" and mark.point[3] == "TOPRIGHT")
            assert(env.gearGood.goldPilotMark and not env.gearGood.goldPilotMark.hidden, "marca la variante buena")
            assert(env.b11.goldPilotMark == nil or env.b11.goldPilotMark.hidden, "no marca lo del vendedor")
            assert(env.gearBad.goldPilotMark == nil or env.gearBad.goldPilotMark.hidden, "no marca otra variante")
            mock.flushTimers()
            assert(env.b10.goldPilotMark == mark and not mark.hidden, "reutiliza la textura")
            mock.fire("AUCTION_HOUSE_CLOSED")
            assert(mark.hidden and env.gearGood.goldPilotMark.hidden, "quita las marcas al cerrar")
            assert(closed.count == 0, "al cerrar no cierra las bolsas")
            mock.fire("AUCTION_HOUSE_SHOW")
            assert(opened.count == 2 and env.b10.goldPilotMark == mark and not mark.hidden, "reutiliza la marca al reabrir")
            mock.fire("AUCTION_HOUSE_CLOSED")
        end)
    end,

    ["la moneda muestra un halo oscuro de contraste y lo oculta con ella"] = function(addon, mock)
        mock.combat = false
        local opened, closed = { count = 0 }, { count = 0 }
        local env = setupBags(mock, opened, closed)
        GoldPilotDB = database()
        withGlobals(env.globals, function()
            enableBagMarks(addon)
            mock.fire("AUCTION_HOUSE_SHOW")
            local button = env.b10
            local bg = button.goldPilotMarkBg
            assert(bg and not bg.hidden, "el halo oscuro aparece con la moneda")
            assert(bg.width == 16 and bg.height == 16)
            assert(bg.color[1] == 0.06 and bg.color[2] == 0.04 and bg.color[3] == 0.02 and bg.color[4] == 0.78)
            assert(bg.point[1] == "CENTER" and bg.point[2] == button.goldPilotMark and bg.point[3] == "CENTER")
            assert(button.goldPilotMark.width == 14 and button.goldPilotMark.height == 14)
            assert(button.goldPilotMark.texture == "Interface\\MoneyFrame\\UI-GoldIcon")
            assert(env.b11.goldPilotMarkBg == nil or env.b11.goldPilotMarkBg.hidden)
            mock.fire("AUCTION_HOUSE_CLOSED")
            assert(bg.hidden and button.goldPilotMark.hidden, "el halo se oculta con la moneda")
            mock.fire("AUCTION_HOUSE_SHOW")
            assert(button.goldPilotMarkBg == bg and not bg.hidden, "reutiliza el halo al reabrir")
            mock.fire("AUCTION_HOUSE_CLOSED")
        end)
    end,

    ["al cambiar las bolsas, actualizar su marco o registrar precios vuelve a marcar con una pasada cada 0.3 s"] = function(addon, mock)
        mock.combat = false
        local opened, closed = { count = 0 }, { count = 0 }
        local env = setupBags(mock, opened, closed)
        GoldPilotDB = database()
        withGlobals(env.globals, function()
            enableBagMarks(addon)
            mock.fire("AUCTION_HOUSE_SHOW")
            mock.flushTimers()
            local mark = env.b10.goldPilotMark
            assert(mark and not mark.hidden)
            assert(#mock.timers == 0)
            env.slots[1] = { itemID = 11, hyperlink = "item:11" }
            env.slots[2] = { itemID = 10, hyperlink = "item:10" }
            mock.fire("BAG_UPDATE_DELAYED")
            mock.fire("BAG_UPDATE_DELAYED")
            assert(#mock.timers == 1, "agrupa las pasadas en un solo aviso")
            assert(not mark.hidden and env.b11.goldPilotMark == nil, "la pasada espera su turno")
            mock.flushTimers()
            assert(mark.hidden, "oculta la marca del que ya no conviene")
            assert(env.b11.goldPilotMark and not env.b11.goldPilotMark.hidden, "marca el boton que ahora si conviene")
            GoldPilotDB.prices.Alliance[11] = { last = { t = 199000, p50 = 5000, min = 4500, qty = 5 } }
            addon.Events:send("GOLDPILOT_PRICES_RECORDED")
            mock.flushTimers()
            assert(not mark.hidden and env.b10.goldPilotMark == mark, "marca al registrar precios nuevos")
            GoldPilotDB.prices.Alliance[10] = nil
            env.frame:Update()
            assert(not env.b11.goldPilotMark.hidden, "el gancho del marco espera su turno")
            mock.flushTimers()
            assert(env.b11.goldPilotMark.hidden, "al actualizarse la bolsa vuelve a marcar")
            mock.fire("AUCTION_HOUSE_CLOSED")
        end)
    end,

    ["los ajustes permiten no abrir las bolsas o no marcar"] = function(addon, mock)
        mock.combat = false
        local opened, closed = { count = 0 }, { count = 0 }
        local env = setupBags(mock, opened, closed)
        GoldPilotDB = database()
        withGlobals(env.globals, function()
            addon.Settings.set("openBagsOnAuction", false)
            enableBagMarks(addon)
            mock.fire("AUCTION_HOUSE_SHOW")
            assert(opened.count == 0, "no abre las bolsas con el ajuste desactivado")
            assert(env.b10.goldPilotMark and not env.b10.goldPilotMark.hidden, "con el otro ajuste sigue marcando")
            mock.fire("AUCTION_HOUSE_CLOSED")
            addon.Settings.set("bagMarks", false)
            mock.fire("AUCTION_HOUSE_SHOW")
            assert(opened.count == 0)
            assert(env.b10.goldPilotMark.hidden, "no marca con el ajuste desactivado")
            mock.fire("AUCTION_HOUSE_CLOSED")
            addon.Settings.set("openBagsOnAuction", true)
            mock.fire("AUCTION_HOUSE_SHOW")
            assert(opened.count == 1, "abre las bolsas con el ajuste activo")
            assert(env.b10.goldPilotMark.hidden, "sigue sin marcar")
            mock.flushTimers()
            assert(env.b10.goldPilotMark.hidden)
            addon.Settings.set("bagMarks", true)
            mock.flushTimers()
            assert(not env.b10.goldPilotMark.hidden, "al activar la marca con la subasta abierta vuelve a marcar")
            mock.fire("AUCTION_HOUSE_CLOSED")
        end)
    end,

    ["en combate no abre bolsas, no marca, no programa pasadas ni quita marcas"] = function(addon, mock)
        mock.combat = true
        local opened, closed = { count = 0 }, { count = 0 }
        local env = setupBags(mock, opened, closed)
        GoldPilotDB = database()
        withGlobals(env.globals, function()
            enableBagMarks(addon)
            mock.fire("AUCTION_HOUSE_SHOW")
            mock.fire("BAG_UPDATE_DELAYED")
            addon.Events:send("GOLDPILOT_PRICES_RECORDED")
            mock.flushTimers()
            assert(opened.count == 0, "no abre bolsas en combate")
            assert(env.b10.goldPilotMark == nil and env.gearGood.goldPilotMark == nil, "no marca en combate")
            assert(#mock.timers == 0, "no programa trabajo en combate")
            mock.combat = false
            mock.fire("AUCTION_HOUSE_SHOW")
            mock.flushTimers()
            local mark = env.b10.goldPilotMark
            assert(mark and not mark.hidden)
            mock.combat = true
            mock.fire("AUCTION_HOUSE_CLOSED")
            mock.fire("BAG_UPDATE_DELAYED")
            mock.flushTimers()
            assert(not mark.hidden, "en combate no quita las marcas")
            assert(#mock.timers == 0)
            mock.combat = false
            mock.fire("AUCTION_HOUSE_CLOSED")
        end)
    end,

    ["debug devuelve marcos, botones visitados, worth y estado de las marcas"] = function(addon, mock)
        mock.combat = false
        local opened, closed = { count = 0 }, { count = 0 }
        local env = setupBags(mock, opened, closed)
        GoldPilotDB = database()
        withGlobals(env.globals, function()
            enableBagMarks(addon)
            mock.fire("AUCTION_HOUSE_SHOW")
            local mark = env.b10.goldPilotMark
            assert(mark, "la pasada previa crea la marca")
            mark.IsShown = function(self) return not self.hidden end
            mark.IsVisible = function(self) return not self.hidden end
            mark:Hide()
            local report = addon.BagMarks.debug()
            assert(report.auctionOpen == true)
            assert(report.openBagsOnAuction ~= false and report.bagMarks ~= false)
            assert(report.inCombat == false)
            assert(type(report.filas) == "number" and report.filas >= 3)
            assert(report.worth >= 2)
            local sawKey = false
            for _, example in ipairs(report.worthEjemplos) do
                assert(example.action == "auction")
                if example.clave == "100:222" and example.itemID == 100 and example.qtyAuction == 1 then sawKey = true end
            end
            assert(sawKey, "worthEjemplos incluye las filas que conviene subastar")
            assert(#report.marcos == 2)
            local single, combined = report.marcos[1], report.marcos[2]
            assert(single.nombre == "ContainerFrame1" and single.existe == true)
            assert(combined.nombre == "ContainerFrameCombinedBags" and combined.existe == true)
            for _, frame in ipairs({ single, combined }) do
                assert(frame.isShown == true and frame.isVisible == true)
                assert(frame.enumerateValidItems == true)
                assert(frame.enumerateTipo == "function")
                assert(frame.enumeratePar and frame.enumeratePar[1] == "number" and frame.enumeratePar[2] == "table")
                assert(frame.botonesEnumerate == 2 and frame.botonesNombre == 0)
                assert(frame.botonesVisitados == 2 and #frame.botones == 2)
            end
            local first = single.botones[1]
            assert(first.bag == 0 and first.bagEfectivo == 0 and first.slot == 1 and first.slotEfectivo == 1)
            assert(first.itemID == 10 and first.hyperlink == "item:10")
            assert(first.clave == 10 and first.enWorth == true)
            assert(first.marca == true and first.marcaMostrada == true and first.marcaVisible == true)
            assert(not mark.hidden, "debug repite la pasada de las marcas")
            local second = single.botones[2]
            assert(second.slot == 2 and second.clave == 11 and second.enWorth == false and second.marca == false)
            local good = combined.botones[1]
            assert(good.itemID == 100 and good.hyperlink == "item:100::::::::::::1:222")
            assert(good.clave == "100:222" and good.enWorth == true)
            assert(good.marca == true and good.marcaMostrada == true and good.marcaVisible == true)
            local bad = combined.botones[2]
            assert(bad.clave == "100:333" and bad.enWorth == false and bad.marca == false)
            SlashCmdList.GOLDPILOT("diag bolsas")
            local diag = GoldPilotDB.diag.bolsas
            assert(diag and diag.fecha)
            assert(diag.marcos[2].botones[1].clave == "100:222")
            local warned = false
            for _, line in ipairs(mock.output) do
                if string.find(line, "GoldPilotDB.diag.bolsas", 1, true) then warned = true end
            end
            assert(warned, "avisa de escribir /reload")
            mock.fire("AUCTION_HOUSE_CLOSED")
        end)
    end,

    ["debug guarda el error si la iteracion de EnumerateValidItems falla"] = function(addon, mock)
        mock.combat = false
        local opened, closed = { count = 0 }, { count = 0 }
        local env = setupBags(mock, opened, closed)
        env.combined.EnumerateValidItems = function(self)
            return function() error("falla al iterar las bolsas combinadas") end, self, nil
        end
        GoldPilotDB = database()
        withGlobals(env.globals, function()
            enableBagMarks(addon)
            local report = addon.BagMarks.debug()
            local combined = report.marcos[2]
            assert(combined.nombre == "ContainerFrameCombinedBags")
            assert(combined.errorIteracion and string.find(combined.errorIteracion, "falla al iterar las bolsas combinadas", 1, true))
            assert(combined.botonesEnumerate == 0 and combined.botonesNombre == 0)
            assert(combined.botonesVisitados == 0 and #combined.botones == 0)
            assert(report.marcos[1].botonesVisitados == 2, "sigue con el otro marco")
        end)
    end,
}
