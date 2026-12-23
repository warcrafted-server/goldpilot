local _, addon = ...

addon.Main = { tabs = {}, tabOrder = {}, registeredTabs = {} }
local Main = addon.Main

local function inCombat()
    return InCombatLockdown and InCombatLockdown()
end

local function window()
    GoldPilotCharDB = GoldPilotCharDB or {}
    GoldPilotCharDB.window = GoldPilotCharDB.window or {}
    return GoldPilotCharDB.window
end

local function setPoint(frame, saved)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", tonumber(saved.x) or 0, tonumber(saved.y) or 0)
end

-- Paso más cercano al valor guardado (puede venir de /gpilot set con otro importe).
local function nearestStep(steps, value)
    local best = 1
    for index, step in ipairs(steps) do
        if math.abs(step - value) < math.abs(steps[best] - value) then best = index end
    end
    return best
end

-- El valor puede cambiar desde /gpilot set con la pestaña abierta: se reescribe casilla y deslizador.
addon.Events:subscribe("main", "GOLDPILOT_SETTING_CHANGED", function(key)
    local page = Main.pages and Main.pages.settings
    local box = page and page.checkboxes and page.checkboxes[key]
    if box and box.SetChecked then box:SetChecked(addon.Settings.get(key) == true) end
    local row = page and page.rows and page.rows[key]
    if row then
        if row.refresh then row.refresh() end
        if row.slider then
            local current = tonumber(addon.Settings.get(row.definition.key)) or row.definition.default
            row.slider.syncing = true
            row.slider:SetValue(nearestStep(row.definition.steps, current))
            row.slider.syncing = false
        end
    end
end)

-- Importe sin iconos ni colores, editable: «2g50s», «75s», «30c».
local function plainMoney(copper)
    copper = math.floor(tonumber(copper) or 0)
    local gold, silver, rest = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local text = ""
    if gold > 0 then text = text .. gold .. "g" end
    if silver > 0 then text = text .. silver .. "s" end
    if rest > 0 or text == "" then text = text .. rest .. "c" end
    return text
end

local function valueText(definition, value)
    if definition.format == "percent" then return tostring(value) .. " %" end
    return plainMoney(value)
end

local function parseValue(definition, text)
    if definition.format == "percent" then return tonumber((string.gsub(text or "", "[%%%s]", ""))) end
    return addon.parseMoney(text)
end

local function settingsContainer(page)
    local container = CreateFrame("Frame", nil, page)
    container:SetPoint("TOPLEFT", page, "TOPLEFT", 0, 0)
    container:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
    return container
end

local function buildGeneralSettings(page, root, sync)
    page.settingPanels = page.settingPanels or {}
    local function column(left, right, kind)
        local panel = addon.Native.Panel(root, "detail")
        if panel.SetFrameLevel and root.GetFrameLevel then panel:SetFrameLevel(root:GetFrameLevel()) end
        page.settingPanels[#page.settingPanels + 1] = panel
        panel:SetCard("plain")
        panel:SetPoint("TOPLEFT", root, "TOPLEFT", left, -80)
        panel:SetPoint("BOTTOMRIGHT", root, "BOTTOMLEFT", right, 16)
        return panel
    end
    local function fill(panel, sections, x)
        local y = -16
        for _, section in ipairs(sections) do
            local header = addon.Native.Header(panel)
            header:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, y)
            header:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
            header:SetData(addon.L["SETTING_" .. string.upper(section)])
            y = y - addon.Native.HEADER_HEIGHT - 4
            for _, definition in ipairs(addon.Settings.list(section)) do
                local box = addon.Widgets.checkbox(panel, addon.L[definition.label],
                    addon.Settings.get(definition.key) == true, function(checked)
                        if inCombat() then return end
                        addon.Settings.set(definition.key, checked)
                        sync()
                    end)
                box:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
                page.checkboxes[definition.key] = box
                y = y - 32
            end
            if section == "prices" then
                page.marketAge = page.marketAge or panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                page.marketAge:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, y - 4)
                page.marketAge:SetWidth(320); page.marketAge:SetJustifyH("LEFT")
                page.marketSource = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                page.marketSource:SetPoint("TOPLEFT", page.marketAge, "BOTTOMLEFT", 0, -6)
                page.marketSource:SetWidth(320); page.marketSource:SetJustifyH("LEFT")
                page.marketSource:SetText(addon.L.SETTING_APP_PRICES_SOURCE)
                page.marketSource:SetTextColor(0.65, 0.65, 0.65)
                page.marketReload = page.marketReload or addon.Widgets.frame("Button", nil, panel, "UIPanelButtonTemplate")
                page.marketReload:SetSize(160, 24); page.marketReload:SetPoint("TOPLEFT", page.marketSource, "BOTTOMLEFT", 0, -4)
                page.marketReload:SetText(addon.L.MARKET_RELOAD)
                page.marketReload:SetScript("OnClick", function() addon.Market.reload() end)
                y = y - 94
            end
            y = y - 16
        end
    end
    local leftSections, rightSections = {}, {}
    for _, section in ipairs(addon.Settings.sections()) do
        if section ~= "auction" then
            if section == "fields" or section == "prices" then rightSections[#rightSections + 1] = section
            else leftSections[#leftSections + 1] = section end
        end
    end
    fill(column(14, 440, "list"), leftSections, 14)
    fill(column(448, 884, "detail"), rightSections, 14)
end

-- Cada ajuste numérico ocupa una fila: nombre y ayuda arriba, deslizador por pasos y casilla abajo.
local function buildNumberSetting(page, panel, definition, y)
    local row = CreateFrame("Frame", nil, panel)
    row:SetSize(330, 44)
    row:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, y)

    local label = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    label:SetText(addon.L[definition.label])

    local tip = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tip:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -13)
    tip:SetWidth(330)
    if tip.SetWordWrap then tip:SetWordWrap(false) end
    if tip.SetJustifyH then tip:SetJustifyH("LEFT") end
    if tip.SetTextColor then tip:SetTextColor(0.57, 0.57, 0.57) end
    tip:SetText(addon.L[definition.label .. "_TIP"] or "")

    local box
    local function refresh()
        if box and not box:HasFocus() then
            box:SetText(valueText(definition, addon.Settings.get(definition.key)))
        end
    end
    local slider = addon.Widgets.slider(row, definition.steps, function(index)
        if inCombat() then return end
        local step = definition.steps[math.floor(tonumber(index) + 0.5)]
        if not step then return end
        addon.Settings.set(definition.key, step)
        refresh()
    end)
    slider:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -26)
    box = addon.Widgets.editBox(row)
    box:SetPoint("LEFT", slider, "RIGHT", 12, 0)
    box:SetScript("OnEnterPressed", function(self)
        if inCombat() then return end
        local value = parseValue(definition, self:GetText())
        if value then addon.Settings.set(definition.key, value) end
        self:ClearFocus()
        refresh()
        slider.syncing = true
        slider:SetValue(nearestStep(definition.steps,
            tonumber(addon.Settings.get(definition.key)) or definition.default))
        slider.syncing = false
    end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus(); refresh() end)
    box:SetScript("OnEditFocusLost", refresh)

    local current = tonumber(addon.Settings.get(definition.key)) or definition.default
    slider.syncing = true
    slider:SetValue(nearestStep(definition.steps, current))
    slider.syncing = false
    box:SetText(valueText(definition, current))

    page.rows[definition.key] = { definition = definition, slider = slider, box = box, refresh = refresh }
    return y - 48
end

local function buildDurationSetting(page, panel, definition, y)
    local row = CreateFrame("Frame", nil, panel)
    row:SetSize(330, 66)
    row:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, y)

    local label = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    label:SetText(addon.L[definition.label])

    local selector = addon.Widgets.selector(row, 190)
    selector:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -22)

    local rate = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rate:SetPoint("TOPLEFT", selector, "BOTTOMLEFT", 0, -4)
    rate:SetWidth(300)
    rate:SetWordWrap(true)
    if rate.SetJustifyH then rate:SetJustifyH("LEFT") end

    local function refresh()
        local value = tonumber(addon.Settings.get(definition.key)) or definition.default
        value = math.floor(value + 0.5)
        selector:SetText(addon.DepositRates.label(value))
        local measured = addon.DepositRates.rate(value)
        if measured then
            rate:SetText(string.format(addon.L.SETTING_DEPOSIT_RATE, addon.DepositRates.percent(measured)))
        else
            rate:SetText(addon.L.SETTING_DEPOSIT_RATE_NONE)
        end
    end
    selector:SetOptions(
        function()
            local options = {}
            for _, choice in ipairs(definition.choices) do
                options[#options + 1] = { value = choice, label = addon.DepositRates.label(choice) }
            end
            return options
        end,
        function(value)
            local current = tonumber(addon.Settings.get(definition.key)) or definition.default
            return math.floor(current + 0.5) == value
        end,
        function(value)
            if inCombat() then return end
            addon.Settings.set(definition.key, value)
            refresh()
        end)
    refresh()
    page.rows[definition.key] = { definition = definition, selector = selector, rate = rate, refresh = refresh }
    return y - 68
end

local function buildAuctionSettings(page, root, sync)
    page.settingPanels = page.settingPanels or {}
    local function column(left, right, kind)
        local panel = addon.Native.Panel(root, "detail")
        if panel.SetFrameLevel and root.GetFrameLevel then panel:SetFrameLevel(root:GetFrameLevel()) end
        page.settingPanels[#page.settingPanels + 1] = panel
        panel:SetCard("plain")
        panel:SetPoint("TOPLEFT", root, "TOPLEFT", left, -80)
        panel:SetPoint("BOTTOMRIGHT", root, "BOTTOMLEFT", right, 16)
        return panel
    end
    local leftPanel, rightPanel = column(14, 440, "list"), column(448, 884, "detail")
    local leftHeader = addon.Native.Header(leftPanel)
    leftHeader:SetPoint("TOPLEFT", leftPanel, "TOPLEFT", 10, -14)
    leftHeader:SetPoint("RIGHT", leftPanel, "RIGHT", -10, 0)
    leftHeader:SetData(addon.L.SETTING_AUCTION)
    local rightHeader = addon.Native.Header(rightPanel)
    rightHeader:SetPoint("TOPLEFT", rightPanel, "TOPLEFT", 10, -14)
    rightHeader:SetPoint("RIGHT", rightPanel, "RIGHT", -10, 0)
    rightHeader:SetData(addon.L.SETTING_PRICES)
    local leftY, rightY = -44, -44
    for _, definition in ipairs(addon.Settings.list("auction")) do
        if definition.choices then
            rightY = buildDurationSetting(page, rightPanel, definition, rightY)
        elseif definition.type == "number" then
            rightY = buildNumberSetting(page, rightPanel, definition, rightY)
        else
            local box = addon.Widgets.checkbox(leftPanel, addon.L[definition.label],
                addon.Settings.get(definition.key) == true, function(checked)
                    if inCombat() then return end
                    addon.Settings.set(definition.key, checked)
                    sync()
                end)
            box:SetPoint("TOPLEFT", leftPanel, "TOPLEFT", 10, leftY)
            page.checkboxes[definition.key] = box
            leftY = leftY - 32
        end
    end
end

local function buildSettingsPageButtons(page)
    page.pageButtons = {}
    local buttons = {
        { name = "general", label = addon.L.SETTING_GENERAL },
        { name = "auction", label = addon.L.SETTING_AUCTION },
    }
    local offset = 76 -- a la derecha del logo de la ventana
    for _, entry in ipairs(buttons) do
        local button = addon.Native.Button(page, entry.label, 96, function() page.selectPage(entry.name) end)
        button.caption = entry.label
        button:SetPoint("TOPLEFT", page, "TOPLEFT", offset, -44)
        page.pageButtons[entry.name] = button
        offset = offset + 100
    end
end

local function paintSettingsPageButtons(page, name)
    if not page or not page.pageButtons then return end
    for pageName, button in pairs(page.pageButtons) do
        local active = pageName == name
        if active then
            if button.LockHighlight then button:LockHighlight() end
        elseif button.UnlockHighlight then
            button:UnlockHighlight()
        end
        button.active = active
    end
end

local function buildWindow()
    if Main.frame then return Main.frame end
    local frame = addon.Widgets.window("GoldPilotMainFrame", addon.L.WINDOW_TITLE, 900, 620)
    Main.frame = frame
    local saved = window()
    setPoint(frame, saved)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        local centerX, centerY = UIParent:GetCenter()
        if x and y and centerX and centerY then saved.x, saved.y = x - centerX, y - centerY end
    end)
    if type(UISpecialFrames) ~= "table" then UISpecialFrames = {} end
    local registered
    for _, name in ipairs(UISpecialFrames) do if name == "GoldPilotMainFrame" then registered = true end end
    if not registered then UISpecialFrames[#UISpecialFrames + 1] = "GoldPilotMainFrame" end

    local pages = {}
    local function showTab(name)
        if inCombat() then return end
        Main.activeTab = name
        for tabName, page in pairs(pages) do
            if tabName == name then page:Show() else page:Hide() end
        end
        local builder = Main.tabs[name]
        if builder then builder(pages[name], frame) end
    end
    Main.tabsBar = addon.Widgets.tabs(frame, showTab)
    Main.pages = pages
    -- Quien abre una página desde fuera (órdenes, botón Ajustes de la subasta) marca también su pestaña.
    Main.selectTab = function(name) Main.tabsBar:select(name) end

    local function addPage(name, label, builder)
        local page = CreateFrame("Frame", nil, frame)
        page:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -24)
        page:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
        page:Hide()
        pages[name] = page
        Main.tabs[name] = builder
        Main.tabsBar:add(name, label)
        Main.tabOrder[#Main.tabOrder + 1] = name
    end

    addPage("now", addon.L.TAB_NOW or "now", Main.tabs.now or function() end)
    addPage("inventory", addon.L.TAB_INVENTORY, Main.tabs.inventory or function(page)
        local label = page.placeholder
        if not label then
            label = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            label:SetPoint("CENTER", page, "CENTER", 0, 0)
            page.placeholder = label
        end
        label:SetText(addon.L.COMING_SOON)
    end)
    for _, tab in ipairs(Main.registeredTabs) do
        if tab.name == "trading" then addPage(tab.name, tab.label or tab.name, tab.builder) end
    end
    addPage("zones", addon.L.TAB_ZONES or "zones", Main.tabs.zones or function() end)
    for _, tab in ipairs(Main.registeredTabs) do
        if tab.name == "profit" then addPage(tab.name, tab.label or tab.name, tab.builder) end
    end
    for _, tab in ipairs(Main.registeredTabs) do
        if tab.name == "craft" then addPage(tab.name, tab.label or tab.name, tab.builder) end
    end
    addPage("settings", addon.L.TAB_SETTINGS, function(page)
        local function sync()
            for key, box in pairs(page.checkboxes or {}) do
                box:SetChecked(addon.Settings.get(key) == true)
            end
            for _, row in pairs(page.rows or {}) do
                local current = tonumber(addon.Settings.get(row.definition.key)) or row.definition.default
                if row.refresh then row.refresh() end
                if row.slider then
                    row.slider.syncing = true
                    row.slider:SetValue(nearestStep(row.definition.steps, current))
                    row.slider.syncing = false
                end
            end
            if page.marketAge then
                local houseKey = addon.AuctionHouse.houseKey()
                local house = addon.Market.house(houseKey)
                local enabled = addon.Settings.get("appPrices") ~= false
                if not enabled then page.marketAge:SetText(addon.L.MARKET_PRICES_LABEL .. ": " .. addon.L.SETTING_APP_PRICES_DISABLED)
                elseif house then page.marketAge:SetText(addon.L.MARKET_PRICES_LABEL .. ": " .. addon.Theme.age(math.max(0, time() - house.t)))
                else
                    local expired = false
                    local ok, data = pcall(function() return _G.GoldPilotMarket end)
                    if ok and type(data) == "table" then
                        local valid, houseData = pcall(function() return data.houses[houseKey] end)
                        if valid and type(houseData) == "table" then
                            local readTime, timestamp = pcall(function() return tonumber(houseData.t) end)
                            local timeOk, now = addon.Compat.call("time")
                            expired = readTime and timestamp and timeOk and tonumber(now) and tonumber(now) - timestamp > addon.Market.maxAge
                        end
                    end
                    page.marketAge:SetText(addon.L.MARKET_PRICES_LABEL .. ": " .. (expired and addon.L.MARKET_EXPIRED or addon.L.SETTING_APP_PRICES_NONE))
                end
                if house and enabled then page.marketReload:Show() else page.marketReload:Hide() end
            end
        end
        if not page.built then
            page.built = true
            page.checkboxes = {}
            page.rows = {}
            page.containers = {
                general = settingsContainer(page),
                auction = settingsContainer(page),
            }
            buildGeneralSettings(page, page.containers.general, sync)
            buildAuctionSettings(page, page.containers.auction, sync)
            buildSettingsPageButtons(page)
            page.selectPage = function(name)
                if inCombat() then return false end
                if name ~= "auction" then name = "general" end
                GoldPilotCharDB = GoldPilotCharDB or {}
                GoldPilotCharDB.settingsPage = name
                page.currentPage = name
                for pageName, container in pairs(page.containers) do
                    if pageName == name then container:Show() else container:Hide() end
                end
                paintSettingsPageButtons(page, name)
                sync()
                return true
            end
        end
        page.selectPage(GoldPilotCharDB and GoldPilotCharDB.settingsPage)
    end)
    for _, tab in ipairs(Main.registeredTabs) do
        if tab.name ~= "inventory" and tab.name ~= "now" and
            tab.name ~= "trading" and tab.name ~= "zones" and tab.name ~= "profit" and tab.name ~= "craft" then
            addPage(tab.name, tab.label or tab.name, tab.builder)
        end
    end

    Main.widgets = {
        list = addon.Widgets.list(frame),
        detail = addon.Widgets.detail(frame),
        metrics = addon.Widgets.metrics(frame, {}),
    }
    Main.widgets.list:Hide()
    Main.widgets.detail:Hide()
    Main.widgets.metrics:Hide()
    Main.tabsBar:select("now")
    frame:Hide()
    return frame
end

function Main:registerTab(name, builder, label)
    if type(name) ~= "string" or type(builder) ~= "function" then return false end
    self.tabs[name] = builder
    local found = false
    for _, tab in ipairs(self.registeredTabs) do
        if tab.name == name then
            tab.builder = builder
            if label ~= nil then tab.label = label end
            found = true
        end
    end
    if not found then self.registeredTabs[#self.registeredTabs + 1] = { name = name, builder = builder, label = label } end
    if self.frame and not self.pages[name] then
        local page = CreateFrame("Frame", nil, self.frame)
        page:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 0, -24)
        page:SetPoint("BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", 0, 0)
        page:Hide()
        self.pages[name] = page
        self.tabsBar:add(name, label or name)
        self.tabOrder[#self.tabOrder + 1] = name
    end
    return true
end

function Main:show()
    if inCombat() then addon.Log:info(addon.L.COMBAT_BLOCKED); return false end
    local frame = buildWindow()
    frame:Show()
    if self.tabsBar then self.tabsBar:select(self.activeTab or "now") end
    return true
end

function Main:hide()
    if self.frame then self.frame:Hide() end
end

function Main:toggle()
    if self.frame and self.frame.IsShown and self.frame:IsShown() then
        self.frame:Hide()
        return true
    end
    if inCombat() then addon.Log:info(addon.L.COMBAT_BLOCKED); return false end
    return self:show()
end
