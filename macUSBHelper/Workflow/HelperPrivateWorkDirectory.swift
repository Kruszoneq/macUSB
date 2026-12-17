import Darwin
import Foundation

/// Private folder for installer copies that the standard macOS workflow verifies, modifies,
/// and runs. It lives in the helper's own temporary directory, which for the root daemon is a
/// `root:wheel` 0700 folder under `/private/var/folders`, so processes of the logged-in user
/// cannot replace a copy between its verification and its use.
enum HelperPrivateWorkDirectory {
    static let folderName = "macUSB_work"

    struct InvalidLocation: Error, CustomStringConvertible {
        let path: String
        let reason: String

        var description: String { "\(path): \(reason)" }
    }

    /// Folder that holds one subfolder per workflow attempt.
    static var baseURL: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(folderName, isDirectory: true)
    }

    /// Validates the location, removes everything left by earlier attempts, and creates an
    /// empty folder for this attempt. Returns the folder and the names of removed entries.
    /// The helper runs one workflow at a time, so no other attempt can be using the base folder.
    static func prepare(attempt: UUID) throws -> (url: URL, removedEntries: [String]) {
        let fileManager = FileManager.default
        try validate(fileManager.temporaryDirectory, rejectsGroupAndOtherAccess: false)

        let base = baseURL
        if !entryExists(at: base) {
            try createDirectory(at: base)
        }
        try validate(base, rejectsGroupAndOtherAccess: true)

        let removedEntries = try fileManager.contentsOfDirectory(atPath: base.path).sorted()
        for name in removedEntries {
            try fileManager.removeItem(at: base.appendingPathComponent(name))
        }

        let url = folderURL(for: attempt)
        try createDirectory(at: url)
        try validate(url, rejectsGroupAndOtherAccess: true)
        return (url, removedEntries)
    }

    /// Removes the folder of one attempt. Does nothing when it does not exist.
    static func remove(attempt: UUID) throws {
        let url = folderURL(for: attempt)
        guard entryExists(at: url) else { return }
        try FileManager.default.removeItem(at: url)
    }

    static func folderURL(for attempt: UUID) -> URL {
        baseURL.appendingPathComponent(attempt.uuidString, isDirectory: true)
    }

    // MARK: - File system checks

    /// True when any entry, including a symbolic link, exists at the path.
    private static func entryExists(at url: URL) -> Bool {
        var status = stat()
        return lstat(url.path, &status) == 0
    }

    private static func createDirectory(at url: URL) throws {
        guard mkdir(url.path, 0o700) == 0 else {
            throw InvalidLocation(path: url.path, reason: "mkdir failed: \(String(cString: strerror(errno)))")
        }
        // mkdir applies the umask; set the mode explicitly.
        guard chmod(url.path, 0o700) == 0 else {
            throw InvalidLocation(path: url.path, reason: "chmod failed: \(String(cString: strerror(errno)))")
        }
    }

    /// The entry must be a real directory (not a symbolic link) owned by the helper's user and
    /// not writable by anyone else. Folders created by the helper must also be closed to
    /// group and other access.
    private static func validate(_ url: URL, rejectsGroupAndOtherAccess: Bool) throws {
        var status = stat()
        guard lstat(url.path, &status) == 0 else {
            throw InvalidLocation(path: url.path, reason: "lstat failed: \(String(cString: strerror(errno)))")
        }
        guard (status.st_mode & S_IFMT) == S_IFDIR else {
            throw InvalidLocation(path: url.path, reason: "not a directory (or a symbolic link)")
        }
        guard status.st_uid == geteuid() else {
            throw InvalidLocation(path: url.path, reason: "owned by uid \(status.st_uid), expected \(geteuid())")
        }
        let forbiddenBits: mode_t = rejectsGroupAndOtherAccess ? 0o077 : 0o022
        guard (status.st_mode & forbiddenBits) == 0 else {
            throw InvalidLocation(path: url.path, reason: "mode \(String(status.st_mode & 0o7777, radix: 8)) allows access by others")
        }
    }
}
