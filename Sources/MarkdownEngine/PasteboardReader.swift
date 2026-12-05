#if canImport(AppKit)
import AppKit

/// Reads rich content from, and writes Markdown to, an `NSPasteboard`.
public enum PasteboardReader {
    /// The UTI other Markdown-aware apps look for.
    public static let markdownType = NSPasteboard.PasteboardType("net.daringfireball.markdown")
    static let legacyHTMLType = NSPasteboard.PasteboardType("Apple HTML pasteboard type")

    /// Every usable representation on the pasteboard, richest first.
    public static func candidates(on pasteboard: NSPasteboard) -> [RichContent] {
        var out: [RichContent] = []
        if let html = htmlString(on: pasteboard) { out.append(.html(html)) }
        if let data = pasteboard.data(forType: .rtfd) { out.append(.rtfd(data)) }
        if let data = pasteboard.data(forType: .rtf) { out.append(.rtf(data)) }
        if let text = pasteboard.string(forType: .string) { out.append(.plainText(text)) }
        return out
    }

    /// Replaces the pasteboard contents with Markdown, as plain text and as the Markdown UTI.
    public static func write(markdown: String, to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        pasteboard.setString(markdown, forType: .string)
        pasteboard.setString(markdown, forType: markdownType)
    }

    private static func htmlString(on pasteboard: NSPasteboard) -> String? {
        for type in [NSPasteboard.PasteboardType.html, legacyHTMLType] {
            if let string = pasteboard.string(forType: type), !string.allSatisfy(\.isWhitespace) {
                return string
            }
            if let data = pasteboard.data(forType: type), let string = decode(data), !string.allSatisfy(\.isWhitespace) {
                return string
            }
        }
        return nil
    }

    private static func decode(_ data: Data) -> String? {
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8.hasPrefix("\u{FEFF}") ? String(utf8.dropFirst()) : utf8
        }
        if let utf16 = String(data: data, encoding: .utf16) { return utf16 }
        return String(data: data, encoding: .isoLatin1)
    }
}
#endif
