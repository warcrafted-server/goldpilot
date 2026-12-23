local function setup(addon, mock)
    mock.combat = false
    UnitFactionGroup = function() return "Alliance" end
    mock.items = {
        [5530] = { name = "Polvo cegador", sell = 125, stack = 20, class = 0 },
        [2592] = { name = "Paño de lana", sell = 33, stack = 20, class = 0 },
        [2589] = { name = "Paño de lino", sell = 13, stack = 20, class = 0 },
    }
    C_Item = C_Item or {}
    C_Item.GetItemNameByID = function(id) return mock.items[id] and mock.items[id].name end
    local ctrl = false
    IsControlKeyDown = function() return ctrl end
    HandleModifiedItemClick = function() end
    local clicked = "RightButton"
    GetMouseButtonClicked = function() return clicked end
    GoldPilotDB = {}
    addon.Modules:enableAll()
    return { ctrl = function(value) ctrl = value end, button = function(value) clicked = value end }
end

return {
    ["lista negra: buscar por nombre, añadir, quitar y retirar la ganga"] = function(addon, mock)
        setup(addon, mock)
        addon.Scanner.house("Alliance").byItem[5530] = { 100, 20 }
        addon.Scanner.house("Alliance").byItem[2592] = { 20, 10 }
        addon.Deals.evaluate(5530)
        assert(addon.Deals.items[5530] ~= nil, "antes era ganga")
        local found = addon.BlacklistUI.search("polvo")
        assert(#found == 1 and found[1].itemID == 5530)
        assert(#addon.BlacklistUI.search("Paño de l") == 1, "solo lo que GoldPilot conoce")
        assert(#addon.BlacklistUI.search("p") == 0, "al menos dos letras")
        addon.BlacklistUI:open()
        local frame = addon.BlacklistUI.frame
        assert(frame.contentPanel.background and frame.contentPanel.nineSlice,
            "lista negra usa el panel neutro de la casa de subastas")
        frame.search:SetText("polvo")
        frame.search.scripts.OnEnterPressed(frame.search)
        local row = frame.resultRows[1]
        assert(row.selection and row.highlight, "filas con resaltado nativo de la casa de subastas")
        assert(row.itemID == 5530 and not row.hidden)
        row.button.scripts.OnClick(row.button)
        assert(addon.Vendor.unsellable(5530) and addon.Deals.items[5530] == nil, "añadida y ganga retirada")
        assert(frame.listRows[1].itemID == 5530 and not frame.listRows[1].hidden)
        assert(frame.resultRows[1].button.enabled == false, "ya en la lista: no se vuelve a añadir")
        frame.listRows[1].button.scripts.OnClick(frame.listRows[1].button)
        assert(not addon.Vendor.unsellable(5530) and frame.listRows[1].hidden, "quitada")
    end,

    ["lista negra: Ctrl+clic derecho en filas, bolsas y chat solo añade"] = function(addon, mock)
        local keys = setup(addon, mock)
        addon.Scanner.house("Alliance").byItem[5530] = { 100, 20 }
        addon.Deals.evaluate(5530)
        assert(not addon.BlacklistUI.isAddClick("RightButton"), "sin Ctrl no hace nada")
        keys.ctrl(true)
        assert(not addon.BlacklistUI.isAddClick("LeftButton"))
        HandleModifiedItemClick("|cffffffff|Hitem:5530::::|h[Polvo cegador]|h|r")
        assert(addon.Vendor.unsellable(5530), "desde las bolsas o el chat")
        HandleModifiedItemClick("|cffffffff|Hitem:5530::::|h[Polvo cegador]|h|r")
        assert(addon.Vendor.unsellable(5530) and addon.BlacklistUI.frame and not addon.BlacklistUI.frame.hidden,
            "ya estaba: no lo quita, abre la ventana")
        keys.button("LeftButton")
        HandleModifiedItemClick("|cffffffff|Hitem:2592::::|h[Paño de lana]|h|r")
        assert(not addon.Vendor.unsellable(2592), "Ctrl+clic izquierdo es del juego")
        assert(addon.BlacklistUI.addFromClick(2592) == true and addon.Vendor.unsellable(2592))
    end,

    ["lista negra: en combate añade sin abrir y abre la ventana al salir"] = function(addon, mock)
        local keys = setup(addon, mock)
        addon.Scanner.house("Alliance").byItem[5530] = { 100, 20 }
        mock.combat = true
        keys.ctrl(true)
        HandleModifiedItemClick("|cffffffff|Hitem:5530::::|h[Polvo cegador]|h|r")
        assert(addon.Vendor.unsellable(5530), "añade aunque esté en combate")
        assert(addon.BlacklistUI.frame == nil, "en combate no crea la ventana")
        local before = #mock.output
        HandleModifiedItemClick("|cffffffff|Hitem:5530::::|h[Polvo cegador]|h|r")
        assert(addon.BlacklistUI.frame == nil or addon.BlacklistUI.frame.hidden,
            "ya estaba: en combate no muestra la ventana")
        local text = table.concat(mock.output, "\n", before + 1)
        assert(text:find(addon.L.BLACKLIST_COMBAT_LATER, 1, true), "avisa de que se abrirá al salir")
        mock.combat = false
        mock.fire("PLAYER_REGEN_ENABLED")
        assert(addon.BlacklistUI.frame and not addon.BlacklistUI.frame.hidden,
            "al salir de combate abre la ventana")
    end,

    ["lista negra: /gpilot negra abre la ventana"] = function(addon, mock)
        setup(addon, mock)
        SlashCmdList.GOLDPILOT("negra")
        assert(addon.BlacklistUI.frame and not addon.BlacklistUI.frame.hidden)
        assert(_G.GoldPilotBlacklistFrame == addon.BlacklistUI.frame)
    end,
}
