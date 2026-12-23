-- Decodificador JSON minimo para las pruebas. Como el de KOReader sin la opcion
-- "simple", representa null con una funcion, no con nil. No admite escapes \u.

local function null() end

local ESCAPES = { ['"'] = '"', ["\\"] = "\\", ["/"] = "/", n = "\n", t = "\t", r = "\r" }

return function(text)
    local pos = 1

    local function peek()
        pos = text:find("%S", pos) or #text + 1
        return text:sub(pos, pos)
    end

    local function expect(char)
        assert(peek() == char, "expected " .. char .. " at byte " .. pos)
        pos = pos + 1
    end

    local function parseString()
        expect('"')
        local out = {}
        while true do
            local char = text:sub(pos, pos)
            assert(char ~= "", "unterminated string")
            pos = pos + 1
            if char == '"' then
                return table.concat(out)
            end
            if char == "\\" then
                char = assert(ESCAPES[text:sub(pos, pos)], "unsupported escape")
                pos = pos + 1
            end
            out[#out + 1] = char
        end
    end

    local function parseValue()
        local char = peek()
        if char == '"' then
            return parseString()
        end
        if char == "{" or char == "[" then
            local close = char == "{" and "}" or "]"
            local out = {}
            pos = pos + 1
            if peek() == close then
                pos = pos + 1
                return out
            end
            while true do
                if char == "{" then
                    local key = parseString()
                    expect(":")
                    out[key] = parseValue()
                else
                    out[#out + 1] = parseValue()
                end
                if peek() ~= "," then
                    break
                end
                pos = pos + 1
            end
            expect(close)
            return out
        end
        for word, value in pairs({ ["true"] = true, ["false"] = false, ["null"] = null }) do
            if text:sub(pos, pos + #word - 1) == word then
                pos = pos + #word
                return value
            end
        end
        local number = text:match("^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
        assert(number, "unexpected character at byte " .. pos)
        pos = pos + #number
        return tonumber(number)
    end

    local value = parseValue()
    assert(peek() == "", "trailing data")
    return value
end
