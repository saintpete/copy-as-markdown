import KeyboardShortcuts
import MarkdownEngine
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @AppStorage(AppSettings.Key.hotkeyEnabled) private var hotkeyEnabled = false
    @AppStorage(AppSettings.Key.playSound) private var playSound = true
    @AppStorage(AppSettings.Key.bulletMarker) private var bulletMarker = MarkdownOptions.BulletMarker.dash.rawValue
    @AppStorage(AppSettings.Key.emphasisMarker) private var emphasisMarker = MarkdownOptions.EmphasisMarker.asterisk.rawValue
    @AppStorage(AppSettings.Key.strongMarker) private var strongMarker = MarkdownOptions.StrongMarker.asterisks.rawValue
    @AppStorage(AppSettings.Key.hardBreakStyle) private var hardBreakStyle = MarkdownOptions.HardBreakStyle.twoSpaces.rawValue
    @AppStorage(AppSettings.Key.dropDataURIImages) private var dropDataURIImages = true

    @State private var loginItemStatus = LoginItem.status

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "development build"
    }

    var body: some View {
        Form {
            Section("Right-click menu") {
                Text("Select text in any app, right-click, and pick **Copy as Markdown** from the Services submenu. With the cursor in a text field, **Paste as Markdown** inserts the clipboard converted to Markdown.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text("Both items also live in the app's own menu under Services. Keyboard shortcuts for them are set in System Settings.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text("Chrome, Brave, Edge, Arc and Electron apps hand Services plain text only. There, copy with ⌘C first, then use **Paste as Markdown** where you are pasting, or the shortcut below.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Keyboard Shortcuts for Services…", action: openServicesShortcuts)
                    Button("Refresh Services Menu") { NSUpdateDynamicServices() }
                }
            }

            Section("Clipboard shortcut (optional)") {
                Toggle("Convert the clipboard to Markdown with a global shortcut", isOn: $hotkeyEnabled)
                KeyboardShortcuts.Recorder("Shortcut:", name: .convertClipboard)
                    .disabled(!hotkeyEnabled)
                Toggle("Play a sound after converting", isOn: $playSound)
                    .disabled(!hotkeyEnabled)
                Text("Copy with ⌘C as usual, press the shortcut, then paste anywhere. This works in apps that hide the Services menu. While it is on, Copy as Markdown stays open in the background as a login item with no icon. It never asks for the Accessibility permission.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if hotkeyEnabled, loginItemStatus == .requiresApproval {
                    HStack {
                        Text("The login item needs your approval in System Settings.")
                            .font(.callout)
                        Spacer()
                        Button("Open Login Items…", action: LoginItem.openSystemSettings)
                    }
                }
            }

            Section("Markdown style") {
                Picker("Bullets:", selection: $bulletMarker) {
                    ForEach(MarkdownOptions.BulletMarker.allCases, id: \.rawValue) { marker in
                        Text("\(marker.rawValue) item").tag(marker.rawValue)
                    }
                }
                Picker("Emphasis:", selection: $emphasisMarker) {
                    ForEach(MarkdownOptions.EmphasisMarker.allCases, id: \.rawValue) { marker in
                        Text("\(marker.rawValue)italic\(marker.rawValue)").tag(marker.rawValue)
                    }
                }
                Picker("Strong:", selection: $strongMarker) {
                    ForEach(MarkdownOptions.StrongMarker.allCases, id: \.rawValue) { marker in
                        Text("\(marker.rawValue)bold\(marker.rawValue)").tag(marker.rawValue)
                    }
                }
                Picker("Line breaks:", selection: $hardBreakStyle) {
                    Text("Two trailing spaces").tag(MarkdownOptions.HardBreakStyle.twoSpaces.rawValue)
                    Text("Backslash").tag(MarkdownOptions.HardBreakStyle.backslash.rawValue)
                }
                Toggle("Replace embedded (data:) images with their alt text", isOn: $dropDataURIImages)
            }

            Section {
                HStack {
                    Text("Version \(version)")
                    Spacer()
                    Link("Source on GitHub", destination: URL(string: "https://github.com/saintpete/copy-as-markdown")!)
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            loginItemStatus = LoginItem.status
        }
        .onChange(of: hotkeyEnabled) {
            // The app delegate registers or removes the login item; read back the result shortly after.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                loginItemStatus = LoginItem.status
            }
        }
    }

    /// System Settings › Keyboard › Keyboard Shortcuts › Services, where Service shortcuts are edited.
    private func openServicesShortcuts() {
        let candidates = [
            "x-apple.systempreferences:com.apple.Keyboard-Settings.extension?Shortcuts",
            "x-apple.systempreferences:com.apple.preference.keyboard?Shortcuts",
        ]
        for candidate in candidates {
            if let url = URL(string: candidate), NSWorkspace.shared.open(url) { return }
        }
    }
}
