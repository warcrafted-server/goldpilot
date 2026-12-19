local _, addon = ...

-- Tarifa real del depósito de subasta por duración, medida con el juego:
-- GoldPilotDB.depositRates[duración] = { r = depósito / (precio de vendedor * cantidad), t = fecha }.
local DepositRates = {}
addon.DepositRates = DepositRates

DepositRates.MIN_DEPOSIT = 100

local DURATIONS = { 1, 2, 3 }
local DURATION_GLOBALS = { "AUCTION_DURATION_ONE", "AUCTION_DURATION_TWO", "AUCTION_DURATION_THREE" }
local DURATION_KEYS = { "DEPOSIT_DURATION_ONE", "DEPOSIT_DURATION_TWO", "DEPOSIT_DURATION_THREE" }

local function inCombat()
    local ok, value = addon.Compat.call("InCombatLockdown")
    return ok and value == true
end

local function now()
    local ok, value = addon.Compat.call("time")
    return ok and tonumber(value) or 0
end

local function validDuration(duration)
    duration = tonumber(duration)
    if duration == 1 or duration == 2 or duration == 3 then return duration end
end

function DepositRates.learn(duration, deposit, vendorUnit, quantity, minDeposit)
    duration = validDuration(duration)
    deposit, vendorUnit, quantity = tonumber(deposit), tonumber(vendorUnit), tonumber(quantity)
    if not duration or not deposit or deposit <= 0 then return nil end
    if not vendorUnit or vendorUnit <= 0 or not quantity or quantity <= 0 then return nil end
    minDeposit = tonumber(minDeposit)
    if minDeposit and deposit < minDeposit then return nil end
    local rate = deposit / (vendorUnit * quantity)
    if rate <= 0 then return nil end
    GoldPilotDB = GoldPilotDB or {}
    if type(GoldPilotDB.depositRates) ~= "table" then GoldPilotDB.depositRates = {} end
    GoldPilotDB.depositRates[duration] = { r = rate, t = now() }
    return rate
end

function DepositRates.rate(duration)
    duration = validDuration(duration)
    if not duration or type(GoldPilotDB) ~= "table" then return nil end
    local rates = GoldPilotDB.depositRates
    local entry = type(rates) == "table" and rates[duration] or nil
    local rate = type(entry) == "table" and tonumber(entry.r) or nil
    if rate and rate > 0 then return rate end
end

function DepositRates.label(duration)
    duration = validDuration(duration)
    if not duration then return "" end
    local global = _G[DURATION_GLOBALS[duration]]
    if type(global) == "string" and global ~= "" then return global end
    return addon.L and addon.L[DURATION_KEYS[duration]] or tostring(duration)
end

function DepositRates.percent(rate)
    rate = tonumber(rate)
    if not rate or rate <= 0 then return nil end
    local value = rate * 100
    local rounded = math.floor(value + 0.5)
    if math.abs(value - rounded) < 0.05 then return tostring(rounded) end
    local text = string.format("%.1f", value)
    if string.sub(text, -2) == ".0" then text = string.sub(text, 1, -3) end
    return text
end

local function bagIDs()
    local maxBag = tonumber(NUM_TOTAL_EQUIPPED_BAG_SLOTS) or 5
    local ids = {}
    for bag = 0, maxBag do ids[#ids + 1] = bag end
    return ids
end

local function itemInfo(itemID)
    local ok, name, _, _, _, _, _, _, stack, _, _, sellPrice = addon.Compat.call("C_Item.GetItemInfo", itemID)
    if not ok or name == nil then
        ok, name, _, _, _, _, _, _, stack, _, _, sellPrice = addon.Compat.call("GetItemInfo", itemID)
    end
    if not ok or name == nil then return nil end
    return tonumber(stack) or 1, tonumber(sellPrice)
end

-- Objeto no ligado de las bolsas que sea apilable y tenga precio de vendedor, prefiriendo el de
-- mayor valor por ranura (precio unitario x unidades) para que el deposito sea preciso.
local function bagCommodity()
    if not addon.Compat.has("C_Container.GetContainerNumSlots") or not addon.Compat.has("C_Container.GetContainerItemInfo") then
        return nil
    end
    local best
    for _, bag in ipairs(bagIDs()) do
        local slotsOk, slots = addon.Compat.call("C_Container.GetContainerNumSlots", bag)
        if slotsOk and tonumber(slots) then
            for slot = 1, tonumber(slots) do
                local infoOk, info = addon.Compat.call("C_Container.GetContainerItemInfo", bag, slot)
                if infoOk and type(info) == "table" and tonumber(info.itemID) and info.isBound ~= true then
                    local itemID = tonumber(info.itemID)
                    local count = tonumber(info.stackCount) or 0
                    if count > 0 then
                        local stack, sell = itemInfo(itemID)
                        if stack and stack > 1 and sell and sell > 0 then
                            local value = sell * count
                            if not best or value > best.value then
                                best = { itemID = itemID, sell = sell, count = count, value = value }
                            end
                        end
                    end
                end
            end
        end
    end
    if best then return best.itemID, best.sell, best.count end
end

local function measure()
    if inCombat() then return false end
    local itemID, vendorUnit, quantity = bagCommodity()
    if not itemID then return false end
    for _, duration in ipairs(DURATIONS) do
        local ok, deposit = addon.Compat.call("C_AuctionHouse.CalculateCommodityDeposit", itemID, duration, quantity)
        deposit = ok and tonumber(deposit) or nil
        if deposit and deposit >= DepositRates.MIN_DEPOSIT then
            DepositRates.learn(duration, deposit, vendorUnit, quantity)
        end
    end
    return true
end

function DepositRates.measure()
    local ok, result = pcall(measure)
    return ok and result == true
end

addon.Modules:register("deposit-rates", {
    onEnable = function()
        addon.Events:subscribe("deposit-rates", "AUCTION_HOUSE_SHOW", function()
            if inCombat() then return end
            addon.Timer.after(0.5, DepositRates.measure, "deposit-rates")
        end)
    end,
})

return DepositRates
