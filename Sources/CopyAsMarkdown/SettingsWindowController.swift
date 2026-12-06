import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSWindowController {
    convenience init(rightCommand: RightCommandObserver) {
        let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(rightCommand: rightCommand)))
        window.title = "Copy as Markdown"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(NSSize(width: 540, height: 860))
        window.isReleasedWhenClosed = false
        window.center()
        self.init(window: window)
    }

    func show() {
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
