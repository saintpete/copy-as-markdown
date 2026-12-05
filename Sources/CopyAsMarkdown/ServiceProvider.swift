import AppKit

/// Receives the two Services declared in `Packaging/Info.plist`.
///
/// The method names must match the `NSMessage` values there: macOS calls
/// `copyAsMarkdown:userData:error:` and `pasteAsMarkdown:userData:error:` on the
/// object assigned to `NSApp.servicesProvider`.
@MainActor
final class ServiceProvider: NSObject {
    private let converter: ClipboardConverter
    private let onActivity: () -> Void

    init(converter: ClipboardConverter, onActivity: @escaping () -> Void) {
        self.converter = converter
        self.onActivity = onActivity
    }

    @objc func copyAsMarkdown(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        onActivity()
        do {
            try converter.copyAsMarkdown(selection: pasteboard)
        } catch let failure {
            report(failure, to: error)
        }
    }

    @objc func pasteAsMarkdown(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        onActivity()
        do {
            try converter.pasteAsMarkdown(into: pasteboard)
        } catch let failure {
            report(failure, to: error)
        }
    }

    private func report(_ failure: Error, to error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        NSSound.beep()
        error.pointee = "Copy as Markdown could not convert that: \(failure)" as NSString
    }
}
