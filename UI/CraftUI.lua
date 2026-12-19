local _, addon = ...

-- Pestaña «Fabricar»: de las recetas que sabes, cuáles dejan oro (comprando los reactivos en la
-- subasta o al vendedor y vendiendo el producto) y cuáles suben habilidad. El oro manda el
-- orden. Los datos salen de Engine/Crafting con lo que GoldPilot guardó al abrir cada profesión.
local CraftUI = {}
addon.CraftUI = CraftUI

local GREEN, RED, GRAY = { 0.35, 0.9, 0.4 }, { 1, 0.3, 0.25 }, { 0.65, 0.65, 0.65 }
local GOLD, MUTED, SOFT = { 1, 0.82, 0.2 }, { 0.55, 0.5, 0.42 }, { 0.78, 0.72, 0.55 }

local function combat()
    return InCombatLockdown and InCombatLockdown()
end

local function visible()
    return addon.Main and addon.Main.frame and addon.Main.frame.IsShown and addon.Main.frame:IsShown()
end

local function currentTime()
    local ok, value = addon.Compat.call("time")
    return ok and tonumber(value) or 0
end

local function characterName()
    local _, name = addon.Compat.call("UnitName", "player")
    return type(name) == "string" and name or "unknown"
end

-- Dinero con signo: las pérdidas salen en rojo con un menos delante.
local function signed(copper)
    if copper < 0 then return "-" .. addon.Theme.money(-copper), RED end
    return addon.Theme.money(copper), copper > 0 and GREEN or GRAY
end

local function itemName(itemID)
    if addon.InventoryUI and addon.InventoryUI.itemName then return addon.InventoryUI.itemName(itemID, itemID) end
    return "#" .. tostring(itemID)
end

local function section(lines, label)
    lines[#lines + 1] = { text = label, color = MUTED, size = 11, gap = 10 }
end

local function addLine(lines, label, right, rightColor)
    lines[#lines + 1] = { text = label, right = right, color = SOFT, rightColor = rightColor }
end

local function sellModeOf(saved)
    return saved == "vendor" and "vendor" or "best"
end

local function batchOf(saved)
    if saved == 5 or saved == "5" or saved == "x5" then return 5 end
    if saved == "gray" or saved == "gris" or saved == "hasta gris" then return "gray" end
    return 1
end

local function batchLabel(batch)
    local L = addon.L
    if batch == "gray" then return L.CRAFT_BATCH_GRAY end
    if batch == 5 then return L.CRAFT_BATCH_5 end
    return L.CRAFT_BATCH_1
end

local function batchCount(batch, item)
    if batch == "gray" then return addon.Crafting.craftsToGray(item) end
    return batch == 5 and 5 or 1
end

-- Colores de la profesión: naranja, amarillo y verde suben habilidad; gris no.
local DIFFICULTY_COLORS = { [0] = { 1, 0.5, 0.25 }, [1] = { 1, 1, 0 }, [2] = { 0.25, 0.75, 0.25 } }

local function ageText(stamp)
    local seconds = math.max(0, currentTime() - (tonumber(stamp) or 0))
    if seconds < 3600 then return string.format(addon.L.CRAFT_AGE_MIN, math.max(1, math.floor(seconds / 60))) end
    if seconds < 86400 then return string.format(addon.L.CRAFT_AGE_HOUR, math.floor(seconds / 3600)) end
    return string.format(addon.L.CRAFT_AGE_DAY, math.floor(seconds / 86400))
end

local function difficultyLabel(value)
    local L = addon.L
    if value == 0 then return L.CRAFT_DIFF_ORANGE end
    if value == 1 then return L.CRAFT_DIFF_YELLOW end
    if value == 2 then return L.CRAFT_DIFF_GREEN end
    if value == 3 then return L.CRAFT_DIFF_GRAY end
    return nil
end

-- Profesiones guardadas del personaje, por nombre.
function CraftUI:professions()
    local built = addon.Crafting.build(GoldPilotDB or {}, addon.AuctionHouse.houseKey(), characterName(), currentTime(),
        { sellMode = sellModeOf(self.sell) })
    local keys = {}
    for key in pairs(built) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return tostring(built[a].name) < tostring(built[b].name) end)
    return built, keys
end

function CraftUI:rows(profession)
    local list = profession.list
    if self.view == "skill" then list = addon.Crafting.skillList(list) end
    local L = addon.L
    local rows = {}
    for _, item in ipairs(list) do
        local text = item.name or ("#" .. tostring(item.id))
        local right, color
        if item.status == "ok" then
            if self.view == "skill" and item.perPoint ~= nil then
                local amount, amountColor = signed(item.perPoint)
                right, color = string.format(L.CRAFT_PER_POINT, amount), amountColor
            else
                right, color = signed(item.profit)
            end
        else
            right, color = L.CRAFT_NO_PRICE, GRAY
        end
        if item.crashed or item.inflated or item.thin or item.short or item.limited
            or item.crowded or item.depositRisk or item.bait then
            right = right .. " !"
        end
        local row = { key = item.id, text = text, right = right, rightColor = color, item = item }
        local tint = item.skillUp and DIFFICULTY_COLORS[tonumber(item.difficulty) or 1]
        if tint then
            -- Como en la profesión: el color de la dificultad (naranja, amarillo, verde) y una flecha.
            row.color = tint
            row.tag, row.tagColor = "^", tint
            row.tagBg = { tint[1] * 0.3, tint[2] * 0.3, tint[3] * 0.3, 0.95 }
            row.accent = { tint[1], tint[2], tint[3], 1 }
        end
        rows[#rows + 1] = row
    end
    return rows
end

function CraftUI:detail(item)
    local L, lines = addon.L, {}
    lines[#lines + 1] = { text = item.name or ("#" .. tostring(item.id)), size = 14, color = GOLD }
    local label = difficultyLabel(tonumber(item.difficulty))
    if item.skillUp then
        lines[#lines + 1] = { text = L.CRAFT_SKILL_UP .. (label and (" · " .. label) or ""), color = GREEN, size = 11 }
    elseif label then
        lines[#lines + 1] = { text = label, color = GRAY, size = 11 }
    end
    if item.status == "ok" then
        local profit, profitColor = signed(item.profit)
        addLine(lines, L.CRAFT_PROFIT, profit, profitColor)
        local owned, ownedColor = signed(item.profitOwned)
        addLine(lines, L.CRAFT_PROFIT_OWNED, owned, ownedColor)
        if item.perPoint ~= nil then
            local perPoint, perPointColor = signed(item.perPoint)
            addLine(lines, L.CRAFT_PER_POINT_LABEL, perPoint, perPointColor)
        end
        if item.pointsLeft then
            lines[#lines + 1] = { text = string.format(L.CRAFT_POINTS_LEFT, item.pointsLeft), color = SOFT, size = 11, gap = 4 }
        end
        addLine(lines, L.CRAFT_COST, addon.Theme.money(item.cost))
        addLine(lines, L.CRAFT_COST_OWNED, addon.Theme.money(item.costOwned))
        if item.usesCraft then
            lines[#lines + 1] = { text = L.CRAFT_USES_CRAFT, color = SOFT, size = 11, gap = 4 }
        end
        addLine(lines, item.via == "vendor" and L.CRAFT_INCOME_VENDOR or L.CRAFT_INCOME_AH, addon.Theme.money(item.income))
        if item.crashed then lines[#lines + 1] = { text = L.CRAFT_CRASHED, color = RED, size = 11, gap = 4 } end
        if item.inflated then
            lines[#lines + 1] = { text = string.format(L.CRAFT_INFLATED, addon.Theme.money(item.latest), addon.Theme.money(item.typical)), color = RED, size = 11, gap = 4 }
        end
        if item.thin then lines[#lines + 1] = { text = L.CRAFT_THIN, color = SOFT, size = 11, gap = 4 } end
        if item.crowded then lines[#lines + 1] = { text = L.CRAFT_CROWDED, color = SOFT, size = 11, gap = 4 } end
        if item.depositRisk then
            lines[#lines + 1] = { text = string.format(L.CRAFT_DEPOSIT_RISK, addon.Theme.money(item.deposit)), color = RED, size = 11, gap = 4 }
        end
        if item.bait then lines[#lines + 1] = { text = L.CRAFT_BAIT, color = SOFT, size = 11, gap = 4 } end
        if item.short then lines[#lines + 1] = { text = L.CRAFT_SHORT, color = RED, size = 11, gap = 4 } end
        if item.variant then lines[#lines + 1] = { text = L.CRAFT_VARIANT, color = SOFT, size = 11, gap = 4 } end
        if item.oldest then
            lines[#lines + 1] = { text = string.format(L.CRAFT_AGE, ageText(item.oldest)), color = MUTED, size = 11, gap = 4 }
        end
    else
        if item.noProduct then lines[#lines + 1] = { text = L.CRAFT_NO_PRODUCT, color = SOFT, size = 11, gap = 4 } end
        for _, itemID in ipairs(item.missing or {}) do
            lines[#lines + 1] = { text = string.format(L.CRAFT_NO_REAGENT, itemName(itemID)), color = SOFT, size = 11 }
        end
    end
    if item.limited then lines[#lines + 1] = { text = L.CRAFT_LIMITED, color = RED, size = 11, gap = 4 } end
    local function sourceLabel(source)
        if source == "vendor" then return L.CRAFT_SRC_VENDOR end
        if source == "craft" then return L.CRAFT_SRC_CRAFT end
        return L.CRAFT_SRC_AH
    end
    local function subReagents(reagent, indent)
        for _, sub in ipairs(reagent.sub and reagent.sub.reagents or {}) do
            local text = string.format("%s%d × %s · %s", indent, sub.quantity, itemName(sub.itemID), sourceLabel(sub.source))
            if sub.source == "craft" and sub.sub and sub.sub.skillUp then
                text = text .. " · " .. L.CRAFT_SUB_SKILL_UP
            end
            addLine(lines, text, addon.Theme.money(sub.unit * sub.quantity))
            if sub.source == "craft" and sub.sub then subReagents(sub, indent .. "  ") end
        end
    end
    local function reagentsOf(source, heading)
        local shown = false
        for _, reagent in ipairs(item.reagents) do
            if reagent.source == source then
                if not shown then section(lines, heading); shown = true end
                local text = string.format("%d × %s", reagent.quantity, itemName(reagent.itemID))
                if reagent.have > 0 then text = text .. string.format(L.CRAFT_HAVE, reagent.have) end
                if reagent.bait then text = text .. " · " .. L.CRAFT_BAIT_REAGENT end
                if reagent.source == "craft" and reagent.sub and reagent.sub.skillUp then
                    text = text .. " · " .. L.CRAFT_SUB_SKILL_UP
                end
                addLine(lines, text, addon.Theme.money(reagent.unit * reagent.quantity) .. " · " .. sourceLabel(reagent.source))
                if reagent.source == "craft" then subReagents(reagent, "    ") end
            end
        end
    end
    reagentsOf("vendor", L.CRAFT_SECTION_VENDOR)
    reagentsOf("ah", L.CRAFT_SECTION_AH)
    reagentsOf("craft", L.CRAFT_SECTION_CRAFT)
    return lines
end

function CraftUI:refresh()
    if combat() or not visible() or not self.page or addon.Main.activeTab ~= "craft" then return false end
    GoldPilotCharDB = GoldPilotCharDB or {}
    self.view = GoldPilotCharDB.craftView == "skill" and "skill" or "gold"
    self.sell = sellModeOf(GoldPilotCharDB.craftSell)
    self.batch = batchOf(GoldPilotCharDB.craftBatch)
    self.viewButton:SetText(self.view == "skill" and addon.L.CRAFT_VIEW_SKILL or addon.L.CRAFT_VIEW_GOLD)
    self.sellButton:SetText(self.sell == "vendor" and addon.L.CRAFT_SELL_VENDOR or addon.L.CRAFT_SELL_BEST)
    self.batchButton:SetText(batchLabel(self.batch))
    local built, keys = self:professions()
    if #keys == 0 then
        self.selectedItem = nil
        self.professionButton:SetText(addon.L.CRAFT_NO_PROFESSION)
        self.page.emptyText:SetText(addon.L.CRAFT_EMPTY)
        self.page.emptyText:Show()
        self.widgets.list:setRows({})
        self.widgets.detail:setLines({ { text = addon.L.CRAFT_EMPTY, color = GRAY } })
        return true
    end
    local key = GoldPilotCharDB.craftProfession
    if not built[key] then key = keys[1]; GoldPilotCharDB.craftProfession = key end
    local profession = built[key]
    self.professionKeys = keys
    self.professionButton:SetText(string.format(addon.L.CRAFT_PROFESSION, tostring(profession.name or key),
        tonumber(profession.skill) or 0, tonumber(profession.max) or 0))
    local rows = self:rows(profession)
    local selected
    for _, row in ipairs(rows) do if row.key == self.selectedID then selected = row end end
    if not selected then selected = rows[1]; self.selectedID = selected and selected.key or nil end
    self.selectedItem = selected and selected.item or nil
    self.widgets.list.selected = self.selectedID
    self.widgets.list:setRows(rows)
    if #rows == 0 then
        self.selectedItem = nil
        self.page.emptyText:SetText(self.view == "skill" and addon.L.CRAFT_NO_SKILLUPS or addon.L.CRAFT_EMPTY)
        self.page.emptyText:Show()
        self.widgets.detail:setLines({ { text = addon.L.CRAFT_PICK, color = GRAY } })
    else
        self.page.emptyText:Hide()
        self.widgets.detail:setLines(self:detail(selected.item))
    end
    return true
end

function CraftUI:addToShopping()
    if combat() then return end
    local item = self.selectedItem
    for _, row in ipairs(self.widgets and self.widgets.list and self.widgets.list.data or {}) do
        if row.key == self.selectedID then item = row.item; break end
    end
    if not item or item.status ~= "ok" then return end
    local Shopping = addon.Shopping
    if not Shopping or not Shopping.set then return end
    local savedBatch = GoldPilotCharDB and GoldPilotCharDB.craftBatch
    local batch = savedBatch ~= nil and batchOf(savedBatch) or (self.batch or 1)
    local needs = addon.Crafting.shoppingNeeds(item, batchCount(batch, item))
    local added = 0
    for _, need in ipairs(needs) do
        local current = Shopping.get and Shopping.get(need.itemID)
        local max, qty = need.max, need.qty
        if type(current) == "table" then
            max = math.max(tonumber(current.max) or 0, max)
            qty = (tonumber(current.qty) or 0) + qty
        end
        if Shopping.set(need.itemID, max, qty) ~= false then added = added + 1 end
    end
    if added > 0 then
        addon.Log:info(string.format(addon.L.CRAFT_SHOPPING_ADDED, added))
    else
        addon.Log:info(addon.L.CRAFT_SHOPPING_NONE)
    end
end

function CraftUI:build(page)
    if self.page == page and page._craftBuilt then return self:refresh() end
    self.page, page._craftBuilt = page, true
    self.widgets = { list = addon.Widgets.list(page, nil, 372), detail = addon.Widgets.detail(page) }
    self.widgets.list:ClearAllPoints()
    self.widgets.list:SetPoint("TOPLEFT", page, "TOPLEFT", 20, -52)
    self.widgets.list:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 20, 20)
    self.widgets.list:SetWidth(372)
    self.widgets.detail:ClearAllPoints()
    self.widgets.detail:SetPoint("TOPLEFT", page, "TOPLEFT", 424, -112)
    self.widgets.detail:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -14, 16)
    self.widgets.detail.contentWidth = 298
    local list = self.widgets.list
    local background = addon.Widgets.panel(page, list.GetFrameLevel and list:GetFrameLevel() - 1)
    background:SetPoint("TOPLEFT", page, "TOPLEFT", 14, -48)
    background:SetPoint("BOTTOMRIGHT", page, "BOTTOMLEFT", 418, 16)
    page.emptyText = background:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    page.emptyText:SetPoint("CENTER", background, "CENTER", 0, 0)
    if page.emptyText.SetWidth then page.emptyText:SetWidth(340) end
    page.emptyText:Hide()
    self.professionButton = addon.Widgets.selector(page, 230)
    self.professionButton:SetPoint("TOPLEFT", page, "TOPLEFT", 16, -16)
    self.professionButton:SetScript("OnClick", function()
        if combat() or not self.professionKeys then return end
        GoldPilotCharDB = GoldPilotCharDB or {}
        local current = 1
        for index, key in ipairs(self.professionKeys) do
            if key == GoldPilotCharDB.craftProfession then current = index end
        end
        GoldPilotCharDB.craftProfession = self.professionKeys[current % #self.professionKeys + 1]
        self.selectedID = nil
        self:refresh()
    end)
    self.viewButton = addon.Widgets.selector(page, 170)
    self.viewButton:SetPoint("TOPLEFT", page, "TOPLEFT", 256, -16)
    self.viewButton:SetScript("OnClick", function()
        if combat() then return end
        GoldPilotCharDB = GoldPilotCharDB or {}
        GoldPilotCharDB.craftView = GoldPilotCharDB.craftView == "skill" and "gold" or "skill"
        self.selectedID = nil
        self:refresh()
    end)
    -- Los controles nuevos no caben en la barra superior con los dos selectores: van encima del detalle.
    self.sellButton = addon.Widgets.selector(page, 190)
    self.sellButton:SetPoint("TOPLEFT", page, "TOPLEFT", 424, -48)
    self.sellButton:SetScript("OnClick", function()
        if combat() then return end
        GoldPilotCharDB = GoldPilotCharDB or {}
        GoldPilotCharDB.craftSell = sellModeOf(GoldPilotCharDB.craftSell) == "vendor" and "best" or "vendor"
        self:refresh()
    end)
    self.batchButton = addon.Widgets.selector(page, 124)
    self.batchButton:SetPoint("TOPLEFT", page, "TOPLEFT", 622, -48)
    self.batchButton:SetScript("OnClick", function()
        if combat() then return end
        GoldPilotCharDB = GoldPilotCharDB or {}
        local current = batchOf(GoldPilotCharDB.craftBatch)
        if current == 1 then GoldPilotCharDB.craftBatch = 5
        elseif current == 5 then GoldPilotCharDB.craftBatch = "gray"
        else GoldPilotCharDB.craftBatch = 1 end
        self:refresh()
    end)
    self.shoppingButton = addon.Widgets.frame("Button", nil, page, "UIPanelButtonTemplate")
    self.shoppingButton:SetSize(150, 24)
    self.shoppingButton:SetPoint("TOPLEFT", page, "TOPLEFT", 424, -78)
    self.shoppingButton:SetText(addon.L.CRAFT_ADD_SHOPPING)
    self.shoppingButton:SetScript("OnClick", function() self:addToShopping() end)
    self.sellSelector, self.batchSelector, self.addShoppingButton = self.sellButton, self.batchButton, self.shoppingButton
    self.addButton, self.quantityButton = self.shoppingButton, self.batchButton
    self.widgets.list.onSelect = function(row)
        if combat() then return end
        self.selectedID = row.key
        self:refresh()
    end
    return self:refresh()
end

addon.Main:registerTab("craft", function(page) CraftUI:build(page) end, addon.L.TAB_CRAFT)

addon.Modules:register("craft-ui", { onEnable = function()
    local function refresh()
        if visible() and addon.Main.activeTab == "craft" then CraftUI:refresh() end
    end
    for _, event in ipairs({ "GOLDPILOT_RECIPES_CHANGED", "GOLDPILOT_VENDOR_PRICES", "GOLDPILOT_PRICES_RECORDED",
        "GET_ITEM_INFO_RECEIVED", "BAG_UPDATE_DELAYED", "SKILL_LINES_CHANGED" }) do
        addon.Events:subscribe("craft-ui", event, refresh, 0.5)
    end
end })

return CraftUI
