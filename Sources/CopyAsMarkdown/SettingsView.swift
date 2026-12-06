import KeyboardShortcuts
import MarkdownEngine
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    let rightCommand: RightCommandObserver

    @AppStorage(AppSettings.Key.hotkeyEnabled) private var hotkeyEnabled = false
    @AppStorage(AppSettings.Key.rightCommandEnabled) private var rightCommandEnabled = false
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
                Text("Select text in any app, right-click, and pick **Copy as Markdown** from the Services submenu. **Paste as Markdown** lives in the application menu under Services and inserts the clipboard converted to Markdown.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text("Chrome, Brave, Edge, Arc and Electron apps hand Services plain text only, so the menu item loses formatting there. Right ⌘ + C below does not have that problem.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Keyboard Shortcuts for Services…", action: openServicesShortcuts)
                    Button("Refresh Services Menu") { NSUpdateDynamicServices() }
                }
            }

            Section("Right ⌘ + C") {
                Toggle("Copy as Markdown with the right Command key", isOn: $rightCommandEnabled)
                Text("Hold the ⌘ key on the right side of the keyboard and press C. The app in front copies as usual, and the clipboard is converted the moment it lands. Works in every app, including Chrome. The left ⌘ key keeps copying normally.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text("Needs the Input Monitoring permission, which lets the app see keystrokes. It never sends keystrokes and never asks for Accessibility.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                switch rightCommand.status {
                case .listening:
                    Label("Listening for right ⌘ + C.", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.callout)
                case .needsPermission:
                    HStack {
                        Label("Waiting for Input Monitoring permission.", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .font(.callout)
                        Spacer()
                        Button("Open Input Monitoring…") { RightCommandObserver.openInputMonitoringSettings() }
                    }
                case .off:
                    EmptyView()
                }
            }

            Section("Clipboard shortcut") {
                Toggle("Convert the clipboard to Markdown with a global shortcut", isOn: $hotkeyEnabled)
                KeyboardShortcuts.Recorder("Shortcut:", name: .convertClipboard)
                    .disabled(!hotkeyEnabled)
                Text("The permission-free two-step version: copy with ⌘C as usual, press the shortcut, then paste anywhere.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section("Feedback") {
                Toggle("Play a sound after converting", isOn: $playSound)
                    .disabled(!hotkeyEnabled && !rightCommandEnabled)
                Text("While either keyboard feature is on, Copy as Markdown stays open in the background as a login item with no icon.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if (hotkeyEnabled || rightCommandEnabled), loginItemStatus == .requiresApproval {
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
        .onChange(of: hotkeyEnabled) { refreshLoginItemStatus() }
        .onChange(of: rightCommandEnabled) { _, enabled in
            if enabled { rightCommand.requestPermissionIfNeeded() }
            refreshLoginItemStatus()
        }
    }

    /// The app delegate registers or removes the login item; read back the result shortly after.
    private func refreshLoginItemStatus() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            loginItemStatus = LoginItem.status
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
