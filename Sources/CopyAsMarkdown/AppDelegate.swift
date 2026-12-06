import AppKit
import MarkdownEngine

/// Lifecycle for an app that is usually not running.
///
/// macOS launches it when someone picks a Service, it converts, and it quits a minute later.
/// Only when one of the optional keyboard features is enabled does it stay resident, as a
/// login item with no icon. Launching it by hand (Finder, Spotlight) opens the settings window.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings.shared
    private lazy var converter = ClipboardConverter(settings: settings)
    private lazy var serviceProvider = ServiceProvider(converter: converter) { [weak self] in
        self?.scheduleIdleQuit()
    }
    private lazy var hotkey = HotkeyController(converter: converter, settings: settings)
    private lazy var rightCommand = RightCommandObserver(converter: converter, settings: settings)
    private var settingsWindow: SettingsWindowController?
    private var idleTimer: Timer?

    /// How long a Service-launched instance lingers before quitting. Relaunching is cheap.
    private let idleTimeout: TimeInterval = 60

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        MainMenu.install()
        NSApp.servicesProvider = serviceProvider
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        registerServicesIfNeeded()
        hotkey.start()
        rightCommand.apply()
        syncLoginItem()

        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.settingsDidChange() }
        }

        if LaunchReason.current() == .user {
            showSettings()
        }
        scheduleIdleQuit()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    // MARK: - Settings window

    private func showSettings() {
        if settingsWindow == nil {
            let controller = SettingsWindowController(rightCommand: rightCommand)
            settingsWindow = controller
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: controller.window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.scheduleIdleQuit(after: 1) }
            }
        }
        settingsWindow?.show()
        cancelIdleQuit()
    }

    // MARK: - Services registration

    /// Asks the pasteboard server to re-read our Info.plist once per build, so a fresh
    /// install or an upgrade shows up in the Services menu without a logout.
    private func registerServicesIfNeeded() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "dev"
        guard settings.defaults.string(forKey: AppSettings.Key.registeredVersion) != version else { return }
        NSUpdateDynamicServices()
        settings.defaults.set(version, forKey: AppSettings.Key.registeredVersion)
    }

    // MARK: - Shortcut and login item

    private func settingsDidChange() {
        hotkey.apply()
        rightCommand.apply()
        syncLoginItem()
        scheduleIdleQuit()
    }

    /// Keeps the login-item registration in step with the shortcut toggle.
    private func syncLoginItem() {
        let wanted = settings.isResident
        let status = LoginItem.status
        let registered = status == .enabled || status == .requiresApproval
        guard wanted != registered else { return }
        do {
            try LoginItem.setEnabled(wanted)
        } catch {
            NSLog("Copy as Markdown: login item update failed: \(error)")
        }
    }

    // MARK: - Idle quit

    private func scheduleIdleQuit(after delay: TimeInterval? = nil) {
        cancelIdleQuit()
        guard !settings.isResident else { return }
        idleTimer = Timer.scheduledTimer(withTimeInterval: delay ?? idleTimeout, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.quitIfIdle() }
        }
    }

    private func cancelIdleQuit() {
        idleTimer?.invalidate()
        idleTimer = nil
    }

    private func quitIfIdle() {
        guard !settings.isResident, settingsWindow?.window?.isVisible != true else { return }
        NSApp.terminate(nil)
    }
}
