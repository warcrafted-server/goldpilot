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
        assert(ui.widgets.list.data[1].right == addon.Theme.money(2000 * 0.95 - 1600) .. " !",
            "el aviso también sale en Más oro")
        GoldPilotDB, GoldPilotCharDB = originalDB, originalCharDB
    end,
}
