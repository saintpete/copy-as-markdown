import AppKit
import MarkdownEngine

/// The three things the app does, all thin wrappers over one engine.
@MainActor
final class ClipboardConverter {
    private let settings: AppSettings

    init(settings: AppSettings) {
        self.settings = settings
    }

    private var converter: MarkdownConverter {
        MarkdownConverter(options: settings.markdownOptions)
    }

    /// Service "Copy as Markdown": the host app's selection arrives on `selection`;
    /// the Markdown goes to the general pasteboard, ready for an ordinary paste.
    func copyAsMarkdown(selection: NSPasteboard) throws {
        let markdown = try converter.markdown(fromFirstOf: PasteboardReader.candidates(on: selection))
        PasteboardReader.write(markdown: markdown, to: .general)
    }

    /// Service "Paste as Markdown": converts the general pasteboard and hands the result
    /// back on `result`, which the host app inserts at the insertion point. The general
    /// pasteboard is left untouched.
    func pasteAsMarkdown(into result: NSPasteboard) throws {
        let markdown = try converter.markdown(fromFirstOf: PasteboardReader.candidates(on: .general))
        result.clearContents()
        result.setString(markdown, forType: .string)
    }

    /// Global shortcut: rewrites the general pasteboard in place. Plain text is left alone.
    func convertClipboardInPlace() throws {
        let candidates = PasteboardReader.candidates(on: .general)
        guard candidates.contains(where: \.isRich) else { throw ConversionError.nothingToConvert }
        PasteboardReader.write(markdown: try converter.markdown(fromFirstOf: candidates), to: .general)
    }
}
