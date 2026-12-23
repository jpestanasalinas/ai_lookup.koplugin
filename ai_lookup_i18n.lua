--[[--
ai_lookup_i18n.lua — traducciones propias del plugin.

El texto base esta en ingles y cada idioma tiene su archivo l10n/<codigo>.po,
con el codigo que usa KOReader ("es", "pt_BR"...). Lo que no este traducido ahi
se busca en las traducciones de KOReader.

Se usa igual que gettext: local _ = require("ai_lookup_i18n"); _("Text").

El nombre lleva el prefijo del plugin porque require() comparte los modulos
entre todos los plugins.
--]]

local gettext = require("gettext")

local L10N_DIR = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./") .. "l10n/"

local ESCAPES = { n = "\n", t = "\t", r = "\r" }

-- Contenido de una cadena entre comillas de un .po, o nil si no la hay.
local function unquote(text)
    local body = text:match('^%s*"(.*)"%s*$')
    if not body then
        return nil
    end
    return (body:gsub("\\(.)", function(c)
        return ESCAPES[c] or c
    end))
end

-- Devuelve la tabla msgid -> msgstr del archivo, vacia si no existe. Se omiten
-- las entradas sin traducir y las marcadas como "fuzzy". No admite msgctxt ni
-- plurales, que el plugin no usa.
local function loadPo(path)
    local translations = {}
    local file = io.open(path, "r")
    if not file then
        return translations
    end

    local msgid, msgstr, field
    local fuzzy = false
    local function add()
        if msgid and msgid ~= "" and msgstr and msgstr ~= "" and not fuzzy then
            translations[msgid] = msgstr
        end
        msgid, msgstr, field, fuzzy = nil, nil, nil, false
    end

    for line in file:lines() do
        line = line:gsub("\r$", "")
        local keyword, rest = line:match("^(msg%a+)%s+(.*)$")
        if keyword == "msgid" then
            msgid, field = unquote(rest), "msgid"
        elseif keyword == "msgstr" then
            msgstr, field = unquote(rest), "msgstr"
        elseif line:match('^%s*"') then
            -- Continuacion de la cadena anterior.
            local text = unquote(line) or ""
            if field == "msgid" then
                msgid = msgid .. text
            elseif field == "msgstr" then
                msgstr = msgstr .. text
            end
        elseif line:match("^%s*$") then
            add()
        elseif line:match("^#,.*fuzzy") then
            fuzzy = true
        end
    end
    add()
    file:close()
    return translations
end

-- Traducciones ya leidas, por codigo de idioma.
local loaded = {}

local function translationsFor(language)
    if not loaded[language] then
        local translations = loadPo(L10N_DIR .. language .. ".po")
        -- "es_AR" sin archivo propio usa "es".
        local base = language:match("^(%a+)_")
        if base and next(translations) == nil then
            translations = loadPo(L10N_DIR .. base .. ".po")
        end
        loaded[language] = translations
    end
    return loaded[language]
end

return function(msgid)
    local language = gettext.current_lang
    if type(language) == "string" then
        -- Sin la codificacion: "es_ES.utf8" -> "es_ES".
        language = language:match("^[%a_]+")
        local translation = language and translationsFor(language)[msgid]
        if translation then
            return translation
        end
    end
    return gettext(msgid)
end
