-- Ejecuta las pruebas desde la raiz del repositorio: luajit spec/run.lua
-- Sin dependencias: basta con LuaJIT, el interprete que usa KOReader.

package.path = "./?.lua;./spec/?.lua;" .. package.path

local SPECS = {
    "answercache_spec", "api_spec", "apierror_spec", "dictentry_spec",
    "notesave_spec", "task_spec", "textutil_spec", "tls_spec", "updater_spec",
}

local passed, failed = 0, 0
local group = ""

function describe(name, body)
    group = name
    body()
end

function it(name, body)
    local ok, err = xpcall(body, debug.traceback)
    if ok then
        passed = passed + 1
    else
        failed = failed + 1
        print("FAIL " .. group .. ": " .. name .. "\n" .. tostring(err))
    end
end

local function show(value)
    if type(value) == "string" then
        return string.format("%q", value)
    end
    return tostring(value)
end

local function same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then
        return a == b
    end
    for key, value in pairs(a) do
        if not same(value, b[key]) then
            return false
        end
    end
    for key in pairs(b) do
        if a[key] == nil then
            return false
        end
    end
    return true
end

-- Compara por contenido, tambien las tablas.
function assert_equal(expected, actual)
    if not same(expected, actual) then
        error("expected " .. show(expected) .. ", got " .. show(actual), 2)
    end
end

for _, spec in ipairs(SPECS) do
    require(spec)
end

print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
