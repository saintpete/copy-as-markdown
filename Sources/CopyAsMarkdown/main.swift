import AppKit

// No storyboard, no xib: the app is assembled in code so that `swift build` is the whole build.
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
