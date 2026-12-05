import AppKit

/// Why the app was launched. Services and login items launch it silently;
/// a person launching it expects to see the settings window.
enum LaunchReason: Equatable {
    case user
    case loginItem
    case service

    @MainActor
    static func current() -> LaunchReason {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventClass == fourCharCode("aevt"), // kCoreEventClass
              event.eventID == fourCharCode("oapp"),    // kAEOpenApplication
              let property = event.paramDescriptor(forKeyword: fourCharCode("prdt")) // keyAEPropData
        else {
            return .user
        }
        switch property.enumCodeValue {
        case fourCharCode("lgit"): return .loginItem // keyAELaunchedAsLogInItem
        case fourCharCode("svit"): return .service   // keyAELaunchedAsServiceItem
        default: return .user
        }
    }

    private static func fourCharCode(_ code: String) -> UInt32 {
        code.utf8.reduce(0) { ($0 << 8) | UInt32($1) }
    }
}
