require("koreader_stubs")

-- Sustitutos de lo que cargan ai_lookup_tls.lua y ai_lookup_netrequest.lua.
local files, ssl, lfs = {}, {}, require("libs/libkoreader-lfs")
local handshake_ok, certificate, closed = true, nil, false
local tls_socket = setmetatable({}, { __index = {
    sni = function() end,
    settimeout = function() return 1 end,
    dohandshake = function()
        if handshake_ok then return true end
        return nil, "certificate verify failed"
    end,
    getpeercertificate = function() return certificate end,
    send = function() return "sent" end,
    close = function() closed = true end,
} })
local wrapped_with
ssl.wrap = function(_, params)
    wrapped_with = params
    return tls_socket
end
package.loaded["ssl"] = ssl
package.loaded["socket"] = {
    tcp = function() return { connect = function() return 1 end, close = function() end } end,
    try = function(value, err)
        if not value then error(err, 0) end
        return value
    end,
    skip = function(count, ...) return select(count + 1, ...) end,
}

local Tls = require("ai_lookup_tls")

local function cert(dns, common_name, ip)
    return {
        extensions = function()
            return { ["2.5.29.17"] = (dns or ip) and { dNSName = dns, iPAddress = ip } or nil }
        end,
        subject = function() return { { name = "commonName", value = common_name } } end,
    }
end

local function withBundle(present, body)
    local previous = lfs.attributes
    lfs.attributes = function(path)
        if path == "data/ca-bundle.crt" and present then return "file" end
        return files[path]
    end
    local ok, err = pcall(body)
    lfs.attributes = previous
    assert(ok, err)
end

describe("Tls.mode", function()
    it("leaves verification to a KOReader that already does it", function()
        ssl.checkhostname = function() end
        assert_equal("native", Tls.mode())
        ssl.checkhostname = nil
    end)
    it("verifies itself when the CA bundle is there", function()
        withBundle(true, function() assert_equal("plugin", Tls.mode()) end)
    end)
    it("cannot verify without a CA bundle", function()
        withBundle(false, function() assert_equal("none", Tls.mode()) end)
    end)
end)

describe("Tls.certificateMatches", function()
    local function check(expected, certificate_, host)
        assert_equal(expected, Tls.certificateMatches(certificate_, host))
    end
    it("accepts the exact name, ignoring case", function()
        check(true, cert({ "API.groq.com" }), "api.groq.com")
    end)
    it("rejects another name", function()
        check(false, cert({ "evil.example" }), "api.groq.com")
    end)
    it("accepts a wildcard for exactly one label", function()
        check(true, cert({ "*.groq.com" }), "api.groq.com")
        check(false, cert({ "*.groq.com" }), "a.b.groq.com")
        check(false, cert({ "*.groq.com" }), "groq.com")
        check(false, cert({ "*.com" }), "groq.com")
    end)
    it("ignores the common name when there are alternative names", function()
        check(false, cert({ "evil.example" }, "api.groq.com"), "api.groq.com")
        check(true, cert(nil, "api.groq.com"), "api.groq.com")
    end)
    it("matches an IP address only as such", function()
        check(true, cert(nil, nil, { "10.0.0.1" }), "10.0.0.1")
        check(false, cert(nil, "10.0.0.1"), "10.0.0.1")
    end)
    it("rejects a missing certificate", function()
        check(false, nil, "api.groq.com")
    end)
end)

describe("Tls.creator", function()
    local function connect(dns, handshake)
        handshake_ok, certificate, closed = handshake, cert({ dns }), false
        local conn = Tls.creator(30)()
        local ok, err = pcall(conn.connect, conn, "api.groq.com", 443)
        return ok, err, conn
    end
    it("asks for a verified certificate and forwards to the TLS socket", function()
        local ok, _, conn = connect("api.groq.com", true)
        assert_equal(true, ok)
        assert_equal("peer", wrapped_with.verify)
        assert_equal("data/ca-bundle.crt", wrapped_with.cafile)
        assert_equal("sent", conn:send("x"))
    end)
    it("fails when the handshake fails", function()
        local ok, err = connect("api.groq.com", false)
        assert_equal(false, ok)
        assert_equal("certificate verify failed", err)
    end)
    it("closes and fails when the name does not match", function()
        local ok, err = connect("evil.example", true)
        assert_equal(false, ok)
        assert_equal("certificate does not match the server name", err)
        assert_equal(true, closed)
    end)
end)

describe("NetRequest over HTTPS", function()
    local used
    local http = { request = function(request) used = { "http", request } return 1, 200, {} end }
    local https = { request = function(request) used = { "https", request } return 1, 200, {} end }

    local function send(url, mode)
        local saved = {}
        local stubs = {
            ["socket.http"] = http,
            ["ssl.https"] = https,
            ltn12 = { source = {} },
            socketutil = {
                set_timeout = function() end,
                reset_timeout = function() end,
            },
            ai_lookup_tls = { mode = function() return mode end, creator = function() return "creator" end },
        }
        for name, value in pairs(stubs) do
            saved[name] = package.loaded[name]
            package.loaded[name] = value
        end
        used = nil
        local NetRequest = dofile("ai_lookup_netrequest.lua")
        local response, err = NetRequest.send{ url = url, discard_body = true }
        for name in pairs(stubs) do
            package.loaded[name] = saved[name]
        end
        return response, err
    end

    it("verifies with its own connection on an older KOReader", function()
        send("https://api.groq.com/x", "plugin")
        assert_equal("http", used[1])
        assert_equal("creator", used[2].create)
    end)
    it("uses ssl.https when KOReader verifies or nothing can", function()
        for _, mode in ipairs({ "native", "none" }) do
            send("https://api.groq.com/x", mode)
            assert_equal("https", used[1])
            assert_equal(nil, used[2].create)
        end
    end)
    it("leaves plain HTTP alone", function()
        send("http://192.168.1.2/x", "plugin")
        assert_equal("http", used[1])
        assert_equal(nil, used[2].create)
    end)
    it("refuses a proxy instead of bypassing it", function()
        http.PROXY = "http://proxy:3128"
        local response, err = send("https://api.groq.com/x", "plugin")
        http.PROXY = nil
        assert_equal(nil, response)
        assert_equal("proxy not supported", err)
        assert_equal(nil, used)
    end)
end)
