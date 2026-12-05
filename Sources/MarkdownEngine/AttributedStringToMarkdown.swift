#if canImport(AppKit)
import AppKit

/// Converts rich text (RTF, RTFD, or any `NSAttributedString`) into Markdown.
///
/// Rich text carries appearance, not meaning, so structure has to be inferred:
/// headings from font size relative to the body text, lists from `NSTextList`,
/// tables from `NSTextTable`, code from monospaced fonts, and inline formatting
/// from font traits. HTML is always preferred when a source app offers it.
public struct AttributedStringToMarkdownConverter: Sendable {
    public var options: MarkdownOptions

    public init(options: MarkdownOptions = MarkdownOptions()) {
        self.options = options
    }

    public func document(from attributed: NSAttributedString) -> MarkdownDocument {
        MarkdownDocument(blocks: AttributedBlockBuilder(attributed: attributed).build())
    }

    public func markdown(from attributed: NSAttributedString) -> String {
        MarkdownSerializer(options: options).render(document(from: attributed))
    }
}

final class AttributedBlockBuilder {
    private let attributed: NSAttributedString
    private let string: NSString
    private let bodyFontSize: CGFloat

    private var blocks: [Block] = []
    private var listStack: [MutableList] = []
    private var pendingCode: [String]?
    private var pendingTable: PendingTable?

    init(attributed: NSAttributedString) {
        self.attributed = attributed
        self.string = attributed.string as NSString
        self.bodyFontSize = Self.dominantFontSize(in: attributed)
    }

    func build() -> [Block] {
        var location = 0
        while location < string.length {
            let range = string.paragraphRange(for: NSRange(location: location, length: 0))
            guard range.length > 0 else { break }
            process(paragraphRange: range)
            location = NSMaxRange(range)
        }
        closeCode()
        closeTable()
        closeLists()
        return blocks
    }

    // MARK: - Paragraphs

    private func process(paragraphRange range: NSRange) {
        let paragraph = attributed.attributedSubstring(from: range)
        let content = paragraph.attributedSubstring(from: NSRange(location: 0, length: Self.lengthWithoutTerminator(paragraph.string as NSString)))
        let style = paragraph.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        let textLists = style?.textLists ?? []
        let tableBlock = style?.textBlocks.compactMap { $0 as? NSTextTableBlock }.last
        let isBlank = content.string.allSatisfy(\.isWhitespace)

        if let tableBlock {
            closeCode()
            closeLists()
            if pendingTable?.table !== tableBlock.table {
                closeTable()
                pendingTable = PendingTable(table: tableBlock.table)
            }
            pendingTable?.add(rawInlines(content, ignoreBold: false), row: tableBlock.startingRow, column: tableBlock.startingColumn)
            return
        }
        closeTable()

        if isBlank {
            closeCode()
            if textLists.isEmpty { closeLists() }
            return
        }

        if let list = textLists.last {
            closeCode()
            let inlines = InlineNormalizer.normalize(rawInlines(Self.strippingListMarker(from: content), ignoreBold: false))
            addListItem(
                depth: textLists.count,
                ordered: list.isOrdered,
                start: list.startingItemNumber,
                blocks: inlines.isEmpty ? [] : [.paragraph(inlines)]
            )
            return
        }
        closeLists()

        if isMonospaced(content) {
            let line = content.string.replacingOccurrences(of: "\u{2028}", with: "\n")
            pendingCode = (pendingCode ?? []) + [line]
            return
        }
        closeCode()

        if let level = headingLevel(of: content) {
            let inlines = InlineNormalizer.normalize(rawInlines(content, ignoreBold: true))
            if !inlines.isEmpty { blocks.append(.heading(level: level, inlines)) }
            return
        }

        for run in InlineNormalizer.splitParagraphs(rawInlines(content, ignoreBold: false)) {
            let inlines = InlineNormalizer.normalize(run)
            if !inlines.isEmpty { blocks.append(.paragraph(inlines)) }
        }
    }

    // MARK: - Inline runs

    private func rawInlines(_ content: NSAttributedString, ignoreBold: Bool) -> [Inline] {
        var inlines: [Inline] = []
        let text = content.string as NSString

        content.enumerateAttributes(in: NSRange(location: 0, length: content.length), options: []) { attributes, range, _ in
            var context = InlineContext()
            let font = attributes[.font] as? NSFont
            let traits = font?.fontDescriptor.symbolicTraits ?? []
            if !ignoreBold, traits.contains(.bold) { context.strong = true }
            if traits.contains(.italic) { context.emphasis = true }
            if let strike = attributes[.strikethroughStyle] as? Int, strike != 0 { context.strikethrough = true }
            if let link = attributes[.link] {
                let destination = (link as? URL)?.absoluteString ?? (link as? String) ?? ""
                if !destination.isEmpty { context.link = InlineContext.LinkTarget(destination: destination, title: nil) }
            }
            let isCode = font.map(Self.isMonospacedFont) ?? false

            var segment = ""
            func flush() {
                guard !segment.isEmpty else { return }
                if isCode {
                    inlines.append(context.wrap(.code(segment.replacingOccurrences(of: "\u{00A0}", with: " "))))
                } else {
                    inlines.append(context.wrap(.text(segment)))
                }
                segment = ""
            }
            for character in text.substring(with: range) {
                switch character {
                case "\u{2028}", "\n", "\r", "\r\n":
                    flush()
                    inlines.append(.lineBreak)
                case "\u{FFFC}":
                    flush() // Attachments (inline images) have no address in Markdown; dropped.
                default:
                    segment.append(character)
                }
            }
            flush()
        }
        return inlines
    }

    // MARK: - Classification

    private func headingLevel(of content: NSAttributedString) -> Int? {
        var size: CGFloat?
        var allBold = true
        var uniform = true
        let text = content.string as NSString

        content.enumerateAttribute(.font, in: NSRange(location: 0, length: content.length), options: []) { value, range, stop in
            if text.substring(with: range).allSatisfy(\.isWhitespace) { return }
            let font = (value as? NSFont) ?? NSFont.systemFont(ofSize: NSFont.systemFontSize)
            if let known = size, abs(known - font.pointSize) > 0.5 {
                uniform = false
                stop.pointee = true
                return
            }
            size = font.pointSize
            if !font.fontDescriptor.symbolicTraits.contains(.bold) { allBold = false }
        }

        guard uniform, let size else { return nil }
        let ratio = size / bodyFontSize
        if ratio >= 1.75 { return 1 }
        if ratio >= 1.35 { return 2 }
        if ratio >= 1.12, allBold { return 3 }
        return nil
    }

    private func isMonospaced(_ content: NSAttributedString) -> Bool {
        let text = content.string as NSString
        var sawText = false
        var mono = true
        content.enumerateAttribute(.font, in: NSRange(location: 0, length: content.length), options: []) { value, range, stop in
            if text.substring(with: range).allSatisfy(\.isWhitespace) { return }
            sawText = true
            guard let font = value as? NSFont, Self.isMonospacedFont(font) else {
                mono = false
                stop.pointee = true
                return
            }
        }
        return sawText && mono
    }

    static func isMonospacedFont(_ font: NSFont) -> Bool {
        if font.fontDescriptor.symbolicTraits.contains(.monoSpace) { return true }
        let name = (font.familyName ?? font.fontName).lowercased()
        return ["mono", "courier", "menlo", "consolas", "monaco", "fira code", "source code", "jetbrains"]
            .contains { name.contains($0) }
    }

    private static func dominantFontSize(in attributed: NSAttributedString) -> CGFloat {
        var weights: [CGFloat: Int] = [:]
        let text = attributed.string as NSString
        attributed.enumerateAttribute(.font, in: NSRange(location: 0, length: attributed.length), options: []) { value, range, _ in
            let size = ((value as? NSFont)?.pointSize ?? NSFont.systemFontSize).rounded()
            let count = text.substring(with: range).filter { !$0.isWhitespace }.count
            if count > 0 { weights[size, default: 0] += count }
        }
        return weights.max(by: { $0.value < $1.value })?.key ?? NSFont.systemFontSize
    }

    private static func lengthWithoutTerminator(_ text: NSString) -> Int {
        var end = text.length
        while end > 0 {
            let character = text.character(at: end - 1)
            if character == 0x0A || character == 0x0D || character == 0x2029 {
                end -= 1
            } else {
                break
            }
        }
        return end
    }

    /// Cocoa stores list markers ("\t•\t", "\t1.\t") as real characters; Markdown supplies its own.
    private static let listMarker = try! NSRegularExpression(
        pattern: #"^[\t ]*(?:[•◦▪‣⁃∙·\-–—*]|\(?[0-9]+[.)]|\(?[a-zA-Z][.)]|\(?[ivxlcdmIVXLCDM]+[.)]|[☐☑✓✔])[\t ]+"#
    )

    private static func strippingListMarker(from content: NSAttributedString) -> NSAttributedString {
        let text = content.string
        let full = NSRange(location: 0, length: (text as NSString).length)
        guard let match = listMarker.firstMatch(in: text, range: full) else { return content }
        return content.attributedSubstring(from: NSRange(location: match.range.length, length: full.length - match.range.length))
    }

    // MARK: - Lists

    private final class MutableList {
        let ordered: Bool
        let start: Int
        var items: [MutableItem] = []
        init(ordered: Bool, start: Int) {
            self.ordered = ordered
            self.start = start
        }
    }

    private final class MutableItem {
        var blocks: [Block]
        var children: [MutableList] = []
        init(blocks: [Block]) { self.blocks = blocks }
    }

    private func addListItem(depth: Int, ordered: Bool, start: Int, blocks itemBlocks: [Block]) {
        while listStack.count > depth { popList() }
        if listStack.count == depth, let top = listStack.last, top.ordered != ordered { popList() }
        while listStack.count < depth {
            let list = MutableList(ordered: ordered, start: max(1, start))
            if let parent = listStack.last {
                if parent.items.isEmpty { parent.items.append(MutableItem(blocks: [])) }
                parent.items[parent.items.count - 1].children.append(list)
            }
            listStack.append(list)
        }
        listStack[listStack.count - 1].items.append(MutableItem(blocks: itemBlocks))
    }

    private func popList() {
        let list = listStack.removeLast()
        if listStack.isEmpty { blocks.append(.list(freeze(list))) }
    }

    private func closeLists() {
        while !listStack.isEmpty { popList() }
    }

    private func freeze(_ list: MutableList) -> List {
        List(ordered: list.ordered, start: list.start, items: list.items.map { item in
            ListItem(blocks: item.blocks + item.children.map { .list(freeze($0)) })
        })
    }

    // MARK: - Code

    private func closeCode() {
        guard let lines = pendingCode else { return }
        pendingCode = nil
        blocks.append(.codeBlock(language: nil, code: lines.joined(separator: "\n")))
    }

    // MARK: - Tables

    private final class PendingTable {
        let table: NSTextTable
        private var cells: [Int: [Int: [Inline]]] = [:]

        init(table: NSTextTable) { self.table = table }

        func add(_ inlines: [Inline], row: Int, column: Int) {
            var existing = cells[row, default: [:]][column, default: []]
            if !existing.isEmpty, !inlines.isEmpty { existing.append(.lineBreak) }
            existing.append(contentsOf: inlines)
            cells[row, default: [:]][column] = existing
        }

        func freeze() -> Table? {
            let rowIndices = cells.keys.sorted()
            guard !rowIndices.isEmpty else { return nil }
            let columnCount = cells.values.map { ($0.keys.max() ?? -1) + 1 }.max() ?? 0
            let rows = rowIndices.map { row in
                (0..<columnCount).map { column in InlineNormalizer.normalize(cells[row]?[column] ?? []) }
            }
            return Table(header: rows[0], alignments: Array(repeating: .unspecified, count: columnCount), rows: Array(rows.dropFirst()))
        }
    }

    private func closeTable() {
        guard let pending = pendingTable else { return }
        pendingTable = nil
        if let table = pending.freeze() { blocks.append(.table(table)) }
    }
}
#endif
