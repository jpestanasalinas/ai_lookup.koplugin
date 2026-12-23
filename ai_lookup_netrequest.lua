--[[--
ai_lookup_netrequest.lua — peticiones HTTP y HTTPS con tiempos de espera.

Hace red, asi que debe llamarse desde un subproceso (Trapper).
--]]

local http = require("socket.http")
local https = require("ssl.https")
local logger = require("logger")
local ltn12 = require("ltn12")
local socket = require("socket")
local socketutil = require("socketutil")
local Tls = require("ai_lookup_tls")
local _ = require("ai_lookup_i18n")

local NetRequest = {}

-- options:
--   url, method, headers
--   body: cadena que se envia (opcional)
--   file: archivo abierto donde se escribe la respuesta (opcional)
--   discard_body: la respuesta no interesa
--   block_timeout, total_timeout: en segundos
--
-- Si el servidor responde, con cualquier codigo, devuelve
-- { code, headers, status, body }; body es nil con file o discard_body.
-- Si no, devuelve nil, el mensaje y true cuando la peticion lanzo un error.
function NetRequest.send(options)
    -- Antes de crear el sink: lee de aqui el tiempo maximo total.
    socketutil:set_timeout(options.block_timeout, options.total_timeout)

    local chunks
    local request = {
        url = options.url,
        method = options.method,
        headers = options.headers,
    }
    if options.body then
        request.source = ltn12.source.string(options.body)
    end
    if options.file then
        request.sink = socketutil.file_sink(options.file)
    elseif not options.discard_body then
        chunks = {}
        request.sink = socketutil.table_sink(chunks)
    end

    local client = http.request
    if options.url:lower():sub(1, 7) ~= "http://" then
        client = https.request
        local mode = Tls.mode()
        if mode == "plugin" then
            -- ssl.https no admite "create": se usa socket.http con uno propio.
            -- Como ssl.https, no funciona a traves de un proxy.
            if http.PROXY then
                socketutil:reset_timeout()
                return nil, "proxy not supported"
            end
            request.create = Tls.creator(options.block_timeout)
            client = http.request
        elseif mode == "none" then
            logger.warn("AI Lookup: no CA bundle, the server certificate is not verified")
        end
    end

    local ok, code, headers, status = pcall(function()
        return socket.skip(1, client(request))
    end)
    socketutil:reset_timeout()

    if not ok then
        return nil, tostring(code), true
    end
    if headers == nil then
        return nil, tostring(status or code or _("network unreachable"))
    end
    return {
        code = code,
        headers = headers,
        status = status,
        body = chunks and table.concat(chunks),
    }
end

return NetRequest
