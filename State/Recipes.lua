local _, addon = ...

-- Recetas aprendidas de cada profesión, con sus reactivos y su producto. La API de profesiones
-- (C_TradeSkillUI) solo responde con la ventana de la profesión abierta, así que al abrirla se
-- guarda lo necesario en GoldPilotDB.chars[personaje].recipes[profesión] para valorarlo después
-- (Engine/Crafting). Solo se guardan las que ya sabes y que dan un objeto.
local Recipes = {}
addon.Recipes = Recipes

local OWNER = "recipes"
local BATCH = 40         -- recetas por trozo, para no bloquear el fotograma
local MIN_GAP = 5        -- segundos entre dos capturas por actualizaciones de la lista
local token, lastCapture = 0, 0

local function inCombat()
    local ok, value = addon.Compat.call("InCombatLockdown")
    return ok and value == true
end

local function call(path, ...)
    local ok, value = addon.Compat.call(path, ...)
    if ok then return value end
end

local function now()
    local ok, value = addon.Compat.call("time")
    return ok and tonumber(value) or 0
end

local function characterKey()
    local _, name = addon.Compat.call("UnitName", "player")
    if type(name) ~= "string" or name == "" then name = "unknown" end
    return name
end

-- Una receta guardada: { n = nombre, o = objeto producido, q = unidades, qm = unidades máximas (si
-- varía), r = { { q, ids = {...} } },
-- d = dificultad (0 naranja, 1 amarilla, 2 verde, 3 gris), u = sube habilidad, t = nivel en que es gris }.
-- Cada ranura de reactivo admite varios objetos alternativos (calidades); se guardan todos.
-- nil si la receta no se puede valorar (sin producto o con un reactivo que no es un objeto).
function Recipes.parse(info, schematic)
    if type(info) ~= "table" or type(schematic) ~= "table" then return nil end
    local output = tonumber(schematic.outputItemID)
    if not output or output < 1 then return nil end
    local reagents = {}
    for _, slot in ipairs(type(schematic.reagentSlotSchematics) == "table" and schematic.reagentSlotSchematics or {}) do
        if type(slot) == "table" and slot.required ~= false then
            local ids = {}
            for _, reagent in ipairs(type(slot.reagents) == "table" and slot.reagents or {}) do
                local itemID = type(reagent) == "table" and tonumber(reagent.itemID)
                if itemID and itemID > 0 then ids[#ids + 1] = itemID end
            end
            local quantity = tonumber(slot.quantityRequired)
            if #ids == 0 or not quantity or quantity < 1 then return nil end
            reagents[#reagents + 1] = { q = quantity, ids = ids }
        end
    end
    if #reagents == 0 then return nil end
    local quantity = math.max(1, tonumber(schematic.quantityMin) or 1)
    local quantityMax = tonumber(schematic.quantityMax)
    if quantityMax and quantityMax <= quantity then quantityMax = nil end
    return {
        n = type(info.name) == "string" and string.sub(info.name, 1, 80) or nil,
        o = output,
        q = quantity,
        qm = quantityMax,
        r = reagents,
        d = tonumber(info.relativeDifficulty),
        u = info.canSkillUp == true or nil,
        t = tonumber(info.maxTrivialLevel),
    }
end

local function store(base, list)
    GoldPilotDB = GoldPilotDB or {}
    GoldPilotDB.chars = GoldPilotDB.chars or {}
    local key = characterKey()
    local char = GoldPilotDB.chars[key]
    if type(char) ~= "table" then char = {}; GoldPilotDB.chars[key] = char end
    if type(char.recipes) ~= "table" then char.recipes = {} end
    local professionKey = tostring(base.professionID or base.professionName)
    char.recipes[professionKey] = {
        name = base.professionName, skill = tonumber(base.skillLevel), max = tonumber(base.maxSkillLevel),
        t = now(), list = list,
    }
    if addon.Crafting then addon.Crafting.forgetReagents() end
    addon.Events:send("GOLDPILOT_RECIPES_CHANGED", key, professionKey)
end

-- Lee las recetas de la profesión abierta por trozos y las guarda al terminar.
function Recipes.capture()
    if inCombat() then return false end
    local base = call("C_TradeSkillUI.GetBaseProfessionInfo")
    local ids = call("C_TradeSkillUI.GetAllRecipeIDs")
    if type(base) ~= "table" or not (base.professionID or base.professionName) or type(ids) ~= "table" then
        return false
    end
    local queue = {}
    for _, id in pairs(ids) do
        local number = tonumber(id)
        if number then queue[#queue + 1] = number end
    end
    table.sort(queue)
    token = token + 1
    local mine = token
    lastCapture = now()
    local list, index = {}, 1

    local function step()
        if mine ~= token or inCombat() then return end
        local stop = math.min(#queue, index + BATCH - 1)
        for i = index, stop do
            local id = queue[i]
            local info = call("C_TradeSkillUI.GetRecipeInfo", id)
            if type(info) == "table" and info.learned == true then
                local parsed = Recipes.parse(info, call("C_TradeSkillUI.GetRecipeSchematic", id, false))
                if parsed then list[id] = parsed end
            end
        end
        index = stop + 1
        if index <= #queue then
            addon.Timer.after(0.05, step, OWNER)
        else
            store(base, list)
        end
    end
    step()
    return true
end

-- Recetas guardadas de un personaje (por defecto, el actual): { [clave de profesión] = {...} }.
function Recipes.saved(character)
    local db = GoldPilotDB
    local char = type(db) == "table" and type(db.chars) == "table" and db.chars[character or characterKey()]
    return type(char) == "table" and type(char.recipes) == "table" and char.recipes or {}
end

addon.Modules:register("recipes", {
    onEnable = function()
        addon.Events:subscribe(OWNER, "TRADE_SKILL_SHOW", function() Recipes.capture() end, 0.5)
        addon.Events:subscribe(OWNER, "TRADE_SKILL_LIST_UPDATE", function()
            if now() - lastCapture >= MIN_GAP then Recipes.capture() end
        end, 2)
    end,
})

return Recipes
