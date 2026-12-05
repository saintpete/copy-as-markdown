import AppKit

// Drives both Services through the real pasteboard server, exactly as the Services menu
// would. Run after `make install`:
//
//     swift Scripts/service-smoke-test.swift
//
// "Copy as Markdown" has no return type, so macOS dispatches it without waiting; the test
// polls the clipboard for a couple of seconds before judging the result.

var failures = 0

func check(_ condition: Bool, _ message: String) {
    print((condition ? "  ✓ " : "  ✗ ") + message)
    if !condition { failures += 1 }
}

func waitForClipboard(toChangeFrom changeCount: Int, timeout: TimeInterval = 5) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if NSPasteboard.general.changeCount != changeCount { return true }
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
    return false
}

print("Copy as Markdown")
let html = "<h2>Hello</h2><p>Some <b>bold</b> text and a <a href=\"https://example.com\">link</a>.</p><ul><li>one</li><li>two</li></ul>"
let selection = NSPasteboard(name: NSPasteboard.Name(rawValue: "smoke-selection-\(UUID().uuidString)"))
selection.clearContents()
selection.setString(html, forType: .html)
selection.setString("Hello Some bold text and a link. one two", forType: .string)
NSPasteboard.general.clearContents()
NSPasteboard.general.setString("sentinel", forType: .string)
let before = NSPasteboard.general.changeCount
check(NSPerformService("Copy as Markdown", selection), "service was found and accepted the request")
check(waitForClipboard(toChangeFrom: before), "clipboard changed within 5 seconds")
let copied = NSPasteboard.general.string(forType: .string) ?? ""
let expectedCopy = "## Hello\n\nSome **bold** text and a [link](https://example.com).\n\n- one\n- two"
check(copied == expectedCopy, "clipboard holds the expected Markdown")
if copied != expectedCopy { print("    got: \(copied.debugDescription)") }
check(NSPasteboard.general.string(forType: NSPasteboard.PasteboardType("net.daringfireball.markdown")) == expectedCopy, "clipboard also carries the Markdown UTI")
selection.releaseGlobally()

print("Paste as Markdown")
NSPasteboard.general.clearContents()
NSPasteboard.general.setString("<p>Pasted <i>rich</i> text</p>", forType: .html)
NSPasteboard.general.setString("Pasted rich text", forType: .string)
let result = NSPasteboard(name: NSPasteboard.Name(rawValue: "smoke-result-\(UUID().uuidString)"))
result.clearContents()
check(NSPerformService("Paste as Markdown", result), "service was found and returned")
check(result.string(forType: .string) == "Pasted *rich* text", "host receives the converted Markdown")
check(NSPasteboard.general.string(forType: .html) != nil, "general clipboard is left untouched")
result.releaseGlobally()

print(failures == 0 ? "\nAll good." : "\n\(failures) check(s) failed.")
exit(failures == 0 ? 0 : 1)
