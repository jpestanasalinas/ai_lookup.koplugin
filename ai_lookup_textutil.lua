--[[--
ai_lookup_textutil.lua — conversion del Markdown del modelo y recorte del contexto.

No depende de ningun modulo de KOReader, para poder probarlo fuera de el.
--]]

local TextUtil = {}

-- Tamano maximo del contexto que se envia al modelo.
TextUtil.MAX_CONTEXT_BYTES = 1500

-- Convierte la respuesta Markdown del modelo a texto plano: se usa para el
-- boton "Copy" (para que se copie texto legible, sin asteriscos ni etiquetas).
function TextUtil.markdownToPlain(text)
    if not text then
        return text
    end
    text = text:gsub("\r\n", "\n"):gsub("\r", "\n")
    text = text:gsub("```[%w]*\n?", "")
    text = text:gsub("```", "")
    text = text:gsub("`(.-)`", "%1")
    -- Encabezados al inicio de linea
    text = text:gsub("\n#+%s*", "\n")
    text = text:gsub("^#+%s*", "")
    -- Vinetas de lista -> punto medio
    text = text:gsub("\n%s*[%*%-]%s+", "\n• ")
    text = text:gsub("^%s*[%*%-]%s+", "• ")
    -- Negrita y cursiva
    text = text:gsub("%*%*(.-)%*%*", "%1")
    text = text:gsub("__(.-)__", "%1")
    text = text:gsub("%*(.-)%*", "%1")
    return text
end

-- Escapa los caracteres con significado en HTML para no inyectar etiquetas
-- procedentes del modelo (solo anadimos despues las que controlamos nosotros).
local function escape_html(text)
    text = text:gsub("&", "&amp;")
    text = text:gsub("<", "&lt;")
    text = text:gsub(">", "&gt;")
    return text
end

-- Solo negrita y cursiva. Se aplica despues de escapar HTML y en este orden
-- (negrita antes que cursiva) para que "**x**" no se confunda con "*x*".
local function apply_inline_markup(text)
    text = text:gsub("%*%*(.-)%*%*", "<b>%1</b>")
    text = text:gsub("%*(.-)%*", "<i>%1</i>")
    return text
end

-- Convierte la respuesta Markdown del modelo a HTML restringido (negrita,
-- cursiva y listas), que es lo que KOReader sabe renderizar en el TextViewer
-- (text_format = "html"). Cualquier otra sintaxis se deja como texto.
function TextUtil.markdownToHtml(text)
    if not text then
        return text
    end
    text = text:gsub("\r\n", "\n"):gsub("\r", "\n")
    text = text:gsub("```[%w]*\n?", "")
    text = text:gsub("```", "")
    text = text:gsub("`(.-)`", "%1")
    text = escape_html(text)

    local out = {}
    local in_list = false
    for line in (text .. "\n"):gmatch("(.-)\n") do
        local list_item = line:match("^%s*[%-%*]%s+(.*)$")
        local heading = line:match("^%s*#+%s*(.*)$")
        if heading and heading ~= "" then
            if in_list then
                out[#out + 1] = "</ul>"
                in_list = false
            end
            out[#out + 1] = "<b>" .. apply_inline_markup(heading) .. "</b>"
        elseif list_item then
            if not in_list then
                out[#out + 1] = "<ul>"
                in_list = true
            end
            out[#out + 1] = "<li>" .. apply_inline_markup(list_item) .. "</li>"
        else
            if in_list then
                out[#out + 1] = "</ul>"
                in_list = false
            end
            if line ~= "" then
                out[#out + 1] = apply_inline_markup(line) .. "<br/>"
            end
        end
    end
    if in_list then
        out[#out + 1] = "</ul>"
    end
    return table.concat(out, "\n")
end

-- Indica si el byte es de continuacion UTF-8 (no inicia un caracter).
local function is_continuation_byte(b)
    return b ~= nil and b >= 0x80 and b < 0xC0
end

-- Primeros max_bytes bytes de la cadena, sin partir un caracter UTF-8.
function TextUtil.utf8Head(s, max_bytes)
    if #s <= max_bytes then
        return s
    end
    local last = max_bytes
    while last > 0 and is_continuation_byte(s:byte(last + 1)) do
        last = last - 1
    end
    return s:sub(1, last)
end

-- Ultimos max_bytes bytes de la cadena, sin partir un caracter UTF-8.
local function utf8_tail(s, max_bytes)
    if #s <= max_bytes then
        return s
    end
    local first = #s - max_bytes + 1
    while is_continuation_byte(s:byte(first)) do
        first = first + 1
    end
    return s:sub(first)
end

local function collapse_spaces(s)
    return ((s or ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

-- Une el texto anterior, la seleccion marcada con [[...]] y el posterior. Si no
-- caben en TextUtil.MAX_CONTEXT_BYTES bytes, recorta los extremos mas alejados de la
-- seleccion, que se conserva siempre entera. Cada lado dispone de la mitad del
-- espacio, mas lo que no use el otro.
function TextUtil.buildContext(selection, before, after)
    local marked = "[[" .. collapse_spaces(selection) .. "]]"
    before = collapse_spaces(before)
    after = collapse_spaces(after)

    -- Se descuentan los dos espacios que rodean la seleccion.
    local available = math.max(0, TextUtil.MAX_CONTEXT_BYTES - #marked - 2)
    local before_budget = math.max(math.floor(available / 2), available - #after)
    local after_budget = available - math.min(#before, before_budget)

    if #before > before_budget then
        before = "…" .. utf8_tail(before, before_budget)
    end
    if #after > after_budget then
        after = TextUtil.utf8Head(after, after_budget) .. "…"
    end

    return collapse_spaces(before .. " " .. marked .. " " .. after)
end

return TextUtil
