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

local function slot(quantity, ...)
    local reagents = {}
    for _, id in ipairs({ ... }) do reagents[#reagents + 1] = { itemID = id } end
    return { required = true, quantityRequired = quantity, reagents = reagents }
end

return {
    ["recipes guarda solo las recetas aprendidas que dan un objeto, con sus reactivos"] = function(addon, mock)
        local recipes = {
            [10] = { info = { name = "Capa de montañero", learned = true, relativeDifficulty = 1, canSkillUp = true, maxTrivialLevel = 160 },
                schematic = { outputItemID = 500, quantityMin = 1, reagentSlotSchematics = { slot(5, 4234), slot(2, 8170, 8171),
                    { required = false, quantityRequired = 1, reagents = { { itemID = 999 } } } } } },
            [11] = { info = { name = "Sin aprender", learned = false }, schematic = { outputItemID = 501, reagentSlotSchematics = { slot(1, 1) } } },
            [12] = { info = { name = "Encantamiento", learned = true }, schematic = { reagentSlotSchematics = { slot(1, 2) } } },
            [13] = { info = { name = "Reactivo raro", learned = true }, schematic = { outputItemID = 502, reagentSlotSchematics = { { required = true, quantityRequired = 1, reagents = {} } } } },
        }
        withGlobals({
            InCombatLockdown = function() return false end,
            time = function() return 1000 end,
            UnitName = function() return "Player" end,
            C_TradeSkillUI = {
                GetBaseProfessionInfo = function() return { professionID = 165, professionName = "Peletería", skillLevel = 148, maxSkillLevel = 225 } end,
                GetAllRecipeIDs = function() return { 13, 12, 11, 10 } end,
                GetRecipeInfo = function(id) return recipes[id].info end,
                GetRecipeSchematic = function(id) return recipes[id].schematic end,
            },
        }, function()
            addon.Modules:enableAll()
            local changed
            addon.Events:subscribe("test", "GOLDPILOT_RECIPES_CHANGED", function(...) changed = { ... } end)
            mock.fire("TRADE_SKILL_SHOW")
            mock.flushTimers()
            local saved = addon.Recipes.saved("Player")["165"]
            assert(saved and saved.name == "Peletería" and saved.skill == 148 and saved.max == 225 and saved.t == 1000)
            assert(saved.list[10] and not saved.list[11] and not saved.list[12] and not saved.list[13],
                "solo la aprendida con producto y reactivos válidos")
            local cape = saved.list[10]
            assert(cape.n == "Capa de montañero" and cape.o == 500 and cape.q == 1 and cape.d == 1 and cape.u == true and cape.t == 160)
            assert(#cape.r == 2 and cape.r[1].q == 5 and cape.r[1].ids[1] == 4234, "el reactivo opcional no cuenta")
            assert(cape.r[2].q == 2 and #cape.r[2].ids == 2 and cape.r[2].ids[2] == 8171, "calidades alternativas")
            assert(changed and changed[1] == "Player" and changed[2] == "165")
        end)
    end,

    ["recipes no lee nada en combate ni sin datos de la profesión"] = function(addon, mock)
        local calls = 0
        withGlobals({
            InCombatLockdown = function() return true end,
            time = function() return 1 end,
            UnitName = function() return "Player" end,
            C_TradeSkillUI = {
                GetBaseProfessionInfo = function() calls = calls + 1; return {} end,
                GetAllRecipeIDs = function() return { 1 } end,
                GetRecipeInfo = function() calls = calls + 1 end,
                GetRecipeSchematic = function() calls = calls + 1 end,
            },
        }, function()
            addon.Modules:enableAll()
            assert(addon.Recipes.capture() == false and calls == 0, "en combate no se consulta")
        end)
        withGlobals({
            InCombatLockdown = function() return false end,
            UnitName = function() return "Player" end,
            C_TradeSkillUI = {
                GetBaseProfessionInfo = function() return {} end,
                GetAllRecipeIDs = function() return { 1 } end,
                GetRecipeInfo = function() end,
                GetRecipeSchematic = function() end,
            },
        }, function()
            assert(addon.Recipes.capture() == false, "sin profesión abierta no se guarda nada")
            assert(next(addon.Recipes.saved("Player")) == nil)
        end)
    end,

    ["recipes guarda la cantidad máxima solo si supera la mínima"] = function(addon)
        local info = { name = "Receta variable", learned = true, relativeDifficulty = 0, canSkillUp = true, maxTrivialLevel = 100 }
        local function schematic(minimum, maximum)
            return { outputItemID = 500, quantityMin = minimum, quantityMax = maximum, reagentSlotSchematics = { slot(1, 1) } }
        end
        local varying = addon.Recipes.parse(info, schematic(1, 3))
        assert(varying.q == 1 and varying.qm == 3, "guarda el máximo cuando supera la mínima")
        local fixed = addon.Recipes.parse(info, schematic(2, 2))
        assert(fixed.q == 2 and fixed.qm == nil, "si es igual no guarda qm")
        local noMax = addon.Recipes.parse(info, schematic(1))
        assert(noMax.q == 1 and noMax.qm == nil)
        local lower = addon.Recipes.parse(info, schematic(3, 2))
        assert(lower.q == 3 and lower.qm == nil, "un máximo menor que la mínima no se guarda")
    end,
}
