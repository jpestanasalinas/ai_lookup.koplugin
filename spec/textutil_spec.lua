local TextUtil = require("ai_lookup_textutil")

local MAX = TextUtil.MAX_CONTEXT_BYTES

-- Indica si la cadena es UTF-8 bien formado (caracteres completos).
local function is_utf8(s)
    local rest = s:gsub("[%z\1-\127]", "")
        :gsub("[\194-\223][\128-\191]", "")
        :gsub("[\224-\239][\128-\191][\128-\191]", "")
        :gsub("[\240-\244][\128-\191][\128-\191][\128-\191]", "")
    return rest == ""
end

describe("TextUtil.markdownToPlain", function()
    it("removes emphasis, headings and code marks", function()
        assert_equal("Title\nbold, italic, more and code",
            TextUtil.markdownToPlain("## Title\n**bold**, *italic*, __more__ and `code`"))
    end)

    it("turns list markers into bullets and normalizes line breaks", function()
        assert_equal("• one\n• two", TextUtil.markdownToPlain("- one\r\n* two"))
    end)

    it("drops code fences", function()
        assert_equal("x = 1\n", TextUtil.markdownToPlain("```lua\nx = 1\n```"))
    end)

    it("accepts nil", function()
        assert_equal(nil, TextUtil.markdownToPlain(nil))
    end)
end)

describe("TextUtil.markdownToHtml", function()
    it("renders bold, italic and headings", function()
        assert_equal("<b>Title</b>\n<b>bold</b> and <i>italic</i><br/>",
            TextUtil.markdownToHtml("# Title\n**bold** and *italic*"))
    end)

    it("opens and closes lists", function()
        assert_equal("a<br/>\n<ul>\n<li>one</li>\n<li>two</li>\n</ul>\nb<br/>",
            TextUtil.markdownToHtml("a\n- one\n- two\nb"))
        assert_equal("<ul>\n<li>last</li>\n</ul>", TextUtil.markdownToHtml("- last"))
    end)

    it("escapes HTML coming from the model", function()
        assert_equal("&lt;script&gt; &amp;<br/>", TextUtil.markdownToHtml("<script> &"))
    end)

    it("accepts nil", function()
        assert_equal(nil, TextUtil.markdownToHtml(nil))
    end)
end)

describe("TextUtil.utf8Head", function()
    it("does not split a character", function()
        assert_equal("a", TextUtil.utf8Head("añ", 2))
        assert_equal("añ", TextUtil.utf8Head("añ", 3))
    end)
end)

describe("TextUtil.buildContext", function()
    it("marks the selection and collapses spaces", function()
        assert_equal("one [[two three]] four",
            TextUtil.buildContext(" two\nthree ", "one  ", "\n four"))
    end)

    it("accepts missing surroundings", function()
        assert_equal("[[word]]", TextUtil.buildContext("word", nil, nil))
    end)

    it("trims the ends farthest from the selection", function()
        local context = TextUtil.buildContext("sel",
            "START " .. string.rep("a ", MAX) .. "near-before",
            "near-after " .. string.rep("b ", MAX) .. "END")
        assert_equal(true, context:find("near-before [[sel]] near-after", 1, true) ~= nil)
        assert_equal(nil, context:find("START", 1, true))
        assert_equal(nil, context:find("END", 1, true))
        assert_equal("…", context:sub(1, #"…"))
        assert_equal("…", context:sub(-#"…"))
        -- Las dos marcas de recorte no cuentan para el limite.
        assert_equal(true, #context <= MAX + 2 * #"…")
    end)

    it("gives the unused half to the other side", function()
        local context = TextUtil.buildContext("sel", "short", string.rep("b", 2 * MAX))
        assert_equal("short [[sel]] bbb", context:sub(1, 17))
        assert_equal(MAX + #"…", #context)
    end)

    it("does not split characters when trimming", function()
        for offset = 0, 3 do
            local pad = string.rep("x", offset)
            local context = TextUtil.buildContext("sel",
                string.rep("ñ€", MAX) .. pad, pad .. string.rep("€ñ", MAX))
            assert_equal(true, is_utf8(context))
        end
    end)

    it("always keeps the whole selection", function()
        local selection = string.rep("s", 2 * MAX)
        local context = TextUtil.buildContext(selection, "before", "after")
        assert_equal(true, context:find("[[" .. selection .. "]]", 1, true) ~= nil)
    end)
end)
