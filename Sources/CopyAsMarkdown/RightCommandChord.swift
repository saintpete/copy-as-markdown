import CoreGraphics

/// Decides whether a key event is "right ⌘ + C": the Command key on the right side of
/// the keyboard, held with C and nothing else.
///
/// Menu shortcuts and the Carbon hotkey API only see the logical Command modifier. The
/// physical key survives in the device-dependent flag bits that ride along on every key
/// event, which is what makes the gesture distinguishable from an ordinary ⌘C.
enum RightCommandChord {
    /// NX_DEVICELCMDKEYMASK from IOKit's IOLLEvent.h.
    static let deviceLeftCommand: UInt64 = 0x0000_0008
    /// NX_DEVICERCMDKEYMASK from IOKit's IOLLEvent.h.
    static let deviceRightCommand: UInt64 = 0x0000_0010
    /// kVK_ANSI_C: the physical C key position.
    static let keyCodeC: Int64 = 8

    static func matches(keyCode: Int64, flags: CGEventFlags, isAutorepeat: Bool) -> Bool {
        if isAutorepeat { return false }
        guard keyCode == keyCodeC else { return false }
        guard flags.contains(.maskCommand) else { return false }
        if flags.contains(.maskShift) || flags.contains(.maskAlternate) || flags.contains(.maskControl) {
            return false
        }
        let raw = flags.rawValue
        return raw & deviceRightCommand != 0 && raw & deviceLeftCommand == 0
    }

    static func matches(_ event: CGEvent) -> Bool {
        matches(
            keyCode: event.getIntegerValueField(.keyboardEventKeycode),
            flags: event.flags,
            isAutorepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        )
    }
}
