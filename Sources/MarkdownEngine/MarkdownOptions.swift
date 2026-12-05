import Foundation

/// Output style knobs. Every option has a conventional default, so `MarkdownOptions()`
/// produces GitHub-Flavored Markdown that most editors and renderers agree on.
public struct MarkdownOptions: Equatable, Sendable {
    public enum BulletMarker: String, CaseIterable, Sendable {
        case dash = "-"
        case asterisk = "*"
        case plus = "+"
    }

    public enum EmphasisMarker: String, CaseIterable, Sendable {
        case asterisk = "*"
        case underscore = "_"
    }

    public enum StrongMarker: String, CaseIterable, Sendable {
        case asterisks = "**"
        case underscores = "__"
    }

    public enum HardBreakStyle: String, CaseIterable, Sendable {
        /// Two trailing spaces before the newline. Invisible, but what most people expect.
        case twoSpaces
        /// A backslash before the newline. Visible and survives editors that strip trailing whitespace.
        case backslash
    }

    public var bulletMarker: BulletMarker = .dash
    public var emphasisMarker: EmphasisMarker = .asterisk
    public var strongMarker: StrongMarker = .asterisks
    public var hardBreakStyle: HardBreakStyle = .twoSpaces

    /// Replace images whose source is a `data:` URI with their alt text.
    /// A base64 blob pasted into a Markdown document is never what anyone wanted.
    public var dropDataURIImages: Bool = true

    public init() {}
}
