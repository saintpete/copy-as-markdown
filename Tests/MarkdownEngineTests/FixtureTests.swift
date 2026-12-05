import Foundation
import Testing
@testable import MarkdownEngine

/// Every `Fixtures/<name>.html` is converted and compared with `Fixtures/<name>.md`.
///
/// To add a case, drop in a pair of files. To regenerate the expected output after an
/// intentional change, run `UPDATE_FIXTURES=1 swift test` and review the diff.
struct FixtureTests {
    static let fixturesURL = Bundle.module.url(forResource: "Fixtures", withExtension: nil)!

    /// The fixtures as they live in the source tree, so `UPDATE_FIXTURES` can rewrite them.
    static let sourceFixturesURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures")

    static let names: [String] = {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: fixturesURL.path)) ?? []
        return files.filter { $0.hasSuffix(".html") }.map { String($0.dropLast(5)) }.sorted()
    }()

    @Test(arguments: names)
    func fixture(_ name: String) throws {
        let html = try String(contentsOf: Self.fixturesURL.appendingPathComponent("\(name).html"), encoding: .utf8)
        let actual = try HTMLToMarkdownConverter().markdown(from: html)

        if ProcessInfo.processInfo.environment["UPDATE_FIXTURES"] == "1" {
            try (actual + "\n").write(to: Self.sourceFixturesURL.appendingPathComponent("\(name).md"), atomically: true, encoding: .utf8)
            return
        }

        var expected = try String(contentsOf: Self.fixturesURL.appendingPathComponent("\(name).md"), encoding: .utf8)
        while expected.hasSuffix("\n") { expected.removeLast() }

        #expect(actual == expected, Comment(rawValue: "Fixture '\(name)'\n--- expected ---\n\(expected)\n--- actual ---\n\(actual)\n---"))
    }

    @Test func fixturesExist() {
        #expect(Self.names.count >= 10)
    }
}
