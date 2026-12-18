import Foundation

/// Rules that decide whether a whole disk is a supported external USB or removable SD target.
/// Analysis discovery and the privileged helper share them, so the helper accepts exactly the
/// disk types that discovery can offer.
nonisolated enum USBTargetQualification {
    /// Media kind reported by `diskutil info -plist` (`BusProtocol`).
    static func diskInfoKind(_ info: [String: Any]?) -> USBTargetMediaKind? {
        USBTargetMediaKind.from(busProtocol: info?["BusProtocol"] as? String)
    }

    /// Registry SD identification wins; otherwise diskutil, then the registry.
    static func mediaKind(registryKind: USBTargetMediaKind?, diskInfoKind: USBTargetMediaKind?) -> USBTargetMediaKind? {
        registryKind == .sdCard ? .sdCard : (diskInfoKind ?? registryKind)
    }

    /// Removable state from diskutil, falling back to the same-identity registry value.
    static func removable(diskInfo: [String: Any]?, registryRemovable: Bool?) -> Bool? {
        (diskInfo?["RemovableMedia"] as? Bool) ?? (diskInfo?["Removable"] as? Bool) ?? registryRemovable
    }

    /// External USB or removable SD confirmed by current same-identity registry evidence.
    static func isConfirmedByRegistry(kind: USBTargetMediaKind?, removable: Bool?) -> Bool {
        kind == .usb || (kind == .sdCard && removable == true)
    }

    /// `diskutil info` names this field WholeDisk; IOMedia uses Whole.
    static func diskInfoMatches(_ info: [String: Any], device: String) -> Bool {
        info["DeviceIdentifier"] as? String == device && info["WholeDisk"] as? Bool == true
    }

    /// External physical USB or removable SD confirmed by `diskutil info` for the same whole disk.
    static func isConfirmedByDiskInfo(
        _ info: [String: Any],
        device: String,
        mediaKind: USBTargetMediaKind?,
        removable: Bool?
    ) -> Bool {
        let internalMedia = (info["Internal"] as? Bool) ?? (info["OSInternalMedia"] as? Bool)
        return ((diskInfoKind(info) == .usb && internalMedia == false)
            || (mediaKind == .sdCard && removable == true))
            && (info["VirtualOrPhysical"] as? String)?.lowercased() == "physical"
            && diskInfoMatches(info, device: device)
    }

    /// SD admission always requires confirmed removable media.
    static func satisfiesSDRemovablePolicy(mediaKind: USBTargetMediaKind?, removable: Bool?) -> Bool {
        mediaKind != .sdCard || removable == true
    }
}
