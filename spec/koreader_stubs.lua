-- Sustitutos minimos de los modulos de KOReader que cargan los modulos probados.
-- Las pruebas pueden cambiar sus campos.

local json_decode = require("json_decode")

local function stub(name, value)
    package.preload[name] = function() return value end
end

for _, name in ipairs({ "ffi/archiver", "libs/libkoreader-lfs", "socketutil" }) do
    stub(name, {})
end
stub("logger", { dbg = function() end, warn = function() end, err = function() end })
stub("ai_lookup_i18n", function(text) return text end)
stub("ai_lookup_netrequest", {})
stub("ffi/util", {
    template = function(text, ...)
        local args = { ... }
        return (text:gsub("%%(%d)", function(i) return tostring(args[tonumber(i)]) end))
    end,
})
stub("json", {
    encode = function() return "{}" end,
    decode = setmetatable({}, { __call = function(_, text) return json_decode(text) end }),
})
stub("ui/widget/infomessage", { new = function(_, options) return options end })
stub("ui/uimanager", {})
stub("ui/network/manager", {})
stub("ui/trapper", {})
