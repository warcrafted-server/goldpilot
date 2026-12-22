local _, addon = ...

local Tooltip = {}
addon.Tooltip = Tooltip

local function inCombat()
    return InCombatLockdown and InCombatLockdown()
end

local function itemIDFromTooltip(tooltip, data)
    local id = data and (data.id or data.itemID)
    if tonumber(id) then return tonumber(id) end
    if tooltip and tooltip.GetItem then
        local _, link = tooltip:GetItem()
        local ok, itemID = addon.Compat.call("GetItemInfoInstant", link)
        if ok then return tonumber(itemID) end
    end
end

local function linkFromTooltip(tooltip, data)
    if data and type(data.hyperlink) == "string" then return data.hyperlink end
    if tooltip and tooltip.GetItem then
        local _, link = tooltip:GetItem()
        if type(link) == "string" then return link end
    end
    if TooltipUtil and TooltipUtil.GetDisplayedItem and tooltip then
        local ok, _, link = pcall(TooltipUtil.GetDisplayedItem, tooltip)
        if ok and type(link) == "string" then return link end
    end
end

local function fieldSettings()
    local saved = GoldPilotDB and GoldPilotDB.settings and GoldPilotDB.settings.tooltipFields or {}
    return { vendor = saved.vendor ~= false, last = saved.last ~= false,
        median = saved.median ~= false, advice = saved.advice ~= false }
end

local function isBound(data)
    local labels = { "ITEM_SOULBOUND", "ITEM_BIND_ON_PICKUP", "ITEM_BIND_QUEST", "ITEM_ACCOUNTBOUND",
        "ITEM_BNETACCOUNTBOUND", "ITEM_ACCOUNTBOUND_UNTIL_EQUIP" }
    for _, line in ipairs(data and data.lines or {}) do
        for _, name in ipairs(labels) do
            local label = _G[name]
            if label and line.leftText == label then return true end
        end
    end
    return false
end

local function statusBadges(db, itemID, key)
    if type(db) ~= "table" then return nil end
    local badges = {}
    if type(db.unsellable) == "table" and db.unsellable[itemID] then
        badges[#badges + 1] = "|cffff6655[Blacklist]|r"
    end
    local shopping = type(db.shopping) == "table" and db.shopping[itemID] or nil
    if type(shopping) == "table" and (tonumber(shopping.qty) or 0) > 0 then
        badges[#badges + 1] = "|cff66ccff[<= " .. addon.Theme.money(tonumber(shopping.max) or 0) .. "]|r"
    end
    local reserved = type(db.reserved) == "table" and db.reserved or {}
    local count = tonumber(reserved[key]) or 0
    if count <= 0 then count = tonumber(reserved[itemID]) or 0 end
    if count > 0 then
        badges[#badges + 1] = "|cffffd266[R:" .. count .. "]|r"
    end
    if #badges > 0 then return table.concat(badges, " ") end
end

local function characterKey()
    local ok, name = addon.Compat.call("UnitName", "player")
    if not ok or type(name) ~= "string" or name == "" then name = "unknown" end
    return name
end

local function keyCounts(character, key)
    if type(character) ~= "table" then return 0, 0 end
    local bags = type(character.bags) == "table" and tonumber(character.bags[key]) or 0
    local bank = type(character.bank) == "table" and tonumber(character.bank[key]) or 0
    if bags < 0 then bags = 0 end
    if bank < 0 then bank = 0 end
    return bags, bank
end

local function inventoryInfo(db, key)
    local chars = type(db) == "table" and type(db.chars) == "table" and db.chars or {}
    local ownBags, ownBank = keyCounts(chars[characterKey()], key)
    local total = 0
    local breakdown = {}
    for charName, character in pairs(chars) do
        local bags, bank = keyCounts(character, key)
        if bags + bank > 0 then
            total = total + bags + bank
            breakdown[#breakdown + 1] = { name = charName, bags = bags, bank = bank }
        end
    end
    if total <= 0 then return nil end
    table.sort(breakdown, function(a, b) return tostring(a.name) < tostring(b.name) end)
    return { own = ownBags + ownBank, ownBank = ownBank, total = total, breakdown = breakdown }
end

function Tooltip:add(tooltip, data)
    if not tooltip or (tooltip.IsForbidden and tooltip:IsForbidden()) then return end
    if inCombat() then return end
    local settings = GoldPilotDB and GoldPilotDB.settings
    if settings and settings.tooltip == false then return end
    local link = linkFromTooltip(tooltip, data)
    local itemID = itemIDFromTooltip(tooltip, data)
    if not itemID and link then itemID = addon.ItemKey.itemID(addon.ItemKey.fromLink(link, false)) end
    if not itemID then return end
    local key = link and addon.ItemKey.fromLink(link, addon.ItemKey.isGear(itemID)) or nil
    if addon.ItemKey.itemID(key) ~= itemID then key = itemID end
    local nowOk, now = addon.Compat.call("time")
    if not nowOk or not tonumber(now) then return end
    local houseKey = addon.AuctionHouse.houseKey()
    local db = GoldPilotDB or {}
    local observation = addon.Prices.get(db, houseKey, key)
    local valueKey = key
    if not observation and addon.ItemKey.isGear(itemID) then
        local fallback, fallbackKey = addon.Prices.cheapestVariant(db, houseKey, itemID)
        observation, valueKey = fallback, fallbackKey or key
    end
    local badges = statusBadges(db, itemID, key)
    local bound = isBound(data)
    if not bound and addon.AuctionHouse:isOpen() and (not observation or tonumber(now) - (tonumber(observation.t) or 0) >= 600) then
        addon.AuctionHouse:enqueue(itemID, true)
    end
    local value = addon.Valuation.value(db, houseKey, valueKey, now)
    local vendor = value.vendor and value.vendor.price
    local ref = value.ref
    local stale = not ref and value.why and value.why.reason == "stale" and value.why.best or nil
    local shown = ref or stale
    local appPrice = shown and shown.class == "EXT" and shown or nil
    local fields = fieldSettings()
    local L = addon.L
    local dim = "|cff8a8a8a"
    local expanded = IsShiftKeyDown and IsShiftKeyDown()
    local inventory = inventoryInfo(db, key)

    local function compactQuantityLines()
        local lines = {}
        if not inventory then return lines end
        local text = string.format(L.TOOLTIP_HAVE, inventory.own)
        if inventory.ownBank > 0 then text = text .. " " .. string.format(L.TOOLTIP_BANK, inventory.ownBank) end
        if inventory.total ~= inventory.own then text = text .. " · " .. string.format(L.TOOLTIP_ACCOUNT, inventory.total) end
        lines[#lines + 1] = text
        if expanded then
            for _, entry in ipairs(inventory.breakdown) do
                lines[#lines + 1] = entry.name .. " · " .. L.INVENTORY_BAGS .. " " .. entry.bags
                    .. " · " .. L.INVENTORY_BANK .. " " .. entry.bank
            end
        end
        return lines
    end

    if bound then
        if not vendor then return end
        local lines = {}
        if fields.vendor then lines[#lines + 1] = { L.TOOLTIP_ROW_VENDOR, addon.Theme.money(vendor) } end
        if fields.advice then lines[#lines + 1] = { L.TOOLTIP_ROW_ADVICE, "|cffffcc40" .. L.TOOLTIP_SELLER .. "|r" } end
        if #lines == 0 then return end
        local segments = {}
        if fields.vendor then segments[#segments + 1] = L.TOOLTIP_ROW_VENDOR .. " " .. addon.Theme.money(vendor) end
        if fields.advice then segments[#segments + 1] = "|cffffcc40" .. L.TOOLTIP_SELLER .. "|r" end
        for _, line in ipairs(compactQuantityLines()) do tooltip:AddLine(line, 1, 1, 1) end
        if #segments > 0 then tooltip:AddLine(table.concat(segments, " · "), 1, 1, 1) end
        if expanded then
            tooltip:AddLine(" ")
            if tooltip.AddDoubleLine then
                tooltip:AddDoubleLine(L.TOOLTIP_HEADER, "", 1, 0.82, 0.2, 1, 1, 1)
                for _, entry in ipairs(lines) do tooltip:AddDoubleLine(entry[1], entry[2], 0.78, 0.72, 0.55, 1, 1, 1) end
            else
                tooltip:AddLine(L.TOOLTIP_HEADER)
                for _, entry in ipairs(lines) do tooltip:AddLine(entry[1] .. ": " .. entry[2]) end
            end
            if badges then tooltip:AddLine(badges, 1, 1, 1) end
        end
        return
    end

    local hasPrice = observation or vendor or appPrice
    if not hasPrice then
        for _, line in ipairs(compactQuantityLines()) do tooltip:AddLine(line, 1, 1, 1) end
        return
    end
    local cut = db.houses and db.houses[houseKey] and db.houses[houseKey].cut
    local recommendation = addon.Advisor.recommend(vendor, ref and ref.price, cut)

    local rows = {}
    local function row(label, text) rows[#rows + 1] = { label, text } end
    local function dimmed(text) return dim .. text .. "|r" end
    local function money(copper, isStale) return isStale and dimmed(addon.Theme.money(copper)) or addon.Theme.money(copper) end
    local function adviceRow()
        if not (fields.advice and ref and recommendation.action) then return end
        local action = recommendation.action == "auction" and L.TOOLTIP_AUCTION or L.TOOLTIP_SELLER
        local color = recommendation.action == "auction" and "|cff59e666" or "|cffffcc40"
        if recommendation.action == "auction" and recommendation.vendor
            and recommendation.net and recommendation.net > recommendation.vendor then
            action = action .. " (+" .. addon.Theme.money(recommendation.net - recommendation.vendor) .. ")"
        end
        row(L.TOOLTIP_ROW_ADVICE, color .. action .. "|r")
    end

    if fields.vendor then
        row(L.TOOLTIP_ROW_VENDOR, vendor and addon.Theme.money(vendor) or dimmed(L.TOOLTIP_NO_VENDOR))
    end
    if observation then
        local isStale = not ref or valueKey ~= key
        if fields.last then row(L.TOOLTIP_ROW_LAST, money(observation.min, isStale or appPrice ~= nil)) end
        if fields.median then row(L.TOOLTIP_ROW_MEDIAN, money(shown and shown.price or observation.p50, isStale)) end
        adviceRow()
    elseif appPrice then
        if fields.median then row(L.TOOLTIP_ROW_MEDIAN, money(appPrice.price, not ref)) end
        adviceRow()
    elseif fields.last or fields.median then
        row(L.TOOLTIP_ROW_AUCTION, dimmed(L.TOOLTIP_NO_AUCTION))
    end

    if expanded and observation then
        local saleText = string.format(L.TOOLTIP_UNITS, observation.qty)
        local appPrices = not addon.Settings or type(addon.Settings.get) ~= "function"
            or addon.Settings.get("appPrices") ~= false
        local market = appPrices and addon.Market and type(addon.Market.get) == "function"
            and addon.Market.get(houseKey, key) or nil
        if market and tonumber(market.rate) and tonumber(market.rate) > 0 then
            saleText = saleText .. " ~" .. math.floor(tonumber(market.rate) + 0.5) .. "/d"
        end
        row(L.TOOLTIP_ROW_FORSALE, saleText)
        local trend = addon.Prices.trend(db, houseKey, key, tonumber(now))
        if trend then
            local text
            if trend.percent > 2 then text = string.format(L.TOOLTIP_TREND_UP, trend.percent, trend.days)
            elseif trend.percent < -2 then text = string.format(L.TOOLTIP_TREND_DOWN, -trend.percent, trend.days)
            else text = string.format(L.TOOLTIP_TREND_FLAT, trend.days) end
            row(L.TOOLTIP_ROW_TREND, text)
        end
        if recommendation.cutAssumed then row(L.TOOLTIP_ROW_CUT, dimmed(L.TOOLTIP_CUT_ASSUMED)) end
    elseif expanded and not observation and not appPrice then
        row(L.TOOLTIP_ROW_FORSALE, dimmed(L.TOOLTIP_DETAILS_NONE))
    end

    local segments = {}
    local mainText
    if fields.median then
        local price = shown and shown.price or (observation and observation.p50)
        if price then mainText = money(price, not ref or valueKey ~= key) end
    elseif fields.last and observation then
        mainText = money(observation.min, not ref or valueKey ~= key or appPrice ~= nil)
    end
    if mainText then segments[#segments + 1] = L.TOOLTIP_AUCTION .. " " .. mainText end
    if fields.vendor and vendor then segments[#segments + 1] = L.TOOLTIP_ROW_VENDOR .. " " .. addon.Theme.money(vendor) end
    if fields.advice and ref and recommendation.action then
        local action = recommendation.action == "auction" and L.TOOLTIP_AUCTION or L.TOOLTIP_SELLER
        local color = recommendation.action == "auction" and "|cff59e666" or "|cffffcc40"
        segments[#segments + 1] = color .. action .. "|r"
    end

    local compact = compactQuantityLines()
    if #segments > 0 then compact[#compact + 1] = table.concat(segments, " · ") end
    if #compact == 0 and not (expanded and #rows > 0) then return end
    for _, line in ipairs(compact) do tooltip:AddLine(line, 1, 1, 1) end
    if not expanded or #rows == 0 then return end

    local info = ""
    local dated = appPrice or observation
    if dated then
        local age = addon.Theme.age(math.max(0, tonumber(now) - dated.t))
        local source = appPrice and (addon.Theme.colors.EXT .. L.SELL_CONF_EXT .. "|r")
            or addon.Theme.badge(observation.src or "OBS")
        info = dimmed(age .. (stale and (" - " .. L.TOOLTIP_STALE) or "")) .. " " .. source
    end
    if tooltip.AddDoubleLine then
        tooltip:AddLine(" ")
        tooltip:AddDoubleLine(L.TOOLTIP_HEADER, info, 1, 0.82, 0.2, 1, 1, 1)
        for _, entry in ipairs(rows) do
            tooltip:AddDoubleLine(entry[1], entry[2], 0.78, 0.72, 0.55, 1, 1, 1)
        end
    else
        tooltip:AddLine(L.TOOLTIP_HEADER .. (info ~= "" and (" " .. info) or ""))
        for _, entry in ipairs(rows) do tooltip:AddLine(entry[1] .. ": " .. entry[2]) end
    end
    if badges then tooltip:AddLine(badges, 1, 1, 1) end
end

addon.Modules:register("tooltip", {
    onEnable = function()
        -- Dentro de Uniframe se usa su repartidor común de tooltips: un solo gancho para todos.
        local central = _G.Uniframe and _G.Uniframe.Tooltip
        if type(central) == "table" and type(central.Register) == "function" then
            central:Register("goldpilot:prices", { kind = "item", priority = 30, handler = function(tooltip, context)
                Tooltip:add(tooltip, context and context.data)
            end })
            return
        end
        if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data) Tooltip:add(tooltip, data) end)
        elseif GameTooltip and GameTooltip.HookScript then
            GameTooltip:HookScript("OnTooltipSetItem", function(tooltip) Tooltip:add(tooltip) end)
        end
    end,
})
