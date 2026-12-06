# Copy as Markdown

Right-click selected text in any Mac app and copy it as Markdown. Or paste whatever rich text is on your clipboard as Markdown. That is the whole app.

- **No menu bar icon, no background process, no permissions.** It is a macOS Service. The system launches it when you pick the menu item, it converts, and it quits a minute later.
- **Works where you copy from.** Safari, Mail, Notes, Pages, Word: anything that hands a Service HTML or rich text. Chromium browsers (Chrome, Brave, Edge, Arc) hand Services plain text only; right ⌘ + C covers them.
- **GitHub-Flavored Markdown out.** Headings, bold, italic, strikethrough, links, images, inline code, fenced code blocks with language, nested lists, task lists, tables and block quotes.
- **Right ⌘ + C, optionally.** Hold the right-hand Command key and press C in any app, Chrome included, and the clipboard is converted the instant the copy lands. One permission (Input Monitoring), no Accessibility, no icon.
- **An optional clipboard shortcut** for the permission-free two-step version: ⌘C, then a shortcut.

## Install

### Download a build

1. Download `Copy-as-Markdown-<version>.zip` from [Releases](https://github.com/saintpete/copy-as-markdown/releases) and unzip it.
2. Move **Copy as Markdown.app** into `/Applications` or `~/Applications`.
3. Open it once. Builds are not yet notarized, so macOS blocks the first launch: right-click the app, choose **Open**, and confirm. The settings window appears and the two menu items are now registered.

### Build from source

Needs Xcode 26 or newer (Swift 6.2+). There is no Xcode project; `swift build` is the build.

```bash
git clone https://github.com/saintpete/copy-as-markdown.git
cd copy-as-markdown
make install
```

`make install` builds a universal app, copies it to `~/Applications`, refreshes the Services menu and opens the settings window.

## Use

### Copy as Markdown

Select text, right-click, choose **Services ▸ Copy as Markdown**. Paste anywhere with ⌘V.

The default shortcut is ⇧⌘M. Change it in System Settings ▸ Keyboard ▸ Keyboard Shortcuts ▸ Services ▸ Text. The settings window has a button that takes you there.

### Paste as Markdown

Copy something rich with ⌘C as usual. Click into any text field and choose **Paste as Markdown** from the application menu's Services submenu (TextEdit ▸ Services ▸ Paste as Markdown, for example), or give it a shortcut in System Settings. The clipboard is converted on the way in and your clipboard itself is left exactly as it was, so you can still paste the rich version elsewhere. If the clipboard holds only plain text, it is inserted unchanged.

It is not in the right-click menu: context menus only list Services that act on the selection, and this one acts on the clipboard.

This covers the case where the *source* app does not offer Services but the destination does: copy from Slack, paste as Markdown into Bear.

### Where the menu items appear

macOS shows Services in apps built on its own text system: Safari, Firefox, Mail, Notes, Pages, TextEdit, Xcode, BBEdit, Bear, iA Writer and most Mac apps. Third-party Services always live in the **Services** submenu; only Apple's own items get the top level of the context menu.

**Chromium is the special case.** Chrome, Brave, Edge, Arc and Electron apps do show a Services submenu, but Chromium's implementation hands a Service only the plain selected text ([`writeSelectionToPasteboard`](https://source.chromium.org/chromium/chromium/src/+/main:content/app_shim_remote_cocoa/render_widget_host_view_cocoa.mm) writes nothing but a string). The menu item there gives you the text with the formatting already gone. Their ordinary ⌘C does put HTML on the clipboard, which is exactly what right ⌘ + C relies on, so that is the gesture to use in those apps. ⌘C followed by **Paste as Markdown** or the clipboard shortcut works too. Paste as Markdown *into* a Chromium text field works normally.

Apps that draw their own context menus entirely, which includes Slack, VS Code, Obsidian, Discord and Notion, do not show Services when you right-click at all. For everything else, there is the clipboard shortcut.

### Right ⌘ + C (optional)

Open the app (Spotlight: *Copy as Markdown*) and turn on **Copy as Markdown with the right Command key**. macOS asks for the Input Monitoring permission the first time; allow the app in System Settings ▸ Privacy & Security ▸ Input Monitoring and the status line in the settings window turns green within a few seconds.

From then on, hold the ⌘ key on the **right** side of the keyboard and press C. The app in front performs its own ordinary copy, exactly as if you had used the left ⌘ key, and Copy as Markdown converts the clipboard the moment it changes. Because every app's normal copy includes its rich flavor, this works in Chrome, Brave, Edge, Arc, Electron apps and anything else, with one keystroke. The left ⌘ key keeps copying normally, and a copy that only produced plain text is left alone.

**If you build from source:** macOS ties the Input Monitoring grant to the app's code signature, and an ad-hoc signature changes with every build, so a rebuilt ad-hoc app silently loses the grant and the status stays orange. `Scripts/build-app.sh` therefore signs with any Developer ID or Apple Development certificate it finds in your keychain (an Apple Development certificate is free with any Apple ID through Xcode), which keeps the identity stable across builds. If you must stay ad-hoc, re-enable the app under Input Monitoring after each build, or run `tccutil reset ListenEvent com.saintpete.CopyAsMarkdown` and grant it again.

How it works, and why the permission is Input Monitoring rather than Accessibility: menu shortcuts only see the logical Command modifier, but every key event also carries a flag saying which physical ⌘ key is down. A listen-only event tap reads that flag. The app never sends, swallows or alters a keystroke, so it does not need to "control this computer"; it only needs to see keys, which is what Input Monitoring grants. While the feature is on, the app stays running as a login item with no icon, because something has to be listening. The C key is matched by its physical position, so on Dvorak layouts use the key in the QWERTY C position.

### The clipboard shortcut (optional)

Open the app (Spotlight: *Copy as Markdown*) and turn on **Convert the clipboard to Markdown with a global shortcut**. The flow is then:

1. ⌘C in any app
2. ⌃⌥⌘M (or whatever you record in the settings window)
3. ⌘V anywhere

A short sound confirms the conversion; a beep means the clipboard held nothing rich to convert.

While this is on, the app stays running in the background as a login item with no icon, because a process has to be alive to hear the shortcut. It uses the permission-free Carbon hotkey API, so it never asks for Accessibility or Input Monitoring. Turn it off and the app goes back to not running at all.

## How the conversion works

- **HTML is preferred** when the source app offers it. Browsers, Mail, Word, Slack and Google Docs all do.
- **RTF and RTFD are the fallback** for Notes, Pages, TextEdit and other Cocoa apps. Rich text carries no semantics, so structure is inferred: headings from font size relative to the body text, lists from the paragraph's text lists, tables from text tables, code from monospaced fonts.
- **Plain text passes through** unchanged.
- The HTML path understands inline styles, so Google Docs' `font-weight:700` spans become bold and its `<b style="font-weight:normal">` wrapper does not. Hidden elements, scripts and styles are dropped. Images with `data:` sources are replaced by their alt text (a setting).
- Output is GitHub-Flavored Markdown: ATX headings, `-` bullets, `*` emphasis, `**` strong, `~~` strikethrough, fenced code blocks with a language when the page named one, pipe tables whose first row is the header, and hard breaks as two trailing spaces. The markers and break style are settings.
- Lost on purpose: colors, fonts, sizes, underlines, alignment, and images embedded inside RTFD (they have no address to link to).

The conversion fixtures under `Tests/MarkdownEngineTests/Fixtures` show exactly what goes in and what comes out.

## Settings

Everything lives in `UserDefaults` under the bundle identifier `com.saintpete.CopyAsMarkdown`. Use the settings window or `defaults`:

```bash
defaults write com.saintpete.CopyAsMarkdown bulletMarker "*"
```

| Key | Values | Default | Meaning |
| --- | --- | --- | --- |
| `rightCommandEnabled` | `true` / `false` | `false` | Convert the clipboard after a right ⌘ + C copy; needs Input Monitoring; runs as a login item |
| `hotkeyEnabled` | `true` / `false` | `false` | Listen for the clipboard shortcut and run as a login item |
| `KeyboardShortcuts_convertClipboard` | recorded in the window | ⌃⌥⌘M | The shortcut itself, stored by the KeyboardShortcuts package; the default is in `Sources/CopyAsMarkdown/HotkeyController.swift` |
| `playSound` | `true` / `false` | `true` | Sound after a successful keyboard-triggered conversion |
| `bulletMarker` | `-` `*` `+` | `-` | Bullet list marker |
| `emphasisMarker` | `*` `_` | `*` | Italic marker |
| `strongMarker` | `**` `__` | `**` | Bold marker |
| `hardBreakStyle` | `twoSpaces` `backslash` | `twoSpaces` | How a `<br>` is written |
| `dropDataURIImages` | `true` / `false` | `true` | Replace `data:` images with their alt text |

Service shortcuts are not settings of this app. macOS owns them, under System Settings ▸ Keyboard ▸ Keyboard Shortcuts ▸ Services.

## Command line

The same engine is available as a small tool, useful in scripts and for checking a conversion:

```bash
make cli
cam page.html                 # HTML file to Markdown on stdout
pbpaste | cam                 # whatever is on stdin, as HTML
cam --clipboard               # print the clipboard as Markdown
cam --clipboard --in-place    # rewrite the clipboard, like the shortcut does
cam --bullet '*' --emphasis _ --breaks backslash page.html
```

## FAQ

**Why isn't it at the top level of the right-click menu?**
macOS does not let third-party apps put items there. Services is the only sanctioned extension point for every app's context menu, and third-party Services go in the Services submenu. The upside is that nothing has to run in the background and nothing needs a permission.

**Why does right ⌘ + C need a permission when the menu item does not?**
The menu item is a Service: macOS delivers the selection to the app, nothing has to be running or listening. Right ⌘ + C needs a process that can see the keystroke, and seeing keystrokes is what Input Monitoring gates. It is deliberately not Accessibility: the app observes the copy you already made instead of sending keystrokes on your behalf, so it never asks to control the computer.

**The menu items don't show up.**
Make sure the app is in `/Applications` or `~/Applications` and has been opened once, then run `/System/Library/CoreServices/pbs -flush; /System/Library/CoreServices/pbs -update` (or click **Refresh Services Menu** in the settings window) and relaunch the app you are right-clicking in. Also check System Settings ▸ Keyboard ▸ Keyboard Shortcuts ▸ Services ▸ Text: items can be unticked there. Remember that the app you are right-clicking in must show a Services submenu at all; Electron apps such as Slack, VS Code and Claude do not.

If you are building a fork: macOS 26 silently hides a Service whose `Info.plist` entry has no `NSRequiredContext` key. An empty dictionary is enough, and `Packaging/Info.plist` carries one for each Service. Without it the Service is registered and even runs via `NSPerformService`, but never appears in a menu.

**Does it send anything anywhere?**
No. There is no network code in the app. The only link is the GitHub button in the settings window.

**Why does the menu item sometimes give me plain text?**
The source app handed the Service only plain text. Every Chromium-based app does this (see above), and some Mac apps do it for selections inside custom views. Use right ⌘ + C there, or ⌘C followed by Paste as Markdown; `cam --clipboard` shows what the app actually put on the clipboard.

## Development

```
Sources/MarkdownEngine      The converter. Pure Swift, no UI, no pasteboard side effects.
  Model.swift               A small Markdown document model
  HTMLToMarkdown.swift      HTML → model, via SwiftSoup
  AttributedStringToMarkdown.swift   RTF/RTFD (NSAttributedString) → model
  InlineNormalizer.swift    Merges, trims and hoists whitespace in inline runs
  MarkdownSerializer.swift  Model → text, with all escaping rules
  PasteboardReader.swift    NSPasteboard in, Markdown out
Sources/CopyAsMarkdown      The app: Services provider, settings window, right ⌘ + C observer, optional hotkey
Sources/cam                 The command-line tool
Tests/MarkdownEngineTests   Fixture pairs plus unit tests (Swift Testing)
Tests/CopyAsMarkdownTests   Key-chord matching for right ⌘ + C
Packaging/Info.plist        The Services declaration lives here
Scripts/build-app.sh        Assembles the .app from the SwiftPM build
Scripts/service-smoke-test.swift   Drives both Services through the real pasteboard server
```

Common tasks:

```bash
swift test                               # unit and fixture tests
UPDATE_FIXTURES=1 swift test             # rewrite expected .md files after an intentional change
make app                                 # universal, ad-hoc signed build/Copy as Markdown.app
make install                             # ...and install it to ~/Applications
swift Scripts/service-smoke-test.swift   # end-to-end check of the installed Services
```

Most contributions are a new fixture pair in `Tests/MarkdownEngineTests/Fixtures` plus the engine change that makes it pass. See [CONTRIBUTING.md](CONTRIBUTING.md).

Releases are cut by pushing a tag that matches `VERSION`, for example `v0.1.0`. The release workflow builds, zips and publishes; if signing and notarization secrets are configured it signs and notarizes as well.

## Credits

- [SwiftSoup](https://github.com/scinfu/SwiftSoup) parses the HTML.
- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) records and listens for the optional shortcut.

## License

[MIT](LICENSE)
