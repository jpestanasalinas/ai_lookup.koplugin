--[[--
AI Lookup

Al seleccionar una palabra o frase mientras lees, anade un boton "AI Lookup"
al menu de resaltado de KOReader y a la ventana del diccionario. Envia la
seleccion junto con el contexto cercano (palabras anteriores y posteriores, es
decir, el parrafo) a un modelo de IA gratuito con API compatible con OpenAI y
muestra la respuesta.

Por defecto usa Groq, que es gratuito y solo necesita una API key
(https://console.groq.com). El endpoint y el modelo se pueden cambiar desde el
menu para usar Gemini, OpenRouter u otro proveedor compatible.

@module koplugin.ai_lookup
--]]

local AnswerCache = require("answercache")
local ApiError = require("apierror")
local ConfirmBox = require("ui/widget/confirmbox")
local DataStorage = require("datastorage")
local Device = require("device")
local DictEntry = require("dictentry")
local DictView = require("dictview")
local InfoMessage = require("ui/widget/infomessage")
local InputDialog = require("ui/widget/inputdialog")
local KeyValuePage = require("ui/widget/keyvaluepage")
local LuaSettings = require("luasettings")
local NetRequest = require("netrequest")
local NetworkMgr = require("ui/network/manager")
local SpinWidget = require("ui/widget/spinwidget")
local TextViewer = require("ui/widget/textviewer")
local Trapper = require("ui/trapper")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local md5 = require("ffi/sha2").md5
local json = require("json")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local socketutil = require("socketutil")
local util = require("util")
local Updater = require("updater")
local Utf8Proc = require("ffi/utf8proc")
local _ = require("ai_lookup_i18n")
local gettext = require("gettext")
local T = require("ffi/util").template

-- Valores por defecto: Groq es gratuito y solo requiere pegar una API key.
local DEFAULT_ENDPOINT = "https://api.groq.com/openai/v1/chat/completions"
local DEFAULT_MODEL = "openai/gpt-oss-120b"
local DEFAULT_CONTEXT_WORDS = 40
-- Estilo de la respuesta: "dictionary" (entrada de diccionario) o
-- "explanation" (explicacion general + contextual, comportamiento original).
local DEFAULT_ANSWER_STYLE = "dictionary"
-- Formato de salida: "html" (renderizado con negritas/cursiva/listas) o
-- "plain" (texto plano), util cuando el visor muestra etiquetas HTML en crudo.
local DEFAULT_OUTPUT_FORMAT = "html"

-- Idiomas comunes ofrecidos en el selector de idioma de respuesta.
local LANGUAGES = {
    "English", "Spanish", "French", "German", "Italian", "Portuguese",
    "Dutch", "Polish", "Russian", "Ukrainian", "Turkish", "Arabic",
    "Chinese", "Japanese", "Korean", "Hindi", "Catalan", "Galician",
    "Basque", "Swedish", "Norwegian", "Danish", "Finnish", "Czech",
    "Greek", "Romanian", "Hungarian", "Hebrew", "Indonesian", "Vietnamese",
    "Thai",
}

-- Codigo de idioma de la interfaz de KOReader, sin la region, al idioma de
-- respuesta correspondiente de LANGUAGES. "C" es el ingles sin traducir.
local LANGUAGE_BY_CODE = {
    C = "English", en = "English", es = "Spanish", fr = "French",
    de = "German", it = "Italian", pt = "Portuguese", nl = "Dutch",
    pl = "Polish", ru = "Russian", uk = "Ukrainian", tr = "Turkish",
    ar = "Arabic", zh = "Chinese", ja = "Japanese", ko = "Korean",
    hi = "Hindi", ca = "Catalan", gl = "Galician", eu = "Basque",
    sv = "Swedish", nb = "Norwegian", da = "Danish", fi = "Finnish",
    cs = "Czech", el = "Greek", ro = "Romanian", hu = "Hungarian",
    he = "Hebrew", id = "Indonesian", vi = "Vietnamese", th = "Thai",
}
-- Si el idioma de la interfaz no esta en la tabla.
local FALLBACK_LANGUAGE = "English"

local REQUEST_BLOCK_TIMEOUT = 30
local REQUEST_TOTAL_TIMEOUT = 90
local MAX_ANSWER_CHARS = 4000
local MAX_CONTEXT_CHARS = 1500

-- Filtro por nombre para la lista de modelos: la API no expone si un modelo
-- es de pago, de audio o preview, asi que descartamos los que no son modelos
-- de chat (audio, moderacion, embeddings, guard, preview, etc.).
local MODEL_ID_DENYLIST = {
    "whisper", "tts", "orpheus", "guard", "embed", "moderation",
    "safeguard", "speech", "rerank", "preview", "audio", "canary",
}

local function is_usable_chat_model(id)
    local lower = id:lower()
    for _, word in ipairs(MODEL_ID_DENYLIST) do
        if lower:find(word, 1, true) then
            return false
        end
    end
    return true
end

-- Convierte la respuesta Markdown del modelo a texto plano: se usa para el
-- boton "Copy" (para que se copie texto legible, sin asteriscos ni etiquetas).
local function markdown_to_plain(text)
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
local function markdown_to_html(text)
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

-- Devuelve la longitud en bytes del primer caracter UTF-8 de la cadena.
local function first_char_len(s)
    local b = s:byte(1)
    if not b then
        return 0
    end
    if b >= 0xF0 then
        return 4
    elseif b >= 0xE0 then
        return 3
    elseif b >= 0xC0 then
        return 2
    end
    return 1
end

-- Indica si el byte es de continuacion UTF-8 (no inicia un caracter).
local function is_continuation_byte(b)
    return b ~= nil and b >= 0x80 and b < 0xC0
end

-- Primeros max_bytes bytes de la cadena, sin partir un caracter UTF-8.
local function utf8_head(s, max_bytes)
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

-- Quita los espacios y saltos de linea de los extremos, habituales al pegar un
-- valor. Lo que no es una cadena se devuelve tal cual.
local function trim(value)
    if type(value) ~= "string" then
        return value
    end
    return (value:match("^%s*(.-)%s*$"))
end

local function collapse_spaces(s)
    return ((s or ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

-- Une el texto anterior, la seleccion marcada con [[...]] y el posterior. Si no
-- caben en MAX_CONTEXT_CHARS bytes, recorta los extremos mas alejados de la
-- seleccion, que se conserva siempre entera. Cada lado dispone de la mitad del
-- espacio, mas lo que no use el otro.
local function build_context(selection, before, after)
    local marked = "[[" .. collapse_spaces(selection) .. "]]"
    before = collapse_spaces(before)
    after = collapse_spaces(after)

    -- Se descuentan los dos espacios que rodean la seleccion.
    local available = math.max(0, MAX_CONTEXT_CHARS - #marked - 2)
    local before_budget = math.max(math.floor(available / 2), available - #after)
    local after_budget = available - math.min(#before, before_budget)

    if #before > before_budget then
        before = "…" .. utf8_tail(before, before_budget)
    end
    if #after > after_budget then
        after = utf8_head(after, after_budget) .. "…"
    end

    return collapse_spaces(before .. " " .. marked .. " " .. after)
end

-- Pone en mayuscula la primera letra de la seleccion (seguro en UTF-8).
local function capitalize_first(text)
    if not text or text == "" then
        return text
    end
    local len = first_char_len(text)
    local first = text:sub(1, len)
    local rest = text:sub(len + 1)
    local upper
    if Utf8Proc and Utf8Proc.uppercase_dumb then
        upper = Utf8Proc.uppercase_dumb(first)
    else
        upper = first:upper() -- respaldo solo ASCII
    end
    return upper .. rest
end

-- Idioma de respuesta mientras no se elija otro: el de la interfaz de KOReader.
local function default_language()
    -- Puede llevar region ("pt_BR", "it_IT"): solo cuenta la primera parte.
    local code = type(gettext.current_lang) == "string" and gettext.current_lang:match("^%a+")
    return LANGUAGE_BY_CODE[code] or FALLBACK_LANGUAGE
end

local AILookup = WidgetContainer:extend{
    name = "ai_lookup",
    is_doc_only = true,
}

-- Resultado de leer configuration.lua. Vive en el modulo, no en la instancia,
-- porque KOReader crea una nueva cada vez que se abre un libro.
local config_file
-- El aviso de archivo con errores se muestra solo una vez por sesion.
local config_error_shown = false

-- Devuelve los valores del archivo y, si tiene errores, un mensaje para el
-- usuario. Que el archivo no exista no es un error. El mensaje de Lua no se
-- muestra ni se registra: puede citar el texto del archivo, API key incluida.
-- Solo se aprovecha el numero de linea.
local function load_config_file(path)
    if not lfs.attributes(path, "mode") then
        return {}
    end
    local chunk, err = loadfile(path)
    local ok, result
    if chunk then
        ok, result = pcall(chunk)
        if ok and type(result) == "table" then
            return result
        end
        err = not ok and result or nil
    end

    local message
    local line = type(err) == "string" and err:match("configuration%.lua:(%d+):")
    if line then
        message = T(_("configuration.lua has an error on line %1. Check that line and the one before it."), line)
    elseif ok then
        message = _("configuration.lua must return a table of settings (\"return { ... }\").")
    else
        message = _("configuration.lua could not be loaded.")
    end
    return {}, message
end

function AILookup:init()
    self.settings = LuaSettings:open(DataStorage:getSettingsDir() .. "/ai_lookup.lua")
    self.cache = AnswerCache.new(
        LuaSettings:open(DataStorage:getSettingsDir() .. "/ai_lookup_cache.lua"), md5)

    -- Boton en el menu que aparece al seleccionar texto.
    if self.ui and self.ui.highlight then
        self.ui.highlight:addToHighlightDialog("20_ai_lookup", function(reader_highlight)
            return {
                text = _("AI Lookup"),
                callback = function()
                    self:lookup(reader_highlight)
                end,
            }
        end)
    end

    -- Y en la ventana del diccionario, que es lo que suele abrirse al mantener
    -- pulsada una sola palabra.
    self:addDictionaryButton()

    if self.ui and self.ui.menu then
        self.ui.menu:registerToMainMenu(self)
    end

    local _values, config_error = self:getConfigFileDefaults()
    if config_error and not config_error_shown then
        config_error_shown = true
        -- En el siguiente ciclo, para que el lector no tape el aviso.
        UIManager:nextTick(function()
            UIManager:show(InfoMessage:new{ text = config_error })
        end)
    end
end

-- addToDictButtons existe desde KOReader v2026.07; en versiones anteriores no se
-- anade el boton.
function AILookup:addDictionaryButton()
    local dictionary = self.ui and self.ui.dictionary
    if not dictionary or not dictionary.addToDictButtons then
        return
    end
    dictionary:addToDictButtons({
        id = "ai_lookup",
        text = _("AI Lookup"),
        -- Fila propia que no depende de la personalizacion de botones: asi
        -- aparece tambien a quien ya habia cambiado la disposicion.
        conditional = true,
        show_func = function(dict_popup)
            return self:isSelectionLookup(dict_popup)
        end,
        callback = function(dict_popup)
            self:lookup(dict_popup.highlight)
        end,
    })
end

-- Indica si la ventana muestra la palabra seleccionada en el libro, que es la
-- unica de la que hay contexto. No es asi en Wikipedia, en las busquedas
-- escritas a mano ni en las de una palabra tomada de otra definicion, aunque
-- estas ultimas conserven la seleccion original.
function AILookup:isSelectionLookup(dict_popup)
    if dict_popup.is_wiki then
        return false
    end
    local selected = dict_popup.highlight and dict_popup.highlight.selected_text
    if not selected or not selected.text or selected.text == "" then
        return false
    end
    -- La ventana guarda la palabra ya limpia, asi que se compara del mismo modo.
    local dictionary = self.ui.dictionary
    return dict_popup.word == dictionary:cleanSelection(selected.text)
        or dict_popup.word == dictionary:cleanSelection(util.cleanupSelectedText(selected.text))
end

--==========================================================================
-- Configuracion
--==========================================================================

-- Permite preconfigurar el plugin con un archivo configuration.lua opcional
-- dentro de la carpeta del plugin. Se lee una sola vez por sesion.
function AILookup:getConfigFileDefaults()
    if not self.path then
        return {}
    end
    if not config_file then
        local values, err = load_config_file(self.path .. "/configuration.lua")
        config_file = { values = values, error = err }
        if err then
            logger.warn("AI Lookup:", err)
        end
    end
    return config_file.values, config_file.error
end

function AILookup:getConfig()
    local file_defaults = self:getConfigFileDefaults()
    local function pick(key, default)
        -- Se limpia tambien al leer: cubre configuration.lua y los ajustes
        -- que ya se guardaron con espacios.
        local value = trim(self.settings:readSetting(key))
        if value == nil or value == "" then
            value = trim(file_defaults[key])
        end
        if value == nil or value == "" then
            value = default
        end
        return value
    end
    return {
        api_key = pick("api_key", ""),
        endpoint = pick("endpoint", DEFAULT_ENDPOINT),
        model = pick("model", DEFAULT_MODEL),
        language = pick("language", default_language()),
        context_words = pick("context_words", DEFAULT_CONTEXT_WORDS),
        answer_style = pick("answer_style", DEFAULT_ANSWER_STYLE),
        output_format = pick("output_format", DEFAULT_OUTPUT_FORMAT),
    }
end

--==========================================================================
-- Consulta
--==========================================================================

function AILookup:getBookDescription()
    local props = self.ui and self.ui.doc_props
    if not props or not props.title or props.title == "" then
        return ""
    end
    local authors = props.authors
    if type(authors) == "table" then
        authors = table.concat(authors, ", ")
    end
    if authors and authors ~= "" then
        return T("The book is «%1» by %2. ", props.title, authors)
    end
    return T("The book is «%1». ", props.title)
end

function AILookup:buildUserPrompt(config, selection, before, after)
    local context = build_context(selection, before, after)

    if config.answer_style == "explanation" then
        return T(
            "%1Selected word or phrase: \"%2\"\n" ..
            "Context where it appears in the book: \"%3\"\n\n" ..
            "Answer in %4:\n" ..
            "1) Explain the general meaning of the word or phrase (add synonyms when useful).\n" ..
            "2) Explain its precise meaning in this specific context, taking the surrounding text into account.\n" ..
            "Be concise and clear. Do not ask questions.",
            self:getBookDescription(), selection, context, config.language
        )
    end

    -- Estilo diccionario: el modelo devuelve los datos en JSON y dictentry.lua
    -- compone la entrada. El idioma se sustituye en el esqueleto antes de pasar
    -- por T(), escapando "%" para gsub.
    local schema = DictEntry.SCHEMA:gsub("%%1", (config.language:gsub("%%", "%%%%")))

    return T(
        "%1Selected word or phrase: \"%2\"\n" ..
        "Context where it appears in the book: \"%3\"\n\n" ..
        "Write a dictionary entry for \"%2\" as a JSON object with exactly this shape:\n" ..
        "%4\n\n" ..
        "Give at most 3 senses, the one used in the context included. " ..
        "\"context.sense\" is the number of that sense, counting from 1. " ..
        "Be concise and objective.",
        self:getBookDescription(), selection, context, schema
    )
end

local EXPLANATION_SYSTEM_PROMPT = "You are a precise reading assistant and dictionary. "
    .. "Always answer in the language the user asks for. "
    .. "Format your answer with Markdown, but use only **bold**, "
    .. "*italic* and '- ' bullet lists. Do not use headings (#), "
    .. "tables, code blocks, backticks or links. "
    .. "Be concise and objective."

-- Solo hace red: se ejecuta en un subproceso, asi que no debe tocar la UI.
function AILookup:queryModel(config, prompt)
    local request_body = {
        model = config.model,
        messages = {
            {
                role = "system",
                content = config.system_prompt,
            },
            {
                role = "user",
                content = prompt,
            },
        },
        temperature = 0.3,
        stream = false,
    }

    local ok_encode, encoded = pcall(json.encode, request_body)
    if not ok_encode or not encoded then
        return { ok = false, error = _("Could not encode the request.") }
    end

    local response, request_error = NetRequest.send{
        url = config.endpoint,
        method = "POST",
        headers = {
            ["Content-Type"] = "application/json",
            ["Content-Length"] = tostring(#encoded),
            ["Authorization"] = "Bearer " .. config.api_key,
        },
        body = encoded,
        block_timeout = REQUEST_BLOCK_TIMEOUT,
        total_timeout = REQUEST_TOTAL_TIMEOUT,
    }
    if not response then
        return { ok = false, error = request_error }
    end
    local code, headers, status = response.code, response.headers, response.status
    if code ~= 200 then
        local body = response.body
        logger.warn("AI Lookup HTTP error:", tostring(code), body:sub(1, 600))
        -- socketutil.describe_error no existe en todas las versiones de KOReader.
        local reason
        if socketutil.describe_error then
            reason = socketutil.describe_error(code, REQUEST_BLOCK_TIMEOUT, REQUEST_TOTAL_TIMEOUT)
        end
        return {
            ok = false,
            error = ApiError.describe(code, headers, body, function(text)
                return json.decode(text, json.decode.simple)
            end, reason or tostring(status or "")),
        }
    end

    local ok_decode, decoded = pcall(json.decode, response.body, json.decode.simple)
    if not ok_decode or type(decoded) ~= "table" then
        return { ok = false, error = _("The response is not valid JSON.") }
    end
    -- "error" es un objeto o una cadena; otros valores (false, p. ej.) no lo son.
    local api_error = decoded.error
    if type(api_error) == "table" or (type(api_error) == "string" and api_error ~= "") then
        local message = api_error
        if type(api_error) == "table" then
            message = type(api_error.message) == "string" and api_error.message or _("unknown error")
        end
        return { ok = false, error = _("The API returned an error: ") .. message }
    end

    local choice = type(decoded.choices) == "table" and decoded.choices[1]
    local message = type(choice) == "table" and choice.message
    local answer = type(message) == "table" and message.content
    if type(answer) ~= "string" or answer == "" then
        return { ok = false, error = _("The model returned an empty answer.") }
    end

    return { ok = true, text = answer }
end

function AILookup:lookup(reader_highlight)
    local selected = reader_highlight.selected_text
    if not selected or not selected.text or selected.text == "" then
        UIManager:show(InfoMessage:new{ text = _("Select a word or phrase first.") })
        return
    end

    local config = self:getConfig()
    local selection = util.cleanupSelectedText(selected.text)
    local before, after = reader_highlight:getSelectedWordContext(config.context_words)
    local prompt = self:buildUserPrompt(config, selection, before, after)
    local request_config = {
        api_key = config.api_key,
        endpoint = config.endpoint,
        model = config.model,
        system_prompt = config.answer_style == "explanation"
            and EXPLANATION_SYSTEM_PROMPT or DictEntry.SYSTEM_PROMPT,
    }
    -- Los prompts incluyen la seleccion, el contexto, el libro, el idioma y el
    -- estilo. La ruta distingue ademas los libros sin titulo.
    local book = self:getBookDescription()
    if book == "" then
        book = self.ui.document and self.ui.document.file or ""
    end
    local cache_key = self.cache:key(request_config.endpoint, request_config.model,
        request_config.system_prompt, prompt, book)

    local query
    local function parseEntry(text)
        if config.answer_style ~= "explanation" then
            return DictEntry.parse(text, json.decode)
        end
    end

    local function show(entry, text, refresh_callback)
        if entry then
            self:showEntry(entry, config, refresh_callback)
        else
            self:showResult(selection, text, refresh_callback)
        end
    end

    local function finish(result)
        if not result or not result.ok then
            UIManager:show(InfoMessage:new{
                text = T(_("Could not get an answer:\n%1"), (result and result.error) or _("unknown error")),
            })
            return
        end
        local entry = parseEntry(result.text)
        -- Una entrada de diccionario que no se puede leer no se guarda: asi la
        -- siguiente consulta vuelve a intentarlo.
        if entry or config.answer_style == "explanation" then
            self.cache:put(cache_key, result.text)
        end
        show(entry, result.text)
    end

    -- La consulta se hace siempre en un subproceso (Trapper). Es importante
    -- NO bloquear el hilo principal con la peticion de red: en Android eso
    -- hace crashear el hilo de render (hwuiTask) del proceso.
    local function run()
        Trapper:wrap(function()
            logger.dbg("AI Lookup:", request_config.endpoint, request_config.model)
            local completed, result = Trapper:dismissableRunInSubprocess(function()
                local query_ok, res = xpcall(function()
                    return self:queryModel(request_config, prompt)
                end, function(err)
                    logger.warn("AI Lookup query error:", err, debug.traceback("", 2))
                    return tostring(err)
                end)
                if not query_ok then
                    return { ok = false, error = res }
                end
                return res
            end, _("Consulting the AI…"))

            if not completed then
                UIManager:show(InfoMessage:new{ text = _("Consultation interrupted.") })
                return
            end
            if result == nil then
                logger.warn("AI Lookup: the subprocess did not return a result")
                UIManager:show(InfoMessage:new{ text = _("Could not get an answer: the consultation failed.") })
                return
            end
            finish(result)
        end)
    end

    query = function()
        if not config.api_key or config.api_key == "" then
            local _values, config_error = self:getConfigFileDefaults()
            UIManager:show(InfoMessage:new{
                text = config_error
                    or _("No API key configured yet.\nOpen the menu: Search → AI Lookup settings."),
            })
            return
        end
        if NetworkMgr:willRerunWhenOnline(run) then
            return
        end
        run()
    end

    -- Una respuesta guardada se muestra sin red ni API key.
    local cached = self.cache:get(cache_key)
    if cached then
        show(parseEntry(cached), cached, query)
        return
    end
    query()
end

local function copy_to_clipboard(text)
    Device.input.setClipboardText(text)
    UIManager:show(InfoMessage:new{ text = _("Copied to clipboard.") })
end

-- Muestra una entrada de diccionario: en la ventana propia o, con el formato de
-- texto plano, en el visor de texto.
-- refresh_callback solo llega con las respuestas guardadas.
function AILookup:showEntry(entry, config, refresh_callback)
    local plain = DictEntry.toPlain(entry, config.language)
    local copy_callback
    if Device:hasClipboard() then
        copy_callback = function()
            copy_to_clipboard(plain)
        end
    end

    local title = refresh_callback and _("AI Lookup (saved)") or _("AI Lookup")
    if config.output_format == "plain" then
        self:showTextViewer({ title = title, text = plain }, copy_callback, refresh_callback)
        return
    end

    UIManager:show(DictView:new{
        title = title,
        html_body = DictEntry.toHtml(entry, config.language),
        css = DictEntry.CSS,
        copy_callback = copy_callback,
        refresh_callback = refresh_callback,
    })
end

-- Muestra el visor de texto con los botones "Copy" y "Ask again" que procedan.
function AILookup:showTextViewer(options, copy_callback, refresh_callback)
    local viewer
    local row = {}
    if copy_callback then
        row[#row + 1] = { text = _("Copy"), callback = copy_callback }
    end
    if refresh_callback then
        row[#row + 1] = {
            text = _("Ask again"),
            callback = function()
                UIManager:close(viewer)
                refresh_callback()
            end,
        }
    end
    options.add_default_buttons = true
    options.buttons_table = #row > 0 and { row } or nil
    viewer = TextViewer:new(options)
    UIManager:show(viewer)
end

function AILookup:showResult(selection, text, refresh_callback)
    local output_format = self:getConfig().output_format
    local plain = markdown_to_plain(text)
    if #plain > MAX_ANSWER_CHARS then
        plain = utf8_head(plain, MAX_ANSWER_CHARS) .. "…"
        text = plain
    end

    local display_text, text_format
    if output_format == "plain" then
        display_text = plain
    else
        display_text = markdown_to_html(text)
        text_format = "html"
    end

    local copy_callback
    if Device:hasClipboard() then
        copy_callback = function()
            copy_to_clipboard(plain)
        end
    end

    local title = refresh_callback and _("AI Lookup (saved)") or _("AI Lookup")
    self:showTextViewer({
        title = title .. ": " .. capitalize_first(selection),
        title_multilines = true,
        text = display_text,
        text_format = text_format,
    }, copy_callback, refresh_callback)
end

--==========================================================================
-- Ajustes (menu)
--==========================================================================

function AILookup:addToMainMenu(menu_items)
    menu_items.ai_lookup_settings = {
        text = _("AI Lookup settings"),
        sorting_hint = "search",
        sub_item_table = {
            {
                text_func = function()
                    local key = self:getConfig().api_key
                    if not key or key == "" then
                        return _("Set API key")
                    end
                    return T(_("Change API key (current: %1…)"), key:sub(1, 4))
                end,
                callback = function(touchmenu_instance)
                    self:editSetting(_("API key"), "api_key", touchmenu_instance)
                end,
            },
            {
                text_func = function()
                    return T(_("Model: %1"), self:getConfig().model)
                end,
                callback = function(touchmenu_instance)
                    self:editSetting(_("Model"), "model", touchmenu_instance)
                end,
            },
            {
                text = _("Choose model from available list"),
                keep_menu_open = true,
                callback = function(touchmenu_instance)
                    self:fetchAndChooseModel(touchmenu_instance)
                end,
            },
            {
                text_func = function()
                    return T(_("API endpoint: %1"), self:getConfig().endpoint)
                end,
                callback = function(touchmenu_instance)
                    self:editSetting(_("API endpoint"), "endpoint", touchmenu_instance)
                end,
            },
            {
                text_func = function()
                    return T(_("Answer language: %1"), _(self:getConfig().language))
                end,
                keep_menu_open = true,
                callback = function(touchmenu_instance)
                    self:showLanguagePicker(touchmenu_instance)
                end,
            },
            {
                text_func = function()
                    local style = self:getConfig().answer_style
                    return T(_("Answer style: %1"), style == "explanation"
                        and _("Explanation") or _("Dictionary"))
                end,
                callback = function(touchmenu_instance)
                    local new_style = self:getConfig().answer_style == "explanation"
                        and "dictionary" or "explanation"
                    self.settings:saveSetting("answer_style", new_style)
                    self.settings:flush()
                    UIManager:show(InfoMessage:new{
                        text = new_style == "dictionary"
                            and _("Answer style set to dictionary.")
                            or _("Answer style set to explanation."),
                    })
                    if touchmenu_instance then
                        touchmenu_instance:updateItems()
                    end
                end,
            },
            {
                text_func = function()
                    local fmt = self:getConfig().output_format
                    return T(_("Output format: %1"), fmt == "plain"
                        and _("Plain text") or _("Formatted"))
                end,
                callback = function(touchmenu_instance)
                    local new_fmt = self:getConfig().output_format == "plain"
                        and "html" or "plain"
                    self.settings:saveSetting("output_format", new_fmt)
                    self.settings:flush()
                    UIManager:show(InfoMessage:new{
                        text = new_fmt == "plain"
                            and _("Output format set to plain text.")
                            or _("Output format set to formatted."),
                    })
                    if touchmenu_instance then
                        touchmenu_instance:updateItems()
                    end
                end,
            },
            {
                text_func = function()
                    return T(_("Context words: %1"), self:getConfig().context_words)
                end,
                callback = function(touchmenu_instance)
                    self:editContextWords(touchmenu_instance)
                end,
            },
            {
                text_func = function()
                    return T(_("Clear saved answers (%1)"), self.cache:count())
                end,
                enabled_func = function()
                    return self.cache:count() > 0
                end,
                keep_menu_open = true,
                callback = function(touchmenu_instance)
                    self:confirmClearCache(touchmenu_instance)
                end,
                separator = true,
            },
            {
                text = _("How to get a free API key"),
                keep_menu_open = true,
                callback = function()
                    UIManager:show(InfoMessage:new{
                        text = _("Create a free account at console.groq.com, generate an API key and paste it here.\nGroq is free and needs no credit card."),
                    })
                end,
            },
            {
                text_func = function()
                    local version = self:getLocalVersion()
                    if version then
                        return T(_("Check for updates (v%1)"), version)
                    end
                    return _("Check for updates")
                end,
                separator = true,
                callback = function()
                    self:checkForUpdates()
                end,
            },
            {
                text = _("Restore default settings"),
                keep_menu_open = true,
                callback = function(touchmenu_instance)
                    self:confirmRestoreDefaults(touchmenu_instance)
                end,
            },
        },
    }
end

function AILookup:confirmClearCache(touchmenu_instance)
    UIManager:show(ConfirmBox:new{
        text = _("Delete all saved answers?"),
        ok_text = _("Delete"),
        ok_callback = function()
            self.cache:clear()
            if touchmenu_instance then
                touchmenu_instance:updateItems()
            end
        end,
    })
end

function AILookup:confirmRestoreDefaults(touchmenu_instance)
    UIManager:show(ConfirmBox:new{
        text = _("Restore default settings?\n\nThis also deletes the API key saved from the menu."),
        ok_text = _("Restore"),
        ok_callback = function()
            -- reset() sustituye los datos por la tabla que reciba: sin ella
            -- quedarian en nil.
            self.settings:reset({})
            self.settings:flush()
            -- flush() puede dejar los ajustes anteriores, API key incluida,
            -- en la copia de respaldo.
            os.remove(self.settings.file .. ".old")
            UIManager:show(InfoMessage:new{ text = _("Settings restored to defaults.") })
            if touchmenu_instance then
                touchmenu_instance:updateItems()
            end
        end,
    })
end

function AILookup:editSetting(title, key, touchmenu_instance)
    local dialog
    dialog = InputDialog:new{
        title = title,
        input = tostring(self.settings:readSetting(key) or self:getConfig()[key] or ""),
        allow_newline = false,
        buttons = {
            {
                {
                    text = _("Cancel"),
                    id = "close",
                    callback = function()
                        UIManager:close(dialog)
                    end,
                },
                {
                    text = _("Set"),
                    is_enter_default = true,
                    callback = function()
                        self.settings:saveSetting(key, trim(dialog:getInputText()))
                        self.settings:flush()
                        UIManager:close(dialog)
                        if touchmenu_instance then
                            touchmenu_instance:updateItems()
                        end
                    end,
                },
            },
        },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function AILookup:editContextWords(touchmenu_instance)
    UIManager:show(SpinWidget:new{
        title_text = _("Context words"),
        info_text = _("How many words before and after the selection are sent as context."),
        value = self:getConfig().context_words,
        value_min = 0,
        value_max = 200,
        value_step = 5,
        value_hold_step = 20,
        default_value = DEFAULT_CONTEXT_WORDS,
        callback = function(spin)
            self.settings:saveSetting("context_words", spin.value)
            self.settings:flush()
            if touchmenu_instance then
                touchmenu_instance:updateItems()
            end
        end,
    })
end

--==========================================================================
-- Lista de modelos disponibles (GET <base>/models, compatible con OpenAI)
--==========================================================================

function AILookup:getModelsUrl(endpoint)
    local base = endpoint:gsub("/chat/completions/*$", "")
    if base == endpoint then
        base = endpoint:gsub("/*$", "")
    end
    return base .. "/models"
end

function AILookup:fetchModels(config)
    local response, request_error = NetRequest.send{
        url = self:getModelsUrl(config.endpoint),
        method = "GET",
        headers = { ["Authorization"] = "Bearer " .. config.api_key },
        block_timeout = REQUEST_BLOCK_TIMEOUT,
        total_timeout = REQUEST_TOTAL_TIMEOUT,
    }
    if not response then
        return { ok = false, error = request_error }
    end
    local code, headers, status = response.code, response.headers, response.status
    if code ~= 200 then
        local body = response.body
        logger.warn("AI Lookup models HTTP error:", tostring(code), body:sub(1, 600))
        return {
            ok = false,
            error = ApiError.describe(code, headers, body, function(text)
                return json.decode(text, json.decode.simple)
            end, tostring(status or "")),
        }
    end

    local ok_decode, decoded = pcall(json.decode, response.body, json.decode.simple)
    if not ok_decode or type(decoded) ~= "table" or type(decoded.data) ~= "table" then
        return { ok = false, error = _("Could not parse the model list.") }
    end

    local ids = {}
    for _, entry in ipairs(decoded.data) do
        if type(entry) == "table" and type(entry.id) == "string" then
            if is_usable_chat_model(entry.id) then
                table.insert(ids, entry.id)
            end
        end
    end
    table.sort(ids)
    if #ids == 0 then
        return { ok = false, error = _("No models available for this API key.") }
    end
    return { ok = true, models = ids }
end

function AILookup:fetchAndChooseModel(touchmenu_instance)
    local config = self:getConfig()
    if not config.api_key or config.api_key == "" then
        local _values, config_error = self:getConfigFileDefaults()
        UIManager:show(InfoMessage:new{ text = config_error or _("Set your API key first.") })
        return
    end

    local function run()
        Trapper:wrap(function()
            local ok, err = xpcall(function()
                local completed, result = Trapper:dismissableRunInSubprocess(function()
                    return self:fetchModels(config)
                end, _("Fetching models…"))

                if not completed then
                    return
                end
                if type(result) ~= "table" then
                    UIManager:show(InfoMessage:new{
                        text = _("Could not fetch the model list (no response from the subprocess)."),
                    })
                    return
                end
                if not result.ok then
                    UIManager:show(InfoMessage:new{
                        text = T(_("Could not fetch models:\n%1"), tostring(result.error or _("unknown error"))),
                    })
                    return
                end
                self:showModelPicker(result.models, touchmenu_instance)
            end, debug.traceback)

            if not ok then
                logger.warn("AI Lookup fetch error:", err)
                UIManager:show(InfoMessage:new{
                    text = T(_("AI Lookup error:\n%1"), tostring(err)),
                })
            end
        end)
    end

    if NetworkMgr:willRerunWhenOnline(run) then
        return
    end
    run()
end

function AILookup:showModelPicker(models, touchmenu_instance)
    local current = self:getConfig().model
    local current_label = _("current")
    local picker
    local kv_pairs = {}
    for _idx, model in ipairs(models) do
        table.insert(kv_pairs, {
            model,
            model == current and current_label or "",
            callback = function()
                self.settings:saveSetting("model", model)
                self.settings:flush()
                UIManager:close(picker)
                UIManager:show(InfoMessage:new{ text = T(_("Model set to %1."), model) })
                if touchmenu_instance then
                    touchmenu_instance:updateItems()
                end
            end,
        })
    end
    picker = KeyValuePage:new{
        title = _("Choose a model"),
        kv_pairs = kv_pairs,
    }
    UIManager:show(picker)
end

function AILookup:showLanguagePicker(touchmenu_instance)
    local current = self:getConfig().language
    local current_label = _("current")
    local picker
    local kv_pairs = {}
    for _idx, lang in ipairs(LANGUAGES) do
        table.insert(kv_pairs, {
            _(lang),
            lang == current and current_label or "",
            callback = function()
                self.settings:saveSetting("language", lang)
                self.settings:flush()
                UIManager:close(picker)
                UIManager:show(InfoMessage:new{ text = T(_("Answer language set to %1."), _(lang)) })
                if touchmenu_instance then
                    touchmenu_instance:updateItems()
                end
            end,
        })
    end
    table.insert(kv_pairs, {
        _("Other (type manually)"),
        "",
        callback = function()
            UIManager:close(picker)
            self:editSetting(_("Answer language"), "language", touchmenu_instance)
        end,
    })
    picker = KeyValuePage:new{
        title = _("Answer language"),
        kv_pairs = kv_pairs,
    }
    UIManager:show(picker)
end

--==========================================================================
-- Actualizaciones
--==========================================================================

function AILookup:getLocalVersion()
    if not self.path then
        return nil
    end
    return Updater:readVersion(self.path)
end

function AILookup:checkForUpdates()
    if not self.path then
        UIManager:show(InfoMessage:new{ text = _("Could not determine the plugin folder.") })
        return
    end

    -- Las instalaciones por git se actualizan con "git pull": reemplazar la
    -- carpeta destruiria el repositorio.
    if lfs.attributes(self.path .. "/.git", "mode") == "directory" then
        UIManager:show(InfoMessage:new{
            text = _("This plugin was installed with git.\nUpdate it by running \"git pull\" from the plugin folder.\nAutomatic updates are disabled for git installs."),
        })
        return
    end

    local local_version = self:getLocalVersion()

    local function run()
        Trapper:wrap(function()
            local completed, result = Trapper:dismissableRunInSubprocess(function()
                local query_ok, tag, err = pcall(function()
                    return Updater:getLatestTag()
                end)
                if not query_ok then
                    return { ok = false, error = tostring(tag) }
                end
                if not tag then
                    return { ok = false, error = err or _("Could not check for updates.") }
                end
                return { ok = true, tag = tag }
            end, _("Checking for updates…"))

            if not completed then
                return
            end
            if type(result) ~= "table" then
                UIManager:show(InfoMessage:new{ text = _("Could not check for updates (no response from the subprocess).") })
                return
            end
            if not result.ok then
                UIManager:show(InfoMessage:new{
                    text = T(_("Could not check for updates:\n%1"), tostring(result.error)),
                })
                return
            end

            local latest = Updater:normalizeVersion(result.tag)
            if not local_version or Updater:compareVersions(latest, local_version) <= 0 then
                UIManager:show(InfoMessage:new{
                    text = T(_("You already have the latest version (v%1)."), tostring(local_version or "?")),
                })
                return
            end

            UIManager:show(ConfirmBox:new{
                text = T(_("A new version is available.\n\nInstalled: v%1\nAvailable: v%2\n\nUpdate now?"),
                    tostring(local_version), tostring(latest)),
                ok_text = _("Update"),
                ok_callback = function()
                    self:performUpdate(result.tag)
                end,
            })
        end)
    end

    if NetworkMgr:willRerunWhenOnline(run) then
        return
    end
    run()
end

function AILookup:performUpdate(tag)
    local plugin_path = self.path

    local function run()
        Trapper:wrap(function()
            -- Solo la descarga y la extraccion se pueden cancelar tocando la
            -- pantalla (mata el subproceso).
            local completed, result = Trapper:dismissableRunInSubprocess(function()
                local ok, res = pcall(function()
                    return Updater:prepareUpdate(plugin_path, tag)
                end)
                if not ok then
                    return { ok = false, error = tostring(res) }
                end
                return res
            end, _("Downloading the update…"))

            if not completed then
                Updater:discardUpdate(plugin_path)
                UIManager:show(InfoMessage:new{ text = _("Update interrupted.") })
                return
            end

            -- El reemplazo no usa la red y va en el proceso principal, para que
            -- no se pueda interrumpir a medias.
            if type(result) == "table" and result.ok then
                local installing = InfoMessage:new{ text = _("Installing the update…") }
                UIManager:show(installing)
                UIManager:forceRePaint()
                local version = result.version
                local ok, res = pcall(function()
                    return Updater:applyUpdate(plugin_path, result.root)
                end)
                UIManager:close(installing)
                result = ok and res or { ok = false, error = tostring(res) }
                result.version = version
            end
            if type(result) ~= "table" then
                UIManager:show(InfoMessage:new{ text = _("The update failed (no response from the subprocess).") })
                return
            end
            if not result.ok then
                UIManager:show(InfoMessage:new{
                    text = T(_("The update failed:\n%1"), tostring(result.error)),
                })
                return
            end

            UIManager:askForRestart(
                T(_("AI Lookup updated to v%1.\n\nPlease restart KOReader to apply the changes."),
                    tostring(result.version or Updater:normalizeVersion(tag)))
            )
        end)
    end

    if NetworkMgr:willRerunWhenOnline(run) then
        return
    end
    run()
end

return AILookup
