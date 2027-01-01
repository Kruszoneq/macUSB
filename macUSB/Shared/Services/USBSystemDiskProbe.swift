import Darwin
import Foundation
import IOKit
import IOKit.storage

/// Identifies the whole disks that the running macOS depends on, so neither discovery nor the
/// privileged helper treats them as USB creation targets.
nonisolated enum USBSystemDiskProbe {
    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    private static let systemMountPoints = ["/", "/System/Volumes/Data"]

    /// Registry IDs of every whole IOMedia above the devices mounted at `/` and
    /// `/System/Volumes/Data`, including the physical store of the APFS container.
    static func wholeDiskIdentities() throws -> Set<UInt64> {
        var identities = Set<UInt64>()
        for mountPoint in systemMountPoints {
            do {
                identities.formUnion(try wholeDiskIdentities(mountedAt: mountPoint))
            } catch where mountPoint != "/" {
                continue
            }
        }
        guard !identities.isEmpty else {
            throw Failure(description: "the disk that holds the running system could not be identified")
        }
        return identities
    }

    /// Registry IDs of every whole IOMedia above the device that stores `mountPoint`, which may be
    /// any path inside a mounted file system. `visit` receives each registry entry on those paths.
    static func wholeDiskIdentities(
        mountedAt mountPoint: String,
        visit: (io_registry_entry_t) -> Void = { _ in }
    ) throws -> Set<UInt64> {
        var info = statfs()
        guard statfs(mountPoint, &info) == 0 else {
            throw Failure(description: "cannot read the device of \(mountPoint): \(String(cString: strerror(errno)))")
        }
        let source = withUnsafeBytes(of: &info.f_mntfromname) {
            String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
        }
        guard source.hasPrefix("/dev/"),
              let match = IOBSDNameMatching(kIOMainPortDefault, 0, String(source.dropFirst(5))) else {
            throw Failure(description: "device \(source) of \(mountPoint) is not a disk")
        }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, match)
        guard service != IO_OBJECT_NULL else {
            throw Failure(description: "device \(source) of \(mountPoint) is not in the registry")
        }
        defer { IOObjectRelease(service) }
        return wholeMediaAncestors(of: service, visit: visit)
    }

    /// Walks every parent path in the service plane and collects whole IOMedia identities.
    private static func wholeMediaAncestors(
        of entry: io_registry_entry_t,
        visit: (io_registry_entry_t) -> Void
    ) -> Set<UInt64> {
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
            visit(current)
            if IOObjectConformsTo(current, "IOMedia") != 0,
               IORegistryEntryCreateCFProperty(current, kIOMediaWholeKey as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? Bool == true {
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
}
