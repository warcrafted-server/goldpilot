return {
    ["los enlaces identifican objetos y variantes por bonificación"] = function(addon)
        local key = addon.ItemKey.fromLink
        assert(key("item:15520::::::::16:1489::1:1:12726:1:28:5237:::::", true) == "15520:12726")
        assert(key("item:10057::::::::16:1489:::1:12747::::::", true) == "10057:12747")
        assert(key("item:10057::::::::16:1489::1:1:12747:1:28:5239:::::", true) == "10057:12747")
        assert(key("|cffa335ee|Hitem:15520::::::::16:1489::1:1:12726:1:28:5237:::::|h[Item]|h|r", true) == "15520:12726")
        assert(key("item:12345:::::::::::::", true) == 12345)
        assert(key("item:12345::::::::::::2:9:4", false) == 12345)
        assert(key("item:12345::::::::::::2:9:4", true) == "12345:4-9")
        assert(key("not an item", true) == nil and key("item:nope", true) == nil)
        assert(addon.ItemKey.itemID("15520:12726") == 15520 and addon.ItemKey.itemID(10057) == 10057)
        assert(addon.ItemKey.itemID("id:15520") == nil)
    end,
    ["isGear distingue arma y armadura y no cachea datos desconocidos"] = function(addon, mock)
        C_Item, GetItemInfoInstant = nil, nil
        assert(not addon.ItemKey.isGear(990001))
        mock.items[990001] = { class = 2 }
        mock.items[990002] = { class = 4 }
        mock.items[990003] = { class = 7 }
        C_Item = { GetItemInfoInstant = function(itemID)
            local item = mock.items[itemID]
            return itemID, 4, 1, "INVTYPE_HEAD", 1, item and item.class or 7
        end }
        assert(addon.ItemKey.isGear(990001) and addon.ItemKey.isGear(990002))
        assert(not addon.ItemKey.isGear(990003))
        C_Item = { GetItemInfoInstant = function() return 990004, 4, 1, "INVTYPE_HEAD", 1, 4 end }
        assert(addon.ItemKey.isGear(990004))
    end,
    ["fromLink distingue sufijo aleatorio en equipo y conserva el formato de bonuses"] = function(addon)
        local key = addon.ItemKey.fromLink
        assert(key("item:15520::::::12726", true) == "15520:s12726")
        assert(key("item:15520::::::12726", false) == 15520)
        assert(key("item:15520::::::12726:0:0:0:0:0:1:5237", true) == "15520:s12726:5237")
        assert(key("item:15520::::::12726:0:0:0:0:0:2:5237:1489", true) == "15520:s12726:1489-5237")
        assert(key("item:15520::::::0:0:0:0:0:0:1:5237", true) == "15520:5237")
        assert(key("item:15520::::::::16:1489::1:1:12726:1:28:5237:::::", true) == "15520:12726")
        assert(addon.ItemKey.itemID("15520:s12726") == 15520)
        assert(addon.ItemKey.itemID("15520:s12726:1489-5237") == 15520)
    end,
}
