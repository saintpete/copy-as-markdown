import Foundation
import MarkdownEngine

/// Every user-facing setting, stored in `UserDefaults` under stable, documented keys.
///
/// Change them in the settings window, or from a terminal:
///
///     defaults write com.saintpete.CopyAsMarkdown bulletMarker "*"
///
/// The global shortcut itself is stored by the KeyboardShortcuts package under
/// `KeyboardShortcuts_convertClipboard`; its default lives in `HotkeyController.swift`.
@MainActor
final class AppSettings {
    static let shared = AppSettings()

    enum Key {
        static let hotkeyEnabled = "hotkeyEnabled"
        static let playSound = "playSound"
        static let bulletMarker = "bulletMarker"
        static let emphasisMarker = "emphasisMarker"
        static let strongMarker = "strongMarker"
        static let hardBreakStyle = "hardBreakStyle"
        static let dropDataURIImages = "dropDataURIImages"
        static let registeredVersion = "registeredServicesVersion"
    }

    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.hotkeyEnabled: false,
            Key.playSound: true,
            Key.bulletMarker: MarkdownOptions.BulletMarker.dash.rawValue,
            Key.emphasisMarker: MarkdownOptions.EmphasisMarker.asterisk.rawValue,
            Key.strongMarker: MarkdownOptions.StrongMarker.asterisks.rawValue,
            Key.hardBreakStyle: MarkdownOptions.HardBreakStyle.twoSpaces.rawValue,
            Key.dropDataURIImages: true,
        ])
    }

    var hotkeyEnabled: Bool { defaults.bool(forKey: Key.hotkeyEnabled) }
    var playSound: Bool { defaults.bool(forKey: Key.playSound) }

    var markdownOptions: MarkdownOptions {
        var options = MarkdownOptions()
        if let raw = defaults.string(forKey: Key.bulletMarker), let value = MarkdownOptions.BulletMarker(rawValue: raw) {
            options.bulletMarker = value
        }
        if let raw = defaults.string(forKey: Key.emphasisMarker), let value = MarkdownOptions.EmphasisMarker(rawValue: raw) {
            options.emphasisMarker = value
        }
        if let raw = defaults.string(forKey: Key.strongMarker), let value = MarkdownOptions.StrongMarker(rawValue: raw) {
            options.strongMarker = value
        }
        if let raw = defaults.string(forKey: Key.hardBreakStyle), let value = MarkdownOptions.HardBreakStyle(rawValue: raw) {
            options.hardBreakStyle = value
        }
        options.dropDataURIImages = defaults.bool(forKey: Key.dropDataURIImages)
        return options
    }
}
