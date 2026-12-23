require("koreader_stubs")
local ApiError = require("ai_lookup_apierror")
local decode = require("json_decode")

local function describe_error(code, headers, body, fallback)
    return ApiError.describe(code, headers or {}, body or "", decode, fallback or "")
end

describe("ApiError.describe", function()
    it("explains the usual codes", function()
        assert_equal("The provider rejected the request. Check your API key. (HTTP 401)", describe_error(401))
        assert_equal("The provider is unavailable. Try again later. (HTTP 503)", describe_error(503))
    end)

    it("uses Retry-After", function()
        assert_equal("You have reached the provider's rate limit.\nTry again in 7 seconds. (HTTP 429)",
            describe_error(429, { ["retry-after"] = "7" }))
    end)

    it("extracts the message from the body, also inside a list", function()
        local expected = "The server returned HTTP 400.\nbad model"
        assert_equal(expected, describe_error(400, nil, '{"error": {"message": "bad model"}}'))
        assert_equal(expected, describe_error(400, nil, '[{"error": {"message": "bad model"}}]'))
    end)

    it("falls back to the given detail", function()
        assert_equal("The server returned HTTP 400.\nBad Request", describe_error(400, nil, "", "Bad Request"))
    end)

    it("truncates long details without splitting a character", function()
        assert_equal("The server returned HTTP 400.\n" .. ("x"):rep(599) .. "…",
            describe_error(400, nil, ("x"):rep(599) .. "ñ" .. "yyy"))
    end)
end)
