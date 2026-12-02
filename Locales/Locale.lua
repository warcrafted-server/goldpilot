local _, addon = ...
addon.L = {}
-- Un archivo por idioma registra sus textos; enGB y esMX usan los de enUS y esES.
addon.LocaleStrings = { enUS = {}, esES = {} }
local ALIASES = { enGB = "enUS", esMX = "esES" }

function addon.LocaleRegister(locale, values)
    local target = addon.LocaleStrings[locale] or {}
    addon.LocaleStrings[locale] = target
    for key, value in pairs(values) do target[key] = value end
end

function addon.LocaleSet(locale)
    locale = ALIASES[locale] or locale
    local strings = addon.LocaleStrings
    setmetatable(addon.L, { __index = function(_, key)
        local selected = strings[locale]
        return selected and selected[key] or strings.enUS[key] or "[" .. tostring(key) .. "]"
    end })
end

addon.LocaleSet(GetLocale and GetLocale() or "enUS")
