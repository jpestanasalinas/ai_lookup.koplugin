local DictEntry = require("ai_lookup_dictentry")
local decode = require("json_decode")

local VALID = [[
{
  "headword": "efímero",
  "etymology": "Del griego.",
  "senses": [
    {"pos": "adj.", "definition": "Pasajero.", "example": "La fama es efímera"},
    {"pos": "adj.", "definition": "Que dura un día.", "example": "Una flor efímera"}
  ],
  "synonyms": ["fugaz", "breve"],
  "antonyms": ["duradero"],
  "context": {"sense": 2, "explanation": "Que no permanece."}
}]]

local function parse(text)
    return DictEntry.parse(text, decode)
end

describe("DictEntry.parse", function()
    it("reads a valid entry", function()
        assert_equal({
            headword = "efímero",
            etymology = "Del griego.",
            senses = {
                { pos = "adj.", definition = "Pasajero.", example = "La fama es efímera" },
                { pos = "adj.", definition = "Que dura un día.", example = "Una flor efímera" },
            },
            synonyms = { "fugaz", "breve" },
            antonyms = { "duradero" },
            context = "Que no permanece.",
            context_sense = 2,
        }, parse(VALID))
    end)

    it("ignores text and code fences around the object", function()
        local entry = parse("Here is the entry:\n```json\n" .. VALID .. "\n```\nHope it helps.")
        assert_equal("efímero", entry.headword)
        assert_equal(2, #entry.senses)
    end)

    it("rejects truncated JSON", function()
        assert_equal(nil, parse(VALID:sub(1, #VALID - 1)))
        assert_equal(nil, parse(VALID:sub(1, 40)))
    end)

    it("rejects text without an object", function()
        assert_equal(nil, parse("I don't know that word."))
        assert_equal(nil, parse(nil))
    end)

    it("discards null values", function()
        local entry = parse([[
{"headword": "run", "etymology": null,
 "senses": [null, {"pos": null, "definition": null},
            {"pos": null, "definition": "Move fast.", "example": null}],
 "synonyms": [null, "sprint"], "antonyms": null,
 "context": {"sense": null, "explanation": null}}]])
        assert_equal({
            headword = "run",
            senses = { { definition = "Move fast." } },
            synonyms = { "sprint" },
            antonyms = {},
        }, entry)
    end)

    it("rejects an entry without a headword", function()
        assert_equal(nil, parse([[{"headword": null, "senses": [{"definition": "x"}]}]]))
    end)

    it("rejects an entry without senses or context", function()
        assert_equal(nil, parse([[{"headword": "run", "senses": null, "context": null}]]))
    end)

    it("keeps at most three senses and six words", function()
        local entry = parse([[
{"headword": "x",
 "senses": [{"definition": "1"}, {"definition": "2"}, {"definition": "3"}, {"definition": "4"}],
 "synonyms": ["a", "b", "c", "d", "e", "f", "g"]}]])
        assert_equal(3, #entry.senses)
        assert_equal(6, #entry.synonyms)
    end)

    it("omits the context sense when it does not exist", function()
        local entry = parse((VALID:gsub('"sense": 2', '"sense": 9')))
        assert_equal(nil, entry.context_sense)
        assert_equal("Que no permanece.", entry.context)
    end)
end)

describe("DictEntry rendering", function()
    it("escapes HTML coming from the model", function()
        local html = DictEntry.toHtml(parse([[{"headword": "<b>&", "senses": [{"definition": "x"}]}]]), "English")
        assert_equal('<p class="headword">&lt;b&gt;&amp;</p>\n<p>x</p>', html)
    end)

    it("composes the plain text entry", function()
        local plain = DictEntry.toPlain(parse(VALID), "Spanish")
        assert_equal(table.concat({
            "efímero",
            "Del griego.",
            "",
            "1. adj. Pasajero. «La fama es efímera»",
            "2. adj. Que dura un día. «Una flor efímera»",
            "Sin. fugaz, breve.",
            "Ant. duradero.",
            "",
            "◆ En este pasaje (acep. 2): Que no permanece.",
        }, "\n"), plain)
    end)
end)
