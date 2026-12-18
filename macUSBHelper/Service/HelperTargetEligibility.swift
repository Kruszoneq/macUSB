import Foundation

/// Helper-side floor for the whole disk named in a USB workflow request.
///
/// The app chooses the target; the helper does not trust that choice blindly. Before admission it
/// confirms, from current system data bound to the request's registry identity, that the disk is
/// external physical USB media or a removable SD card and does not hold the running system.
/// It uses the same `USBSystemDiskProbe`, `USBDiscoveryRegistryProbe`, and
/// `USBTargetQualification` as analysis discovery: the registry confirms the disk, or
/// `diskutil info` does when the registry cannot. `AllowExternalDrives` stays an app policy.
enum HelperTargetEligibility {
    struct Rejection: Error, CustomStringConvertible {
        let description: String
    }

    private static let diskutilTimeout: TimeInterval = 10

    /// Returns a short English description of the accepted evidence, or throws `Rejection`.
    static func validate(_ target: USBTargetIdentity) throws -> String {
        guard target.disk.range(of: #"^disk[0-9]+\z"#, options: .regularExpression) != nil else {
            throw Rejection(description: "target \(target.disk) is not a whole-disk BSD name")
        }
        guard let media = currentMedia(of: target) else {
            throw Rejection(description: "target \(target.disk) does not match registry entry \(target.id) as whole media")
        }
        let systemDisks: Set<UInt64>
        do {
            systemDisks = try USBSystemDiskProbe.wholeDiskIdentities()
        } catch {
            throw Rejection(description: "running system disk unknown: \(error)")
        }
        guard !systemDisks.contains(target.id) else {
            throw Rejection(description: "target \(target.disk) holds the running system")
        }
        if USBTargetQualification.isConfirmedByRegistry(kind: media.mediaKind, removable: media.removable) {
            return "registry confirms \(media.mediaKind?.rawValue ?? "unknown") media (\(media.typeEvidence), removable=\(media.removable.map(String.init) ?? "unknown"))"
        }

        guard let info = diskutilInfo(for: target.disk) else {
            throw Rejection(description: "target \(target.disk) is not confirmed: registry (\(media.typeEvidence)), diskutil info unavailable")
        }
        // Re-read the registry identity after diskutil so the info cannot describe a replaced disk.
        guard USBTargetQualification.diskInfoMatches(info, device: target.disk), currentMedia(of: target) != nil else {
            throw Rejection(description: "diskutil info does not describe the requested whole disk \(target.disk)")
        }
        let kind = USBTargetQualification.mediaKind(
            registryKind: media.mediaKind,
            diskInfoKind: USBTargetQualification.diskInfoKind(info)
        )
        let removable = USBTargetQualification.removable(diskInfo: info, registryRemovable: media.removable)
        let summary = "bus=\(info["BusProtocol"] as? String ?? "unknown"), internal=\((info["Internal"] as? Bool).map(String.init) ?? "unknown"), physical=\(info["VirtualOrPhysical"] as? String ?? "unknown"), removable=\(removable.map(String.init) ?? "unknown"); registry \(media.typeEvidence)"
        guard USBTargetQualification.isConfirmedByDiskInfo(info, device: target.disk, mediaKind: kind, removable: removable),
              USBTargetQualification.satisfiesSDRemovablePolicy(mediaKind: kind, removable: removable) else {
            throw Rejection(description: "target \(target.disk) is not external physical USB or removable SD media (\(summary))")
        }
        return "diskutil confirms \(kind?.rawValue ?? "unknown") media (\(summary))"
    }

    /// Current registry evidence for the target's BSD name, only while it is the same whole media.
    private static func currentMedia(of target: USBTargetIdentity) -> USBDiscoveryRegistryProbe.Media? {
        guard let media = USBDiscoveryRegistryProbe.media(named: target.disk), media.identity == target.id else {
            return nil
        }
        return media
    }

    // MARK: - diskutil

    private static func diskutilInfo(for disk: String) -> [String: Any]? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/diskutil")
        process.arguments = ["info", "-plist", "/dev/\(disk)"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        do {
            try process.run()
        } catch {
            return nil
        }
        var data = Data()
        let reader = DispatchQueue(label: "macUSB.helper.target-eligibility.diskutil")
        let readDone = DispatchSemaphore(value: 0)
        reader.async {
            data = output.fileHandleForReading.readDataToEndOfFile()
            readDone.signal()
        }
        guard finished.wait(timeout: .now() + diskutilTimeout) == .success else {
            process.terminate()
            return nil
        }
        guard readDone.wait(timeout: .now() + 2) == .success else {
            return nil
        }
        guard process.terminationStatus == 0, !data.isEmpty,
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) else {
            return nil
        }
        return plist as? [String: Any]
    }
}
