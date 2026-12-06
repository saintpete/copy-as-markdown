// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CopyAsMarkdown",
    platforms: [.macOS(.v14)],
    products: [
        // The conversion engine: HTML or rich text in, Markdown out. No UI, no pasteboard side effects.
        .library(name: "MarkdownEngine", targets: ["MarkdownEngine"]),
        // The macOS app: registers the two Services and hosts the optional clipboard hotkey.
        .executable(name: "CopyAsMarkdown", targets: ["CopyAsMarkdown"]),
        // A small command-line front end for scripting and for debugging fixtures.
        .executable(name: "cam", targets: ["cam"]),
    ],
    dependencies: [
        .package(url: "https://github.com/scinfu/SwiftSoup.git", from: "2.14.5"),
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts", from: "2.4.0"),
    ],
    targets: [
        .target(
            name: "MarkdownEngine",
            dependencies: ["SwiftSoup"]
        ),
        .executableTarget(
            name: "CopyAsMarkdown",
            dependencies: ["MarkdownEngine", "KeyboardShortcuts"]
        ),
        .executableTarget(
            name: "cam",
            dependencies: ["MarkdownEngine"]
        ),
        .testTarget(
            name: "MarkdownEngineTests",
            dependencies: ["MarkdownEngine"],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(
            name: "CopyAsMarkdownTests",
            dependencies: ["CopyAsMarkdown"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
