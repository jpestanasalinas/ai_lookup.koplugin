require("koreader_stubs")
local Api = require("ai_lookup_api")
local NetRequest = require("ai_lookup_netrequest")

local CONFIG = { endpoint = "https://host/v1/chat/completions", api_key = "key", model = "m", system_prompt = "s" }

-- Hace que la siguiente peticion reciba esta respuesta; devuelve la peticion.
local function respond(code, body)
    local sent = {}
    NetRequest.send = function(options)
        for key, value in pairs(options) do
            sent[key] = value
        end
        return { code = code, headers = {}, status = "", body = body }
    end
    return sent
end

describe("Api.queryModel", function()
    it("returns the answer", function()
        local sent = respond(200, '{"choices": [{"message": {"content": "hi"}}]}')
        assert_equal({ ok = true, text = "hi" }, Api.queryModel(CONFIG, "p"))
        assert_equal(CONFIG.endpoint, sent.url)
        assert_equal("POST", sent.method)
        assert_equal("{}", sent.body)
        assert_equal({
            ["Authorization"] = "Bearer key",
            ["Content-Type"] = "application/json",
            ["Content-Length"] = "2",
        }, sent.headers)
    end)

    it("reports errors", function()
        respond(200, "not json")
        assert_equal({ ok = false, error = "The response is not valid JSON." }, Api.queryModel(CONFIG, "p"))
        respond(200, '{"error": {"message": "bad"}}')
        assert_equal({ ok = false, error = "The API returned an error: bad" }, Api.queryModel(CONFIG, "p"))
        respond(200, '{"choices": [{"message": {"content": null}}], "error": null}')
        assert_equal({ ok = false, error = "The model returned an empty answer." }, Api.queryModel(CONFIG, "p"))
        respond(404, "")
        assert_equal({ ok = false, error = "Not found. Check the model and the API endpoint. (HTTP 404)" },
            Api.queryModel(CONFIG, "p"))
    end)

    it("reports network errors", function()
        NetRequest.send = function() return nil, "timeout" end
        assert_equal({ ok = false, error = "timeout" }, Api.queryModel(CONFIG, "p"))
        assert_equal({ ok = false, error = "timeout" }, Api.fetchModels(CONFIG))
    end)
end)

describe("Api.fetchModels", function()
    it("lists the chat models in order", function()
        local sent = respond(200, '{"data": [{"id": "zeta"}, {"id": "whisper-1"}, {"id": "alpha"}]}')
        assert_equal({ ok = true, models = { "alpha", "zeta" } }, Api.fetchModels(CONFIG))
        assert_equal("https://host/v1/models", sent.url)
        assert_equal("GET", sent.method)
        assert_equal({ ["Authorization"] = "Bearer key" }, sent.headers)
    end)

    it("reports an unusable list", function()
        respond(200, "not json")
        assert_equal({ ok = false, error = "Could not parse the model list." }, Api.fetchModels(CONFIG))
        respond(200, '{"data": [{"id": "whisper-1"}]}')
        assert_equal({ ok = false, error = "No models available for this API key." }, Api.fetchModels(CONFIG))
    end)
end)

describe("Api.modelsUrl", function()
    it("derives the URL from the endpoint", function()
        assert_equal("https://host/v1/models", Api.modelsUrl("https://host/v1/chat/completions/"))
        assert_equal("https://host/v1/models", Api.modelsUrl("https://host/v1/"))
    end)
end)
