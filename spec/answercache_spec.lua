local AnswerCache = require("ai_lookup_answercache")

local function new_cache()
    local data = {}
    local store = {
        readSetting = function(_, key) return data[key] end,
        saveSetting = function(_, key, value) data[key] = value end,
        flush = function() end,
    }
    return AnswerCache.new(store, function(text) return text end)
end

describe("AnswerCache", function()
    it("returns what was saved and replaces the same key", function()
        local cache = new_cache()
        assert_equal(nil, cache:get("a"))
        cache:put("a", "one")
        cache:put("a", "two")
        assert_equal("two", cache:get("a"))
        assert_equal(1, cache:count())
    end)

    it("drops the oldest answer over the limit", function()
        local cache = new_cache()
        for i = 1, 101 do
            cache:put("k" .. i, "text")
        end
        assert_equal(100, cache:count())
        assert_equal(nil, cache:get("k1"))
        assert_equal("text", cache:get("k101"))
    end)

    it("does not save very long answers", function()
        local cache = new_cache()
        cache:put("a", ("x"):rep(16 * 1024 + 1))
        assert_equal(0, cache:count())
    end)

    it("tells apart different splits of the same text", function()
        local cache = new_cache()
        assert_equal(false, cache:key("ab", "c") == cache:key("a", "bc"))
    end)

    it("clears everything", function()
        local cache = new_cache()
        cache:put("a", "one")
        cache:clear()
        assert_equal(0, cache:count())
    end)
end)
