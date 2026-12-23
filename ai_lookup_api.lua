--[[--
ai_lookup_api.lua — peticiones a la API del proveedor, compatible con OpenAI.

Hace red, asi que debe llamarse desde un subproceso (ai_lookup_task.lua) y no
debe tocar la interfaz.
--]]

local ApiError = require("ai_lookup_apierror")
local NetRequest = require("ai_lookup_netrequest")
local json = require("json")
local logger = require("logger")
local socketutil = require("socketutil")
local _ = require("ai_lookup_i18n")

local REQUEST_BLOCK_TIMEOUT = 30
local REQUEST_TOTAL_TIMEOUT = 90

-- Filtro por nombre para la lista de modelos: la API no expone si un modelo
-- es de pago, de audio o preview, asi que descartamos los que no son modelos
-- de chat (audio, moderacion, embeddings, guard, preview, etc.).
local MODEL_ID_DENYLIST = {
    "whisper", "tts", "orpheus", "guard", "embed", "moderation",
    "safeguard", "speech", "rerank", "preview", "audio", "canary",
}

local Api = {}

local function is_usable_chat_model(id)
    local lower = id:lower()
    for _idx, word in ipairs(MODEL_ID_DENYLIST) do
        if lower:find(word, 1, true) then
            return false
        end
    end
    return true
end

local function decode_json(text)
    return json.decode(text, json.decode.simple)
end

-- Envia la peticion y devuelve el JSON de la respuesta (nil si no es una tabla).
-- Si no hay respuesta o el codigo no es 200, devuelve nil y el mensaje de error.
local function request(config, url, method, body)
    local headers = { ["Authorization"] = "Bearer " .. config.api_key }
    if body then
        headers["Content-Type"] = "application/json"
        headers["Content-Length"] = tostring(#body)
    end
    local response, request_error = NetRequest.send{
        url = url,
        method = method,
        headers = headers,
        body = body,
        block_timeout = REQUEST_BLOCK_TIMEOUT,
        total_timeout = REQUEST_TOTAL_TIMEOUT,
    }
    if not response then
        return nil, request_error
    end

    local code = response.code
    if code ~= 200 then
        logger.warn("AI Lookup HTTP error:", method, tostring(code), response.body:sub(1, 600))
        -- socketutil.describe_error no existe en todas las versiones de KOReader.
        local reason
        if socketutil.describe_error then
            reason = socketutil.describe_error(code, REQUEST_BLOCK_TIMEOUT, REQUEST_TOTAL_TIMEOUT)
        end
        return nil, ApiError.describe(code, response.headers, response.body, decode_json,
            reason or tostring(response.status or ""))
    end

    local ok, decoded = pcall(decode_json, response.body)
    return ok and type(decoded) == "table" and decoded or nil
end

-- Envia el prompt al modelo. Devuelve { ok = true, text = ... } o
-- { ok = false, error = ... }.
function Api.queryModel(config, prompt)
    local ok_encode, encoded = pcall(json.encode, {
        model = config.model,
        messages = {
            { role = "system", content = config.system_prompt },
            { role = "user", content = prompt },
        },
        temperature = 0.3,
        stream = false,
    })
    if not ok_encode or not encoded then
        return { ok = false, error = _("Could not encode the request.") }
    end

    local decoded, request_error = request(config, config.endpoint, "POST", encoded)
    if not decoded then
        return { ok = false, error = request_error or _("The response is not valid JSON.") }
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

-- URL de la lista de modelos (GET <base>/models) a partir de la de chat.
function Api.modelsUrl(endpoint)
    local base = endpoint:gsub("/chat/completions/*$", "")
    if base == endpoint then
        base = endpoint:gsub("/*$", "")
    end
    return base .. "/models"
end

-- Devuelve { ok = true, models = { id, ... } } o { ok = false, error = ... }.
function Api.fetchModels(config)
    local decoded, request_error = request(config, Api.modelsUrl(config.endpoint), "GET")
    if request_error then
        return { ok = false, error = request_error }
    end
    if not decoded or type(decoded.data) ~= "table" then
        return { ok = false, error = _("Could not parse the model list.") }
    end

    local ids = {}
    for _idx, entry in ipairs(decoded.data) do
        if type(entry) == "table" and type(entry.id) == "string" and is_usable_chat_model(entry.id) then
            ids[#ids + 1] = entry.id
        end
    end
    table.sort(ids)
    if #ids == 0 then
        return { ok = false, error = _("No models available for this API key.") }
    end
    return { ok = true, models = ids }
end

return Api
