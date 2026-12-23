--[[--
ai_lookup_notesave.lua — decide donde y como se guarda una respuesta como nota.

No depende de ningun modulo de KOReader, para poder probarlo fuera de el.
--]]

local NoteSave = {}

local function same_position(a, b, paging)
    if not paging then
        return a.pos0 == b.pos0 and a.pos1 == b.pos1
    end
    return a.pos0.page == b.pos0.page and a.pos1.page == b.pos1.page
        and a.pos0.x == b.pos0.x and a.pos0.y == b.pos0.y
        and a.pos1.x == b.pos1.x and a.pos1.y == b.pos1.y
end

-- Indice del resaltado que ocupa exactamente la seleccion, o nil. Los
-- marcadores de pagina (sin "drawer") no cuentan.
function NoteSave.findHighlight(annotations, selection, paging)
    for index, item in ipairs(annotations) do
        if item.drawer and item.pos0 and item.pos1 and same_position(item, selection, paging) then
            return index
        end
    end
end

-- Indica si la nota ya incluye el texto, para no guardarlo dos veces.
function NoteSave.contains(note, text)
    return note ~= nil and note:find(text, 1, true) ~= nil
end

-- Anade el texto al final de la nota, separado por una linea en blanco (igual
-- que hace KOReader).
function NoteSave.append(note, text)
    return note .. "\n\n" .. text
end

return NoteSave
