require("koreader_stubs")
local NetworkMgr = require("ui/network/manager")
local Task = require("ai_lookup_task")
local Trapper = require("ui/trapper")
local UIManager = require("ui/uimanager")

-- Ejecuta la tarea y devuelve lo que ocurrio, en orden. state indica si el
-- usuario cancela, si el subproceso no responde o si no hay conexion.
local function run(work, state, on_success)
    state = state or {}
    local events = {}
    local function add(event) events[#events + 1] = event end
    UIManager.show = function(_, widget) add("show: " .. widget.text) end
    NetworkMgr.willRerunWhenOnline = function() return state.offline or false end
    Trapper.wrap = function(_, body) body() end
    Trapper.dismissableRunInSubprocess = function(_, body)
        if state.cancelled then return false end
        local result = body()
        if state.lost then return true end
        return true, result
    end
    Task.run{
        work = work,
        on_success = on_success or function(result) add("success: " .. result.value) end,
        on_cancel = not state.silent and function() add("cancel") end or nil,
        error_text = "failed: %1",
        no_response_text = "no response",
    }
    return events
end

local function succeed() return { ok = true, value = "v" } end

describe("Task.run", function()
    it("passes the result on", function()
        assert_equal({ "success: v" }, run(succeed))
    end)

    it("shows the error", function()
        assert_equal({ "show: failed: x" }, run(function() return { ok = false, error = "x" } end))
        assert_equal({ "show: failed: unknown error" }, run(function() return { ok = false } end))
    end)

    it("shows the error raised by the work", function()
        assert_equal({ "show: failed: boom" }, run(function() error("boom", 0) end))
    end)

    it("shows the error raised by on_success", function()
        assert_equal({ "show: AI Lookup error:\nboom" }, run(succeed, nil, function() error("boom", 0) end))
    end)

    it("handles cancellation", function()
        assert_equal({ "cancel" }, run(succeed, { cancelled = true }))
        assert_equal({}, run(succeed, { cancelled = true, silent = true }))
    end)

    it("reports a lost subprocess", function()
        assert_equal({ "show: no response" }, run(succeed, { lost = true }))
    end)

    it("does nothing until there is a connection", function()
        assert_equal({}, run(succeed, { offline = true }))
    end)
end)
