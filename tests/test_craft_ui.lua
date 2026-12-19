local function detailText(panel)
    local values = {}
    for _, label in ipairs(panel.labels or {}) do
        if not label.hidden and label.value then values[#values + 1] = label.value end
    end
    for _, label in pairs(panel.values or {}) do
        if not label.hidden and label.value then values[#values + 1] = label.value end
    end
    return table.concat(values, " ")
end

local function priced(value)
    return { last = { t = 199000, min = value, p50 = value, qty = 20 } }
end

local function boxedLine(panel, needle, red)
    for index, label in ipairs(panel.labels or {}) do
        if not label.hidden and label.value and tostring(label.value):find(needle, 1, true) then
            local box = panel.boxes and panel.boxes[index]
            if box and box.visible and box.color and box.color[1] == red then return true end
        end
    end
    return false
end

local function setup(addon, mock)
    UnitName = function() return "Ana" end
    local house = addon.AuctionHouse.houseKey()
    mock.items[4234] = { name = "Cuero pesado", class = 7, subclass = 6 }
    mock.items[2320] = { name = "Hilo refinado", class = 7, subclass = 5 }
    mock.items[500] = { name = "Capa de montañero", class = 4, subclass = 1, sell = 0 }
    GoldPilotDB = {
        prices = { [house] = { [4234] = priced(300), [500] = priced(2000), [501] = priced(100) } },
        houses = { [house] = { cut = 0.05 } },
        vendorBuy = { [2320] = { p = 50, t = 1, u = true } },
        chars = { Ana = { bags = {}, recipes = { ["165"] = { name = "Peletería", skill = 148, max = 225, t = 1, list = {
            [10] = { n = "Capa de montañero", o = 500, q = 1, d = 1, u = true, t = 200,
                r = { { q = 5, ids = { 4234 } }, { q = 2, ids = { 2320 } } } },
            [11] = { n = "Receta gris", o = 501, q = 1, d = 3, u = true, t = 100,
                r = { { q = 1, ids = { 4234 } } } },
            [12] = { n = "Sin precio", o = 502, q = 1, d = 0, u = true, t = 300,
                r = { { q = 1, ids = { 9999 } } } },
        } } } } },
    }
    GoldPilotCharDB = {}
end

return {
    ["fabricar lista las recetas por ganancia, marca la habilidad y deja sin precio al final"] = function(addon, mock)
        local originalDB, originalCharDB = GoldPilotDB, GoldPilotCharDB
        setup(addon, mock)
        addon.Main:show()
        addon.Main.tabsBar:select("craft")
        local ui = addon.CraftUI
        local rows = ui.widgets.list.data
        assert(#rows == 3 and rows[1].key == 10 and rows[2].key == 11 and rows[3].key == 12)
        assert(rows[1].tag == "^" and rows[1].color[1] == 1 and rows[1].color[2] == 1, "la capa (amarilla) lleva flecha y color amarillo")
        assert(rows[2].tag == nil and rows[3].tag == nil or rows[3].tag == "^", "la gris no lleva marca")
        assert(rows[2].tag == nil)
        assert(rows[1].right == addon.Theme.money(2000 * 0.95 - 1600), "ganancia neta con la comisión descontada")
        assert(rows[3].right == addon.L.CRAFT_NO_PRICE)
        assert(ui.professionButton:GetText():find("Peletería 148/225", 1, true))
        local text = detailText(ui.widgets.detail)
        assert(text:find(addon.Theme.money(1600), 1, true) and text:find(addon.L.CRAFT_SRC_VENDOR, 1, true))
        ui.viewButton.scripts.OnClick(ui.viewButton)
        assert(GoldPilotCharDB.craftView == "skill" and #ui.widgets.list.data == 1 and ui.widgets.list.data[1].key == 10,
            "solo la que sube habilidad: la gris no")
        GoldPilotDB, GoldPilotCharDB = originalDB, originalCharDB
    end,

    ["fabricar sin recetas guardadas explica qué hacer"] = function(addon, mock)
        local originalDB, originalCharDB = GoldPilotDB, GoldPilotCharDB
        setup(addon, mock)
        GoldPilotDB.chars.Ana.recipes = nil
        addon.Main:show()
        addon.Main.tabsBar:select("craft")
        assert(addon.CraftUI.page.emptyText:GetText() == addon.L.CRAFT_EMPTY)
        assert(#addon.CraftUI.widgets.list.data == 0)
        GoldPilotDB, GoldPilotCharDB = originalDB, originalCharDB
    end,

    ["fabricar: sube habilidad muestra coste por punto, puntos restantes y avisos de stock"] = function(addon, mock)
        local originalDB, originalCharDB = GoldPilotDB, GoldPilotCharDB
        setup(addon, mock)
        addon.Main:show()
        addon.Main.tabsBar:select("craft")
        local ui = addon.CraftUI
        local rows = ui.widgets.list.data
        assert(rows[1].right == addon.Theme.money(2000 * 0.95 - 1600), "en Más oro sigue mostrando la ganancia")
        assert(not rows[1].right:find(" !", 1, true), "sin avisos no lleva exclamación")
        ui.viewButton.scripts.OnClick(ui.viewButton)
        rows = ui.widgets.list.data
        assert(#rows == 1 and rows[1].key == 10)
        assert(rows[1].right == string.format(addon.L.CRAFT_PER_POINT, addon.Theme.money(math.floor(300 / 0.75))),
            "en Sube habilidad muestra la ganancia por punto")
        local text = detailText(ui.widgets.detail)
        assert(text:find(addon.L.CRAFT_PER_POINT_LABEL, 1, true), "el detalle nombra el coste por punto")
        assert(text:find(string.format(addon.L.CRAFT_POINTS_LEFT, 52), 1, true), "puntos que quedan hasta gris")
        GoldPilotDB.vendorBuy[2320] = { p = 50, t = 1 }
        ui:refresh()
        local expected = string.format(addon.L.CRAFT_PER_POINT, addon.Theme.money(math.floor(300 / 0.75))) .. " !"
        assert(ui.widgets.list.data[1].right == expected, "el aviso añade ' !' a la cifra")
        assert(detailText(ui.widgets.detail):find(addon.L.CRAFT_LIMITED, 1, true), "aviso de stock limitado en el detalle")
        ui.viewButton.scripts.OnClick(ui.viewButton)
        ui.viewButton.scripts.OnClick(ui.viewButton)
        assert(ui.widgets.list.data[1].right == addon.Theme.money(2000 * 0.95 - 1600) .. " !",
            "el aviso también sale en Más oro")
        GoldPilotDB, GoldPilotCharDB = originalDB, originalCharDB
    end,

    ["fabricar: selector de venta solo vendedor y detalle por secciones"] = function(addon, mock)
        local originalDB, originalCharDB = GoldPilotDB, GoldPilotCharDB
        setup(addon, mock)
        mock.items[500].sell = 400
        addon.Main:show()
        addon.Main.tabsBar:select("craft")
        local ui = addon.CraftUI
        local L = addon.L
        assert(ui.sellButton:GetText() == L.CRAFT_SELL_BEST)
        local text = detailText(ui.widgets.detail)
        assert(text:find(L.CRAFT_SECTION_VENDOR, 1, true) and text:find(L.CRAFT_SECTION_AH, 1, true),
            "reactivos separados por vendedor y subasta")
        assert(not text:find(L.CRAFT_REAGENTS, 1, true), "ya no hay una sola sección Reactivos")
        ui.sellButton.scripts.OnClick(ui.sellButton)
        assert(GoldPilotCharDB.craftSell == "vendor" and ui.sellButton:GetText() == L.CRAFT_SELL_VENDOR)
        local cape
        for _, row in ipairs(ui.widgets.list.data) do if row.key == 10 then cape = row end end
        assert(cape and cape.right == "-" .. addon.Theme.money(1600 - 400), "ganancia con ingreso de vendedor")
        local vendorText = detailText(ui.widgets.detail)
        assert(vendorText:find(L.CRAFT_INCOME_VENDOR, 1, true))
        assert(vendorText:find(L.CRAFT_SECTION_VENDOR, 1, true) and vendorText:find(L.CRAFT_SECTION_AH, 1, true))
        ui.sellButton.scripts.OnClick(ui.sellButton)
        assert(GoldPilotCharDB.craftSell == "best" and ui.sellButton:GetText() == L.CRAFT_SELL_BEST)
        GoldPilotDB, GoldPilotCharDB = originalDB, originalCharDB
    end,

    ["fabricar: + GP Compras suma a la lista sin pisarla y cicla cantidades"] = function(addon, mock)
        local originalDB, originalCharDB = GoldPilotDB, GoldPilotCharDB
        setup(addon, mock)
        addon.Main:show()
        addon.Main.tabsBar:select("craft")
        local ui = addon.CraftUI
        local L = addon.L
        assert(ui.batchButton:GetText() == L.CRAFT_BATCH_1 and ui.shoppingButton:GetText() == L.CRAFT_ADD_SHOPPING)
        local originalShopping = addon.Shopping
        local store = { [4234] = { max = 100, qty = 2, bought = 1 } }
        local calls = {}
        addon.Shopping = {
            get = function(id)
                local entry = store[id]
                return entry and { max = entry.max, qty = entry.qty, bought = entry.bought } or nil
            end,
            set = function(id, max, qty)
                calls[#calls + 1] = { id, max, qty }
                local old = store[id]
                store[id] = { max = max, qty = qty, bought = old and old.bought or 0 }
                return true
            end,
        }
        ui.shoppingButton.scripts.OnClick(ui.shoppingButton)
        assert(#calls == 1 and calls[1][1] == 4234 and calls[1][2] == 360 and calls[1][3] == 7,
            "suma 5 unidades a las 2 que había y conserva el mayor máximo")
        assert(store[4234].bought == 1, "no toca lo ya comprado")
        assert(mock.output[#mock.output]:find(string.format(L.CRAFT_SHOPPING_ADDED, 1), 1, true))
        ui.batchButton.scripts.OnClick(ui.batchButton)
        assert(GoldPilotCharDB.craftBatch == 5 and ui.batchButton:GetText() == L.CRAFT_BATCH_5)
        ui.shoppingButton.scripts.OnClick(ui.shoppingButton)
        assert(#calls == 2 and calls[2][2] == 360 and calls[2][3] == 32, "x5 suma 25 más a las 7")
        ui.batchButton.scripts.OnClick(ui.batchButton)
        assert(GoldPilotCharDB.craftBatch == "gray" and ui.batchButton:GetText() == L.CRAFT_BATCH_GRAY)
        ui.shoppingButton.scripts.OnClick(ui.shoppingButton)
        assert(#calls == 3 and calls[3][2] == 360 and calls[3][3] == 382, "hasta gris suma 350 más a las 32")
        local before = #calls
        GoldPilotDB.chars.Ana.bags = { [4234] = 400 }
        ui:refresh()
        ui.shoppingButton.scripts.OnClick(ui.shoppingButton)
        assert(#calls == before and mock.output[#mock.output]:find(L.CRAFT_SHOPPING_NONE, 1, true),
            "sin faltas no añade nada y lo dice")
        mock.combat = true
        ui.addToShopping(ui)
        assert(#calls == before, "en combate no añade nada")
        mock.combat = false
        addon.Shopping = originalShopping
        GoldPilotDB, GoldPilotCharDB = originalDB, originalCharDB
    end,

    ["fabricar: avisa de producto saturado, deposito en riesgo y reactivo cebo"] = function(addon, mock)
        local originalDB, originalCharDB = GoldPilotDB, GoldPilotCharDB
        setup(addon, mock)
        mock.items[500].sell = 40
        local house = addon.AuctionHouse.houseKey()
        GoldPilotDB.prices[house][4234] = { last = { t = 199000, min = 10, p50 = 100, qty = 20 } }
        GoldPilotDB.prices[house][500] = { last = { t = 199000, min = 170, p50 = 170, qty = 150 } }
        GoldPilotDB.prices[house][501] = { last = { t = 199000, min = 1, p50 = 1, qty = 20 } }
        GoldPilotDB.depositRates = { [1] = { r = 0.3, t = 199000 } }
        addon.Main:show()
        addon.Main.tabsBar:select("craft")
        local ui = addon.CraftUI
        local L = addon.L
        local cape
        for _, row in ipairs(ui.widgets.list.data) do if row.key == 10 then cape = row end end
        assert(cape and cape.right == addon.Theme.money(11) .. " !", "los avisos nuevos añaden ' !' a la cifra")
        local text = detailText(ui.widgets.detail)
        assert(text:find(L.CRAFT_CROWDED, 1, true), "aviso de producto saturado")
        assert(text:find(string.format(L.CRAFT_DEPOSIT_RISK, addon.Theme.money(24)), 1, true), "aviso de depósito en riesgo")
        assert(text:find(L.CRAFT_BAIT, 1, true), "aviso de reactivo con anuncio cebo")
        assert(text:find(L.CRAFT_BAIT_REAGENT, 1, true), "el reactivo cebo se marca en su sección")
        GoldPilotDB, GoldPilotCharDB = originalDB, originalCharDB
    end,

    ["fabricar: sección Lo fabricas tu con subreactivos, fuente y sube habilidad"] = function(addon, mock)
        local originalDB, originalCharDB = GoldPilotDB, GoldPilotCharDB
        setup(addon, mock)
        local house = addon.AuctionHouse.houseKey()
        mock.items[100] = { name = "Barra de cobre", class = 7, subclass = 6 }
        mock.items[200] = { name = "Mineral de cobre", class = 7, subclass = 6 }
        mock.items[502] = { name = "Espada", class = 4, subclass = 1, sell = 0 }
        GoldPilotDB.prices[house][200] = priced(100)
        GoldPilotDB.prices[house][100] = priced(500)
        GoldPilotDB.prices[house][502] = priced(2000)
        GoldPilotDB.chars.Ana.recipes["164"] = { name = "Herrería", skill = 100, max = 225, t = 1, list = {
            [20] = { n = "Barra de cobre", o = 100, q = 1, d = 1, u = true, t = 300,
                r = { { q = 2, ids = { 200 } } } },
        } }
        GoldPilotDB.chars.Ana.recipes["171"] = { name = "Armería", skill = 100, max = 225, t = 1, list = {
            [30] = { n = "Espada", o = 502, q = 1, d = 1, u = true, t = 300,
                r = { { q = 1, ids = { 100 } } } },
        } }
        GoldPilotCharDB.craftProfession = "171"
        addon.Main:show()
        addon.Main.tabsBar:select("craft")
        local ui, L = addon.CraftUI, addon.L
        local rows = ui.widgets.list.data
        assert(#rows == 1 and rows[1].key == 30)
        local text = detailText(ui.widgets.detail)
        assert(text:find(L.CRAFT_SECTION_CRAFT, 1, true), "sección Lo fabricas tu")
        assert(text:find(L.CRAFT_USES_CRAFT, 1, true), "aviso del coste de los materiales")
        assert(text:find("Barra de cobre", 1, true) and text:find("Mineral de cobre", 1, true), "reactivo y subreactivo")
        assert(text:find(L.CRAFT_SRC_AH, 1, true), "de dónde sale el subreactivo")
        assert(text:find(L.CRAFT_SUB_SKILL_UP, 1, true), "marca sube habilidad de la subreceta")
        local originalShopping = addon.Shopping
        local calls = {}
        addon.Shopping = {
            get = function() return nil end,
            set = function(id, max, qty) calls[#calls + 1] = { id, max, qty }; return true end,
        }
        ui.shoppingButton.scripts.OnClick(ui.shoppingButton)
        addon.Shopping = originalShopping
        assert(#calls == 1 and calls[1][1] == 200 and calls[1][2] == 120 and calls[1][3] == 2,
            "+ GP Compras añade los minerales del intermedio")
        GoldPilotDB, GoldPilotCharDB = originalDB, originalCharDB
    end,

    ["fabricar: el selector de vista cicla las tres vistas y el objetivo del plan"] = function(addon, mock)
        local originalDB, originalCharDB = GoldPilotDB, GoldPilotCharDB
        setup(addon, mock)
        addon.Main:show()
        addon.Main.tabsBar:select("craft")
        local ui, L = addon.CraftUI, addon.L
        assert(ui.viewButton:GetText() == L.CRAFT_VIEW_GOLD)
        ui.viewButton.scripts.OnClick(ui.viewButton)
        assert(GoldPilotCharDB.craftView == "skill" and ui.viewButton:GetText() == L.CRAFT_VIEW_SKILL)
        ui.viewButton.scripts.OnClick(ui.viewButton)
        assert(GoldPilotCharDB.craftView == "plan" and ui.viewButton:GetText() == L.CRAFT_VIEW_PLAN)
        assert(ui.batchButton:GetText() == L.CRAFT_TARGET_5)
        ui.batchButton.scripts.OnClick(ui.batchButton)
        assert(GoldPilotCharDB.craftPlanTarget == 10 and ui.batchButton:GetText() == L.CRAFT_TARGET_10)
        ui.batchButton.scripts.OnClick(ui.batchButton)
        assert(GoldPilotCharDB.craftPlanTarget == "max" and ui.batchButton:GetText() == L.CRAFT_TARGET_MAX)
        ui.batchButton.scripts.OnClick(ui.batchButton)
        assert(GoldPilotCharDB.craftPlanTarget == 5 and ui.batchButton:GetText() == L.CRAFT_TARGET_5)
        ui.viewButton.scripts.OnClick(ui.viewButton)
        assert(GoldPilotCharDB.craftView == "gold" and ui.viewButton:GetText() == L.CRAFT_VIEW_GOLD)
        GoldPilotDB, GoldPilotCharDB = originalDB, originalCharDB
    end,

    ["fabricar: el plan pinta pasos, resumen, aviso de instructor y añade sus reactivos"] = function(addon, mock)
        local originalDB, originalCharDB = GoldPilotDB, GoldPilotCharDB
        setup(addon, mock)
        addon.Main:show()
        addon.Main.tabsBar:select("craft")
        local ui, L = addon.CraftUI, addon.L
        ui.viewButton.scripts.OnClick(ui.viewButton)
        ui.viewButton.scripts.OnClick(ui.viewButton)
        local rows = ui.widgets.list.data
        assert(#rows == 1 and rows[1].key == 10 and rows[1].text == "Capa de montañero")
        assert(rows[1].right == string.format(L.CRAFT_PLAN_STEP, 7, 148, 153), "x7 · 148-153")
        local text = detailText(ui.widgets.detail)
        assert(text:find(string.format(L.CRAFT_PLAN_SKILL, 148, 153, 153), 1, true), "habilidad actual, alcanzada y objetivo")
        assert(text:find(string.format(L.CRAFT_PLAN_CRAFTS, 7), 1, true), "fabricaciones totales")
        assert(text:find(L.CRAFT_PLAN_NET, 1, true) and text:find(L.CRAFT_PLAN_APPROX, 1, true), "resumen aproximado")
        assert(text:find(L.CRAFT_PLAN_REAGENTS, 1, true) and text:find("35 × Cuero pesado", 1, true),
            "reactivos del plan con sus unidades")
        assert(not text:find(string.format(L.CRAFT_PLAN_BLOCKED, 153), 1, true), "no avisa si llega al objetivo")
        ui.batchButton.scripts.OnClick(ui.batchButton)
        assert(ui.widgets.list.data[1].right == string.format(L.CRAFT_PLAN_STEP, 14, 148, 158), "+10 llega a 158")
        ui.batchButton.scripts.OnClick(ui.batchButton)
        assert(GoldPilotCharDB.craftPlanTarget == "max")
        rows = ui.widgets.list.data
        assert(#rows == 1 and rows[1].right == string.format(L.CRAFT_PLAN_STEP, 70, 148, 200),
            "máximo sube hasta que la receta se vuelve gris con 200")
        text = detailText(ui.widgets.detail)
        assert(text:find(string.format(L.CRAFT_PLAN_BLOCKED, 200), 1, true), "aviso de instructor si no llega al objetivo")
        local originalShopping = addon.Shopping
        local calls = {}
        addon.Shopping = {
            get = function() return nil end,
            set = function(id, max, qty) calls[#calls + 1] = { id, max, qty }; return true end,
        }
        ui.shoppingButton.scripts.OnClick(ui.shoppingButton)
        addon.Shopping = originalShopping
        assert(#calls == 1 and calls[1][1] == 4234 and calls[1][2] == 360 and calls[1][3] == 350,
            "+ GP Compras añade todos los reactivos del plan")
        GoldPilotDB.chars.Ana.recipes["165"].list[10] = nil
        ui:refresh()
        assert(#ui.widgets.list.data == 0 and ui.page.emptyText:GetText() == L.CRAFT_NO_SKILLUPS,
            "sin pasos muestra el texto vacío")
        GoldPilotDB, GoldPilotCharDB = originalDB, originalCharDB
    end,

    ["fabricar: boton Actualizar precios activo con la subasta abierta y encola unicos"] = function(addon, mock)
        local originalDB, originalCharDB = GoldPilotDB, GoldPilotCharDB
        setup(addon, mock)
        addon.Main:show()
        addon.Main.tabsBar:select("craft")
        local ui, L = addon.CraftUI, addon.L
        local button = ui.refreshPricesButton
        assert(button and button:GetText() == L.CRAFT_REFRESH_PRICES)
        assert(button.width == 164 and button.height == 24)
        assert(button.point[1] == "TOPLEFT" and button.point[3] == "TOPLEFT"
            and button.point[4] == 582 and button.point[5] == -130)
        assert(button.enabled == false, "con la subasta cerrada el boton esta desactivado")
        local originalIsOpen, originalEnqueue = addon.AuctionHouse.isOpen, addon.AuctionHouse.enqueue
        local open = true
        addon.AuctionHouse.isOpen = function() return open end
        ui:refresh()
        assert(button.enabled == true, "con la subasta abierta se activa")
        local calls = {}
        addon.AuctionHouse.enqueue = function(self, itemID, front, force)
            calls[#calls + 1] = { itemID, front, force }
            return true
        end
        local ok, err = pcall(function()
            button.scripts.OnClick(button)
            local ids = {}
            for _, call in ipairs(calls) do
                ids[call[1]] = true
                assert(call[2] == true and call[3] == true, "se encola con prioridad y force")
            end
            assert(#calls == 6 and ids[500] and ids[501] and ids[502] and ids[4234] and ids[2320] and ids[9999],
                "productos y reactivos unicos de la profesion activa")
            assert(mock.output[#mock.output]:find(string.format(L.CRAFT_REFRESH_QUEUED, 6), 1, true))
            local before = #calls
            mock.combat = true
            ui:refreshPrices()
            assert(#calls == before, "en combate no encola")
            mock.combat = false
            open = false
            ui:refresh()
            assert(button.enabled == false, "al cerrar la subasta se desactiva")
            ui:refreshPrices()
            assert(#calls == before, "con la subasta cerrada no encola")
        end)
        mock.combat = false
        addon.AuctionHouse.isOpen, addon.AuctionHouse.enqueue = originalIsOpen, originalEnqueue
        GoldPilotDB, GoldPilotCharDB = originalDB, originalCharDB
        if not ok then error(err) end
    end,

    ["fabricar: el detalle muestra ventas estimadas y ganancia diaria"] = function(addon, mock)
        local originalDB, originalCharDB = GoldPilotDB, GoldPilotCharDB
        setup(addon, mock)
        local house = addon.AuctionHouse.houseKey()
        GoldPilotDB.prices[house][500] = { last = { t = 199000, min = 2000, p50 = 2000, qty = 20 } }
        local originalGet = addon.Market.get
        addon.Market.get = function(key, itemID)
            if key == house and itemID == 500 then
                return { t = 199000, min = 2000, p50 = 2000, qty = 5, rate = 4 }
            end
        end
        local ok, err = pcall(function()
            addon.Main:show()
            addon.Main.tabsBar:select("craft")
            local ui, L = addon.CraftUI, addon.L
            local text = detailText(ui.widgets.detail)
            assert(text:find(L.CRAFT_RATE, 1, true), "fila de ventas estimadas")
            assert(text:find("~4/d", 1, true), "tasa redondeada por dia")
            assert(text:find(L.CRAFT_DAILY_PROFIT, 1, true), "fila de ganancia diaria")
            assert(text:find(addon.Theme.money(1200), 1, true), "ganancia multiplicada por la tasa diaria")
        end)
        addon.Market.get = originalGet
        GoldPilotDB, GoldPilotCharDB = originalDB, originalCharDB
        if not ok then error(err) end
    end,

    ["fabricar: KPIs, iconos de producto y buscador en tiempo real"] = function(addon, mock)
        local originalDB, originalCharDB = GoldPilotDB, GoldPilotCharDB
        local originalCatalog, originalGetIcon = addon.RecipesCatalog, C_Item.GetItemIconByID
        setup(addon, mock)
        addon.RecipesCatalog = { vendorReagents = {}, trainers = {}, recipes = {} }
        C_Item.GetItemIconByID = function(itemID) return "icon:" .. tostring(itemID) end
        mock.items[501] = { name = "Anillo oxidado", class = 4, subclass = 1, sell = 0 }
        addon.Main:show()
        addon.Main.tabsBar:select("craft")
        local ui, L = addon.CraftUI, addon.L
        local metrics = ui.widgets.metrics
        assert(metrics.point[1] == "TOPLEFT" and metrics.point[4] == 16 and metrics.point[5] == -44)
        assert(metrics.contentWidth == 728 and #metrics.items == 4)
        assert(metrics.items[1].value.value == "1" and metrics.items[1].label.value == L.CRAFT_KPI_PROFITABLE)
        assert(metrics.items[2].value.value == addon.Theme.money(300) and metrics.items[2].label.value == L.CRAFT_KPI_BEST)
        assert(metrics.items[3].value.value == "1" and metrics.items[3].label.value == L.CRAFT_KPI_SKILLUPS)
        assert(metrics.items[4].value.value == "0" and metrics.items[4].label.value == L.CRAFT_KPI_MISSING)
        assert(metrics.items[4].value.color[1] == 0.48 and metrics.items[4].value.color[3] == 1,
            "el KPI de recetas por conseguir va en azul cielo")
        local rows = ui.widgets.list.data
        assert(#rows == 3 and rows[1].icon == "icon:500" and rows[2].icon == "icon:501"
            and rows[3].icon == "icon:502", "cada fila lleva el icono de su producto")
        ui.searchBox:SetText("capa")
        ui.searchBox.scripts.OnTextChanged(ui.searchBox)
        assert(#ui.widgets.list.data == 1 and ui.widgets.list.data[1].key == 10,
            "el buscador filtra por nombre de receta")
        ui.searchBox:SetText("anillo")
        ui.searchBox.scripts.OnTextChanged(ui.searchBox)
        assert(#ui.widgets.list.data == 1 and ui.widgets.list.data[1].key == 11,
            "el buscador también filtra por nombre del objeto")
        ui.searchBox:SetText("no existe")
        ui.searchBox.scripts.OnTextChanged(ui.searchBox)
        assert(#ui.widgets.list.data == 0 and ui.page.emptyText:GetText() == L.CRAFT_NO_RESULTS)
        mock.combat = true
        ui.searchBox:SetText("capa")
        ui.searchBox.scripts.OnTextChanged(ui.searchBox)
        assert(ui.search == "no existe" and ui.page.emptyText:GetText() == L.CRAFT_NO_RESULTS,
            "en combate no cambia el filtro")
        mock.combat = false
        ui.searchBox:SetText("")
        ui.searchBox.scripts.OnTextChanged(ui.searchBox)
        assert(#ui.widgets.list.data == 3)
        C_Item.GetItemIconByID = originalGetIcon
        addon.RecipesCatalog = originalCatalog
        GoldPilotDB, GoldPilotCharDB = originalDB, originalCharDB
    end,

    ["fabricar: Por conseguir muestra badges, detalle dorado, break-even y añade el plano AH"] = function(addon, mock)
        local originalDB, originalCharDB = GoldPilotDB, GoldPilotCharDB
        local originalCatalog, originalShopping = addon.RecipesCatalog, addon.Shopping
        setup(addon, mock)
        local house = addon.AuctionHouse.houseKey()
        mock.items[502] = { name = "Espada de prueba", class = 4, subclass = 1, sell = 0 }
        mock.items[503] = { name = "Reliquia rara", class = 4, subclass = 1, sell = 0 }
        GoldPilotDB.prices[house][501] = priced(3000)
        GoldPilotDB.prices[house][502] = priced(2500)
        GoldPilotDB.prices[house][503] = priced(2000)
        GoldPilotDB.prices[house][901] = priced(180)
        addon.RecipesCatalog = {
            vendorReagents = { [10] = { p = 20, u = true } },
            trainers = { ["165"] = {
                { n = "Instructora Z", z = "Zona Z", f = "N", m = 222, x = 55, y = 45, max = 225 },
            } },
            recipes = { ["165"] = {
                [101] = { o = 500, q = 1, req = 148, y = 160, g = 180, gr = 200, src = "V", plan = 900,
                    v = { { n = "Vendedor X", z = "Zona X", f = "N", m = 111, x = 40, y = 50, p = 300 } },
                    r = { { q = 2, ids = { 10 } } } },
                [102] = { o = 501, q = 1, req = 150, y = 160, g = 180, gr = 200, src = "T",
                    r = { { q = 1, ids = { 10 } } } },
                [103] = { o = 502, q = 1, req = 148, y = 160, g = 180, gr = 200, src = "A", plan = 901,
                    r = { { q = 1, ids = { 10 } } } },
                [104] = { o = 503, q = 1, req = 150, y = 160, g = 180, gr = 200, src = "D",
                    r = { { q = 1, ids = { 10 } } } },
            } },
        }
        addon.Main:show()
        addon.Main.tabsBar:select("craft")
        local ui, L = addon.CraftUI, addon.L
        ui.missingButton.scripts.OnClick(ui.missingButton)
        assert(ui.missingMode == true)
        local rows = ui.widgets.list.data
        assert(#rows == 4, "lista las cuatro recetas por conseguir")
        local byKey = {}
        for _, row in ipairs(rows) do byKey[row.key] = row end
        assert(byKey[101].tag == L.CRAFT_TAG_VENDOR and byKey[102].tag == L.CRAFT_TAG_TRAINER
            and byKey[103].tag == L.CRAFT_TAG_AH and byKey[104].tag == L.CRAFT_TAG_DROP,
            "badges diferenciados por forma de conseguirla")
        assert(byKey[101].tagColor ~= byKey[102].tagColor and byKey[102].tagBg ~= byKey[103].tagBg)
        assert(byKey[102].color ~= nil and byKey[102].color[1] == 0.55, "atenuada si aún no se puede aprender")
        assert(ui.widgets.metrics.items[4].value.value == "4", "KPI cuenta las recetas recomendadas")
        ui.widgets.list.onSelect({ key = 101 })
        local text = detailText(ui.widgets.detail)
        assert(text:find("Vendedor X", 1, true) and text:find("Zona X", 1, true)
            and text:find("(40, 50)", 1, true) and text:find(addon.Theme.money(300), 1, true),
            "detalle del vendedor con zona, coordenadas y precio")
        assert(text:find(string.format(L.CRAFT_BREAKEVEN, 1), 1, true), "línea de amortización")
        assert(boxedLine(ui.widgets.detail, "Vendedor X", 0.26), "caja destacada dorada para cómo conseguirla")
        assert(boxedLine(ui.widgets.detail, L.CRAFT_PROFIT, 0.10), "la ganancia positiva va en caja verde")
        assert(ui.waypointButton.hidden == false and ui.shoppingButton:GetText() == L.CRAFT_ADD_SHOPPING)
        ui.widgets.list.onSelect({ key = 102 })
        text = detailText(ui.widgets.detail)
        assert(text:find("Instructora Z", 1, true) and text:find("Zona Z", 1, true)
            and text:find("(55, 45)", 1, true) and text:find("150", 1, true),
            "detalle del instructor con habilidad requerida")
        assert(ui.shoppingButton:GetText() == L.CRAFT_ADD_SHOPPING)
        ui.widgets.list.onSelect({ key = 103 })
        text = detailText(ui.widgets.detail)
        assert(text:find("#901", 1, true) and text:find(addon.Theme.money(180), 1, true),
            "detalle del plano en subasta con su coste")
        assert(ui.shoppingButton:GetText() == L.CRAFT_ADD_PLAN, "el botón cambia a añadir plano")
        local store = { [901] = { max = 100, qty = 2, bought = 1 } }
        local calls = {}
        addon.Shopping = {
            get = function(id)
                local entry = store[id]
                return entry and { max = entry.max, qty = entry.qty, bought = entry.bought } or nil
            end,
            set = function(id, max, qty)
                calls[#calls + 1] = { id, max, qty }
                local old = store[id]
                store[id] = { max = max, qty = qty, bought = old and old.bought or 0 }
                return true
            end,
        }
        ui.shoppingButton.scripts.OnClick(ui.shoppingButton)
        assert(#calls == 1 and calls[1][1] == 901 and calls[1][2] == 216 and calls[1][3] == 3,
            "suma el plano al máximo con margen y cantidad uno sin pisar lo existente")
        assert(store[901].bought == 1)
        assert(mock.output[#mock.output]:find(L.CRAFT_PLAN_ADDED, 1, true))
        ui.widgets.list.onSelect({ key = 104 })
        text = detailText(ui.widgets.detail)
        assert(text:find(L.CRAFT_ACQUIRE_DROP, 1, true) and ui.waypointButton.hidden == true,
            "receta de botín sin waypoint y con texto de botín/misión")
        assert(ui.shoppingButton:GetText() == L.CRAFT_ADD_SHOPPING, "restaura el texto fuera del plano AH")
        addon.Shopping = originalShopping
        addon.RecipesCatalog = originalCatalog
        GoldPilotDB, GoldPilotCharDB = originalDB, originalCharDB
    end,

    ["fabricar: Marcar en TomTom vendedor e instructor, con y sin TomTom"] = function(addon, mock)
        local originalDB, originalCharDB = GoldPilotDB, GoldPilotCharDB
        local originalCatalog = addon.RecipesCatalog
        local originalTomTom = TomTom
        setup(addon, mock)
        addon.RecipesCatalog = {
            vendorReagents = { [10] = { p = 20, u = true } },
            trainers = { ["165"] = {
                { n = "Instructora Z", z = "Zona Z", f = "N", m = 222, x = 55, y = 45, max = 225 },
            } },
            recipes = { ["165"] = {
                [101] = { o = 500, q = 1, req = 148, y = 160, g = 180, gr = 200, src = "V",
                    v = { { n = "Vendedor X", z = "Zona X", f = "N", m = 111, x = 40, y = 50, p = 300 } },
                    r = { { q = 2, ids = { 10 } } } },
                [102] = { o = 500, q = 1, req = 150, y = 160, g = 180, gr = 200, src = "T",
                    r = { { q = 1, ids = { 10 } } } },
            } },
        }
        local ok, err = pcall(function()
            addon.Main:show()
            addon.Main.tabsBar:select("craft")
            local ui, L = addon.CraftUI, addon.L
            ui.missingButton.scripts.OnClick(ui.missingButton)
            local calls = {}
            TomTom = { AddWaypoint = function(self, mapID, x, y, options)
                calls[#calls + 1] = { mapID, x, y, options.title }
            end }
            ui.widgets.list.onSelect({ key = 101 })
            assert(ui.waypointButton.hidden == false and ui.waypointButton:GetText() == L.CRAFT_WAYPOINT)
            ui.waypointButton.scripts.OnClick(ui.waypointButton)
            assert(#calls == 1 and calls[1][1] == 111 and calls[1][2] == 0.4 and calls[1][3] == 0.5
                and calls[1][4] == "Vendedor X")
            assert(mock.output[#mock.output]:find(string.format(L.CRAFT_WAYPOINT_SET, "Vendedor X"), 1, true))
            ui.widgets.list.onSelect({ key = 102 })
            ui.waypointButton.scripts.OnClick(ui.waypointButton)
            assert(#calls == 2 and calls[2][1] == 222 and calls[2][2] == 0.55 and calls[2][3] == 0.45
                and calls[2][4] == "Instructora Z")
            TomTom = nil
            ui.waypointButton.scripts.OnClick(ui.waypointButton)
            assert(mock.output[#mock.output]:find(string.format(L.CRAFT_WAYPOINT_INFO, "Zona Z", "55", "45",
                "Instructora Z"), 1, true), "sin TomTom imprime zona, coordenadas y NPC")
            TomTom = { AddWaypoint = function() calls[#calls + 1] = "combat" end }
            mock.combat = true
            ui.waypointButton.scripts.OnClick(ui.waypointButton)
            assert(#calls == 2, "en combate no llama a TomTom")
            mock.combat = false
        end)
        TomTom = originalTomTom
        addon.RecipesCatalog = originalCatalog
        GoldPilotDB, GoldPilotCharDB = originalDB, originalCharDB
        if not ok then error(err) end
    end,

    ["fabricar: plan óptimo permite incluir recetas por conseguir"] = function(addon, mock)
        local originalDB, originalCharDB = GoldPilotDB, GoldPilotCharDB
        local originalCatalog = addon.RecipesCatalog
        setup(addon, mock)
        local house = addon.AuctionHouse.houseKey()
        mock.items[503] = { name = "Producto nuevo", class = 4, subclass = 1, sell = 0 }
        GoldPilotDB.prices[house][503] = priced(30)
        addon.RecipesCatalog = {
            vendorReagents = { [10] = { p = 20, u = true } },
            trainers = { ["165"] = {
                { n = "Instructora Z", z = "Zona Z", f = "N", m = 222, x = 55, y = 45, max = 225 },
            } },
            recipes = { ["165"] = {
                [201] = { o = 503, q = 1, req = 150, y = 170, g = 200, gr = 230, src = "T",
                    r = { { q = 1, ids = { 10 } } } },
            } },
        }
        GoldPilotCharDB.craftView = "plan"
        GoldPilotCharDB.craftPlanTarget = "max"
        addon.Main:show()
        addon.Main.tabsBar:select("craft")
        local ui, L = addon.CraftUI, addon.L
        assert(ui.includeUnlearnedButton.hidden == false and ui.waypointButton.hidden == true)
        local rows = ui.widgets.list.data
        assert(#rows == 1 and rows[1].key == 10 and rows[1].right == string.format(L.CRAFT_PLAN_STEP, 70, 148, 200),
            "sin recetas por conseguir el plan se queda en 200")
        assert(ui.plan.blocked == true and #ui.plan.usedUnlearned == 0)
        assert(not detailText(ui.widgets.detail):find(L.CRAFT_PLAN_UNLEARNED, 1, true))
        ui.includeUnlearnedButton.scripts.OnClick(ui.includeUnlearnedButton)
        assert(ui.includeUnlearned == true and ui.plan.blocked == false and ui.plan.reached == 225)
        assert(#ui.plan.usedUnlearned == 1 and ui.plan.usedUnlearned[1].id == 201)
        rows = ui.widgets.list.data
        assert(#rows == 2 and rows[1].key == 10 and rows[2].key == 201
            and rows[1].step.from == 148 and rows[1].step.to == 200
            and rows[2].step.from == 200 and rows[2].step.to == 225,
            "con recetas por conseguir completa el plan hasta el máximo")
        assert(ui.widgets.metrics.items[3].value.value == addon.Theme.money(ui.plan.total),
            "KPI del plan muestra el neto: " .. tostring(ui.widgets.metrics.items[3].value.value) .. " vs "
            .. tostring(addon.Theme.money(ui.plan.total)) .. " total=" .. tostring(ui.plan.total))
        local text = detailText(ui.widgets.detail)
        assert(text:find(L.CRAFT_PLAN_UNLEARNED, 1, true) and text:find("Producto nuevo", 1, true),
            "el detalle enumera las recetas por conseguir del plan óptimo")
        ui.includeUnlearnedButton.scripts.OnClick(ui.includeUnlearnedButton)
        assert(ui.includeUnlearned == false and ui.plan.blocked == true and #ui.widgets.list.data == 1)
        ui.missingButton.scripts.OnClick(ui.missingButton)
        assert(ui.missingMode == true and ui.includeUnlearnedButton.hidden == true)
        ui.viewButton.scripts.OnClick(ui.viewButton)
        assert(ui.missingMode == false and GoldPilotCharDB.craftView == "gold"
            and ui.viewButton:GetText() == L.CRAFT_VIEW_GOLD, "el selector de vista sale de Por conseguir y cicla")
        addon.RecipesCatalog = originalCatalog
        GoldPilotDB, GoldPilotCharDB = originalDB, originalCharDB
    end,
}
