import Foundation

/// A deliberately small Markdown document model.
///
/// Both converters (HTML and rich text) produce this tree, and `MarkdownSerializer`
/// turns it into text. Keeping the converters away from string building means the
/// escaping, list indentation and whitespace rules live in exactly one place.
public struct MarkdownDocument: Equatable, Sendable {
    public var blocks: [Block]

    public init(blocks: [Block] = []) {
        self.blocks = blocks
    }

    public var isEmpty: Bool { blocks.isEmpty }
}

public indirect enum Block: Equatable, Sendable {
    case paragraph([Inline])
    case heading(level: Int, [Inline])
    case codeBlock(language: String?, code: String)
    case blockquote([Block])
    case list(List)
    case table(Table)
    case thematicBreak
}

public struct List: Equatable, Sendable {
    public var ordered: Bool
    /// The number of the first item in an ordered list. Ignored for bullet lists.
    public var start: Int
    public var items: [ListItem]

    public init(ordered: Bool, start: Int = 1, items: [ListItem]) {
        self.ordered = ordered
        self.start = start
        self.items = items
    }
}

public struct ListItem: Equatable, Sendable {
    /// `nil` for an ordinary item, `true` or `false` for a task-list checkbox.
    public var checked: Bool?
    public var blocks: [Block]

    public init(checked: Bool? = nil, blocks: [Block]) {
        self.checked = checked
        self.blocks = blocks
    }
}

public struct Table: Equatable, Sendable {
    public enum Alignment: Equatable, Sendable {
        case unspecified, left, center, right
    }

    public var header: [[Inline]]
    public var alignments: [Alignment]
    public var rows: [[[Inline]]]

    public init(header: [[Inline]], alignments: [Alignment], rows: [[[Inline]]]) {
        self.header = header
        self.alignments = alignments
        self.rows = rows
    }
}

public indirect enum Inline: Equatable, Sendable {
    case text(String)
    case emphasis([Inline])
    case strong([Inline])
    case strikethrough([Inline])
    case code(String)
    case link(destination: String, title: String?, [Inline])
    case image(source: String, alt: String, title: String?)
    /// A hard line break (`<br>` in HTML, U+2028 in rich text).
    case lineBreak
}
