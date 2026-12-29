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
        badges[#badges + 1] = "|cffff6655[" .. addon.L.BLACKLIST_TITLE .. "]|r"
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

-- Nombre con el color de su clase (el de las placas); sin clase conocida, tal cual.
local function classColored(name, class)
    local colors = rawget(_G, "RAID_CLASS_COLORS")
    local color = type(class) == "string" and type(colors) == "table" and colors[class] or nil
    if type(color) ~= "table" or type(color.r) ~= "number" then return name end
    return string.format("|cff%02x%02x%02x%s|r", math.floor(color.r * 255 + 0.5), math.floor(color.g * 255 + 0.5),
        math.floor(color.b * 255 + 0.5), name)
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
            breakdown[#breakdown + 1] = { name = charName, bags = bags, bank = bank, class = type(character) == "table" and character.class or nil }
        end
    end
    if total <= 0 then return nil end
    table.sort(breakdown, function(a, b) return tostring(a.name) < tostring(b.name) end)
    return { own = ownBags + ownBank, ownBank = ownBank, total = total, breakdown = breakdown }
end

-- El icono de moneda del final de un texto no cuenta en su ancho y se sale del borde del cuadro:
-- se deja sitio con unos espacios.
-- PocketBank ya enseña quién tiene el objeto y cuántos, con todos los personajes: no se repite.
local function countsShownElsewhere()
    local pocketbank = _G.PocketBankDB
    if type(pocketbank) ~= "table" then return false end
    return not (type(pocketbank.settings) == "table" and pocketbank.settings.tooltip == false)
end

local function padRight(text)
    return text .. "   "
end

-- El cuadro se ajusta al ancho del texto de la izquierda de cada línea: al pasar el precio a la
-- derecha hay que dar a ese texto el ancho que necesita, o el precio pisa la etiqueta.
local function reserveWidth(left, right, head)
    if not (left.GetStringWidth and right.GetStringWidth and left.SetText) then return end
    left:SetText(head)
    local base = left:GetStringWidth()
    left:SetText(head .. string.rep(" ", 10))
    local perSpace = ((left:GetStringWidth() or base) - (base or 0)) / 10
    local needed = right:GetStringWidth()
    if not (perSpace and perSpace > 0 and needed) then left:SetText(head); return end
    left:SetText(head .. string.rep(" ", math.ceil((needed + 16) / perSpace)))
end

-- El «Precio de venta» del juego se pasa a la columna derecha de su misma línea, igual que los
-- precios de GoldPilot, para que se lean alineados. Puede venir con un marco de dinero aparte o como
-- texto con las monedas dentro; si no es ninguno de los dos no se toca nada.
local function alignSellPrice(tooltip, unitCopper)
    local label = _G.SELL_PRICE
    if type(label) ~= "string" or not tooltip.GetName or not tooltip.NumLines then return end
    local name = tooltip:GetName()
    if not name then return end
    local frames = tonumber(tooltip.shownMoneyFrames) or 0
    for index = 1, tooltip:NumLines() do
        local left, right = _G[name .. "TextLeft" .. index], _G[name .. "TextRight" .. index]
        local text = left and left.GetText and left:GetText()
        if right and type(text) == "string" and string.find(text, label, 1, true) then
            for number = 1, frames do
                local money = _G[name .. "MoneyFrame" .. number]
                local copper = money and money.IsShown and money:IsShown() and tonumber(money.staticMoney)
                if copper then
                    right:SetText(padRight(addon.Theme.money(unitCopper or copper)))
                    right:SetTextColor(1, 1, 1)
                    right:Show()
                    money:Hide()
                    reserveWidth(left, right, (string.gsub(text, "%s+$", "")))
                    if tooltip.Show then tooltip:Show() end
                    return
                end
            end
            local head, tail = string.match(text, "^(.-:)%s*(.-)%s*$")
            if head and tail and string.find(tail, "%d") and left.SetText then
                left:SetText(head)
                right:SetText(padRight(unitCopper and addon.Theme.money(unitCopper) or tail))
                right:SetTextColor(1, 1, 1)
                right:Show()
                reserveWidth(left, right, head)
                -- Sin volver a medir, el cuadro se queda estrecho y el precio pisa el texto.
                if tooltip.Show then tooltip:Show() end
            end
            return
        end
    end
end

-- Unidades de la pila sobre la que está el ratón (bolsas): el «Precio de venta» del juego suma toda
-- la pila y aquí se enseña por unidad, con el total de la pila al mantener Mayús. Sin pila, 1.
local function stackCount(tooltip, itemID)
    local owner = tooltip.GetOwner and tooltip:GetOwner()
    local container = rawget(_G, "C_Container")
    if type(owner) ~= "table" or type(container) ~= "table" or type(container.GetContainerItemInfo) ~= "function" then return 1 end
    local bag, slot
    if type(owner.GetBagID) == "function" and type(owner.GetID) == "function" then
        bag, slot = owner:GetBagID(), owner:GetID()
    elseif type(owner.GetParent) == "function" and type(owner.GetID) == "function" then
        local parent = owner:GetParent()
        bag, slot = parent and parent.GetID and parent:GetID(), owner:GetID()
    end
    if bag == nil or slot == nil then return 1 end
    local ok, info = pcall(container.GetContainerItemInfo, bag, slot)
    local count = ok and type(info) == "table" and info.itemID == itemID and tonumber(info.stackCount) or 1
    return count > 1 and count or 1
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
    local count = stackCount(tooltip, itemID)
    -- El juego suma la pila; el precio de venta se enseña por unidad, como la subasta.
    pcall(alignSellPrice, tooltip, count > 1 and tonumber(vendor) or nil)
    local ref = value.ref
    local stale = not ref and value.why and value.why.reason == "stale" and value.why.best or nil
    local shown = ref or stale
    local appPrice = shown and shown.class == "EXT" and shown or nil
    local fields = fieldSettings()
    local L = addon.L
    local dim = "|cff8a8a8a"
    local expanded = IsShiftKeyDown and IsShiftKeyDown()
    local inventory = inventoryInfo(db, key)

    local function emitRows(rows)
        -- Los precios llevan la etiqueta a la izquierda y el importe a la derecha, como el «Precio de
        -- venta» del juego; el resto de datos, en una sola línea.
        for _, entry in ipairs(rows) do
            local c = entry[3] or { 1, 1, 1 }
            if entry.right and tooltip.AddDoubleLine then
                tooltip:AddDoubleLine(entry[1] .. ":", padRight(entry[2]), c[1], c[2], c[3], c[1], c[2], c[3])
            else
                tooltip:AddLine(entry[1] .. ": " .. entry[2], c[1], c[2], c[3])
            end
        end
    end

    local function compactQuantityRows()
        local rows = {}
        if not inventory or countsShownElsewhere() then return rows end
        local own = tostring(inventory.own)
        if inventory.ownBank > 0 then own = own .. " " .. string.format(L.TOOLTIP_BANK, inventory.ownBank) end
        rows[#rows + 1] = { L.TOOLTIP_ROW_HAVE, own }
        if inventory.total ~= inventory.own then rows[#rows + 1] = { L.TOOLTIP_ROW_ACCOUNT, tostring(inventory.total) } end
        if expanded then
            for _, entry in ipairs(inventory.breakdown) do
                rows[#rows + 1] = { classColored(entry.name, entry.class), L.INVENTORY_BAGS .. " " .. entry.bags .. " · " .. L.INVENTORY_BANK .. " " .. entry.bank }
            end
        end
        return rows
    end

    -- Las cantidades van en un bloque propio, separado de los precios.
    local function emitQuantities()
        local rows = compactQuantityRows()
        if #rows == 0 then return end
        tooltip:AddLine(" ")
        emitRows(rows)
    end

    if bound then
        -- Ligado: solo se puede vender al vendedor, y el juego ya pone su precio.
        emitQuantities()
        if badges then tooltip:AddLine(badges, 1, 1, 1) end
        return
    end

    local hasPrice = observation or vendor or appPrice
    if not hasPrice then
        emitQuantities()
        if badges then tooltip:AddLine(badges, 1, 1, 1) end
        return
    end
    local cut = db.houses and db.houses[houseKey] and db.houses[houseKey].cut
    local recommendation = addon.Advisor.recommend(vendor, ref and ref.price, cut)

    local function dimmed(text) return dim .. text .. "|r" end
    local function money(copper, isStale)
        return isStale and dimmed(addon.Theme.money(copper)) or addon.Theme.money(copper)
    end

    -- «Subasta» va justo debajo del «Precio de venta» del juego para compararlos; si la subasta es la
    -- mejor opción, en verde.
    local old = not ref or valueKey ~= key
    local mainText, lastText
    if fields.median then
        local price = shown and shown.price or (observation and observation.p50)
        if price then mainText = money(price, old) end
    end
    if observation and fields.last then lastText = money(observation.min, old or appPrice ~= nil) end
    if not mainText and lastText then mainText = lastText end
    local best = fields.advice and ref and recommendation.action or nil
    local green = { 0.35, 0.9, 0.4 }
    local compact = {}
    if mainText then
        compact[#compact + 1] = { L.TOOLTIP_AUCTION, mainText, best == "auction" and green or nil, right = true }
    elseif fields.last or fields.median then
        compact[#compact + 1] = { L.TOOLTIP_AUCTION, dimmed(L.TOOLTIP_NO_AUCTION), right = true }
    end
    -- Con Mayús solo se añade el último precio visto, además de la mediana ya mostrada.
    if expanded and lastText and fields.median then
        compact[#compact + 1] = { L.TOOLTIP_ROW_LAST, lastText, right = true }
    end
    -- Con Mayús y una pila, el total de la pila (venta y subasta) además del precio por unidad.
    if expanded and count > 1 then
        local mainPrice = (fields.median and (shown and shown.price or (observation and observation.p50)))
            or (fields.last and observation and observation.min) or nil
        if vendor then
            compact[#compact + 1] = { L.TOOLTIP_ROW_VENDOR .. " ×" .. count, addon.Theme.money(vendor * count), right = true }
        end
        if mainPrice then
            compact[#compact + 1] = { L.TOOLTIP_AUCTION .. " ×" .. count, money(mainPrice * count, old), right = true }
        end
    end
    emitRows(compact)
    emitQuantities()
    if badges then tooltip:AddLine(badges, 1, 1, 1) end
end

function Tooltip:addUnit(tooltip, data, unit)
    if not tooltip or (tooltip.IsForbidden and tooltip:IsForbidden()) or inCombat() or addon.safeMode then return end
    local settings = GoldPilotDB and GoldPilotDB.settings
    if settings and (settings.tooltip == false or settings.mobLoot == false) then return end
    if type(unit) ~= "string" and tooltip.GetUnit then
        local ok, _, value = pcall(tooltip.GetUnit, tooltip)
        if ok then unit = value end
    end
    if type(unit) ~= "string" then unit = type(data) == "table" and data.unit or nil end
    if type(unit) ~= "string" then return end
    if type(UnitIsPlayer) == "function" then
        local ok, player = pcall(UnitIsPlayer, unit)
        if ok and player then return end
    end
    if type(UnitGUID) ~= "function" then return end
    local ok, guid = pcall(UnitGUID, unit)
    if not ok or type(guid) ~= "string" then return end
    local index, mobID = 0, nil
    if string.match(guid, "^Creature%-") then
        for part in string.gmatch(guid, "[^-]+") do
            index = index + 1
            if index == 6 then mobID = tonumber(part); break end
        end
    end
    if not mobID then return end
    local db = GoldPilotDB or {}
    local average, n = addon.MobLoot.average(db, mobID, function(key)
        local vendor = addon.Valuation.vendor(key)
        return vendor and vendor.price
    end)
    if not average or n < 3 then return end
    local nowOk, now = addon.Compat.call("time")
    if not nowOk or not tonumber(now) then return end
    local houseKey = addon.AuctionHouse.houseKey()
    local entry = db.mobLoot and db.mobLoot[mobID]
    local house = db.houses and db.houses[houseKey]
    local cut = house and tonumber(house.cut) or addon.Sell and addon.Sell.CUT or 0.05
    local auctionTotal, hasReference = tonumber(entry.coin) or 0, false
    for key, amount in pairs(type(entry.items) == "table" and entry.items or {}) do
        local vendor = addon.Valuation.vendor(key)
        local price = vendor and vendor.price or 0
        local value = addon.ItemData.auctionable(addon.ItemKey.itemID(key)) ~= false
            and addon.Valuation.value(db, houseKey, key, now) or nil
        -- Neto de comisión, y lo que valga más al vendedor se cuenta a ese precio.
        if value and value.ref and value.ref.price * (1 - cut) > price then
            price, hasReference = value.ref.price * (1 - cut), true
        end
        auctionTotal = auctionTotal + price * (tonumber(amount) or 0)
    end
    local auctionAverage = auctionTotal / n
    tooltip:AddLine(string.format(addon.L.TOOLTIP_MOB_LOOT, addon.Theme.money(average), n))
    if hasReference and math.abs(auctionAverage - average) > 0.5 then
        tooltip:AddLine("|cff8a8a8a" .. string.format(addon.L.TOOLTIP_MOB_LOOT_AUCTION, addon.Theme.money(auctionAverage)) .. "|r", 0.54, 0.54, 0.54)
    end
end

addon.Modules:register("tooltip", {
    onEnable = function()
        -- Dentro de Uniframe se usa su repartidor común de tooltips: un solo gancho para todos.
        local central = _G.Uniframe and _G.Uniframe.Tooltip
        if type(central) == "table" and type(central.Register) == "function" then
            central:Register("goldpilot:prices", { kind = "item", priority = 30, handler = function(tooltip, context)
                Tooltip:add(tooltip, context and context.data)
            end })
            central:Register("goldpilot:mob-loot", { kind = "unit", priority = 30, handler = function(tooltip, context)
                Tooltip:addUnit(tooltip, context and context.data, context and context.unit)
            end })
            return
        end
        if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data) Tooltip:add(tooltip, data) end)
            if Enum.TooltipDataType.Unit then
                TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip, data) Tooltip:addUnit(tooltip, data) end)
            end
        elseif GameTooltip and GameTooltip.HookScript then
            GameTooltip:HookScript("OnTooltipSetItem", function(tooltip) Tooltip:add(tooltip) end)
        end
    end,
})
