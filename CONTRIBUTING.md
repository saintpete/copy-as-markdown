# Contributing

Thanks for looking. This is a small project and small, focused pull requests are the easiest to review.

## Fixing or improving a conversion

1. Reproduce it as a fixture. Copy the offending HTML into `Tests/MarkdownEngineTests/Fixtures/<name>.html` and write the Markdown you expect into `<name>.md`. Keep the HTML as close to what the source app actually puts on the clipboard as you can; `cam --clipboard` and `pbpaste -Prefer html` are not the same thing, so a quick way to capture the real payload is:

   ```swift
   // swift -e 'import AppKit; print(NSPasteboard.general.string(forType: .html) ?? "")'
   ```

2. Run `swift test`. The new fixture fails.
3. Change the engine until it passes without breaking the others. If an existing fixture *should* change, run `UPDATE_FIXTURES=1 swift test` and review the diff carefully; the fixtures are the specification.

Rich-text behaviour is tested by building `NSAttributedString`s in `Tests/MarkdownEngineTests/RichTextTests.swift`.

## Working on the app

- `make install` builds and installs to `~/Applications`, then `swift Scripts/service-smoke-test.swift` exercises both Services for real.
- The Services declaration is in `Packaging/Info.plist`. `NSMessage` must match the method names in `ServiceProvider.swift`.
- Keep the empty `NSRequiredContext` dictionaries in those entries. macOS 26 hides a Service without one, and nothing logs why. Check visibility by looking at an app's Services submenu with text selected; `NSPerformService` and `Scripts/service-smoke-test.swift` bypass that filter.
- The app is Swift 6 with strict concurrency. Everything touching AppKit is `@MainActor`.

## Ground rules

- No new dependencies without discussion. The engine is meant to stay pure Swift.
- No network code.
- Nothing that requires the Accessibility permission in the default build. If you want to add an Accessibility-based tier (for example right ⌘ + C), keep it in its own clearly separated, opt-in component.
- Match the existing style: four-space indentation, no trailing whitespace, doc comments on public types explaining *why*.
