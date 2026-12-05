import AppKit
import Foundation
import MarkdownEngine

// cam: the conversion engine on the command line. Handy for scripts and for
// debugging a fixture: `cam Tests/MarkdownEngineTests/Fixtures/table.html`.

let usage = """
usage: cam [options] [file]
       cam --clipboard [--in-place] [options]

Converts HTML or rich text to Markdown and prints it. With no file, reads stdin.

input:
  --html                treat input as HTML (default for stdin and .html/.htm)
  --rtf                 treat input as RTF (default for .rtf)
  --rtfd                treat input as flat RTFD (default for .rtfd)
  --clipboard           read the clipboard instead of a file
  --in-place            with --clipboard: write the Markdown back to the clipboard

style:
  --bullet -|*|+        bullet marker (default -)
  --emphasis *|_        emphasis marker (default *)
  --strong **|__        strong marker (default **)
  --breaks spaces|backslash
                        hard line break style (default spaces)
  --keep-data-images    keep data: URI images instead of their alt text
"""

enum InputKind { case html, rtf, rtfd }

var options = MarkdownOptions()
var kind: InputKind?
var useClipboard = false
var inPlace = false
var path: String?

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(2)
}

var arguments = Array(CommandLine.arguments.dropFirst())
while !arguments.isEmpty {
    let argument = arguments.removeFirst()
    func value() -> String {
        guard !arguments.isEmpty else { fail("\(argument) needs a value") }
        return arguments.removeFirst()
    }
    switch argument {
    case "-h", "--help":
        print(usage)
        exit(0)
    case "--html": kind = .html
    case "--rtf": kind = .rtf
    case "--rtfd": kind = .rtfd
    case "--clipboard": useClipboard = true
    case "--in-place": inPlace = true
    case "--keep-data-images": options.dropDataURIImages = false
    case "--bullet":
        guard let marker = MarkdownOptions.BulletMarker(rawValue: value()) else { fail("--bullet must be -, * or +") }
        options.bulletMarker = marker
    case "--emphasis":
        guard let marker = MarkdownOptions.EmphasisMarker(rawValue: value()) else { fail("--emphasis must be * or _") }
        options.emphasisMarker = marker
    case "--strong":
        guard let marker = MarkdownOptions.StrongMarker(rawValue: value()) else { fail("--strong must be ** or __") }
        options.strongMarker = marker
    case "--breaks":
        switch value() {
        case "spaces": options.hardBreakStyle = .twoSpaces
        case "backslash": options.hardBreakStyle = .backslash
        default: fail("--breaks must be spaces or backslash")
        }
    default:
        if argument.hasPrefix("-") { fail("unknown option \(argument)\n\n\(usage)") }
        path = argument
    }
}

let converter = MarkdownConverter(options: options)

do {
    if useClipboard {
        let candidates = PasteboardReader.candidates(on: .general)
        guard !candidates.isEmpty else { fail("the clipboard is empty") }
        let markdown = try converter.markdown(fromFirstOf: candidates)
        if inPlace {
            PasteboardReader.write(markdown: markdown, to: .general)
        } else {
            print(markdown)
        }
        exit(0)
    }

    let data: Data
    if let path {
        data = try Data(contentsOf: URL(fileURLWithPath: path))
        if kind == nil {
            switch URL(fileURLWithPath: path).pathExtension.lowercased() {
            case "rtf": kind = .rtf
            case "rtfd": kind = .rtfd
            default: kind = .html
            }
        }
    } else {
        data = FileHandle.standardInput.readDataToEndOfFile()
    }

    let content: RichContent
    switch kind ?? .html {
    case .html:
        guard let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16) else {
            fail("input is not valid UTF-8 or UTF-16 text")
        }
        content = .html(html)
    case .rtf:
        content = .rtf(data)
    case .rtfd:
        content = .rtfd(data)
    }
    print(try converter.markdown(from: content))
} catch {
    fail("conversion failed: \(error)")
}
