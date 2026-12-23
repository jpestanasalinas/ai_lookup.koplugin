local NoteSave = require("ai_lookup_notesave")

describe("NoteSave.findHighlight", function()
    it("finds a highlight by its xpointers", function()
        local annotations = {
            { drawer = "lighten", pos0 = "a", pos1 = "b" },
            { drawer = "lighten", pos0 = "c", pos1 = "d" },
        }
        assert_equal(2, NoteSave.findHighlight(annotations, { pos0 = "c", pos1 = "d" }))
    end)

    it("ignores page bookmarks and partial matches", function()
        local annotations = {
            { page = "a" },
            { drawer = "lighten", pos0 = "a", pos1 = "z" },
        }
        assert_equal(nil, NoteSave.findHighlight(annotations, { pos0 = "a", pos1 = "b" }))
    end)

    it("compares page and coordinates in paged documents", function()
        local function position(page, x)
            return { page = page, x = x, y = 5 }
        end
        local annotations = {
            { page = 3 },
            { drawer = "lighten", pos0 = position(3, 1), pos1 = position(3, 9) },
        }
        local same = { pos0 = position(3, 1), pos1 = position(3, 9) }
        local other_page = { pos0 = position(4, 1), pos1 = position(4, 9) }
        assert_equal(2, NoteSave.findHighlight(annotations, same, true))
        assert_equal(nil, NoteSave.findHighlight(annotations, other_page, true))
    end)
end)

describe("NoteSave notes", function()
    it("detects a text that the note already has", function()
        assert_equal(true, NoteSave.contains("mine\n\n50% (a)", "50% (a)"))
        assert_equal(false, NoteSave.contains("mine", "other"))
        assert_equal(false, NoteSave.contains(nil, "other"))
    end)

    it("appends after a blank line", function()
        assert_equal("mine\n\nanswer", NoteSave.append("mine", "answer"))
    end)
end)
