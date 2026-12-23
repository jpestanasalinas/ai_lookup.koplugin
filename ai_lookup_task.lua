--[[--
ai_lookup_task.lua — tareas de red en segundo plano, con aviso cancelable.

La red va siempre en un subproceso (Trapper). Es importante NO bloquear el hilo
principal con la peticion: en Android eso hace crashear el hilo de render
(hwuiTask) del proceso.
--]]

local InfoMessage = require("ui/widget/infomessage")
local NetworkMgr = require("ui/network/manager")
local Trapper = require("ui/trapper")
local UIManager = require("ui/uimanager")
local logger = require("logger")
local _ = require("ai_lookup_i18n")
local T = require("ffi/util").template

local Task = {}

local function notify(text)
    UIManager:show(InfoMessage:new{ text = text })
end

local function log_error(err)
    logger.warn("AI Lookup error:", debug.traceback(tostring(err), 2))
    return tostring(err)
end

-- options:
--   message: aviso que se muestra mientras tanto; tocar la pantalla cancela
--   work: se ejecuta en el subproceso, sin tocar la interfaz, y devuelve
--         { ok = true, ... } o { ok = false, error = ... }
--   on_success: recibe el resultado de work cuando ok es true
--   on_cancel: se llama si el usuario cancela (opcional)
--   error_text: plantilla del mensaje de error; %1 es el detalle
--   no_response_text: mensaje si el subproceso no devuelve nada
--
-- Si no hay conexion, KOReader la activa y repite la tarea despues.
function Task.run(options)
    local function run()
        Trapper:wrap(function()
            local completed, result = Trapper:dismissableRunInSubprocess(function()
                local ok, res = xpcall(options.work, log_error)
                return ok and res or { ok = false, error = not ok and res or nil }
            end, options.message)

            if not completed then
                if options.on_cancel then
                    options.on_cancel()
                end
                return
            end
            if type(result) ~= "table" then
                logger.warn("AI Lookup: the subprocess did not return a result")
                notify(options.no_response_text)
                return
            end
            if not result.ok then
                notify(T(options.error_text, tostring(result.error or _("unknown error"))))
                return
            end

            local ok, err = xpcall(function()
                options.on_success(result)
            end, log_error)
            if not ok then
                notify(T(_("AI Lookup error:\n%1"), err))
            end
        end)
    end

    if NetworkMgr:willRerunWhenOnline(run) then
        return
    end
    run()
end

return Task
