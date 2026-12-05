import AppKit
import Foundation
import Testing
@testable import MarkdownEngine

/// Builds attributed strings the way Cocoa apps do and checks the inferred structure.
struct RichTextTests {
    private let body = NSFont.systemFont(ofSize: 13)
    private let bold = NSFont.boldSystemFont(ofSize: 13)

    private var italic: NSFont {
        NSFont(descriptor: body.fontDescriptor.withSymbolicTraits(.italic), size: 13) ?? body
    }

    private func paragraph(_ parts: [(String, [NSAttributedString.Key: Any])], newline: Bool = true) -> NSAttributedString {
        let result = NSMutableAttributedString()
        for (text, attributes) in parts {
            result.append(NSAttributedString(string: text, attributes: attributes))
        }
        if newline { result.append(NSAttributedString(string: "\n", attributes: parts.last?.1 ?? [:])) }
        return result
    }

    @Test func inlineFormattingFromFontTraits() {
        let text = paragraph([
            ("Hello ", [.font: body]),
            ("bold", [.font: bold]),
            (" and ", [.font: body]),
            ("italic", [.font: italic]),
            (" plus ", [.font: body]),
            ("struck", [.font: body, .strikethroughStyle: NSUnderlineStyle.single.rawValue]),
            (" and a ", [.font: body]),
            ("link", [.font: body, .link: URL(string: "https://example.com")!]),
            (".", [.font: body]),
        ])
        let markdown = AttributedStringToMarkdownConverter().markdown(from: text)
        #expect(markdown == "Hello **bold** and *italic* plus ~~struck~~ and a [link](https://example.com).")
    }

    @Test func largerFontsBecomeHeadings() {
        let text = NSMutableAttributedString()
        text.append(paragraph([("Title", [.font: NSFont.boldSystemFont(ofSize: 24)])]))
        text.append(paragraph([("Section", [.font: NSFont.boldSystemFont(ofSize: 18)])]))
        text.append(paragraph([("Body text that is long enough to be the dominant size.", [.font: body])]))
        text.append(paragraph([("More body text, also at the body size.", [.font: body])], newline: false))
        let markdown = AttributedStringToMarkdownConverter().markdown(from: text)
        #expect(markdown == "# Title\n\n## Section\n\nBody text that is long enough to be the dominant size.\n\nMore body text, also at the body size.")
    }

    @Test func textListsBecomeMarkdownLists() {
        let bulletStyle = NSMutableParagraphStyle()
        bulletStyle.textLists = [NSTextList(markerFormat: .disc, options: 0)]
        let nestedStyle = NSMutableParagraphStyle()
        nestedStyle.textLists = [NSTextList(markerFormat: .disc, options: 0), NSTextList(markerFormat: .decimal, options: 0)]

        let text = NSMutableAttributedString()
        text.append(paragraph([("Intro", [.font: body])]))
        text.append(paragraph([("\t•\tFirst", [.font: body, .paragraphStyle: bulletStyle])]))
        text.append(paragraph([("\t•\tSecond", [.font: body, .paragraphStyle: bulletStyle])]))
        text.append(paragraph([("\t1.\tNested", [.font: body, .paragraphStyle: nestedStyle])]))
        text.append(paragraph([("Outro", [.font: body])], newline: false))

        let markdown = AttributedStringToMarkdownConverter().markdown(from: text)
        #expect(markdown == "Intro\n\n- First\n- Second\n  1. Nested\n\nOutro")
    }

    @Test func monospacedParagraphsBecomeCodeBlocks() {
        let mono = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        let text = NSMutableAttributedString()
        text.append(paragraph([("Run this:", [.font: body])]))
        text.append(paragraph([("let x = 1", [.font: mono])]))
        text.append(paragraph([("print(x)", [.font: mono])]))
        text.append(paragraph([("Inline ", [.font: body]), ("code", [.font: mono]), (" too.", [.font: body])], newline: false))
        let markdown = AttributedStringToMarkdownConverter().markdown(from: text)
        #expect(markdown == "Run this:\n\n```\nlet x = 1\nprint(x)\n```\n\nInline `code` too.")
    }

    @Test func rtfRoundTripThroughConverterFacade() throws {
        let text = paragraph([("Round ", [.font: body]), ("trip", [.font: bold])], newline: false)
        let data = try #require(text.rtf(from: NSRange(location: 0, length: text.length), documentAttributes: [:]))
        let markdown = try MarkdownConverter().markdown(from: .rtf(data))
        #expect(markdown == "Round **trip**")
    }

    @Test func facadeFallsBackPastEmptyHTML() throws {
        let markdown = try MarkdownConverter().markdown(fromFirstOf: [.html("<p>  </p>"), .plainText("plain")])
        #expect(markdown == "plain")
    }

    @Test func facadeThrowsWhenNothingConverts() {
        #expect(throws: ConversionError.nothingToConvert) {
            try MarkdownConverter().markdown(fromFirstOf: [])
        }
    }
}

struct PasteboardTests {
    @Test func prefersHTMLAndWritesMarkdown() throws {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name(rawValue: "CopyAsMarkdownTests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }

        pasteboard.clearContents()
        pasteboard.setString("<p><b>Hi</b></p>", forType: .html)
        pasteboard.setString("Hi", forType: .string)

        let candidates = PasteboardReader.candidates(on: pasteboard)
        #expect(candidates.first == .html("<p><b>Hi</b></p>"))
        #expect(candidates.last == .plainText("Hi"))

        let markdown = try MarkdownConverter().markdown(fromFirstOf: candidates)
        #expect(markdown == "**Hi**")

        PasteboardReader.write(markdown: markdown, to: pasteboard)
        #expect(pasteboard.string(forType: .string) == "**Hi**")
        #expect(pasteboard.string(forType: PasteboardReader.markdownType) == "**Hi**")
        #expect(pasteboard.data(forType: .html) == nil)
    }
}
