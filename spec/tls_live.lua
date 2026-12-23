-- Prueba con conexiones reales de ai_lookup_netrequest.lua y ai_lookup_tls.lua.
-- No forma parte de spec/run.lua: necesita red, LuaSocket, LuaSec y los
-- certificados en data/ca-bundle.crt. La ejecuta .github/workflows/tls.yml.

package.path = "./?.lua;" .. package.path

local ltn12 = require("ltn12")
local https = require("ssl.https")

-- Sustitutos de los modulos de KOReader.
package.loaded["libs/libkoreader-lfs"] = {
    attributes = function(path)
        local file = io.open(path, "rb")
        if file then
            file:close()
            return "file"
        end
    end,
}
package.loaded["logger"] = { warn = print }
package.loaded["ai_lookup_i18n"] = function(text) return text end
package.loaded["socketutil"] = {
    set_timeout = function(_, block_timeout) https.TIMEOUT = block_timeout end,
    reset_timeout = function() end,
    table_sink = ltn12.sink.table,
    file_sink = ltn12.sink.file,
}

local Tls = require("ai_lookup_tls")
local NetRequest = require("ai_lookup_netrequest")

local failed = 0
local function check(name, ok, detail)
    print((ok and "ok    " or "FAIL  ") .. name .. "  (" .. tostring(detail) .. ")")
    if not ok then
        failed = failed + 1
    end
end

local function send(url)
    return NetRequest.send{
        url = url,
        method = "GET",
        headers = { ["User-Agent"] = "ai_lookup.koplugin" },
        block_timeout = 30,
        total_timeout = 60,
    }
end

check("this LuaSec does not verify on its own", Tls.mode() == "plugin", Tls.mode())

-- Referencia: sin el modulo, un certificado caducado se acepta.
local body, code = https.request("https://expired.badssl.com/")
check("plain ssl.https accepts an expired certificate", body ~= nil, code)

local response, err = send("https://api.groq.com/openai/v1/models")
check("Groq is accepted", response ~= nil, response and response.code or err)

response, err = send("https://github.com/jpestanasalinas/ai_lookup.koplugin/releases/latest")
local location = response and response.headers.location
check("the update check follows the redirect",
    location ~= nil and location:find("/releases/tag/", 1, true) ~= nil, location or err)

response, err = send("https://codeload.github.com/jpestanasalinas/ai_lookup.koplugin/zip/refs/tags/v0.7.0")
check("the update download works",
    response ~= nil and response.code == 200 and response.body:sub(1, 2) == "PK",
    response and response.code or err)

for _, host in ipairs({ "expired", "self-signed", "untrusted-root", "wrong.host" }) do
    response, err = send("https://" .. host .. ".badssl.com/")
    check(host .. " is rejected", response == nil, response and response.code or err)
end

os.exit(failed == 0 and 0 or 1)
