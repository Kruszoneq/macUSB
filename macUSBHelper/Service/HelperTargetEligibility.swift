import Darwin
import Foundation
import IOKit
import IOKit.storage

/// Helper-side floor for the whole disk named in a USB workflow request.
///
/// The app chooses the target; the helper does not trust that choice blindly. Before admission it
/// confirms, from current system data bound to the request's registry identity, that the disk is
/// external physical USB media or a removable SD card, and that it does not hold the running
/// system. The rules mirror the app's discovery qualification (`USBTargetDiscoveryService` and
/// `USBDiscoveryRegistryProbe`): a disk is accepted when either the I/O Registry or `diskutil info`
/// confirms it, so every disk the app can offer is still accepted. The app-level
/// `AllowExternalDrives` preference stays an app policy and is not repeated here.
enum HelperTargetEligibility {
    struct Rejection: Error, CustomStringConvertible {
        let description: String
    }

    private enum MediaKind: String {
        case usb
        case sdCard
    }

    private struct RegistryEvidence {
        let kind: MediaKind?
        let removable: Bool?
        let summary: String
    }

    private static let diskutilTimeout: TimeInterval = 10
    private static let systemMountPoints = ["/", "/System/Volumes/Data"]

    /// Returns a short English description of the accepted evidence, or throws `Rejection`.
    static func validate(_ target: USBTargetIdentity) throws -> String {
        guard target.disk.range(of: #"^disk[0-9]+\z"#, options: .regularExpression) != nil else {
            throw Rejection(description: "target \(target.disk) is not a whole-disk BSD name")
        }
        guard let media = registryMedia(for: target) else {
            throw Rejection(description: "target \(target.disk) does not match registry entry \(target.id) as whole media")
        }
        defer { IOObjectRelease(media) }

        let systemDisks = try systemWholeDiskIdentities()
        guard !systemDisks.contains(target.id) else {
            throw Rejection(description: "target \(target.disk) holds the running system")
        }

        let registry = registryEvidence(for: media)
        if registry.kind == .usb {
            return "registry confirms external USB media (\(registry.summary))"
        }
        if registry.kind == .sdCard {
            guard registry.removable == true else {
                throw Rejection(description: "SD media \(target.disk) is not confirmed removable (\(registry.summary))")
            }
            return "registry confirms removable SD media (\(registry.summary))"
        }

        // Same confirmation the app accepts from diskutil when the registry location is missing.
        guard let info = diskutilInfo(for: target.disk) else {
            throw Rejection(description: "target \(target.disk) is not confirmed external: registry (\(registry.summary)), diskutil info unavailable")
        }
        let bus = (info["BusProtocol"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let internalMedia = (info["Internal"] as? Bool) ?? (info["OSInternalMedia"] as? Bool)
        let physical = (info["VirtualOrPhysical"] as? String)?.lowercased() == "physical"
        let removable = (info["RemovableMedia"] as? Bool) ?? (info["Removable"] as? Bool) ?? registry.removable
        let matchesDevice = info["DeviceIdentifier"] as? String == target.disk && info["WholeDisk"] as? Bool == true
        let infoSummary = "bus=\(bus ?? "unknown"), internal=\(internalMedia.map(String.init) ?? "unknown"), physical=\(physical), removable=\(removable.map(String.init) ?? "unknown")"

        // Re-read the registry identity after diskutil so the info cannot describe a replaced disk.
        let stillSameMedia = registryMedia(for: target).map { IOObjectRelease($0); return true } ?? false
        guard matchesDevice, stillSameMedia else {
            throw Rejection(description: "diskutil info for \(target.disk) does not describe the requested whole disk (\(infoSummary))")
        }
        guard physical else {
            throw Rejection(description: "target \(target.disk) is not physical media (\(infoSummary))")
        }
        if bus == "USB", internalMedia == false {
            return "diskutil confirms external USB media (\(infoSummary); registry \(registry.summary))"
        }
        if bus == "SECURE DIGITAL", removable == true {
            return "diskutil confirms removable SD media (\(infoSummary); registry \(registry.summary))"
        }
        throw Rejection(description: "target \(target.disk) is not external USB or removable SD media (\(infoSummary); registry \(registry.summary))")
    }

    // MARK: - Registry

    /// The whole-disk IOMedia with the request's registry entry ID and BSD name.
    private static func registryMedia(for target: USBTargetIdentity) -> io_registry_entry_t? {
        guard let match = IORegistryEntryIDMatching(target.id) else { return nil }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, match)
        guard service != IO_OBJECT_NULL else { return nil }
        guard IOObjectConformsTo(service, "IOMedia") != 0,
              property(service, kIOMediaWholeKey) as? Bool == true,
              property(service, kIOBSDNameKey) as? String == target.disk else {
            IOObjectRelease(service)
            return nil
        }
        return service
    }

    /// Classification from the nearest block storage device above the media, as in the app's
    /// registry probe: a virtual child is never classified by its backing disk.
    private static func registryEvidence(for media: io_registry_entry_t) -> RegistryEvidence {
        let removable = property(media, kIOMediaRemovableKey) as? Bool
        var transport: [String: Any] = [:]
        var storageIcon: [String: Any] = [:]
        var device: [String: Any] = [:]
        var foundStorage = false

        var current = media
        IOObjectRetain(current)
        while true {
            var parent: io_registry_entry_t = IO_OBJECT_NULL
            guard IORegistryEntryGetParentEntry(current, kIOServicePlane, &parent) == KERN_SUCCESS,
                  parent != IO_OBJECT_NULL else { break }
            IOObjectRelease(current)
            current = parent
            if IOObjectConformsTo(current, "IOBlockStorageDevice") != 0 {
                transport = property(current, "Protocol Characteristics") as? [String: Any] ?? [:]
                storageIcon = property(current, "IOMediaIcon") as? [String: Any] ?? [:]
                device = property(current, kIOPropertyDeviceCharacteristicsKey) as? [String: Any] ?? [:]
                foundStorage = true
                break
            }
        }
        IOObjectRelease(current)

        let bus = (transport["Physical Interconnect"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let location = transport["Physical Interconnect Location"] as? String
        let mediaIcon = property(media, "IOMediaIcon") as? [String: Any]
        let isSDIcon = mediaIcon?["IOBundleResourceFile"] as? String == "SD.icns"
            || storageIcon["IOBundleResourceFile"] as? String == "SD.icns"
        let vendor = (device[kIOPropertyVendorNameKey] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let product = (device[kIOPropertyProductNameKey] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let isAppleSDReader = vendor == "APPLE" && product == "SD CARD READER"

        let kind: MediaKind?
        switch bus?.uppercased() {
        case "SECURE DIGITAL": kind = .sdCard
        case "USB" where isSDIcon || isAppleSDReader: kind = .sdCard
        case "USB" where location == "External": kind = .usb
        default: kind = nil
        }
        let summary = "storage=\(foundStorage), transport=\(bus ?? "unknown"), location=\(location ?? "unknown"), sdIcon=\(isSDIcon), appleSDReader=\(isAppleSDReader), removable=\(removable.map(String.init) ?? "unknown")"
        return RegistryEvidence(kind: kind, removable: removable, summary: summary)
    }

    /// Registry IDs of every whole IOMedia that the system volumes depend on, including the
    /// physical store of an APFS container.
    private static func systemWholeDiskIdentities() throws -> Set<UInt64> {
        var identities = Set<UInt64>()
        for mountPoint in systemMountPoints {
            var info = statfs()
            guard statfs(mountPoint, &info) == 0 else {
                if mountPoint == "/" {
                    throw Rejection(description: "cannot read the system volume device: \(String(cString: strerror(errno)))")
                }
                continue
            }
            let source = withUnsafeBytes(of: &info.f_mntfromname) {
                String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
            }
            guard source.hasPrefix("/dev/"),
                  let match = IOBSDNameMatching(kIOMainPortDefault, 0, String(source.dropFirst(5))) else {
                if mountPoint == "/" {
                    throw Rejection(description: "system volume device \(source) is not a disk")
                }
                continue
            }
            let service = IOServiceGetMatchingService(kIOMainPortDefault, match)
            guard service != IO_OBJECT_NULL else {
                if mountPoint == "/" {
                    throw Rejection(description: "system volume device \(source) is not in the registry")
                }
                continue
            }
            identities.formUnion(wholeMediaAncestors(of: service))
            IOObjectRelease(service)
        }
        guard !identities.isEmpty else {
            throw Rejection(description: "the disk that holds the running system could not be identified")
        }
        return identities
    }

    /// Walks every parent path in the service plane and collects whole IOMedia identities.
    private static func wholeMediaAncestors(of entry: io_registry_entry_t) -> Set<UInt64> {
        var identities = Set<UInt64>()
        var pending: [io_registry_entry_t] = []
        var visited = Set<UInt64>()
        IOObjectRetain(entry)
        pending.append(entry)
        while let current = pending.popLast() {
            defer { IOObjectRelease(current) }
            var id: UInt64 = 0
            guard IORegistryEntryGetRegistryEntryID(current, &id) == KERN_SUCCESS,
                  visited.insert(id).inserted else { continue }
            if IOObjectConformsTo(current, "IOMedia") != 0, property(current, kIOMediaWholeKey) as? Bool == true {
                identities.insert(id)
            }
            var iterator: io_iterator_t = IO_OBJECT_NULL
            guard IORegistryEntryGetParentIterator(current, kIOServicePlane, &iterator) == KERN_SUCCESS else { continue }
            while case let parent = IOIteratorNext(iterator), parent != IO_OBJECT_NULL {
                pending.append(parent)
            }
            IOObjectRelease(iterator)
        }
        return identities
    }

    private static func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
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
