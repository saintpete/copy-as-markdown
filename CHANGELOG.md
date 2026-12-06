# Changelog

## Unreleased

- Added **right ⌘ + C**: hold the right-hand Command key and press C in any app to copy as Markdown in one keystroke, Chromium browsers and Electron apps included. Uses a listen-only event tap (Input Monitoring permission), never sends keystrokes, off by default.
- Settings window regrouped: Right ⌘ + C, Clipboard shortcut and Feedback sections; shows the Input Monitoring status with a button to the right pane.
- Documented that Paste as Markdown lives in the application menu's Services submenu, not the right-click menu.
- `Scripts/build-app.sh` now signs with a Developer ID or Apple Development certificate when one is in the keychain, so privacy grants survive rebuilds; ad-hoc remains the fallback.
- Reopening the app now reliably brings its settings window to the front.
- Documented that Chromium-based apps (Chrome, Brave, Edge, Arc, Electron) hand Services plain text only, so Copy as Markdown there loses formatting; use ⌘C with Paste as Markdown or the clipboard shortcut instead. The settings window now says so too.

## 0.1.0

Initial release.

- Fixed: the Services were registered but hidden from every menu on macOS 26 because the `Info.plist` entries lacked `NSRequiredContext`. Both entries now carry an empty one, list the classic `NS*PboardType` names alongside the UTIs, and ship `ServicesMenu.strings`.

- **Copy as Markdown** and **Paste as Markdown** Services for every app that shows the Services menu.
- HTML to Markdown conversion with style awareness (Google Docs, Safari, Chrome, GitHub fragments), tables, task lists, fenced code with language detection.
- RTF and RTFD conversion with inferred headings, lists, tables and code.
- Optional permission-free global shortcut that converts the clipboard in place.
- `cam` command-line tool.
