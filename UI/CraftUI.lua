local _, addon = ...

-- Pestaña «Fabricar»: de las recetas que sabes, cuáles dejan oro (comprando los reactivos en la
-- subasta o al vendedor y vendiendo el producto) y cuáles suben habilidad. El oro manda el
-- orden. Los datos salen de Engine/Crafting con lo que GoldPilot guardó al abrir cada profesión.
local CraftUI = {}
addon.CraftUI = CraftUI

local GREEN, RED, GRAY = { 0.35, 0.9, 0.4 }, { 1, 0.3, 0.25 }, { 0.65, 0.65, 0.65 }
local GOLD, MUTED, SOFT = { 1, 0.82, 0.2 }, { 0.49, 0.49, 0.49 }, { 0.68, 0.68, 0.68 }

local function combat()
    return InCombatLockdown and InCombatLockdown()
end

local function visible()
    return addon.Main and addon.Main.frame and addon.Main.frame.IsShown and addon.Main.frame:IsShown()
end

local function setEnabled(button, enabled)
    if not button then return end
    if button.Enable and button.Disable then
        if enabled then button:Enable() else button:Disable() end
    elseif button.SetEnabled then
        button:SetEnabled(enabled and true or false)
    end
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

local function viewOf(saved)
    if saved == "skill" then return "skill" end
    if saved == "plan" then return "plan" end
    return "gold"
end

local function viewLabel(view)
    local L = addon.L
    if view == "skill" then return L.CRAFT_VIEW_SKILL end
    if view == "plan" then return L.CRAFT_VIEW_PLAN end
    return L.CRAFT_VIEW_GOLD
end

local function planTargetOf(saved)
    if saved == 10 or saved == "10" then return 10 end
    if saved == "max" then return "max" end
    return 5
end

local function planTargetLabel(target)
    local L = addon.L
    if target == "max" then return L.CRAFT_TARGET_MAX end
    if target == 10 then return L.CRAFT_TARGET_10 end
    return L.CRAFT_TARGET_5
end

local function planTargetValue(profession, target)
    local skill = tonumber(profession and profession.skill) or 0
    local max = tonumber(profession and profession.max)
    if target == "max" then return max or skill end
    local wanted = skill + (tonumber(target) == 10 and 10 or 5)
    if max then return math.min(wanted, max) end
    return wanted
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

local function matchesSearch(search, item, text)
    if not search or search == "" then return true end
    local needle = string.lower(search)
    local haystack = string.lower(tostring(item and item.name or text or ""))
    if string.find(haystack, needle, 1, true) then return true end
    if item and item.output then
        local product = string.lower(tostring(itemName(item.output)))
        if string.find(product, needle, 1, true) then return true end
    end
    return false
end

local function productIcon(item)
    if addon.InventoryUI and addon.InventoryUI.itemIcon and item then
        return addon.InventoryUI.itemIcon(item.output)
    end
    return nil
end

local function missingTag(via)
    local L = addon.L
    if via == "trainer" then
        return L.CRAFT_TAG_TRAINER, { 1, 0.85, 0.35 }, { 0.22, 0.22, 0.23, 0.95 }
    end
    if via == "vendor" then
        return L.CRAFT_TAG_VENDOR, { 0.55, 0.95, 0.55 }, { 0.10, 0.28, 0.12, 0.95 }
    end
    if via == "ah" then
        return L.CRAFT_TAG_AH, { 0.55, 0.82, 1 }, { 0.08, 0.20, 0.32, 0.95 }
    end
    return L.CRAFT_TAG_DROP, { 0.85, 0.65, 1 }, { 0.22, 0.13, 0.32, 0.95 }
end

local function acquireText(item)
    local L = addon.L
    if type(item) ~= "table" then return nil end
    if item.acquireVia == "vendor" and type(item.vendor) == "table" then
        local vendor = item.vendor
        return string.format(L.CRAFT_ACQUIRE_VENDOR, tostring(vendor.n or "?"), tostring(vendor.z or "?"),
            tostring(vendor.x or "?"), tostring(vendor.y or "?"),
            addon.Theme.money(tonumber(vendor.p) or tonumber(item.acquireCost) or 0))
    end
    if item.acquireVia == "trainer" and type(item.trainer) == "table" then
        local trainer = item.trainer
        return string.format(L.CRAFT_ACQUIRE_TRAINER, tostring(trainer.n or "?"), tostring(trainer.z or "?"),
            tostring(trainer.x or "?"), tostring(trainer.y or "?"), tostring(item.req or "?"))
    end
    if item.acquireVia == "ah" then
        local plan = tostring(item.plan or "?")
        if item.acquireCost ~= nil then
            return string.format(L.CRAFT_ACQUIRE_AH_COST, plan, addon.Theme.money(item.acquireCost))
        end
        return string.format(L.CRAFT_ACQUIRE_AH, plan)
    end
    if item.acquireVia == "drop" then return L.CRAFT_ACQUIRE_DROP end
    return nil
end

local function waypointLocation(item)
    if type(item) ~= "table" then return nil end
    local loc = item.vendor or item.trainer
    if type(loc) ~= "table" or not loc.m or not loc.x or not loc.y then return nil end
    return loc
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
    local L = addon.L
    local search = self.search or ""
    if self.missingMode then
        local rows = {}
        for _, item in ipairs(self.missingList or {}) do
            local text = item.name or itemName(item.output)
            if matchesSearch(search, item, text) then
                local right, rightColor = L.CRAFT_NO_PRICE, GRAY
                if item.status == "ok" and item.profit ~= nil then right, rightColor = signed(item.profit) end
                local tag, tagColor, tagBg = missingTag(item.acquireVia)
                local row = { key = item.id, text = text, icon = productIcon(item), item = item,
                    right = right, rightColor = rightColor, tag = tag, tagColor = tagColor, tagBg = tagBg }
                if item.canLearnNow == false then row.color = MUTED end
                rows[#rows + 1] = row
            end
        end
        return rows
    end
    if self.view == "plan" then
        local rows = {}
        for _, step in ipairs((self.plan and self.plan.steps) or {}) do
            local item = step.item
            local text = item.name or ("#" .. tostring(item.id))
            if matchesSearch(search, item, text) then
                local row = { key = item.id, text = text, icon = productIcon(item),
                    right = string.format(L.CRAFT_PLAN_STEP, step.crafts, step.from, step.to),
                    rightColor = SOFT, item = item, step = step }
                local tint = item.skillUp and DIFFICULTY_COLORS[tonumber(item.difficulty) or 1]
                if tint then
                    row.color = tint
                    row.tag, row.tagColor = "^", tint
                    row.tagBg = { tint[1] * 0.3, tint[2] * 0.3, tint[3] * 0.3, 0.95 }
                    row.accent = { tint[1], tint[2], tint[3], 1 }
                end
                rows[#rows + 1] = row
            end
        end
        return rows
    end
    local list = profession.list
    if self.view == "skill" then list = addon.Crafting.skillList(list) end
    local rows = {}
    for _, item in ipairs(list) do
        local text = item.name or ("#" .. tostring(item.id))
        if matchesSearch(search, item, text) then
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
            local row = { key = item.id, text = text, icon = productIcon(item),
                right = right, rightColor = color, item = item }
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
    end
    return rows
end

function CraftUI:detail(item)
    local L, lines = addon.L, {}
    if self.view == "plan" and self.plan and not self.missingMode then
        local plan = self.plan
        local current = tonumber(self.planSkill) or (plan.steps[1] and plan.steps[1].from) or 0
        lines[#lines + 1] = { text = string.format(L.CRAFT_PLAN_SKILL, current, plan.reached, plan.target),
            size = 14, color = GOLD }
        lines[#lines + 1] = { text = string.format(L.CRAFT_PLAN_CRAFTS, plan.crafts), color = SOFT, size = 11, gap = 4 }
        local net, netColor = signed(plan.total)
        addLine(lines, L.CRAFT_PLAN_NET, net, netColor)
        lines[#lines + 1] = { text = L.CRAFT_PLAN_APPROX, color = MUTED, size = 11, gap = 4 }
        if plan.blocked then
            lines[#lines + 1] = { text = string.format(L.CRAFT_PLAN_BLOCKED, plan.reached), color = RED, size = 11, gap = 4 }
        end
        if plan.needs and #plan.needs > 0 then
            section(lines, L.CRAFT_PLAN_REAGENTS)
            for _, need in ipairs(plan.needs) do
                lines[#lines + 1] = { text = string.format("%d × %s", need.qty, itemName(need.itemID)),
                    color = SOFT, size = 11, gap = 4 }
            end
        end
        if plan.usedUnlearned and #plan.usedUnlearned > 0 then
            section(lines, L.CRAFT_PLAN_UNLEARNED)
            for _, unlearned in ipairs(plan.usedUnlearned) do
                local text = unlearned.name or itemName(unlearned.output)
                local how = acquireText(unlearned)
                if how then text = text .. " · " .. how end
                lines[#lines + 1] = { text = text, color = SOFT, size = 11, gap = 4 }
            end
        end
    end
    lines[#lines + 1] = { text = item.name or ("#" .. tostring(item.id)), size = 14, color = GOLD,
        gap = #lines > 0 and 10 or nil }
    local label = difficultyLabel(tonumber(item.difficulty))
    if item.skillUp then
        lines[#lines + 1] = { text = L.CRAFT_SKILL_UP .. (label and (" · " .. label) or ""), color = GREEN, size = 11 }
    elseif label then
        lines[#lines + 1] = { text = label, color = GRAY, size = 11 }
    end
    if item.status == "ok" then
        local profitValue = tonumber(item.profit) or 0
        local profit, profitColor = signed(profitValue)
        lines[#lines + 1] = { text = L.CRAFT_PROFIT, right = profit, color = SOFT, rightColor = profitColor,
            box = profitValue > 0 and "green" or "dark" }
        local owned, ownedColor = signed(item.profitOwned)
        addLine(lines, L.CRAFT_PROFIT_OWNED, owned, ownedColor)
        if item.perPoint ~= nil then
            local perPoint, perPointColor = signed(item.perPoint)
            addLine(lines, L.CRAFT_PER_POINT_LABEL, perPoint, perPointColor)
        end
        if item.rate and item.rate > 0 then
            addLine(lines, L.CRAFT_RATE, "~" .. math.floor(item.rate + 0.5) .. "/d")
            if item.dailyProfit and item.dailyProfit > 0 then
                local daily, dailyColor = signed(item.dailyProfit)
                addLine(lines, L.CRAFT_DAILY_PROFIT, daily, dailyColor)
            end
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
    if item.learned == false then
        local how = acquireText(item)
        if how then
            lines[#lines + 1] = { text = how, color = GOLD, size = 11, gap = 10, box = "gold" }
        end
        if item.breakEven then
            lines[#lines + 1] = { text = string.format(L.CRAFT_BREAKEVEN, item.breakEven), color = SOFT, size = 11,
                gap = how and 4 or 10, box = "gold" }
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

function CraftUI:setDetailTop(extra)
    local detail = self.widgets.detail
    detail:ClearAllPoints()
    detail:SetPoint("TOPLEFT", self.page, "TOPLEFT", 424, extra and -190 or -162)
    detail:SetPoint("BOTTOMRIGHT", self.page, "BOTTOMRIGHT", -14, 16)
end

function CraftUI:setMetrics(profession)
    local L = addon.L
    local profitable, best, skillUps = 0, nil, 0
    if profession then
        local list = profession.list or {}
        skillUps = #(addon.Crafting.skillList(list) or {})
        for _, item in ipairs(list) do
            if item.status == "ok" then
                local profit = tonumber(item.profit) or 0
                if profit > 0 then profitable = profitable + 1 end
                if not best or profit > best then best = profit end
            end
        end
    end
    local skillValue, skillColor
    if self.view == "plan" and not self.missingMode and self.plan then
        skillValue, skillColor = signed(tonumber(self.plan.total) or 0)
    else
        skillValue = tostring(skillUps)
        skillColor = skillUps > 0 and GREEN or GRAY
    end
    local recommended = 0
    local skill = tonumber(profession and profession.skill) or 0
    for _, item in ipairs(self.missingList or {}) do
        if item.status == "ok" then
            local profit = tonumber(item.profit) or 0
            local gray = tonumber(item.gray) or 0
            local req = tonumber(item.req) or 0
            if profit > 0 or (gray > skill and req <= skill + 25) then recommended = recommended + 1 end
        end
    end
    local bestValue, bestColor = "—", GRAY
    if best and best > 0 then bestValue, bestColor = addon.Theme.money(best), GREEN end
    self.widgets.metrics:setItems({
        { value = tostring(profitable), label = L.CRAFT_KPI_PROFITABLE, color = GREEN },
        { value = bestValue, label = L.CRAFT_KPI_BEST, color = bestColor },
        { value = skillValue, label = L.CRAFT_KPI_SKILLUPS, color = skillColor },
        { value = tostring(recommended), label = L.CRAFT_KPI_MISSING, color = { 0.48, 0.78, 1 } },
    })
end

function CraftUI:refresh()
    if combat() or not visible() or not self.page or addon.Main.activeTab ~= "craft" then return false end
    local L = addon.L
    setEnabled(self.refreshPricesButton, addon.AuctionHouse and addon.AuctionHouse:isOpen())
    GoldPilotCharDB = GoldPilotCharDB or {}
    self.view = viewOf(GoldPilotCharDB.craftView)
    self.sell = sellModeOf(GoldPilotCharDB.craftSell)
    self.batch = batchOf(GoldPilotCharDB.craftBatch)
    self.planTarget = planTargetOf(GoldPilotCharDB.craftPlanTarget)
    self.viewButton:SetText(viewLabel(self.view))
    self.missingButton:SetText(L.CRAFT_VIEW_MISSING)
    self.sellButton:SetText(self.sell == "vendor" and L.CRAFT_SELL_VENDOR or L.CRAFT_SELL_BEST)
    self.batchButton:SetText(self.view == "plan" and planTargetLabel(self.planTarget) or batchLabel(self.batch))
    local built, keys = self:professions()
    if #keys == 0 then
        self.selectedItem = nil
        self.plan = nil
        self.professionKey = nil
        self.professionKeys = keys
        self.professionOptions = {}
        self.missingList = {}
        self.professionButton:SetText(L.CRAFT_NO_PROFESSION)
        self.page.emptyText:SetText(L.CRAFT_EMPTY)
        self.page.emptyText:Show()
        self.widgets.list:setRows({})
        self.widgets.detail:setLines({ { text = L.CRAFT_EMPTY, color = GRAY } })
        self.shoppingButton:SetText(L.CRAFT_ADD_SHOPPING)
        self.waypointButton:Hide()
        self.includeUnlearnedButton:Hide()
        self:setDetailTop(false)
        self:setMetrics(nil)
        return true
    end
    local key = GoldPilotCharDB.craftProfession
    if not built[key] then key = keys[1]; GoldPilotCharDB.craftProfession = key end
    local profession = built[key]
    self.professionKeys = keys
    local professionOptions = {}
    for _, professionKey in ipairs(keys) do
        local entry = built[professionKey]
        professionOptions[#professionOptions + 1] = { value = professionKey, label = string.format(L.CRAFT_PROFESSION,
            tostring(entry.name or professionKey), tonumber(entry.skill) or 0, tonumber(entry.max) or 0) }
    end
    self.professionOptions = professionOptions
    self.professionKey = key
    self.professionButton:SetText(string.format(L.CRAFT_PROFESSION, tostring(profession.name or key),
        tonumber(profession.skill) or 0, tonumber(profession.max) or 0))
    self.planSkill = tonumber(profession.skill) or 0
    self.missingList = addon.Crafting.missingRecipes(GoldPilotDB or {}, addon.AuctionHouse.houseKey(),
        characterName(), key, currentTime(), nil) or {}
    self.plan = nil
    if self.view == "plan" then
        local candidates = profession.list or {}
        if self.includeUnlearned and #self.missingList > 0 then
            local combined = {}
            for _, item in ipairs(profession.list or {}) do combined[#combined + 1] = item end
            for _, item in ipairs(self.missingList) do combined[#combined + 1] = item end
            candidates = combined
        end
        self.plan = addon.Crafting.planOptimal(candidates, self.planSkill,
            planTargetValue(profession, self.planTarget), { includeUnlearned = self.includeUnlearned == true })
    end
    local rows = self:rows(profession)
    local selected
    for _, row in ipairs(rows) do if row.key == self.selectedID then selected = row end end
    if not selected then selected = rows[1]; self.selectedID = selected and selected.key or nil end
    self.selectedItem = selected and selected.item or nil
    self.widgets.list.selected = self.selectedID
    self.widgets.list:setRows(rows)
    local showWaypoint = self.missingMode and waypointLocation(self.selectedItem) ~= nil
    local showInclude = not self.missingMode and self.view == "plan"
    if showWaypoint then self.waypointButton:Show() else self.waypointButton:Hide() end
    if showInclude then self.includeUnlearnedButton:Show() else self.includeUnlearnedButton:Hide() end
    self:setDetailTop(showWaypoint or showInclude)
    self.shoppingButton:SetText(self.missingMode and self.selectedItem
        and self.selectedItem.acquireVia == "ah" and self.selectedItem.plan
        and L.CRAFT_ADD_PLAN or L.CRAFT_ADD_SHOPPING)
    self:setMetrics(profession)
    if #rows == 0 then
        self.selectedItem = nil
        local empty
        if (self.search or "") ~= "" then empty = L.CRAFT_NO_RESULTS
        elseif self.missingMode then empty = L.CRAFT_MISSING_EMPTY
        elseif self.view == "skill" or self.view == "plan" then empty = L.CRAFT_NO_SKILLUPS
        else empty = L.CRAFT_EMPTY end
        self.page.emptyText:SetText(empty)
        self.page.emptyText:Show()
        self.widgets.detail:setLines({ { text = L.CRAFT_PICK, color = GRAY } })
    else
        self.page.emptyText:Hide()
        self.widgets.detail:setLines(self:detail(selected.item))
    end
    return true
end

function CraftUI:addToShopping()
    if combat() then return end
    if self.missingMode then
        local item = self.selectedItem
        for _, row in ipairs(self.widgets and self.widgets.list and self.widgets.list.data or {}) do
            if row.key == self.selectedID then item = row.item; break end
        end
        if item and item.acquireVia == "ah" and item.plan then
            local Shopping = addon.Shopping
            if not Shopping or not Shopping.set then return end
            local max = math.ceil((tonumber(item.acquireCost) or math.max(100, tonumber(item.profit) or 0))
                * addon.Crafting.SHOP_MARGIN)
            local qty = 1
            local current = Shopping.get and Shopping.get(item.plan)
            if type(current) == "table" then
                max = math.max(tonumber(current.max) or 0, max)
                qty = (tonumber(current.qty) or 0) + qty
            end
            if Shopping.set(item.plan, max, qty) ~= false then
                addon.Log:info(addon.L.CRAFT_PLAN_ADDED)
            else
                addon.Log:info(addon.L.CRAFT_SHOPPING_NONE)
            end
            return
        end
    end
    local needs
    if self.view == "plan" then
        needs = self.plan and self.plan.needs or {}
    else
        local item = self.selectedItem
        for _, row in ipairs(self.widgets and self.widgets.list and self.widgets.list.data or {}) do
            if row.key == self.selectedID then item = row.item; break end
        end
        if not item or item.status ~= "ok" then return end
        local savedBatch = GoldPilotCharDB and GoldPilotCharDB.craftBatch
        local batch = savedBatch ~= nil and batchOf(savedBatch) or (self.batch or 1)
        needs = addon.Crafting.shoppingNeeds(item, batchCount(batch, item))
    end
    local Shopping = addon.Shopping
    if not Shopping or not Shopping.set then return end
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

function CraftUI:markWaypoint()
    if combat() then return end
    local item = self.selectedItem
    for _, row in ipairs(self.widgets and self.widgets.list and self.widgets.list.data or {}) do
        if row.key == self.selectedID then item = row.item; break end
    end
    local loc = waypointLocation(item)
    if not loc then return end
    local L = addon.L
    local title = tostring(loc.n or (item and item.name) or "")
    local info = string.format(L.CRAFT_WAYPOINT_INFO, tostring(loc.z or "?"), tostring(loc.x), tostring(loc.y),
        title ~= "" and title or tostring(loc.z or "?"))
    local TomTom = _G.TomTom
    if TomTom and TomTom.AddWaypoint then
        local ok = pcall(TomTom.AddWaypoint, TomTom, loc.m, loc.x / 100, loc.y / 100, { title = title })
        addon.Log:info(ok and string.format(L.CRAFT_WAYPOINT_SET, title ~= "" and title or tostring(loc.z or "?")) or info)
    else
        addon.Log:info(info)
    end
end

function CraftUI:refreshPrices()
    if combat() then return end
    local AuctionHouse = addon.AuctionHouse
    if not AuctionHouse or not AuctionHouse:isOpen() then return end
    local built, keys = self:professions()
    if not built or not keys or #keys == 0 then return end
    local key = GoldPilotCharDB and GoldPilotCharDB.craftProfession
    local profession = built[key] or built[keys[1]]
    if not profession then return end
    local ids, seen = {}, {}
    local function add(itemID)
        itemID = tonumber(itemID)
        if itemID and not seen[itemID] then
            seen[itemID] = true
            ids[#ids + 1] = itemID
        end
    end
    local function addReagents(reagents, missing)
        for _, itemID in ipairs(missing or {}) do add(itemID) end
        for _, reagent in ipairs(reagents or {}) do
            add(reagent.itemID)
            if reagent.sub then addReagents(reagent.sub.reagents, reagent.sub.missing) end
        end
    end
    for _, item in ipairs(profession.list or {}) do
        add(item.output)
        addReagents(item.reagents, item.missing)
    end
    local queued = 0
    for _, itemID in ipairs(ids) do
        if AuctionHouse:enqueue(itemID, true, true) ~= false then queued = queued + 1 end
    end
    addon.Log:info(string.format(addon.L.CRAFT_REFRESH_QUEUED, queued))
end

function CraftUI:build(page)
    if self.page == page and page._craftBuilt then return self:refresh() end
    self.page, page._craftBuilt = page, true
    self.missingMode, self.includeUnlearned, self.search = false, false, ""
    self.widgets = { list = addon.Widgets.list(page, nil, 372), detail = addon.Widgets.detail(page),
        metrics = addon.Widgets.metrics(page) }
    local list, detail, metrics = self.widgets.list, self.widgets.detail, self.widgets.metrics
    list:ClearAllPoints()
    list:SetPoint("TOPLEFT", page, "TOPLEFT", 20, -104)
    list:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 20, 20)
    list:SetWidth(372)
    detail.contentWidth = 298
    metrics:ClearAllPoints()
    metrics:SetPoint("TOPLEFT", page, "TOPLEFT", 16, -44)
    metrics:SetWidth(728)
    metrics.contentWidth = 728
    self:setDetailTop(false)
    local background = addon.Widgets.panel(page, list.GetFrameLevel and list:GetFrameLevel() - 1)
    background:SetPoint("TOPLEFT", page, "TOPLEFT", 14, -100)
    background:SetPoint("BOTTOMRIGHT", page, "BOTTOMLEFT", 418, 16)
    page.emptyText = background:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    page.emptyText:SetPoint("CENTER", background, "CENTER", 0, 0)
    if page.emptyText.SetWidth then page.emptyText:SetWidth(340) end
    page.emptyText:Hide()
    self.professionButton = addon.Widgets.selector(page, 160)
    self.professionButton:SetPoint("TOPLEFT", page, "TOPLEFT", 76, -12)
    self.professionButton:SetOptions(
        function() return self.professionOptions or {} end,
        function(value) return self.professionKey == value end,
        function(value)
            if combat() or not self.professionKeys then return end
            GoldPilotCharDB = GoldPilotCharDB or {}
            GoldPilotCharDB.craftProfession = value
            self.selectedID = nil
            self:refresh()
        end)
    self.viewButton = addon.Widgets.selector(page, 120)
    self.viewButton:SetPoint("TOPLEFT", page, "TOPLEFT", 244, -12)
    self.viewButton:SetOptions(
        function()
            local options = {}
            for _, value in ipairs({ "gold", "skill", "plan" }) do
                options[#options + 1] = { value = value, label = viewLabel(value) }
            end
            return options
        end,
        function(value) return self.view == value end,
        function(value)
            if combat() then return end
            GoldPilotCharDB = GoldPilotCharDB or {}
            self.missingMode = false
            GoldPilotCharDB.craftView = value
            self.selectedID = nil
            self:refresh()
        end)
    self.missingButton = addon.Widgets.goldButton(page, 130, 24, addon.L.CRAFT_VIEW_MISSING)
    self.missingButton:SetPoint("TOPLEFT", page, "TOPLEFT", 372, -12)
    self.missingButton:SetScript("OnClick", function()
        if combat() then return end
        self.missingMode = not self.missingMode
        self.selectedID = nil
        self:refresh()
    end)
    self.searchBox = addon.Widgets.searchBox(page, 210, addon.L.CRAFT_SEARCH, function(text)
        if combat() then return end
        self.search = text or ""
        self:refresh()
    end)
    self.searchBox:SetPoint("TOPLEFT", page, "TOPLEFT", 510, -12)
    self.widgets.search = self.searchBox
    self.sellButton = addon.Widgets.selector(page, 190)
    self.sellButton:SetPoint("TOPLEFT", page, "TOPLEFT", 424, -100)
    self.sellButton:SetOptions(
        function()
            return {
                { value = "best", label = addon.L.CRAFT_SELL_BEST },
                { value = "vendor", label = addon.L.CRAFT_SELL_VENDOR },
            }
        end,
        function(value) return self.sell == value end,
        function(value)
            if combat() then return end
            GoldPilotCharDB = GoldPilotCharDB or {}
            GoldPilotCharDB.craftSell = value
            self:refresh()
        end)
    self.batchButton = addon.Widgets.selector(page, 124)
    self.batchButton:SetPoint("TOPLEFT", page, "TOPLEFT", 622, -100)
    self.batchButton:SetOptions(
        function()
            local options = {}
            if self.view == "plan" then
                for _, value in ipairs({ 5, 10, "max" }) do
                    options[#options + 1] = { value = value, label = planTargetLabel(value) }
                end
            else
                for _, value in ipairs({ 1, 5, "gray" }) do
                    options[#options + 1] = { value = value, label = batchLabel(value) }
                end
            end
            return options
        end,
        function(value)
            if self.view == "plan" then return self.planTarget == value end
            return self.batch == value
        end,
        function(value)
            if combat() then return end
            GoldPilotCharDB = GoldPilotCharDB or {}
            if viewOf(GoldPilotCharDB.craftView) == "plan" then
                GoldPilotCharDB.craftPlanTarget = value
            else
                GoldPilotCharDB.craftBatch = value
            end
            self:refresh()
        end)
    self.shoppingButton = addon.Widgets.goldButton(page, 150, 24, addon.L.CRAFT_ADD_SHOPPING)
    self.shoppingButton:SetPoint("TOPLEFT", page, "TOPLEFT", 424, -130)
    self.shoppingButton:SetScript("OnClick", function() self:addToShopping() end)
    self.refreshPricesButton = addon.Widgets.goldButton(page, 164, 24, addon.L.CRAFT_REFRESH_PRICES)
    self.refreshPricesButton:SetPoint("TOPLEFT", page, "TOPLEFT", 582, -130)
    self.refreshPricesButton:SetScript("OnClick", function() self:refreshPrices() end)
    self.waypointButton = addon.Widgets.goldButton(page, 150, 24, addon.L.CRAFT_WAYPOINT)
    self.waypointButton:SetPoint("TOPLEFT", page, "TOPLEFT", 424, -160)
    self.waypointButton:SetScript("OnClick", function() self:markWaypoint() end)
    self.waypointButton:Hide()
    self.includeUnlearnedButton = addon.Widgets.goldButton(page, 190, 24, addon.L.CRAFT_INCLUDE_UNLEARNED)
    self.includeUnlearnedButton:SetPoint("TOPLEFT", page, "TOPLEFT", 424, -160)
    self.includeUnlearnedButton:SetScript("OnClick", function()
        if combat() then return end
        self.includeUnlearned = not self.includeUnlearned
        self:refresh()
    end)
    self.includeUnlearnedButton:Hide()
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
    for _, event in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" }) do
        addon.Events:subscribe("craft-ui", event, refresh)
    end
end })

return CraftUI
