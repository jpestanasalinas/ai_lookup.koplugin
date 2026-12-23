--[[--
ai_lookup_answercache.lua — respuestas guardadas, para no repetir una consulta identica.

No depende de ningun widget de KOReader: recibe el almacen (un LuaSettings) y la
funcion de resumen como parametros.
--]]

-- Al superar el limite se descarta la respuesta guardada hace mas tiempo.
local MAX_ENTRIES = 100
-- Una respuesta mas larga no se guarda, para acotar el tamano del archivo.
local MAX_ANSWER_BYTES = 16 * 1024

local AnswerCache = {}
AnswerCache.__index = AnswerCache

function AnswerCache.new(store, digest)
    return setmetatable({ store = store, digest = digest }, AnswerCache)
end

-- La clave resume todo lo que determina la respuesta. Cada parte va precedida de
-- su longitud para que dos repartos distintos del mismo texto no coincidan.
function AnswerCache:key(...)
    local parts = {}
    for i = 1, select("#", ...) do
        local part = tostring((select(i, ...)))
        parts[i] = #part .. ":" .. part
    end
    return self.digest(table.concat(parts))
end

function AnswerCache:entries()
    local entries = self.store:readSetting("entries")
    return type(entries) == "table" and entries or {}
end

function AnswerCache:count()
    return #self:entries()
end

function AnswerCache:get(key)
    for _, entry in ipairs(self:entries()) do
        if entry.key == key and type(entry.text) == "string" then
            return entry.text
        end
    end
    return nil
end

-- Guarda la respuesta como la mas reciente, sustituyendo la anterior de la
-- misma clave.
function AnswerCache:put(key, text)
    local entries = self:entries()
    for i = #entries, 1, -1 do
        if entries[i].key == key then
            table.remove(entries, i)
        end
    end
    if #text <= MAX_ANSWER_BYTES then
        entries[#entries + 1] = { key = key, text = text }
    end
    while #entries > MAX_ENTRIES do
        table.remove(entries, 1)
    end
    self.store:saveSetting("entries", entries)
    self.store:flush()
end

function AnswerCache:clear()
    self.store:saveSetting("entries", {})
    self.store:flush()
    -- flush() puede dejar las respuestas anteriores en la copia de respaldo.
    if self.store.file then
        os.remove(self.store.file .. ".old")
    end
end

return AnswerCache
