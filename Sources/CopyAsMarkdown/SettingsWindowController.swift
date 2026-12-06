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
        // An accessory app has no Dock tile, so reopening it must put this window in front even
        // while another app is active. Activation is cooperative on macOS 14+, so order the
        // window front regardless and let activation follow when the system allows it.
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
        NSApp.activate()
    }
}
