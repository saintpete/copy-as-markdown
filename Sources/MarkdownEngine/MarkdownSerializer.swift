import Foundation

/// Renders a `MarkdownDocument` as GitHub-Flavored Markdown text.
public struct MarkdownSerializer: Sendable {
    public var options: MarkdownOptions

    public init(options: MarkdownOptions = MarkdownOptions()) {
        self.options = options
    }

    /// The rendered document. Blocks are separated by one blank line; there is no trailing newline.
    public func render(_ document: MarkdownDocument) -> String {
        renderBlocks(document.blocks)
    }

    // MARK: - Blocks

    func renderBlocks(_ blocks: [Block]) -> String {
        blocks.map(render).filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    func render(_ block: Block) -> String {
        switch block {
        case .paragraph(let inlines):
            return MarkdownEscaper.escapeLineStarts(renderInlines(inlines, context: .block))

        case .heading(let level, let inlines):
            let text = renderInlines(inlines, context: .singleLine)
            if text.isEmpty { return "" }
            let hashes = String(repeating: "#", count: max(1, min(6, level)))
            return hashes + " " + escapeTrailingHashes(text)

        case .codeBlock(let language, let code):
            return renderCodeBlock(language: language, code: code)

        case .blockquote(let blocks):
            let inner = renderBlocks(blocks)
            if inner.isEmpty { return "" }
            return inner
                .split(separator: "\n", omittingEmptySubsequences: false)
                .map { $0.isEmpty ? ">" : "> " + $0 }
                .joined(separator: "\n")

        case .list(let list):
            return renderList(list)

        case .table(let table):
            return renderTable(table)

        case .thematicBreak:
            return "---"
        }
    }

    private func renderCodeBlock(language: String?, code: String) -> String {
        let fence = String(repeating: "`", count: max(3, longestRun(of: "`", in: code) + 1))
        var body = code
        while body.hasSuffix("\n") { body.removeLast() }
        let info = (language ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return fence + info + "\n" + body + "\n" + fence
    }

    private func renderList(_ list: List) -> String {
        // A list is "tight" when no item holds more than one non-list block.
        let tight = list.items.allSatisfy { item in
            item.blocks.filter { block in
                if case .list = block { return false }
                return true
            }.count <= 1
        }
        let itemSeparator = tight ? "\n" : "\n\n"

        var rendered: [String] = []
        for (index, item) in list.items.enumerated() {
            let marker = list.ordered ? "\(list.start + index)." : options.bulletMarker.rawValue
            var prefix = marker + " "
            if let checked = item.checked {
                prefix += checked ? "[x] " : "[ ] "
            }
            let indent = String(repeating: " ", count: marker.count + 1)
            let content = item.blocks.map(render).filter { !$0.isEmpty }.joined(separator: itemSeparator)

            if content.isEmpty {
                rendered.append(prefix.trimmingCharacters(in: .whitespaces))
                continue
            }

            var text = prefix
            for (lineIndex, line) in content.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                if lineIndex == 0 {
                    text += line
                } else if line.isEmpty {
                    text += "\n"
                } else {
                    text += "\n" + indent + line
                }
            }
            rendered.append(text)
        }
        return rendered.joined(separator: itemSeparator)
    }

    private func renderTable(_ table: Table) -> String {
        let columnCount = max(table.header.count, table.rows.map(\.count).max() ?? 0)
        guard columnCount > 0 else { return "" }

        func cells(_ row: [[Inline]]) -> [String] {
            var out = row.map { renderInlines($0, context: .tableCell) }
            while out.count < columnCount { out.append("") }
            return out
        }

        let header = cells(table.header)
        let body = table.rows.map(cells)

        var widths = Array(repeating: 3, count: columnCount)
        for row in [header] + body {
            for (column, cell) in row.enumerated() {
                widths[column] = max(widths[column], cell.count)
            }
        }

        func line(_ row: [String]) -> String {
            let padded = row.enumerated().map { column, cell in
                cell + String(repeating: " ", count: widths[column] - cell.count)
            }
            return "| " + padded.joined(separator: " | ") + " |"
        }

        let delimiter = (0..<columnCount).map { column -> String in
            let width = widths[column]
            let alignment = column < table.alignments.count ? table.alignments[column] : .unspecified
            switch alignment {
            case .unspecified: return String(repeating: "-", count: width)
            case .left: return ":" + String(repeating: "-", count: width - 1)
            case .right: return String(repeating: "-", count: width - 1) + ":"
            case .center: return ":" + String(repeating: "-", count: max(1, width - 2)) + ":"
            }
        }

        var lines = [line(header), "| " + delimiter.joined(separator: " | ") + " |"]
        lines += body.map(line)
        return lines.joined(separator: "\n")
    }

    // MARK: - Inlines

    enum InlineContext {
        /// Ordinary paragraph text: hard breaks become real line breaks.
        case block
        /// Headings: hard breaks become spaces.
        case singleLine
        /// Table cells: hard breaks become `<br>` and pipes are escaped.
        case tableCell
    }

    func renderInlines(_ inlines: [Inline], context: InlineContext) -> String {
        inlines.map { renderInline($0, context: context) }.joined()
    }

    private func renderInline(_ inline: Inline, context: InlineContext) -> String {
        let inTable = context == .tableCell
        switch inline {
        case .text(let text):
            return MarkdownEscaper.escapeText(text, inTable: inTable)

        case .emphasis(let children):
            let inner = renderInlines(children, context: context)
            if inner.isEmpty { return "" }
            return options.emphasisMarker.rawValue + inner + options.emphasisMarker.rawValue

        case .strong(let children):
            let inner = renderInlines(children, context: context)
            if inner.isEmpty { return "" }
            return options.strongMarker.rawValue + inner + options.strongMarker.rawValue

        case .strikethrough(let children):
            let inner = renderInlines(children, context: context)
            if inner.isEmpty { return "" }
            return "~~" + inner + "~~"

        case .code(let code):
            return renderCodeSpan(code, inTable: inTable)

        case .link(let destination, let title, let children):
            return renderLink(destination: destination, title: title, children: children, context: context)

        case .image(let source, let alt, let title):
            return "![" + escapeBrackets(alt) + "](" + formatDestination(source) + formatTitle(title) + ")"

        case .lineBreak:
            switch context {
            case .block: return options.hardBreakStyle == .backslash ? "\\\n" : "  \n"
            case .singleLine: return " "
            case .tableCell: return "<br>"
            }
        }
    }

    private func renderCodeSpan(_ code: String, inTable: Bool) -> String {
        var text = code.replacingOccurrences(of: "\n", with: " ")
        if inTable {
            text = text.replacingOccurrences(of: "|", with: "\\|")
        }
        let fence = String(repeating: "`", count: longestRun(of: "`", in: text) + 1)
        if text.hasPrefix("`") || text.hasSuffix("`") || (!text.isEmpty && text.allSatisfy { $0 == " " }) {
            text = " " + text + " "
        }
        return fence + text + fence
    }

    private func renderLink(destination: String, title: String?, children: [Inline], context: InlineContext) -> String {
        let text = renderInlines(children, context: context)
        let destination = destination.trimmingCharacters(in: .whitespacesAndNewlines)
        if destination.isEmpty { return text }

        // A link whose text is its own URL reads better as an autolink.
        if title == nil, children.count == 1, case .text(let plain) = children[0] {
            let trimmed = plain.trimmingCharacters(in: .whitespaces)
            if !trimmed.contains(where: \.isWhitespace),
               trimmed == destination || "mailto:" + trimmed == destination {
                return "<" + destination + ">"
            }
        }
        return "[" + text + "](" + formatDestination(destination) + formatTitle(title) + ")"
    }

    private func formatDestination(_ destination: String) -> String {
        var out = ""
        let balanced = parenthesesBalanced(destination)
        for character in destination {
            switch character {
            case " ": out += "%20"
            case "\n", "\r", "\t": continue
            case "<": out += "\\<"
            case ">": out += "\\>"
            case "(" where !balanced, ")" where !balanced:
                out.append("\\")
                out.append(character)
            default: out.append(character)
            }
        }
        return out
    }

    private func formatTitle(_ title: String?) -> String {
        guard let title, !title.isEmpty else { return "" }
        return " \"" + title.replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    private func escapeBrackets(_ text: String) -> String {
        text.replacingOccurrences(of: "[", with: "\\[").replacingOccurrences(of: "]", with: "\\]")
    }

    private func escapeTrailingHashes(_ text: String) -> String {
        let trailing = text.reversed().prefix(while: { $0 == "#" }).count
        guard trailing > 0 else { return text }
        let head = text.dropLast(trailing)
        guard head.isEmpty || head.last == " " else { return text }
        return head + "\\" + String(repeating: "#", count: trailing)
    }

    // MARK: - Helpers

    private func longestRun(of character: Character, in text: String) -> Int {
        var longest = 0
        var current = 0
        for item in text {
            if item == character {
                current += 1
                longest = max(longest, current)
            } else {
                current = 0
            }
        }
        return longest
    }

    private func parenthesesBalanced(_ text: String) -> Bool {
        var depth = 0
        for character in text {
            if character == "(" { depth += 1 }
            if character == ")" {
                depth -= 1
                if depth < 0 { return false }
            }
        }
        return depth == 0
    }
}
