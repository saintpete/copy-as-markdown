import Foundation
import SwiftSoup

/// Converts an HTML string (typically a browser's clipboard fragment) into Markdown.
public struct HTMLToMarkdownConverter: Sendable {
    public var options: MarkdownOptions

    public init(options: MarkdownOptions = MarkdownOptions()) {
        self.options = options
    }

    public func document(from html: String) throws -> MarkdownDocument {
        let parsed = try SwiftSoup.parse(html)
        let root: Element = parsed.body() ?? parsed
        let builder = HTMLBlockBuilder(options: options)
        try builder.convertChildren(of: root, context: InlineContext())
        return MarkdownDocument(blocks: builder.finish())
    }

    public func markdown(from html: String) throws -> String {
        MarkdownSerializer(options: options).render(try document(from: html))
    }
}

/// The subset of CSS that changes how text should be rendered in Markdown.
///
/// Google Docs wraps its whole clipboard payload in `<b style="font-weight:normal">`,
/// and marks real bold text with `<span style="font-weight:700">`, so tag names alone
/// are not enough.
struct InlineStyle {
    var bold: Bool?
    var italic: Bool?
    var strikethrough = false
    var hidden = false

    init(element: Element) throws {
        guard element.hasAttr("style") else { return }
        for (name, value) in InlineStyle.declarations(in: try element.attr("style")) {
            switch name {
            case "font-weight":
                if let weight = Int(value) {
                    bold = weight >= 600
                } else if value == "bold" || value == "bolder" {
                    bold = true
                } else if value == "normal" || value == "lighter" {
                    bold = false
                }
            case "font-style":
                if value.hasPrefix("italic") || value.hasPrefix("oblique") {
                    italic = true
                } else if value == "normal" {
                    italic = false
                }
            case "text-decoration", "text-decoration-line":
                if value.contains("line-through") { strikethrough = true }
            case "display":
                if value == "none" { hidden = true }
            case "visibility":
                if value == "hidden" { hidden = true }
            default:
                break
            }
        }
    }

    static func declarations(in style: String) -> [(name: String, value: String)] {
        style.split(separator: ";").compactMap { declaration in
            let parts = declaration.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { return nil }
            return (
                parts[0].trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                parts[1].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            )
        }
    }
}

/// Walks a SwiftSoup tree and accumulates Markdown blocks.
///
/// Inline content is collected into a pending paragraph; block elements flush it. Formatting
/// is carried in `InlineContext` and applied to each text leaf, which lets inline elements
/// wrap block elements (as `<a>` and Google Docs' `<b>` wrapper do) without special cases.
final class HTMLBlockBuilder {
    private let options: MarkdownOptions
    private var blocks: [Block] = []
    private var inlines: [Inline] = []

    init(options: MarkdownOptions) {
        self.options = options
    }

    func finish() -> [Block] {
        flushParagraph()
        return blocks
    }

    // MARK: - Tag tables

    /// Elements whose content never belongs in the output.
    static let skippedTags: Set<String> = [
        "script", "style", "head", "title", "meta", "link", "base", "noscript", "template",
        "svg", "math", "iframe", "object", "embed", "video", "audio", "canvas", "map", "area",
        "select", "textarea", "option", "optgroup", "datalist", "dialog", "source", "track",
        "param", "colgroup", "col", "wbr",
    ]

    /// Elements that start and end a paragraph but have no other meaning.
    static let blockContainerTags: Set<String> = [
        "p", "div", "section", "article", "main", "header", "footer", "nav", "aside", "figure",
        "figcaption", "address", "form", "fieldset", "legend", "center", "details", "summary",
        "dd", "dl", "body", "html", "tbody", "thead", "tfoot", "tr", "td", "th", "caption",
        "hgroup", "search",
    ]

    /// Elements inside `<pre>` that imply a line break after their content.
    static let lineBlockTags: Set<String> = ["div", "p", "li", "tr"]

    // MARK: - Tree walk

    func convertChildren(of element: Element, context: InlineContext) throws {
        for node in element.getChildNodes() {
            if let text = node as? TextNode {
                appendText(text.getWholeText(), context: context)
            } else if let child = node as? Element {
                try convert(child, context: context)
            }
            // Comments, doctype and data nodes (script bodies) are dropped.
        }
    }

    private func convert(_ element: Element, context: InlineContext) throws {
        let tag = element.tagName().lowercased()
        if Self.skippedTags.contains(tag) { return }

        let style = try InlineStyle(element: element)
        let ariaHidden = try element.attr("aria-hidden").lowercased() == "true"
        if style.hidden || element.hasAttr("hidden") || ariaHidden {
            return
        }

        var ctx = context
        if let bold = style.bold { ctx.strong = bold }
        if let italic = style.italic { ctx.emphasis = italic }
        if style.strikethrough { ctx.strikethrough = true }

        switch tag {
        case "br":
            inlines.append(.lineBreak)

        case "hr":
            appendBlock(.thematicBreak)

        case "img":
            try appendImage(element, context: ctx)

        case "input":
            return // Task-list checkboxes are consumed by the list item code.

        case "h1", "h2", "h3", "h4", "h5", "h6":
            let level = Int(String(tag.dropFirst())) ?? 1
            let content = try collectInlines(of: element, context: ctx)
            if !content.isEmpty { appendBlock(.heading(level: level, content)) }

        case "dt":
            flushParagraph()
            ctx.strong = true
            try convertChildren(of: element, context: ctx)
            flushParagraph()

        case _ where Self.blockContainerTags.contains(tag):
            flushParagraph()
            try convertChildren(of: element, context: ctx)
            flushParagraph()

        case "blockquote":
            let inner = try nestedBlocks(of: element, context: ctx)
            if !inner.isEmpty { appendBlock(.blockquote(inner)) }

        case "pre":
            try appendCodeBlock(element)

        case "ul", "ol", "menu", "dir":
            if let list = try buildList(element, ordered: tag == "ol", context: ctx) {
                appendBlock(.list(list))
            }

        case "li":
            // A list item without a list around it: common in clipboard fragments.
            let item = try listItem(element, context: ctx)
            appendBlock(.list(List(ordered: false, items: [item])))

        case "table":
            try appendTable(element, context: ctx)

        case "code", "kbd", "samp", "tt":
            appendCodeSpan(element, context: ctx)

        case "a":
            let href = try element.attr("href").trimmingCharacters(in: .whitespacesAndNewlines)
            if !href.isEmpty, !href.lowercased().hasPrefix("javascript:") {
                let title = try element.attr("title")
                ctx.link = InlineContext.LinkTarget(destination: href, title: title.isEmpty ? nil : title)
            }
            try convertChildren(of: element, context: ctx)

        case "b", "strong":
            if style.bold == nil { ctx.strong = true }
            try convertChildren(of: element, context: ctx)

        case "i", "em", "cite", "dfn", "var":
            if style.italic == nil { ctx.emphasis = true }
            try convertChildren(of: element, context: ctx)

        case "s", "strike", "del":
            ctx.strikethrough = true
            try convertChildren(of: element, context: ctx)

        case "q":
            inlines.append(wrap(.text("\""), ctx))
            try convertChildren(of: element, context: ctx)
            inlines.append(wrap(.text("\""), ctx))

        default:
            // span, font, u, ins, mark, small, sub, sup, abbr, time, label, button, custom elements…
            try convertChildren(of: element, context: ctx)
        }
    }

    // MARK: - Paragraph accumulation

    private func flushParagraph() {
        guard !inlines.isEmpty else { return }
        let runs = InlineNormalizer.splitParagraphs(inlines)
        inlines = []
        for run in runs {
            let normalized = InlineNormalizer.normalize(run)
            if !normalized.isEmpty { blocks.append(.paragraph(normalized)) }
        }
    }

    private func appendBlock(_ block: Block) {
        flushParagraph()
        blocks.append(block)
    }

    private func appendText(_ raw: String, context: InlineContext) {
        guard !raw.isEmpty else { return }
        inlines.append(wrap(.text(InlineNormalizer.collapse(raw)), context))
    }

    private func wrap(_ leaf: Inline, _ context: InlineContext) -> Inline {
        context.wrap(leaf)
    }

    /// Converts the element's content in a fresh builder and returns the resulting blocks.
    private func nestedBlocks(of element: Element, context: InlineContext) throws -> [Block] {
        let builder = HTMLBlockBuilder(options: options)
        try builder.convertChildren(of: element, context: context)
        return builder.finish()
    }

    /// Converts the element's content and flattens it to a single inline run (headings, table cells).
    private func collectInlines(of element: Element, context: InlineContext) throws -> [Inline] {
        InlineNormalizer.normalize(flatten(try nestedBlocks(of: element, context: context)))
    }

    private func flatten(_ blocks: [Block]) -> [Inline] {
        var out: [Inline] = []
        for block in blocks {
            let part: [Inline]
            switch block {
            case .paragraph(let inlines), .heading(_, let inlines):
                part = inlines
            case .codeBlock(_, let code):
                part = [.code(code)]
            case .blockquote(let inner):
                part = flatten(inner)
            case .list(let list):
                part = joinWithBreaks(list.items.map { flatten($0.blocks) })
            case .table(let table):
                part = joinWithBreaks(([table.header] + table.rows).map { row in
                    row.reduce(into: [Inline]()) { acc, cell in
                        if !acc.isEmpty { acc.append(.text(" ")) }
                        acc.append(contentsOf: cell)
                    }
                })
            case .thematicBreak:
                part = []
            }
            if part.isEmpty { continue }
            if !out.isEmpty { out.append(.lineBreak) }
            out.append(contentsOf: part)
        }
        return out
    }

    private func joinWithBreaks(_ runs: [[Inline]]) -> [Inline] {
        runs.filter { !$0.isEmpty }.reduce(into: [Inline]()) { acc, run in
            if !acc.isEmpty { acc.append(.lineBreak) }
            acc.append(contentsOf: run)
        }
    }

    // MARK: - Leaves

    private func appendImage(_ element: Element, context: InlineContext) throws {
        var source = try element.attr("src").trimmingCharacters(in: .whitespacesAndNewlines)
        if source.isEmpty {
            source = try element.attr("data-src").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let alt = InlineNormalizer.collapse(try element.attr("alt")).trimmingCharacters(in: .whitespaces)
        let title = try element.attr("title")

        if source.isEmpty || (options.dropDataURIImages && source.lowercased().hasPrefix("data:")) {
            if !alt.isEmpty { inlines.append(wrap(.text(alt), context)) }
            return
        }
        inlines.append(wrap(.image(source: source, alt: alt, title: title.isEmpty ? nil : title), context))
    }

    private func appendCodeSpan(_ element: Element, context: InlineContext) {
        let text = InlineNormalizer.collapse(rawText(of: element)).trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        inlines.append(wrap(.code(text), context))
    }

    private func appendCodeBlock(_ pre: Element) throws {
        var language = try language(of: pre)
        if language == nil, let code = try pre.select("code").first() {
            language = try self.language(of: code)
        }
        if language == nil, let parent = pre.parent() {
            language = try self.language(of: parent)
        }

        var code = rawText(of: pre)
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
        if code.hasPrefix("\n") { code.removeFirst() }
        while code.hasSuffix("\n") { code.removeLast() }
        appendBlock(.codeBlock(language: language, code: code))
    }

    private func language(of element: Element) throws -> String? {
        for attribute in ["data-lang", "data-language", "lang"] where element.hasAttr(attribute) {
            let value = try element.attr(attribute).trimmingCharacters(in: .whitespaces)
            if !value.isEmpty, attribute != "lang" || !isNaturalLanguageCode(value) { return value }
        }
        for className in try element.className().split(separator: " ") {
            let lower = className.lowercased()
            for prefix in ["language-", "lang-", "highlight-source-", "brush:"] where lower.hasPrefix(prefix) {
                let value = String(className.dropFirst(prefix.count))
                if !value.isEmpty { return value }
            }
        }
        return nil
    }

    /// `lang="en"` is a natural language, not a programming language.
    private func isNaturalLanguageCode(_ value: String) -> Bool {
        let base = value.split(separator: "-").first.map(String.init) ?? value
        return base.count == 2 && base.allSatisfy(\.isLetter)
    }

    /// Text content with whitespace preserved; `<br>` and block children become newlines.
    private func rawText(of element: Element) -> String {
        var out = ""
        func walk(_ node: Node) {
            if let text = node as? TextNode {
                out += text.getWholeText()
                return
            }
            guard let child = node as? Element else { return }
            let tag = child.tagName().lowercased()
            if tag == "br" {
                out += "\n"
                return
            }
            if Self.skippedTags.contains(tag) { return }
            for grandchild in child.getChildNodes() { walk(grandchild) }
            if Self.lineBlockTags.contains(tag), !out.hasSuffix("\n") { out += "\n" }
        }
        for node in element.getChildNodes() { walk(node) }
        return out
    }

    // MARK: - Lists

    private func buildList(_ element: Element, ordered: Bool, context: InlineContext) throws -> List? {
        var items: [ListItem] = []
        for child in element.children().array() {
            let tag = child.tagName().lowercased()
            if Self.skippedTags.contains(tag) { continue }
            switch tag {
            case "li":
                items.append(try listItem(child, context: context))
            case "ul", "ol", "menu", "dir":
                // A list nested directly inside a list (invalid, but everywhere) belongs to the previous item.
                guard let nested = try buildList(child, ordered: tag == "ol", context: context) else { continue }
                if items.isEmpty {
                    items.append(ListItem(blocks: [.list(nested)]))
                } else {
                    items[items.count - 1].blocks.append(.list(nested))
                }
            default:
                items.append(try listItem(child, context: context))
            }
        }
        guard !items.isEmpty else { return nil }
        let start = Int(try element.attr("start").trimmingCharacters(in: .whitespaces)) ?? 1
        return List(ordered: ordered, start: max(0, start), items: items)
    }

    private func listItem(_ element: Element, context: InlineContext) throws -> ListItem {
        let checked = try detachTaskCheckbox(from: element)
        return ListItem(checked: checked, blocks: try nestedBlocks(of: element, context: context))
    }

    /// Recognizes `<li><input type="checkbox"> …` (GitHub, Notion, most editors) and removes the input.
    private func detachTaskCheckbox(from item: Element) throws -> Bool? {
        let candidates = try item.select("input[type=checkbox]").array()
        guard let input = candidates.first(where: { nearestListItem(of: $0) === item }) else { return nil }
        guard precedingText(of: input, within: item).allSatisfy(\.isWhitespace) else { return nil }
        let checked = input.hasAttr("checked")
        try input.remove()
        return checked
    }

    private func nearestListItem(of element: Element) -> Element? {
        var cursor = element.parent()
        while let current = cursor {
            if current.tagName().lowercased() == "li" { return current }
            cursor = current.parent()
        }
        return nil
    }

    private func precedingText(of target: Element, within root: Element) -> String {
        var text = ""
        var found = false
        func walk(_ node: Node) {
            if found { return }
            if node === target {
                found = true
                return
            }
            if let textNode = node as? TextNode {
                text += textNode.getWholeText()
                return
            }
            for child in node.getChildNodes() {
                walk(child)
                if found { return }
            }
        }
        walk(root)
        return text
    }

    // MARK: - Tables

    private func appendTable(_ table: Element, context: InlineContext) throws {
        if let caption = try table.select("caption").first() {
            let content = try collectInlines(of: caption, context: context)
            if !content.isEmpty { appendBlock(.paragraph(content)) }
        }

        var rows: [[[Inline]]] = []
        var rowAlignments: [[Table.Alignment]] = []

        for row in try tableRows(of: table) {
            var cells: [[Inline]] = []
            var alignments: [Table.Alignment] = []
            for cell in row.children().array() where ["td", "th"].contains(cell.tagName().lowercased()) {
                let style = try InlineStyle(element: cell)
                if style.hidden || cell.hasAttr("hidden") { continue }
                let content = try collectInlines(of: cell, context: context)
                let alignment = try cellAlignment(of: cell)
                let span = max(1, Int(try cell.attr("colspan").trimmingCharacters(in: .whitespaces)) ?? 1)
                cells.append(content)
                alignments.append(alignment)
                for _ in 1..<span {
                    cells.append([])
                    alignments.append(alignment)
                }
            }
            guard cells.contains(where: { !$0.isEmpty }) else { continue }
            rows.append(cells)
            rowAlignments.append(alignments)
        }

        guard let header = rows.first else { return }

        // Alignment comes from the header row, falling back to the first body row per column.
        var alignments = rowAlignments.first ?? []
        if let firstBody = rowAlignments.dropFirst().first {
            for column in alignments.indices where alignments[column] == .unspecified && column < firstBody.count {
                alignments[column] = firstBody[column]
            }
        }

        appendBlock(.table(Table(header: header, alignments: alignments, rows: Array(rows.dropFirst()))))
    }

    private func tableRows(of table: Element) throws -> [Element] {
        var rows: [Element] = []
        for child in table.children().array() {
            switch child.tagName().lowercased() {
            case "tr":
                rows.append(child)
            case "thead", "tbody", "tfoot":
                rows += child.children().array().filter { $0.tagName().lowercased() == "tr" }
            default:
                continue
            }
        }
        return rows
    }

    private func cellAlignment(of cell: Element) throws -> Table.Alignment {
        var value = try cell.attr("align").lowercased()
        if value.isEmpty, cell.hasAttr("style") {
            value = InlineStyle.declarations(in: try cell.attr("style"))
                .first(where: { $0.name == "text-align" })?.value ?? ""
        }
        switch value {
        case "left": return .left
        case "center": return .center
        case "right": return .right
        default: return .unspecified
        }
    }
}
