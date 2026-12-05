import AppKit
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    /// The optional global shortcut that converts the clipboard to Markdown in place.
    ///
    /// This is the default binding. People can record their own in the settings window;
    /// the choice is stored in `UserDefaults` under `KeyboardShortcuts_convertClipboard`.
    static let convertClipboard = Self("convertClipboard", default: .init(.m, modifiers: [.control, .option, .command]))
}

/// Listens for the shortcut. Uses the Carbon hotkey API through KeyboardShortcuts,
/// which needs no Accessibility or Input Monitoring permission.
@MainActor
final class HotkeyController {
    private let converter: ClipboardConverter
    private let settings: AppSettings

    init(converter: ClipboardConverter, settings: AppSettings) {
        self.converter = converter
        self.settings = settings
    }

    func start() {
        KeyboardShortcuts.onKeyUp(for: .convertClipboard) { [weak self] in
            self?.convert()
        }
        apply()
    }

    /// Enables or disables the shortcut to match the setting. Safe to call repeatedly.
    func apply() {
        if settings.hotkeyEnabled {
            KeyboardShortcuts.enable(.convertClipboard)
        } else {
            KeyboardShortcuts.disable(.convertClipboard)
        }
    }

    private func convert() {
        do {
            try converter.convertClipboardInPlace()
            if settings.playSound {
                NSSound(named: "Pop")?.play()
            }
        } catch {
            NSSound.beep()
        }
    }
}
