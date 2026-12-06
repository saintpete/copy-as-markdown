import AppKit
import CoreGraphics
import Observation
import os

/// Watches for right ⌘ + C and converts the clipboard right after the copy lands.
///
/// The app in front performs its own, ordinary copy; this observer never sends or
/// swallows a keystroke. It only needs to *see* the key, so it uses a listen-only event
/// tap, which macOS gates behind the Input Monitoring permission rather than
/// Accessibility. Because Chrome's normal copy includes HTML, this is a one-keystroke
/// Copy as Markdown that works in Chromium browsers and Electron apps too.
@MainActor
@Observable
final class RightCommandObserver {
    enum Status: Equatable {
        case off
        case listening
        case needsPermission
    }

    private(set) var status: Status = .off

    @ObservationIgnored private let converter: ClipboardConverter
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private var tap: CFMachPort?
    @ObservationIgnored private var runLoopSource: CFRunLoopSource?
    @ObservationIgnored private var retryTimer: Timer?
    @ObservationIgnored private var copyWatcher: Timer?
    @ObservationIgnored private var hasRequestedPermission = false
    @ObservationIgnored private let log = Logger(subsystem: "com.saintpete.CopyAsMarkdown", category: "RightCommand")

    init(converter: ClipboardConverter, settings: AppSettings) {
        self.converter = converter
        self.settings = settings
    }

    /// Starts or stops listening to match the setting. Safe to call repeatedly.
    func apply() {
        if settings.rightCommandEnabled {
            start()
        } else {
            stop()
        }
    }

    /// Shows the system's Input Monitoring prompt if the permission is not granted yet.
    func requestPermissionIfNeeded() {
        guard !CGPreflightListenEventAccess() else { return }
        hasRequestedPermission = true
        _ = CGRequestListenEventAccess()
    }

    static func openInputMonitoringSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Tap lifecycle

    private func start() {
        guard tap == nil else { return }
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: rightCommandTapCallback,
            userInfo: context
        ) else {
            if status != .needsPermission {
                log.notice("Could not create the listen-only event tap; Input Monitoring is probably not granted yet.")
            }
            status = .needsPermission
            if !hasRequestedPermission { requestPermissionIfNeeded() }
            scheduleRetry()
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        tap = port
        runLoopSource = source
        retryTimer?.invalidate()
        retryTimer = nil
        status = .listening
        log.notice("Listening for right ⌘ + C.")
    }

    private func stop() {
        retryTimer?.invalidate()
        retryTimer = nil
        copyWatcher?.invalidate()
        copyWatcher = nil
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        tap = nil
        runLoopSource = nil
        status = .off
    }

    /// While the permission is missing, try again every few seconds; macOS grants it live.
    private func scheduleRetry() {
        guard retryTimer == nil else { return }
        retryTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.start() }
        }
    }

    // MARK: - Events

    /// `chordPressed` is decided outside the main-actor hop so the non-Sendable event never crosses it.
    fileprivate func handle(type: CGEventType, chordPressed: Bool) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return
        }
        if chordPressed { waitForCopy() }
    }

    /// The host app is copying as we speak. Give it up to a second, then convert.
    private func waitForCopy() {
        let startCount = NSPasteboard.general.changeCount
        let deadline = Date().addingTimeInterval(1.0)
        copyWatcher?.invalidate()
        copyWatcher = Timer.scheduledTimer(withTimeInterval: 0.04, repeats: true) { [weak self] timer in
            guard let self else {
                timer.invalidate()
                return
            }
            MainActor.assumeIsolated {
                if NSPasteboard.general.changeCount != startCount {
                    self.copyWatcher?.invalidate()
                    self.copyWatcher = nil
                    self.convert()
                } else if Date() > deadline {
                    self.copyWatcher?.invalidate()
                    self.copyWatcher = nil
                }
            }
        }
    }

    private func convert() {
        do {
            try converter.convertClipboardInPlace()
            if settings.playSound {
                NSSound(named: "Pop")?.play()
            }
        } catch {
            // Plain text only, or an unreadable flavor: the ordinary copy stands. Stay quiet.
            log.debug("Nothing to convert after right ⌘ + C: \(String(describing: error), privacy: .public)")
        }
    }
}

/// C entry point for the event tap. Runs on the main run loop, where the source was added.
private func rightCommandTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    if let userInfo {
        let observer = Unmanaged<RightCommandObserver>.fromOpaque(userInfo).takeUnretainedValue()
        let chordPressed = type == .keyDown && RightCommandChord.matches(event)
        MainActor.assumeIsolated {
            observer.handle(type: type, chordPressed: chordPressed)
        }
    }
    return Unmanaged.passUnretained(event)
}
