import Foundation
#if canImport(AppKit)
import AppKit
#endif

/// Something that was copied, in the richest representation available.
public enum RichContent: Equatable, Sendable {
    case html(String)
    case rtf(Data)
    case rtfd(Data)
    case plainText(String)

    /// `false` for plain text, which is passed through unchanged.
    public var isRich: Bool {
        if case .plainText = self { return false }
        return true
    }
}

public enum ConversionError: Error, Equatable, Sendable {
    case unreadableRichText
    case nothingToConvert
}

/// The single entry point used by the app and the command-line tool.
public struct MarkdownConverter: Sendable {
    public var options: MarkdownOptions

    public init(options: MarkdownOptions = MarkdownOptions()) {
        self.options = options
    }

    public func markdown(from content: RichContent) throws -> String {
        switch content {
        case .html(let html):
            return try HTMLToMarkdownConverter(options: options).markdown(from: html)
        case .plainText(let text):
            return text
        case .rtf(let data):
            return try markdown(fromAttributed: NSAttributedString(rtf: data, documentAttributes: nil))
        case .rtfd(let data):
            return try markdown(fromAttributed: NSAttributedString(rtfd: data, documentAttributes: nil))
        }
    }

    /// Converts the first candidate that produces non-empty Markdown.
    ///
    /// Clipboards often carry an HTML flavor that is empty or useless next to a perfectly
    /// good RTF one, so callers pass every flavor they found, richest first.
    public func markdown(fromFirstOf candidates: [RichContent]) throws -> String {
        var lastError: Error?
        for candidate in candidates {
            do {
                let markdown = try markdown(from: candidate)
                if !markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return markdown }
            } catch {
                lastError = error
            }
        }
        if let lastError { throw lastError }
        throw ConversionError.nothingToConvert
    }

    private func markdown(fromAttributed attributed: NSAttributedString?) throws -> String {
        #if canImport(AppKit)
        guard let attributed else { throw ConversionError.unreadableRichText }
        return AttributedStringToMarkdownConverter(options: options).markdown(from: attributed)
        #else
        throw ConversionError.unreadableRichText
        #endif
    }
}
