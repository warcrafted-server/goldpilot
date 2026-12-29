return {
    ["bags save conserva recetas, banco y demas campos previos"] = function(addon)
        UnitName = function() return "Ana" end
        GetMoney = function() return 4321 end
        time = function() return 500 end
        C_Container = {
            GetContainerNumSlots = function() return 0 end,
            GetContainerItemInfo = function() end,
        }
        local recipes = { ["165"] = { name = "Peletería", list = { [10] = { o = 500, r = { { q = 1, ids = { 4234 } } } } } } }
        local bank = { [4234] = 7, ["4234:222"] = 2 }
        GoldPilotDB = { chars = { Ana = { recipes = recipes, bank = bank, bankBound = { [4234] = 1 }, bankSeen = 90,
            money = 10, bags = { [1] = 1 }, bound = {}, equipped = {}, seen = 1 } } }
        addon.Bags.scan = function() return { [4234] = 2 }, { [4234] = 1 } end
        addon.Bags.scanEquipped = function() return { [99] = 1 } end
        for _, module in ipairs(addon.Modules.registered) do
            if module.name == "bags" then module.onEnable() end
        end
        local char = GoldPilotDB.chars.Ana
        assert(char.recipes == recipes, "las recetas guardadas siguen ahí")
        assert(char.bank == bank and char.bankBound[4234] == 1 and char.bankSeen == 90, "el banco se conserva")
        assert(char.money == 4321 and char.bags[4234] == 2 and char.bound[4234] == 1 and char.seen == 500
            and char.equipped[99] == 1, "solo se sobrescriben dinero, bolsas, ligados, equipo y fecha")
    end,
    ["el banco se vuelve a leer al mover objetos y nunca después de cerrarlo"] = function(addon, mock)
        UnitName = function() return "Ana" end
        local inBank = 5
        C_Container = {
            GetContainerNumSlots = function(bag) return bag == -1 and 1 or 0 end,
            GetContainerItemInfo = function(bag)
                if bag == -1 and inBank > 0 then return { itemID = 4234, stackCount = inBank } end
            end,
        }
        GoldPilotDB = {}
        addon.Modules:enableAll()
        mock.flushTimers()
        assert(GoldPilotDB.chars.Ana.bank == nil, "sin abrirlo no se lee")
        mock.fire("BANKFRAME_OPENED"); mock.flushTimers()
        assert(GoldPilotDB.chars.Ana.bank[4234] == 5)
        inBank = 2
        mock.fire("BAG_UPDATE_DELAYED"); mock.flushTimers()
        assert(GoldPilotDB.chars.Ana.bank[4234] == 2, "se nota lo que se saca")
        mock.fire("PLAYERBANKSLOTS_CHANGED")
        mock.fire("BANKFRAME_CLOSED")
        inBank = 0
        mock.flushTimers()
        assert(GoldPilotDB.chars.Ana.bank[4234] == 2, "la lectura pendiente no lo vacía al cerrar")
    end,
}
