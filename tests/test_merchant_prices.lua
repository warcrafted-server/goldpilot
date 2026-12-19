local function withGlobals(values, callback)
    local old = {}
    for name, value in pairs(values) do
        old[name] = _G[name]
        _G[name] = value
    end
    local ok, err = pcall(callback)
    for name in pairs(values) do _G[name] = old[name] end
    if not ok then error(err) end
end

return {
    ["merchant-prices anota lo que cobra el vendedor por unidad, sin monedas especiales ni lo no comprable"] = function(addon, mock)
        local rows = {
            { name = "Hilo refinado", price = 50, stack = 1, avail = -1, link = "|Hitem:2320::::|h[Hilo]|h" },
            { name = "Tinte", price = 600, stack = 5, avail = 3, link = "|Hitem:2604::::|h[Tinte]|h" },
            { name = "Casco de honor", price = 900, stack = 1, avail = -1, extended = true, link = "|Hitem:111::::|h[Casco]|h" },
            { name = "Gratis", price = 0, stack = 1, avail = -1, link = "|Hitem:112::::|h[Gratis]|h" },
        }
        withGlobals({
            InCombatLockdown = function() return false end,
            time = function() return 2000 end,
            GetMerchantNumItems = function() return #rows end,
            GetMerchantItemInfo = function(i)
                local r = rows[i]
                return r.name, "tex", r.price, r.stack, r.avail, true, true, r.extended
            end,
            GetMerchantItemLink = function(i) return rows[i].link end,
        }, function()
            addon.Modules:enableAll()
            GoldPilotDB = GoldPilotDB or {}
            mock.fire("MERCHANT_SHOW")
            mock.flushTimers()
            local price, unlimited = addon.MerchantPrices.price(2320)
            assert(price == 50 and unlimited == true, "hilo: 50 cobres, ilimitado")
            price, unlimited = addon.MerchantPrices.price(2604)
            assert(price == 120 and unlimited == false, "tinte: 600 por 5 = 120 la unidad, stock limitado")
            assert(addon.MerchantPrices.price(111) == nil, "con moneda especial no se anota")
            assert(addon.MerchantPrices.price(112) == nil, "un precio nulo no es un precio")
            assert(addon.MerchantPrices.price(9999) == nil)
        end)
    end,

    ["merchant-prices usa la API nueva si existe y no lee en combate"] = function(addon, mock)
        local combat = true
        withGlobals({
            InCombatLockdown = function() return combat end,
            time = function() return 3000 end,
            GetMerchantNumItems = function() return 1 end,
            GetMerchantItemLink = function() return "|Hitem:2320::::|h[Hilo]|h" end,
            C_MerchantFrame = { GetItemInfo = function() return { price = 75, stackCount = 1, numAvailable = -1, isPurchasable = true } end },
        }, function()
            addon.Modules:enableAll()
            GoldPilotDB = GoldPilotDB or {}
            assert(addon.MerchantPrices.capture() == 0, "en combate no se lee")
            combat = false
            assert(addon.MerchantPrices.capture() == 1)
            assert(addon.MerchantPrices.price(2320) == 75)
        end)
    end,
}
