import Foundation

/// Formatting that is in effect while a converter walks down its source tree.
///
/// Each text leaf is wrapped in the active formatting as it is appended, and the
/// `InlineNormalizer` later merges adjacent leaves that share the same wrappers. This
/// lets inline formatting span block boundaries without any special handling.
struct InlineContext {
    struct LinkTarget: Equatable {
        var destination: String
        var title: String?
    }

    var strong = false
    var emphasis = false
    var strikethrough = false
    var link: LinkTarget?

    /// Wraps a leaf in the active formatting, innermost first, link outermost.
    func wrap(_ leaf: Inline) -> Inline {
        var node = leaf
        if strikethrough { node = .strikethrough([node]) }
        if emphasis { node = .emphasis([node]) }
        if strong { node = .strong([node]) }
        if let link { node = .link(destination: link.destination, title: link.title, [node]) }
        return node
    }
}
