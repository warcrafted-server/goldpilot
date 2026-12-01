return {
    ["la página Subasta muestra los numéricos con deslizador y casilla"] = function(addon, mock)
        mock.combat = false
        addon.Main:show()
        addon.Main.tabsBar:select("settings")
        local page = addon.Main.pages.settings
        assert(page.selectPage("auction"))
        assert(page.currentPage == "auction" and GoldPilotCharDB.settingsPage == "auction")
        local row = page.rows.minMargin
        assert(row and row.slider and row.box)
        assert(row.box:IsShown() and row.box:GetText() == "10 %")
        assert(row.slider.minValue == 1 and row.slider.maxValue == 26)
        -- El deslizador guarda el índice del paso: 10 % es el sexto.
        assert(row.slider.value == 6)
        assert(page.rows.minProfit.box:GetText() == "50c")
        assert(page.rows.maxUntested.box:GetText() == "1g")
        assert(page.checkboxes.sniper and page.checkboxes.sound)
    end,
    ["Enter guarda el valor exacto y mueve el deslizador al paso cercano"] = function(addon, mock)
        mock.combat = false
        addon.Main:show()
        addon.Main.tabsBar:select("settings")
        local page = addon.Main.pages.settings
        page.selectPage("auction")
        local row = page.rows.minMargin
        row.box:SetText("15")
        row.box.scripts.OnEnterPressed(row.box)
        assert(addon.Settings.get("minMargin") == 15)
        assert(row.slider.value == 8)
        assert(row.box:GetText() == "15 %")
        row.box:SetText("abc")
        row.box.scripts.OnEnterPressed(row.box)
        assert(addon.Settings.get("minMargin") == 15 and row.box:GetText() == "15 %")
        row.box:SetText("99")
        row.box.scripts.OnEnterPressed(row.box)
        assert(addon.Settings.get("minMargin") == 50 and row.box:GetText() == "50 %")
        assert(row.slider.value == 26)
    end,
    ["mover el deslizador guarda el paso y la casilla lo sigue"] = function(addon, mock)
        mock.combat = false
        addon.Main:show()
        addon.Main.tabsBar:select("settings")
        local page = addon.Main.pages.settings
        page.selectPage("auction")
        local row = page.rows.minMargin
        row.slider.scripts.OnValueChanged(row.slider, 11)
        assert(addon.Settings.get("minMargin") == 20)
        assert(row.box:GetText() == "20 %")
    end,
    ["un importe en oro se guarda exacto sin tocar los demás ajustes"] = function(addon, mock)
        mock.combat = false
        addon.Main:show()
        addon.Main.tabsBar:select("settings")
        local page = addon.Main.pages.settings
        page.selectPage("auction")
        local profit = page.rows.minProfit
        profit.box:SetText("1g20s")
        profit.box.scripts.OnEnterPressed(profit.box)
        assert(addon.Settings.get("minProfit") == 12000)
        assert(profit.slider.value == 12)
        -- El valor exacto no se reescribe al acercar el deslizador.
        assert(profit.box:GetText() == "1g20s")
        assert(addon.Settings.get("minMargin") == 10)
        assert(page.rows.minMargin.box:GetText() == "10 %")
    end,
    ["Escape restaura el texto guardado y la página queda en cada personaje"] = function(addon, mock)
        mock.combat = false
        addon.Main:show()
        addon.Main.tabsBar:select("settings")
        local page = addon.Main.pages.settings
        page.selectPage("auction")
        local row = page.rows.minMargin
        row.box:SetText("35")
        row.box.scripts.OnEscapePressed(row.box)
        assert(addon.Settings.get("minMargin") == 10 and row.box:GetText() == "10 %")
        assert(page.selectPage("general"))
        assert(GoldPilotCharDB.settingsPage == "general" and page.containers.auction.hidden == true)
        addon.Main.tabsBar:select("now")
        addon.Main.tabsBar:select("settings")
        assert(page.currentPage == "general")
    end,
    ["en combate no se cambia la página ni el valor"] = function(addon, mock)
        mock.combat = false
        addon.Main:show()
        addon.Main.tabsBar:select("settings")
        local page = addon.Main.pages.settings
        page.selectPage("auction")
        local row = page.rows.minMargin
        mock.combat = true
        row.box:SetText("20")
        row.box.scripts.OnEnterPressed(row.box)
        assert(addon.Settings.get("minMargin") == 10)
        row.slider.scripts.OnValueChanged(row.slider, 11)
        assert(addon.Settings.get("minMargin") == 10)
        assert(page.selectPage("general") == false)
        mock.combat = false
    end,
}
