return {
    ["minimap coloca boton segun angulo y aplica valores por defecto"] = function(addon, mock)
        addon.Modules:enableAll()
        local button = addon.Minimap.button
        assert(button and button.width == 31 and button.height == 31)
        assert(math.abs(button.x - math.cos(math.rad(220)) * 75) < 0.01)
        assert(math.abs(button.y - math.sin(math.rad(220)) * 75) < 0.01)
        assert(GoldPilotDB.settings.minimap.angle == 220 and GoldPilotDB.settings.minimap.hidden == false)
    end,
    ["minimap conserva angulo, permite arrastrar y alterna oculto"] = function(addon, mock)
        GoldPilotDB = { settings = { minimap = { angle = 90, hidden = false } } }
        addon.Modules:enableAll()
        local button = addon.Minimap.button
        assert(math.abs(button.x) < 0.01 and button.y == 75)
        -- Cursor dentro del minimapa: el botón sigue en el borde, solo cambia el ángulo.
        GetCursorPosition = function() return 10, 10 end
        Minimap.GetEffectiveScale = function() return 1 end
        button.scripts.OnDragStart(button)
        assert(button.scripts.OnUpdate)
        button.scripts.OnDragStop(button)
        assert(button.scripts.OnUpdate == nil)
        assert(math.abs(GoldPilotDB.settings.minimap.angle - 45) < 0.01)
        assert(math.abs(button.x - math.cos(math.rad(45)) * 75) < 0.01)
        SlashCmdList.GOLDPILOT("minimap")
        assert(GoldPilotDB.settings.minimap.hidden and button.hidden)
        SlashCmdList.GOLDPILOT("minimap")
        assert(not GoldPilotDB.settings.minimap.hidden and not button.hidden)
    end,
    ["el clic derecho del minimapa abre las opciones"] = function(addon, mock)
        addon.Modules:enableAll()
        local button = addon.Minimap.button
        local clicks = button.registeredClicks or {}
        assert(clicks[1] == "LeftButtonUp" and clicks[2] == "RightButtonUp")
        button.scripts.OnClick(button, "RightButton")
        assert(mock.optionsOpen)
    end,
    ["minimap no se crea ni modifica durante combate"] = function(addon, mock)
        mock.combat = true
        addon.Modules:enableAll()
        assert(not addon.Minimap.button)
        SlashCmdList.GOLDPILOT("minimap")
        local settings = GoldPilotDB and GoldPilotDB.settings
        assert(not (settings and settings.minimap))
    end,
}
