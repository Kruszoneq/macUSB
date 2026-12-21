import Foundation
import IOKit
import IOKit.storage

/// Identifies the whole disks that store a selected source file, so analysis can keep that
/// disk out of the target list and the helper can refuse it. Shared with the helper. A source inside a mounted disk image also resolves to the
/// disk that stores the image file, through the backing path that the image's registry
/// entries publish. The probe uses `statfs` and the I/O Registry only; it starts no subprocess.
nonisolated enum USBSourceMediaProbe {
    struct Media: Equatable {
        /// Registry IDs of whole IOMedia on every storage path of the source.
        var identities: Set<UInt64> = []
        /// BSD names of the same whole IOMedia, for targets whose identity is unavailable.
        var wholeDisks: Set<String> = []
        /// Paths whose storing device could not be read.
        var unresolvedPaths: [String] = []

        static let none = Media()
    }

    /// Bounds the chain of nested disk images followed from one source.
    private static let maximumResolvedPaths = 8

    static func media(storing url: URL) -> Media {
        var media = Media()
        var pending = [url.standardizedFileURL.path]
        var resolved = Set<String>()
        while resolved.count < maximumResolvedPaths, let path = pending.popLast() {
            guard resolved.insert(path).inserted else { continue }
            var imagePaths: [String] = []
            do {
                let identities = try USBSystemDiskProbe.wholeDiskIdentities(mountedAt: path) { entry in
                    if IOObjectConformsTo(entry, "IOMedia") != 0,
                       property(entry, kIOMediaWholeKey) as? Bool == true,
                       let bsd = property(entry, kIOBSDNameKey) as? String {
                        media.wholeDisks.insert(bsd)
                    }
                    if let imagePath = diskImagePath(of: entry) {
                        imagePaths.append(imagePath)
                    }
                }
                media.identities.formUnion(identities)
                pending.append(contentsOf: imagePaths)
            } catch {
                media.unresolvedPaths.append(path)
            }
        }
        return media
    }

    /// Backing file of a disk image device. The DiskImages drivers publish it as
    /// `DiskImageURL`, `image-path`, or the virtual interface location path.
    private static func diskImagePath(of entry: io_registry_entry_t) -> String? {
        if let value = property(entry, "DiskImageURL") as? String,
           let url = URL(string: value), url.isFileURL {
            return url.standardizedFileURL.path
        }
        let location = (property(entry, "Protocol Characteristics") as? [String: Any])?["Virtual Interface Location Path"]
        for value in [property(entry, "image-path"), location] {
            let path = (value as? String) ?? (value as? Data).flatMap {
                String(data: $0.prefix { $0 != 0 }, encoding: .utf8)
            }
            if let path, path.hasPrefix("/") {
                return URL(fileURLWithPath: path).standardizedFileURL.path
            }
        }
        return nil
    }

    private static func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
}
