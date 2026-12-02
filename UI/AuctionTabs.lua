local _, addon = ...

-- Pestañas propias en la ventana de subasta (GoldPilot, Compras). Cada una tiene su modo de
-- pantalla propio, que no se añade a la tabla global de Blizzard: SetDisplayMode solo oculta
-- los marcos de sus modos, así que los nuestros se muestran y ocultan con un gancho.
local Tabs = { list = {}, panels = {} }
addon.Tabs = Tabs

local function enabled() return addon.Settings.get("sniper") ~= false end

function Tabs.isOurs(mode)
    for _, entry in ipairs(Tabs.list) do if entry.mode == mode then return true end end
    return false
end

-- Alguna de nuestras pestañas está a la vista (la vigilancia y las consultas solo van entonces).
-- Las pasivas (Ganancias) no compran nada: no cuentan.
function Tabs.anyShown()
    for _, entry in ipairs(Tabs.list) do
        if entry.content:IsShown() and not entry.content.passive then return true end
    end
    for _, panel in ipairs(Tabs.panels) do
        if panel:IsShown() then return true end
    end
    return false
end

-- Panel lateral de respaldo (si no se pudo añadir la pestaña): cuenta como vista.
function Tabs.addPanel(content)
    Tabs.panels[#Tabs.panels + 1] = content
end

local function onDisplayMode(frame)
    -- Primero se ocultan todas y después se muestra la elegida: al pasar de una pestaña
    -- nuestra a otra, el OnHide de la vieja (que para la vigilancia) va antes del OnShow
    -- de la nueva (que la arranca).
    local chosen
    for _, entry in ipairs(Tabs.list) do
        if frame.displayMode == entry.mode then chosen = entry else entry.content:Hide() end
    end
    if chosen then
        chosen.content:SetShown(enabled())
        if type(frame.SetTitle) == "function" then frame:SetTitle(chosen.title) end
    end
end

-- Añade una pestaña tras la última. Devuelve la pestaña o nil (y la retira si quedó a medias).
-- mode es una tabla { "<clave del marco en AuctionHouseFrame>" }.
function Tabs.add(auction, globalName, mode, content, label, title)
    if type(auction.Tabs) ~= "table" or type(auction.tabsForDisplayMode) ~= "table"
        or type(auction.SetDisplayMode) ~= "function" or type(PanelTemplates_SetNumTabs) ~= "function" then
        return nil
    end
    local previous = auction.Tabs[#auction.Tabs]
    local created, tab = pcall(CreateFrame, "Button", globalName, auction, "AuctionHouseFrameDisplayModeTabTemplate")
    if not created or not tab then return nil end
    local ok, err = pcall(function()
        -- En Forever la plantilla ya mete la pestaña en auction.Tabs (parentArray): no se duplica.
        local listed = false
        for _, existing in ipairs(auction.Tabs) do if existing == tab then listed = true end end
        if not listed then table.insert(auction.Tabs, tab) end
        tab:SetText(label)
        tab.displayMode = mode
        tab:SetPoint("LEFT", previous, "RIGHT", -15, 0)
        tab:SetID(#auction.Tabs)
        auction.tabsForDisplayMode[mode] = #auction.Tabs
        auction[mode[1]] = content
        PanelTemplates_SetNumTabs(auction, #auction.Tabs)
        if type(PanelTemplates_TabResize) == "function" then pcall(PanelTemplates_TabResize, tab, 20, nil, 70) end
        content:ClearAllPoints()
        content:SetPoint("TOPLEFT", auction, "TOPLEFT", 8, -62)
        content:SetPoint("BOTTOMRIGHT", auction, "BOTTOMRIGHT", -6, 32)
    end)
    if not ok then
        addon.Log:error("pestaña: " .. tostring(err))
        tab:Hide()
        for i = #auction.Tabs, 1, -1 do if auction.Tabs[i] == tab then table.remove(auction.Tabs, i) end end
        auction.tabsForDisplayMode[mode] = nil
        return nil
    end
    Tabs.list[#Tabs.list + 1] = { mode = mode, content = content, title = title, tab = tab }
    if not Tabs.hooked then
        Tabs.hooked = true
        hooksecurefunc(auction, "SetDisplayMode", onDisplayMode)
    end
    return tab
end

-- Muestra u oculta nuestras pestañas según el ajuste «sniper»; si se desactiva estando en
-- una de ellas, se vuelve a la pestaña Comprar.
function Tabs.applyEnabled()
    local auction = _G.AuctionHouseFrame
    for _, entry in ipairs(Tabs.list) do
        entry.tab:SetShown(enabled())
        if auction and auction.displayMode == entry.mode then
            if not enabled() and AuctionHouseFrameDisplayMode then
                if type(auction.SetDisplayMode) == "function" then
                    pcall(auction.SetDisplayMode, auction, AuctionHouseFrameDisplayMode.Buy)
                end
            else
                entry.content:SetShown(enabled())
            end
        else
            entry.content:Hide()
        end
    end
end

-- Lleva la ventana de subasta a una de nuestras pestañas.
function Tabs.select(mode)
    local auction = _G.AuctionHouseFrame
    if auction and auction:IsShown() and mode and Tabs.isOurs(mode) and type(auction.SetDisplayMode) == "function" then
        pcall(auction.SetDisplayMode, auction, mode)
    end
end

return Tabs
