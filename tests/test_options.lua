return {
    ["los ajustes están en las opciones del juego, cada uno con su texto"] = function(addon, mock)
        addon.Modules:enableAll()
        assert(mock.optionsRegistered)
        for key, setting in pairs(mock.settings) do
            assert(not setting.label:find("^%["), "falta el texto de " .. key)
            assert(setting.default ~= nil and setting.get() ~= nil, key)
            assert(setting.control, key)
        end
        for _, header in ipairs(mock.headers) do assert(not header:find("^%["), header) end
        for label, button in pairs(mock.buttons) do assert(not label:find("^%[") and not button.text:find("^%["), label) end
        assert(mock.settings.minMargin.control == "dropdown" and mock.settings.sniper.control == "checkbox")
        assert(not mock.settings.appPrices, "sin el programa de precios no sale su apartado")
    end,
    ["los importes se eligen de una lista que conserva el valor guardado"] = function(addon, mock)
        addon.Modules:enableAll()
        addon.Settings.set("minMargin", 17)
        local setting, found, last = mock.settings.minMargin, false, -1
        for _, option in ipairs(setting.options()) do
            assert(option.value > last, "en orden") last = option.value
            if option.value == 17 then found = option.label == "17 %" end
        end
        assert(found and setting.get() == 17)
        setting.set(setting, 10)
        assert(addon.Settings.get("minMargin") == 10, "acepta (ajuste, valor)")
        setting.set(20)
        assert(addon.Settings.get("minMargin") == 20, "acepta (valor)")
        for _, option in ipairs(setting.options()) do assert(option.value ~= 17) end
    end,
    ["minimapa y flecha se aplican al cambiarlos"] = function(addon, mock)
        addon.Modules:enableAll()
        mock.settings.minimap.set(false)
        assert(GoldPilotDB.settings.minimap.hidden and addon.Minimap.button.hidden)
        mock.settings.minimap.set(true)
        assert(not GoldPilotDB.settings.minimap.hidden and not addon.Minimap.button.hidden)
        mock.settings.routeWaypoint.set(false)
        assert(GoldPilotDB.settings.routeWaypoint == false and addon.RouteFollow.enabled == false)
        mock.settings.routeWaypoint.set(true)
        assert(addon.RouteFollow.enabled == true)
    end,
    ["con Uniframe el icono del minimapa es la misma opción"] = function(addon, mock)
        local shown, asked = true, nil
        _G.Uniframe = { MinimapButton = function(button, show)
            asked = button
            if show ~= nil then shown = show end
            return shown
        end }
        addon.Modules:enableAll()
        mock.settings.minimap.set(false)
        local own, value = GoldPilotDB.settings.minimap.hidden, mock.settings.minimap.get()
        _G.Uniframe.MinimapButton = function() return nil end
        local fallback = mock.settings.minimap.get()
        _G.Uniframe = nil
        assert(asked == addon.Minimap.button and shown == false and value == false)
        assert(not own and fallback == true, "si Uniframe no lo guarda manda la opción propia")
    end,
    ["las opciones no se abren en combate"] = function(addon, mock)
        addon.Modules:enableAll()
        mock.combat = true
        assert(addon.Options.Open() == false and not mock.optionsOpen)
        mock.combat = false
        assert(addon.Options.Open() and mock.optionsOpen)
    end,
}
