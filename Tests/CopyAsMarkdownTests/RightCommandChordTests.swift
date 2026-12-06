import CoreGraphics
import Testing
@testable import CopyAsMarkdown

/// Flag values as macOS reports them: the logical Command bit plus the device-dependent
/// bit that says which physical ⌘ key is down. 0x100 is the non-coalesced marker that
/// rides along on real key events.
struct RightCommandChordTests {
    private let command = CGEventFlags.maskCommand.rawValue
    private let nonCoalesced: UInt64 = 0x100
    private let left = RightCommandChord.deviceLeftCommand
    private let right = RightCommandChord.deviceRightCommand
    private let keyC = RightCommandChord.keyCodeC

    private func flags(_ raw: UInt64) -> CGEventFlags { CGEventFlags(rawValue: raw) }

    @Test func rightCommandWithCMatches() {
        #expect(RightCommandChord.matches(keyCode: keyC, flags: flags(command | right | nonCoalesced), isAutorepeat: false))
    }

    @Test func leftCommandWithCDoesNotMatch() {
        #expect(!RightCommandChord.matches(keyCode: keyC, flags: flags(command | left | nonCoalesced), isAutorepeat: false))
    }

    @Test func bothCommandKeysDoNotMatch() {
        #expect(!RightCommandChord.matches(keyCode: keyC, flags: flags(command | left | right), isAutorepeat: false))
    }

    @Test func otherKeysAndExtraModifiersDoNotMatch() {
        #expect(!RightCommandChord.matches(keyCode: 9, flags: flags(command | right), isAutorepeat: false))
        #expect(!RightCommandChord.matches(keyCode: keyC, flags: flags(command | right | CGEventFlags.maskShift.rawValue), isAutorepeat: false))
        #expect(!RightCommandChord.matches(keyCode: keyC, flags: flags(command | right | CGEventFlags.maskAlternate.rawValue), isAutorepeat: false))
        #expect(!RightCommandChord.matches(keyCode: keyC, flags: flags(right), isAutorepeat: false))
    }

    @Test func keyRepeatIsIgnored() {
        #expect(!RightCommandChord.matches(keyCode: keyC, flags: flags(command | right), isAutorepeat: true))
    }
}
