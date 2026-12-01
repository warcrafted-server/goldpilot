local function setup(addon)
    UnitFactionGroup = function() return "Horde" end
    time = function() return 500000 end
    local sent = {}
    C_AuctionHouse = {
        MakeItemKey = function(id) return { itemID = id } end,
        SendSearchQuery = function(key) sent[#sent + 1] = key.itemID end,
        GetAuctionHouseCut = function() return 0.05 end,
    }
    GoldPilotDB = { settings = { fullScan = false } }
    addon.Modules:enableAll()
    return sent
end

return {
    ["scanner deja pasar la cola de fondo solo sin consultas en vivo ni escaneo"] = function(addon, mock)
        local sent = setup(addon)
        mock.fire("AUCTION_HOUSE_SHOW")
        local scanner = addon.Scanner
        assert(scanner:search(25, { itemID = 25 }) == true and sent[#sent] == 25)
        assert(scanner:search(26, { itemID = 26 }) == nil, "una búsqueda a la vez")
        scanner:release(25)
        scanner.inProgress = true
        assert(scanner:search(26, { itemID = 26 }) == nil, "espera al escaneo completo")
        scanner.inProgress = false
        scanner.wanted = { 99 }
        assert(scanner:search(26, { itemID = 26 }) == nil, "lo vivo va antes")
        scanner.wanted = {}
        C_AuctionHouse.SendSearchQuery = function() error("rechazada") end
        assert(scanner:search(26, { itemID = 26 }) == false, "el envío rechazado se distingue")
        mock.fire("AUCTION_HOUSE_CLOSED")
    end,
    ["scanner guarda el resultado en vivo por variante para Mis subastas"] = function(addon, mock)
        setup(addon)
        C_AuctionHouse.GetNumItemSearchResults = function() return 3 end
        C_AuctionHouse.GetItemSearchResultInfo = function(_, index)
            return ({
                { buyoutAmount = 500, quantity = 1, itemLink = "item:40::::::::::::1:7", auctionID = 1 },
                { buyoutAmount = 300, quantity = 1, itemLink = "item:40::::::::::::1:8", auctionID = 2 },
                { buyoutAmount = 200, quantity = 1, itemLink = "item:40::::::::::::1:8", auctionID = 3, containsOwnerItem = true },
            })[index]
        end
        mock.fire("AUCTION_HOUSE_SHOW")
        addon.Scanner:watch({ 40 })
        mock.fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 40 })
        local live = addon.Scanner.liveFor(40, 500000)
        assert(live and live.min == 300 and live.next == 500, "sin contar el anuncio propio")
        assert(live.variants["40:7"].min == 500 and live.variants["40:8"].min == 300)
        assert(addon.Scanner.liveFor(40, 500000 + 61) == nil, "caduca al minuto")
        C_AuctionHouse.GetNumItemSearchResults = function() return 0 end
        addon.Scanner:watch({ 40 }, true)
        mock.fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 40 })
        assert(addon.Scanner.liveFor(40, 500000).gone)
        mock.fire("AUCTION_HOUSE_CLOSED")
        assert(addon.Scanner.liveFor(40, 500000) == nil, "cerrar la subasta olvida lo vivo")
    end,
    ["scanner busca por nombre la clave real de un equipo con variantes"] = function(addon, mock)
        setup(addon)
        local keys, browsed = {}, {}
        C_AuctionHouse.SendSearchQuery = function(key) keys[#keys + 1] = key end
        C_AuctionHouse.SendBrowseQuery = function(query) browsed[#browsed + 1] = query.searchString end
        C_AuctionHouse.GetNumItemSearchResults = function() return 0 end
        C_AuctionHouse.GetBrowseResults = function()
            return {
                { itemKey = { itemID = 41, itemSuffix = 7 }, minPrice = 4000 },
                { itemKey = { itemID = 41, itemSuffix = 9 }, minPrice = 3000 },
                { itemKey = { itemID = 99 }, minPrice = 1 },
            }
        end
        addon.Vendor.info[41] = { name = "Hacha", level = 20, quality = 2 }
        addon.Vendor.setCommodity(41, false)
        mock.fire("AUCTION_HOUSE_SHOW")
        addon.Scanner:watch({ 41 })
        assert(#keys == 1 and keys[1].itemID == 41 and not keys[1].itemSuffix)
        mock.fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 41, itemLevel = 20 })
        mock.flushTimers()
        assert(#browsed == 1 and browsed[1] == "Hacha" and addon.Scanner.finding == 41)
        assert(addon.Scanner:liveDue(), "la cola de fondo espera a la búsqueda por nombre")
        mock.fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
        assert(addon.Scanner.finding == nil and addon.Vendor.keys[41].itemSuffix == 9, "la variante más barata")
        assert(#keys == 2 and keys[2].itemSuffix == 9, "se vuelve a buscar con la clave real")
        mock.fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 41, itemSuffix = 9 })
        mock.flushTimers()
        assert(#browsed == 1, "con la clave real, sin anuncios es que se ha vendido")
    end,
    ["scanner refresca tras una compra cancelada sin esperar a la cola de fondo"] = function(addon, mock)
        local sent = setup(addon)
        C_AuctionHouse.StartCommoditiesPurchase = function() return true end
        addon.Modules:enableAll()
        mock.fire("AUCTION_HOUSE_SHOW")
        C_AuctionHouse.StartCommoditiesPurchase(60, 1)
        assert(addon.AuctionHouse:busy(), "la cola de fondo espera a la compra")
        addon.Scanner:watch({ 60 }, true)
        assert(sent[#sent] == 60, "la comprobación tras cancelar no espera")
    end,
    ["scanner no busca con la ficha de venta de Blizzard abierta"] = function(addon, mock)
        local sent = setup(addon)
        local sell = CreateFrame("Frame")
        AuctionHouseFrame = { ItemSellFrame = sell }
        mock.fire("AUCTION_HOUSE_SHOW")
        addon.Scanner:watch({ 50 })
        assert(#sent == 0, "espera mientras se publica")
        sell:Hide()
        mock.flushTimers()
        assert(sent[#sent] == 50, "sigue al cerrar la ficha")
        AuctionHouseFrame = nil
    end,
}
