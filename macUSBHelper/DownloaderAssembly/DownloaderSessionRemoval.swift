import Darwin
import Foundation

/// Root removal of a download session folder that cannot be redirected.
///
/// The session lies in the user's temporary directory, so the user can rename or replace its
/// parent folders at any time, including between the path check and the removal. The helper
/// therefore opens every component of the checked canonical path with `O_NOFOLLOW` and removes
/// the folder tree only through descriptors: a parent replaced by a symbolic link, a session
/// folder of another owner, or a mount point inside the session stops the removal instead of
/// reaching another location.
enum DownloaderSessionRemoval {
    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    /// Removes the session folder at `canonicalPath`, the canonical path returned by
    /// `DownloaderSessionPathPolicy.validateSessionRoot`. A folder that no longer exists counts
    /// as removed.
    static func removeSession(canonicalPath: String, ownerUID: uid_t) throws {
        let components = canonicalPath.split(separator: "/").map(String.init)
        guard canonicalPath.hasPrefix("/"), let sessionName = components.last, components.count > 1 else {
            throw Failure(description: "\(canonicalPath) is not an absolute session path")
        }

        var parentDescriptor = open("/", O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard parentDescriptor >= 0 else {
            throw Failure(description: "cannot open /: \(errnoDescription())")
        }
        defer { close(parentDescriptor) }

        for component in components.dropLast() {
            let next = openat(parentDescriptor, component, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard next >= 0 else {
                let openError = errno
                if openError == ENOENT { return }
                throw Failure(description: "cannot open \(component) of \(canonicalPath) without following links: \(String(cString: strerror(openError)))")
            }
            close(parentDescriptor)
            parentDescriptor = next
        }

        let sessionDescriptor = openat(parentDescriptor, sessionName, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard sessionDescriptor >= 0 else {
            let openError = errno
            if openError == ENOENT { return }
            throw Failure(description: "cannot open \(canonicalPath) without following links: \(String(cString: strerror(openError)))")
        }
        do {
            defer { close(sessionDescriptor) }
            var sessionStatus = stat()
            guard fstat(sessionDescriptor, &sessionStatus) == 0 else {
                throw Failure(description: "cannot read file status of \(canonicalPath): \(errnoDescription())")
            }
            guard sessionStatus.st_uid == ownerUID else {
                throw Failure(description: "\(canonicalPath) is owned by uid \(sessionStatus.st_uid), expected \(ownerUID)")
            }
            try removeContents(of: sessionDescriptor, device: sessionStatus.st_dev, path: canonicalPath)
        }

        guard unlinkat(parentDescriptor, sessionName, AT_REMOVEDIR) == 0 || errno == ENOENT else {
            throw Failure(description: "cannot remove \(canonicalPath): \(errnoDescription())")
        }
    }

    /// Removes everything inside the open directory. Symbolic links are removed as links;
    /// subfolders are opened with `O_NOFOLLOW` and must be the entry just examined.
    private static func removeContents(of directoryDescriptor: Int32, device: dev_t, path: String) throws {
        for name in try entryNames(of: directoryDescriptor, path: path) {
            let entryPath = "\(path)/\(name)"
            var entryStatus = stat()
            guard fstatat(directoryDescriptor, name, &entryStatus, AT_SYMLINK_NOFOLLOW) == 0 else {
                if errno == ENOENT { continue }
                throw Failure(description: "cannot read file status of \(entryPath): \(errnoDescription())")
            }

            guard (entryStatus.st_mode & S_IFMT) == S_IFDIR else {
                guard unlinkat(directoryDescriptor, name, 0) == 0 || errno == ENOENT else {
                    throw Failure(description: "cannot remove \(entryPath): \(errnoDescription())")
                }
                continue
            }

            guard entryStatus.st_dev == device else {
                throw Failure(description: "\(entryPath) is a mount point; the session folder was not removed")
            }
            let childDescriptor = openat(directoryDescriptor, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard childDescriptor >= 0 else {
                throw Failure(description: "cannot open \(entryPath) without following links: \(errnoDescription())")
            }
            do {
                defer { close(childDescriptor) }
                var childStatus = stat()
                guard fstat(childDescriptor, &childStatus) == 0,
                      childStatus.st_dev == entryStatus.st_dev,
                      childStatus.st_ino == entryStatus.st_ino
                else {
                    throw Failure(description: "\(entryPath) changed while the session folder was being removed")
                }
                try removeContents(of: childDescriptor, device: device, path: entryPath)
            }
            guard unlinkat(directoryDescriptor, name, AT_REMOVEDIR) == 0 || errno == ENOENT else {
                throw Failure(description: "cannot remove \(entryPath): \(errnoDescription())")
            }
        }
    }

    private static func entryNames(of directoryDescriptor: Int32, path: String) throws -> [String] {
        let listingDescriptor = dup(directoryDescriptor)
        guard listingDescriptor >= 0 else {
            throw Failure(description: "cannot list \(path): \(errnoDescription())")
        }
        guard let directory = fdopendir(listingDescriptor) else {
            let listError = errno
            close(listingDescriptor)
            throw Failure(description: "cannot list \(path): \(String(cString: strerror(listError)))")
        }
        defer { closedir(directory) }
        rewinddir(directory)

        var names: [String] = []
        while let entry = readdir(directory) {
            let name = withUnsafePointer(to: entry.pointee.d_name) { pointer in
                pointer.withMemoryRebound(to: CChar.self, capacity: MemoryLayout.size(ofValue: entry.pointee.d_name)) {
                    String(cString: $0)
                }
            }
            if name != "." && name != ".." {
                names.append(name)
            }
        }
        return names
    }

    private static func errnoDescription() -> String {
        String(cString: strerror(errno))
    }
}
