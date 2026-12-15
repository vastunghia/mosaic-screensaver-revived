import ColorSync
import CoreGraphics

/// How the app and the .saver name a screen alike (SPEC § 10): by the UUID
/// CoreGraphics gives it, which outlives restarts and reconnections, unlike
/// the `CGDirectDisplayID`.
public enum DisplayIdentity {
    public static func uuid(of display: CGDirectDisplayID) -> String? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(display)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String?
    }
}
