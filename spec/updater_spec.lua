-- updater.lua carga modulos de KOReader que comparar versiones no usa: se
-- sustituyen por tablas vacias.
for _, name in ipairs({ "ffi/archiver", "logger", "netrequest", "libs/libkoreader-lfs" }) do
    package.preload[name] = function() return {} end
end
package.preload["ffi/util"] = function() return { template = function(text) return text end } end
package.preload["ai_lookup_i18n"] = function() return function(text) return text end end

local Updater = require("updater")

local function compare(a, b)
    return Updater:compareVersions(a, b)
end

describe("Updater:compareVersions", function()
    it("orders each component numerically", function()
        assert_equal(-1, compare("0.6.0", "0.7.0"))
        assert_equal(1, compare("0.10.0", "0.9.0"))
        assert_equal(1, compare("1.0.0", "0.99.99"))
        assert_equal(-1, compare("0.5.1", "0.5.2"))
    end)

    it("treats equal versions as equal", function()
        assert_equal(0, compare("0.7.0", "0.7.0"))
        assert_equal(0, compare("v0.7.0", "0.7.0"))
    end)

    it("fills missing components with zero", function()
        assert_equal(0, compare("1.0", "1.0.0"))
        assert_equal(-1, compare("1.0", "1.0.1"))
    end)

    it("treats a missing version as the oldest", function()
        assert_equal(-1, compare(nil, "0.1.0"))
    end)
end)

describe("Updater:normalizeVersion", function()
    it("removes the leading v", function()
        assert_equal("0.7.0", Updater:normalizeVersion("v0.7.0"))
        assert_equal("0.7.0", Updater:normalizeVersion("0.7.0"))
        assert_equal(nil, Updater:normalizeVersion(nil))
    end)
end)
