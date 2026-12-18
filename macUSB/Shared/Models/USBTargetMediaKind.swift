import Foundation

/// Physical target kind, independent of the reader's USB port speed.
nonisolated enum USBTargetMediaKind: String, Hashable, Sendable {
    case usb = "USB"
    case sdCard = "SD CARD"

    static func from(busProtocol: String?) -> Self? {
        switch busProtocol?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "USB": return .usb
        case "SECURE DIGITAL": return .sdCard
        default: return nil
        }
    }
}
