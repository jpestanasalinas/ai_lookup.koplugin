--[[--
apierror.lua — mensajes comprensibles para las respuestas de error de la API.
--]]

local _ = require("ai_lookup_i18n")
local T = require("ffi/util").template

local MAX_DETAIL_BYTES = 600

local ApiError = {}

local function truncate(text)
    if #text <= MAX_DETAIL_BYTES then
        return text
    end
    local last = MAX_DETAIL_BYTES
    -- No partir un caracter UTF-8 (bytes de continuacion: 0x80-0xBF).
    while last > 0 and text:byte(last + 1) >= 0x80 and text:byte(last + 1) < 0xC0 do
        last = last - 1
    end
    return text:sub(1, last) .. "…"
end

-- Devuelve error.message (o error, si es una cadena) del cuerpo, o nil. Algunos
-- proveedores (Gemini) envuelven el objeto en una lista.
local function extractMessage(body, decode)
    local ok, decoded = pcall(decode, body)
    if not ok or type(decoded) ~= "table" then
        return nil
    end
    if type(decoded[1]) == "table" then
        decoded = decoded[1]
    end
    local message = decoded.error
    if type(message) == "table" then
        message = message.message
    end
    if type(message) == "string" and message ~= "" then
        return message
    end
    return nil
end

-- Retry-After es un numero de segundos o una fecha HTTP. LuaSocket entrega los
-- nombres de las cabeceras en minusculas.
local function rateLimitMessage(headers)
    local message = _("You have reached the provider's rate limit.")
    local retry_after = headers and headers["retry-after"]
    if not retry_after or retry_after == "" then
        return message .. "\n" .. _("Wait a moment and try again.")
    end
    if retry_after:match("^%d+$") then
        return message .. "\n" .. T(_("Try again in %1 seconds."), retry_after)
    end
    return message .. "\n" .. T(_("Try again after %1."), retry_after)
end

-- code, headers y body son los de la respuesta; decode interpreta el JSON y
-- fallback es el detalle que se muestra si no hay cuerpo.
function ApiError.describe(code, headers, body, decode, fallback)
    local message
    if code == 401 or code == 403 then
        message = _("The provider rejected the request. Check your API key.")
    elseif code == 404 then
        message = _("Not found. Check the model and the API endpoint.")
    elseif code == 429 then
        message = rateLimitMessage(headers)
    elseif type(code) == "number" and code >= 500 and code < 600 then
        message = _("The provider is unavailable. Try again later.")
    else
        local detail = extractMessage(body, decode)
        if not detail then
            detail = body ~= "" and body or fallback
        end
        return T(_("The server returned HTTP %1.\n%2"), tostring(code), truncate(detail))
    end
    return T(_("%1 (HTTP %2)"), message, tostring(code))
end

return ApiError
