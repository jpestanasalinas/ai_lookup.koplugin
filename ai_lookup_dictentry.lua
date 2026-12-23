--[[--
ai_lookup_dictentry.lua — entrada de diccionario: lee el JSON del modelo y la compone en
HTML (para la ventana propia) o en texto plano (visor y portapapeles).

No depende de ningun widget de KOReader: el decodificador JSON se recibe como
parametro.
--]]

local MAX_SENSES = 3
local MAX_WORDS = 6

-- Etiquetas en el idioma de respuesta, en el orden: sinonimos, antonimos,
-- encabezado del sentido en contexto y abreviatura de "acepcion". Si el idioma
-- no esta en la tabla se usan las etiquetas en ingles.
local LABELS = {
    English = { "Syn.", "Ant.", "In this passage", "sense" },
    Spanish = { "Sin.", "Ant.", "En este pasaje", "acep." },
    French = { "Syn.", "Ant.", "Dans ce passage", "sens" },
    German = { "Syn.", "Ant.", "In dieser Textstelle", "Bed." },
    Italian = { "Sin.", "Contr.", "In questo passo", "acc." },
    Portuguese = { "Sin.", "Ant.", "Nesta passagem", "acep." },
    Dutch = { "Syn.", "Ant.", "In deze passage", "bet." },
    Polish = { "Syn.", "Ant.", "W tym fragmencie", "znacz." },
    Russian = { "Син.", "Ант.", "В этом отрывке", "знач." },
    Ukrainian = { "Син.", "Ант.", "У цьому уривку", "знач." },
    Turkish = { "Eş an.", "Zıt an.", "Bu bölümde", "anlam" },
    Arabic = { "مرادف", "ضد", "في هذا المقطع", "المعنى" },
    Chinese = { "同义", "反义", "本段中", "义项" },
    Japanese = { "類", "対", "この箇所では", "語義" },
    Korean = { "동의어", "반의어", "이 구절에서", "뜻" },
    Hindi = { "पर्याय", "विलोम", "इस अंश में", "अर्थ" },
    Catalan = { "Sin.", "Ant.", "En aquest passatge", "accep." },
    Galician = { "Sin.", "Ant.", "Neste pasaxe", "acep." },
    Basque = { "Sin.", "Ant.", "Pasarte honetan", "adiera" },
    Swedish = { "Syn.", "Mots.", "I detta avsnitt", "bet." },
    Norwegian = { "Syn.", "Ant.", "I dette avsnittet", "bet." },
    Danish = { "Syn.", "Ant.", "I dette afsnit", "bet." },
    Finnish = { "Syn.", "Vast.", "Tässä kohdassa", "merk." },
    Czech = { "Syn.", "Ant.", "V této pasáži", "význ." },
    Greek = { "Συν.", "Αντ.", "Σε αυτό το απόσπασμα", "σημ." },
    Romanian = { "Sin.", "Ant.", "În acest pasaj", "sens" },
    Hungarian = { "Szin.", "Ell.", "Ebben a részben", "jelentés" },
    Hebrew = { "נרדפות", "ניגודים", "בקטע זה", "משמעות" },
    Indonesian = { "Sin.", "Ant.", "Dalam bagian ini", "arti" },
    Vietnamese = { "Đồng nghĩa", "Trái nghĩa", "Trong đoạn này", "nghĩa" },
    Thai = { "คำพ้อง", "คำตรงข้าม", "ในข้อความนี้", "ความหมาย" },
}

local DictEntry = {}

DictEntry.SYSTEM_PROMPT = "You are a precise dictionary. "
    .. "Answer with a single valid JSON object and nothing else: no Markdown, "
    .. "no code fences, no comments."

-- Esqueleto que se incluye en el prompt. %1 es el idioma de respuesta, que
-- rellena quien construye el prompt.
DictEntry.SCHEMA = [[
{
  "headword": "dictionary (lemma) form of the selection, in the language of the book, not translated",
  "etymology": "brief origin, written in %1; empty string for phrases or if unsure",
  "senses": [
    {"pos": "abbreviated part of speech as used by %1 dictionaries; empty for phrases",
     "definition": "written in %1",
     "example": "short example in the language of the book"}
  ],
  "synonyms": ["in the language of the book"],
  "antonyms": ["in the language of the book"],
  "context": {"sense": 1, "explanation": "what it means in this passage, written in %1"}
}]]

-- Devuelve la cadena sin espacios sobrantes ni saltos de linea, o nil. Los
-- valores que no son cadenas (null incluido) se descartan.
local function clean(value)
    if type(value) ~= "string" then
        return nil
    end
    value = value:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if value == "" then
        return nil
    end
    return value
end

local function clean_list(value)
    local out = {}
    if type(value) == "table" then
        for _, item in ipairs(value) do
            local word = clean(item)
            if word and #out < MAX_WORDS then
                out[#out + 1] = word
            end
        end
    end
    return out
end

-- Devuelve la entrada normalizada, o nil si la respuesta no es una entrada
-- utilizable (en ese caso se muestra el texto tal cual).
function DictEntry.parse(text, decode)
    if type(text) ~= "string" then
        return nil
    end
    -- Algunos modelos rodean el JSON con texto o con ```: se toma solo el objeto.
    local object = text:match("{.*}")
    if not object then
        return nil
    end
    local ok, data = pcall(decode, object)
    if not ok or type(data) ~= "table" then
        return nil
    end

    local entry = {
        headword = clean(data.headword),
        etymology = clean(data.etymology),
        senses = {},
        synonyms = clean_list(data.synonyms),
        antonyms = clean_list(data.antonyms),
    }

    if type(data.senses) == "table" then
        for _, sense in ipairs(data.senses) do
            if type(sense) == "table" and #entry.senses < MAX_SENSES then
                local definition = clean(sense.definition)
                if definition then
                    entry.senses[#entry.senses + 1] = {
                        pos = clean(sense.pos),
                        definition = definition,
                        example = clean(sense.example),
                    }
                end
            end
        end
    end

    if type(data.context) == "table" then
        entry.context = clean(data.context.explanation)
        local number = tonumber(data.context.sense)
        -- Solo tiene sentido citar la acepcion si hay mas de una y existe.
        if number and #entry.senses > 1 and entry.senses[number] then
            entry.context_sense = number
        end
    end

    if not entry.headword or (#entry.senses == 0 and not entry.context) then
        return nil
    end
    return entry
end

local function escape_html(text)
    return (text:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

DictEntry.CSS = [[
@page { margin: 0; }
body { margin: 0; line-height: 1.3; font-family: serif; }
p { margin: 0 0 0.4em 0; }
.headword { font-size: 1.5em; font-weight: bold; margin: 0; }
.etymology { font-size: 0.85em; margin: 0 0 0.8em 0; }
.sense { padding-left: 1.2em; text-indent: -1.2em; }
.words { font-size: 0.9em; margin: 0; }
.context { border-top: 1px solid black; margin-top: 0.8em; padding-top: 0.6em; }
]]

local function context_heading(entry, labels)
    local heading = "◆ " .. labels[3]
    local suffix = ""
    if entry.context_sense then
        suffix = " (" .. labels[4] .. " " .. entry.context_sense .. ")"
    end
    return heading, suffix
end

function DictEntry.toHtml(entry, language)
    local labels = LABELS[language] or LABELS.English
    local out = { '<p class="headword">' .. escape_html(entry.headword) .. "</p>" }

    if entry.etymology then
        out[#out + 1] = '<p class="etymology">' .. escape_html(entry.etymology) .. "</p>"
    end

    for i, sense in ipairs(entry.senses) do
        local parts = {}
        if #entry.senses > 1 then
            parts[#parts + 1] = "<b>" .. i .. ".</b>"
        end
        if sense.pos then
            parts[#parts + 1] = "<i>" .. escape_html(sense.pos) .. "</i>"
        end
        parts[#parts + 1] = escape_html(sense.definition)
        if sense.example then
            parts[#parts + 1] = "<i>«" .. escape_html(sense.example) .. "»</i>"
        end
        local class = #entry.senses > 1 and ' class="sense"' or ""
        out[#out + 1] = "<p" .. class .. ">" .. table.concat(parts, " ") .. "</p>"
    end

    for i, words in ipairs({ entry.synonyms, entry.antonyms }) do
        if #words > 0 then
            out[#out + 1] = '<p class="words"><b>' .. labels[i] .. "</b> "
                .. escape_html(table.concat(words, ", ")) .. ".</p>"
        end
    end

    if entry.context then
        local heading, suffix = context_heading(entry, labels)
        out[#out + 1] = '<p class="context"><b>' .. heading .. "</b>" .. suffix
            .. ": " .. escape_html(entry.context) .. "</p>"
    end

    return table.concat(out, "\n")
end

function DictEntry.toPlain(entry, language)
    local labels = LABELS[language] or LABELS.English
    local out = { entry.headword }

    if entry.etymology then
        out[#out + 1] = entry.etymology
    end
    out[#out + 1] = ""

    for i, sense in ipairs(entry.senses) do
        local parts = {}
        if #entry.senses > 1 then
            parts[#parts + 1] = i .. "."
        end
        parts[#parts + 1] = sense.pos
        parts[#parts + 1] = sense.definition
        if sense.example then
            parts[#parts + 1] = "«" .. sense.example .. "»"
        end
        out[#out + 1] = table.concat(parts, " ")
    end

    for i, words in ipairs({ entry.synonyms, entry.antonyms }) do
        if #words > 0 then
            out[#out + 1] = labels[i] .. " " .. table.concat(words, ", ") .. "."
        end
    end

    if entry.context then
        local heading, suffix = context_heading(entry, labels)
        out[#out + 1] = ""
        out[#out + 1] = heading .. suffix .. ": " .. entry.context
    end

    return table.concat(out, "\n")
end

return DictEntry
