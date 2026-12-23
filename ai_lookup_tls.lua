--[[--
ai_lookup_tls.lua — verificacion del certificado en las conexiones HTTPS.

KOReader v2026.07.1 y anteriores usan LuaSec con verify = "none": no comprueban
quien esta al otro lado. Las versiones posteriores ya verifican la cadena y el
nombre del servidor. Este modulo cubre las primeras que traen el archivo de
certificados (data/ca-bundle.crt).
--]]

local lfs = require("libs/libkoreader-lfs")
local socket = require("socket")
local ssl = require("ssl")

-- Ruta relativa a la carpeta de KOReader, la misma que usa KOReader.
local CA_FILE = "data/ca-bundle.crt"
-- Identificador de la extension subjectAltName de un certificado.
local SUBJECT_ALT_NAME = "2.5.29.17"

local Tls = {}

-- Quien verifica las conexiones:
--   "native": KOReader, sin ayuda
--   "plugin": este modulo
--   "none": nadie, porque no hay archivo de certificados
function Tls.mode()
    -- ssl.checkhostname lo anade el mismo cambio de KOReader que activa la
    -- verificacion.
    if ssl.checkhostname then
        return "native"
    end
    if lfs.attributes(CA_FILE, "mode") == "file" then
        return "plugin"
    end
    return "none"
end

-- "*.ejemplo.com" vale para un solo nivel: "a.ejemplo.com", pero no
-- "a.b.ejemplo.com" ni "ejemplo.com".
local function nameMatches(pattern, host)
    pattern = pattern:lower():gsub("%.$", "")
    if pattern == host then
        return true
    end
    local suffix = pattern:match("^%*%.([^*]+%.[^*]+)$")
    return suffix ~= nil and host:match("^[^.]+%.(.+)$") == suffix
end

local function contains(list, value)
    for _idx, item in ipairs(list or {}) do
        if item:lower() == value then
            return true
        end
    end
    return false
end

-- Indica si el certificado se emitio para ese servidor.
function Tls.certificateMatches(certificate, host)
    if not certificate then
        return false
    end
    host = host:lower():gsub("%.$", "")
    local extensions = certificate:extensions() or {}
    local alt_names = extensions[SUBJECT_ALT_NAME] or {}

    -- Una direccion IP solo vale si figura como tal.
    if host:match("^%d+%.%d+%.%d+%.%d+$") or host:find(":", 1, true) then
        return contains(alt_names.iPAddress, host)
    end

    if alt_names.dNSName then
        for _idx, name in ipairs(alt_names.dNSName) do
            if nameMatches(name, host) then
                return true
            end
        end
        return false
    end

    -- El nombre comun solo cuenta si el certificado no trae nombres alternativos.
    for _idx, field in ipairs(certificate:subject() or {}) do
        if field.name == "commonName" and nameMatches(field.value, host) then
            return true
        end
    end
    return false
end

-- Funcion "create" para socket.http, equivalente a la de ssl.https pero que
-- exige un certificado valido para el servidor. timeout es el de cada operacion.
function Tls.creator(timeout)
    local params = {
        mode = "client",
        protocol = "any",
        options = { "all", "no_sslv2", "no_sslv3", "no_tlsv1" },
        verify = "peer",
        cafile = CA_FILE,
    }
    return function()
        local conn = { sock = socket.try(socket.tcp()) }

        function conn:settimeout()
            return self.sock:settimeout(timeout)
        end

        -- Disponible si la conexion falla antes de copiar los metodos.
        function conn:close()
            return self.sock:close()
        end

        function conn:connect(host, port)
            socket.try(self.sock:connect(host, port))
            self.sock = socket.try(ssl.wrap(self.sock, params))
            self.sock:sni(host)
            self.sock:settimeout(timeout)
            socket.try(self.sock:dohandshake())
            if not Tls.certificateMatches(self.sock:getpeercertificate(), host) then
                self.sock:close()
                socket.try(nil, "certificate does not match the server name")
            end
            -- El resto de metodos pasan al socket cifrado.
            for name, method in pairs(getmetatable(self.sock).__index) do
                if type(method) == "function" then
                    conn[name] = function(wrapper, ...)
                        return method(wrapper.sock, ...)
                    end
                end
            end
            return 1
        end

        return conn
    end
end

return Tls
