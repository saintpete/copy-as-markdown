import Foundation
import Testing
@testable import MarkdownEngine

struct SerializerTests {
    private func render(_ blocks: [Block], options: MarkdownOptions = MarkdownOptions()) -> String {
        MarkdownSerializer(options: options).render(MarkdownDocument(blocks: blocks))
    }

    @Test func bulletAndEmphasisMarkersAreConfigurable() {
        var options = MarkdownOptions()
        options.bulletMarker = .asterisk
        options.emphasisMarker = .underscore
        options.strongMarker = .underscores
        let document: [Block] = [
            .list(List(ordered: false, items: [
                ListItem(blocks: [.paragraph([.emphasis([.text("a")]), .text(" "), .strong([.text("b")])])]),
            ])),
        ]
        #expect(render(document, options: options) == "* _a_ __b__")
    }

    @Test func hardBreakStyles() {
        let paragraph: [Block] = [.paragraph([.text("one"), .lineBreak, .text("two")])]
        #expect(render(paragraph) == "one  \ntwo")
        var options = MarkdownOptions()
        options.hardBreakStyle = .backslash
        #expect(render(paragraph, options: options) == "one\\\ntwo")
    }

    @Test func orderedListIndentationFollowsMarkerWidth() {
        let nested = List(ordered: false, items: [ListItem(blocks: [.paragraph([.text("child")])])])
        let items = (1...10).map { number in
            ListItem(blocks: [.paragraph([.text("item \(number)")])] + (number == 10 ? [.list(nested)] : []))
        }
        let output = render([.list(List(ordered: true, start: 1, items: items))])
        #expect(output.hasSuffix("10. item 10\n    - child"))
    }

    @Test func codeSpansPickASafeFence() {
        #expect(render([.paragraph([.code("a`b")])]) == "``a`b``")
        #expect(render([.paragraph([.code("`lead")])]) == "`` `lead ``")
        #expect(render([.paragraph([.code("multi\nline")])]) == "`multi line`")
    }

    @Test func codeBlockFenceGrowsPastContent() {
        let output = render([.codeBlock(language: "md", code: "```\nx\n```")])
        #expect(output == "````md\n```\nx\n```\n````")
    }

    @Test func linkDestinationsAreMadeSafe() {
        let link: Inline = .link(destination: "https://ex.com/a b", title: "t\"q", [.text("x")])
        #expect(render([.paragraph([link])]) == "[x](https://ex.com/a%20b \"t\\\"q\")")
        let balanced: Inline = .link(destination: "https://ex.com/(ok)", title: nil, [.text("x")])
        #expect(render([.paragraph([balanced])]) == "[x](https://ex.com/(ok))")
    }

    @Test func autolinksWhenTextMatchesDestination() {
        let link: Inline = .link(destination: "https://ex.com", title: nil, [.text("https://ex.com")])
        #expect(render([.paragraph([link])]) == "<https://ex.com>")
    }

    @Test func tableCellsEscapePipesAndBreaks() {
        let table = Table(
            header: [[.text("a|b")], [.code("c|d")]],
            alignments: [.left, .right],
            rows: [[[.text("x"), .lineBreak, .text("y")], [.text("z")]]]
        )
        let expected = """
        | a\\|b   | `c\\|d` |
        | :----- | -----: |
        | x<br>y | z      |
        """
        #expect(render([.table(table)]) == expected)
    }

    @Test func headingTrailingHashIsEscaped() {
        #expect(render([.heading(level: 2, [.text("C #")])]) == "## C \\#")
        #expect(render([.heading(level: 2, [.text("C#")])]) == "## C#")
    }

    @Test func blockquoteSeparatesInnerBlocks() {
        let output = render([.blockquote([.paragraph([.text("a")]), .paragraph([.text("b")])])])
        #expect(output == "> a\n>\n> b")
    }
}

struct NormalizerTests {
    @Test func mergesAdjacentFormatting() {
        let input: [Inline] = [.strong([.text("a")]), .strong([.text("b")]), .text(" c")]
        #expect(InlineNormalizer.normalize(input) == [.strong([.text("ab")]), .text(" c")])
    }

    @Test func hoistsEdgeWhitespaceOutOfContainers() {
        let input: [Inline] = [.text("x"), .strong([.text(" y ")]), .text("z")]
        #expect(InlineNormalizer.normalize(input) == [.text("x "), .strong([.text("y")]), .text(" z")])
    }

    @Test func trimsBreaksAndWhitespaceAtEdges() {
        let input: [Inline] = [.lineBreak, .text("  a "), .lineBreak, .text(" b "), .lineBreak]
        #expect(InlineNormalizer.normalize(input) == [.text("a"), .lineBreak, .text("b")])
    }

    @Test func splitsParagraphsOnDoubleBreaks() {
        let input: [Inline] = [.text("a"), .lineBreak, .text(" "), .lineBreak, .text("b"), .lineBreak, .text("c")]
        let runs = InlineNormalizer.splitParagraphs(input)
        #expect(runs.count == 2)
        #expect(InlineNormalizer.normalize(runs[1]) == [.text("b"), .lineBreak, .text("c")])
    }
}

struct EscaperTests {
    @Test func lineStartConstructs() {
        #expect(MarkdownEscaper.escapeLineStart("# h") == "\\# h")
        #expect(MarkdownEscaper.escapeLineStart("#tag") == "#tag")
        #expect(MarkdownEscaper.escapeLineStart("12. x") == "12\\. x")
        #expect(MarkdownEscaper.escapeLineStart("12.5 x") == "12.5 x")
        #expect(MarkdownEscaper.escapeLineStart("- x") == "\\- x")
        #expect(MarkdownEscaper.escapeLineStart("-x") == "-x")
        #expect(MarkdownEscaper.escapeLineStart("===") == "\\===")
        #expect(MarkdownEscaper.escapeLineStart("> q") == "\\> q")
    }

    @Test func intrawordUnderscoresSurvive() {
        #expect(MarkdownEscaper.escapeText("snake_case _x_", inTable: false) == "snake_case \\_x\\_")
    }
}
