import Darwin
import Foundation

/// Private copies of downloaded installer files for helper assembly.
///
/// The downloader keeps its files in the user's temporary directory, which any process of the
/// logged-in user can change. Before the helper installs or mounts such a file as root, it
/// copies the file into its own `root:wheel` 0700 folder (see `HelperPrivateWorkDirectory`) and
/// works only with that copy. On APFS the copy is a clone: it is created instantly, shares the
/// data blocks of the original and does not use extra space, but later writes to the original,
/// through its path, an open descriptor or a hard link, do not reach the clone.
enum DownloaderAssemblyPrivateStaging {
    static let folderName = "macUSB_downloader_work"

    enum CopyMode: String {
        case clone
        case copy
    }

    struct StagedFile {
        let url: URL
        let mode: CopyMode
        let sizeBytes: Int64
        let inode: UInt64
        /// Why a clone was not possible, when `mode` is `.copy`.
        let cloneFailureReason: String?
    }

    struct Failure: Error, CustomStringConvertible {
        let description: String
        /// True when the source itself is unacceptable (a link, not a regular file, or changed
        /// while being copied). False for ordinary I/O problems such as missing free space.
        var concernsSource = false
    }

    /// Detaches disk images still mounted inside the base folder by an interrupted earlier
    /// assembly, so that preparing the folder can remove what that assembly left behind.
    /// Returns the detached mount points.
    static func detachLeftoverMounts() -> [String] {
        let base = HelperPrivateWorkDirectory.baseURL(folderName: folderName)
        var baseStatus = stat()
        guard lstat(base.path, &baseStatus) == 0,
              (baseStatus.st_mode & S_IFMT) == S_IFDIR,
              baseStatus.st_uid == geteuid(),
              let attempts = try? FileManager.default.contentsOfDirectory(atPath: base.path)
        else { return [] }

        var detached: [String] = []
        for attempt in attempts {
            let attemptURL = base.appendingPathComponent(attempt, isDirectory: true)
            var attemptStatus = stat()
            guard lstat(attemptURL.path, &attemptStatus) == 0,
                  (attemptStatus.st_mode & S_IFMT) == S_IFDIR,
                  let entries = try? FileManager.default.contentsOfDirectory(atPath: attemptURL.path)
            else { continue }
            for entry in entries {
                let entryURL = attemptURL.appendingPathComponent(entry, isDirectory: true)
                var entryStatus = stat()
                guard lstat(entryURL.path, &entryStatus) == 0,
                      (entryStatus.st_mode & S_IFMT) == S_IFDIR,
                      entryStatus.st_dev != attemptStatus.st_dev
                else { continue }
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
                process.arguments = ["detach", entryURL.path, "-force"]
                process.standardOutput = FileHandle.nullDevice
                process.standardError = FileHandle.nullDevice
                if (try? process.run()) != nil {
                    process.waitUntilExit()
                    if process.terminationStatus == 0 {
                        detached.append(entryURL.path)
                    }
                }
            }
        }
        return detached
    }

    /// Creates the helper's own copy of `sourceURL` in `directory`, under the same file name.
    /// The source must be a regular file; a symbolic link is refused. The data comes from the
    /// descriptor opened here, so the copy holds exactly what the file contained at that moment.
    static func stage(_ sourceURL: URL, into directory: URL) throws -> StagedFile {
        let sourceDescriptor = open(sourceURL.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard sourceDescriptor >= 0 else {
            let openError = errno
            throw Failure(
                description: "cannot open \(sourceURL.path) without following links: \(String(cString: strerror(openError)))",
                concernsSource: openError == ELOOP
            )
        }
        defer { close(sourceDescriptor) }

        var sourceStatus = stat()
        guard fstat(sourceDescriptor, &sourceStatus) == 0 else {
            throw Failure(description: "cannot read file status of \(sourceURL.path): \(errnoDescription())")
        }
        guard (sourceStatus.st_mode & S_IFMT) == S_IFREG else {
            throw Failure(description: "\(sourceURL.path) is not a regular file", concernsSource: true)
        }

        let directoryDescriptor = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard directoryDescriptor >= 0 else {
            throw Failure(description: "cannot open private work directory \(directory.path): \(errnoDescription())")
        }
        defer { close(directoryDescriptor) }

        let name = sourceURL.lastPathComponent
        var mode = CopyMode.clone
        var cloneFailureReason: String?

        if fclonefileat(sourceDescriptor, directoryDescriptor, name, 0) != 0 {
            let cloneError = errno
            guard cloneError == ENOTSUP || cloneError == EXDEV else {
                throw Failure(description: "cannot clone \(sourceURL.path): \(String(cString: strerror(cloneError)))")
            }
            cloneFailureReason = String(cString: strerror(cloneError))
            mode = .copy
            try copyData(from: sourceDescriptor, into: directoryDescriptor, name: name, sourcePath: sourceURL.path)
        }

        let stagedDescriptor = openat(directoryDescriptor, name, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard stagedDescriptor >= 0 else {
            throw Failure(description: "cannot open the private copy of \(name): \(errnoDescription())")
        }
        defer { close(stagedDescriptor) }

        // A clone keeps the owner and mode of the source; the private copy belongs to the
        // helper's user (root) only.
        guard fchown(stagedDescriptor, geteuid(), getegid()) == 0, fchmod(stagedDescriptor, 0o600) == 0 else {
            throw Failure(description: "cannot restrict access to the private copy of \(name): \(errnoDescription())")
        }

        var stagedStatus = stat()
        guard fstat(stagedDescriptor, &stagedStatus) == 0,
              (stagedStatus.st_mode & S_IFMT) == S_IFREG,
              stagedStatus.st_nlink == 1,
              stagedStatus.st_size == sourceStatus.st_size
        else {
            throw Failure(description: "the private copy of \(name) does not match the source file", concernsSource: true)
        }

        return StagedFile(
            url: directory.appendingPathComponent(name),
            mode: mode,
            sizeBytes: Int64(stagedStatus.st_size),
            inode: UInt64(stagedStatus.st_ino),
            cloneFailureReason: cloneFailureReason
        )
    }

    /// Full data copy for a volume that cannot clone. The new file is created exclusively and
    /// is closed to other users from the start.
    private static func copyData(from sourceDescriptor: Int32, into directoryDescriptor: Int32, name: String, sourcePath: String) throws {
        let targetDescriptor = openat(directoryDescriptor, name, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard targetDescriptor >= 0 else {
            throw Failure(description: "cannot create the private copy of \(name): \(errnoDescription())")
        }
        var copied = false
        defer {
            close(targetDescriptor)
            if !copied {
                unlinkat(directoryDescriptor, name, 0)
            }
        }
        guard lseek(sourceDescriptor, 0, SEEK_SET) == 0 else {
            throw Failure(description: "cannot read \(sourcePath) from the start: \(errnoDescription())")
        }
        guard fcopyfile(sourceDescriptor, targetDescriptor, nil, copyfile_flags_t(COPYFILE_DATA)) == 0 else {
            throw Failure(description: "cannot copy \(sourcePath): \(errnoDescription())")
        }
        copied = true
    }

    private static func errnoDescription() -> String {
        String(cString: strerror(errno))
    }
}

extension DownloaderAssemblyExecutor {
    /// Prepares an empty private folder for this assembly and returns it.
    func preparePrivateStaging() throws -> URL {
        let detachedMounts = DownloaderAssemblyPrivateStaging.detachLeftoverMounts()
        for mount in detachedMounts {
            emitSecurityLog("Private work directory: detached image left by an earlier assembly at \(DiagnosticPath.name(mount)).")
        }

        let attempt = UUID()
        let prepared: (url: URL, removedEntries: [String])
        do {
            prepared = try HelperPrivateWorkDirectory.prepare(
                attempt: attempt,
                folderName: DownloaderAssemblyPrivateStaging.folderName
            )
        } catch {
            emitSecurityLog("Private work directory could not be prepared: \(error)", isError: true)
            throw NSError(
                domain: "macUSBHelper",
                code: 500,
                userInfo: [NSLocalizedDescriptionKey: "The helper's private work directory could not be prepared: \(error)"]
            )
        }
        stateQueue.sync { privateStagingAttempt = attempt }
        if !prepared.removedEntries.isEmpty {
            emitSecurityLog("Private work directory: removed entries left by earlier assemblies: \(prepared.removedEntries.joined(separator: ", ")).")
        }
        emitSecurityLog("Private work directory ready: \(DiagnosticPath.name(prepared.url)) (owner-only, not accessible to other users).")
        return prepared.url
    }

    /// Copies a downloaded file into the private folder and returns the copy the helper uses.
    func stagePrivateCopy(of sourceURL: URL, into directory: URL) throws -> URL {
        let staged: DownloaderAssemblyPrivateStaging.StagedFile
        do {
            staged = try DownloaderAssemblyPrivateStaging.stage(sourceURL, into: directory)
        } catch let failure as DownloaderAssemblyPrivateStaging.Failure {
            emitSecurityLog("Private copy failed: \(failure)", isError: true)
            if failure.concernsSource {
                throw DownloaderAssemblySecurityRejection(reason: "the downloaded file was refused (\(failure))")
            }
            throw NSError(
                domain: "macUSBHelper",
                code: 500,
                userInfo: [NSLocalizedDescriptionKey: "The downloaded file could not be copied into the helper's private work directory: \(failure)"]
            )
        }
        switch staged.mode {
        case .clone:
            emitSecurityLog("Package clone created: \(DiagnosticPath.name(sourceURL)) -> \(DiagnosticPath.name(staged.url)) (mode clone, inode \(staged.inode), \(staged.sizeBytes) bytes).")
        case .copy:
            emitSecurityLog("Package clone not supported (\(staged.cloneFailureReason ?? "unknown reason")); data copied instead.")
            emitSecurityLog("Package copy created: \(DiagnosticPath.name(sourceURL)) -> \(DiagnosticPath.name(staged.url)) (mode copy, inode \(staged.inode), \(staged.sizeBytes) bytes).")
        }
        return staged.url
    }

    /// Removes this assembly's private folder. A failure is logged; the next assembly removes
    /// what is left when it prepares the folder.
    func removePrivateStagingIfNeeded() {
        guard let attempt = stateQueue.sync(execute: { privateStagingAttempt }) else { return }
        let url = HelperPrivateWorkDirectory.folderURL(for: attempt, folderName: DownloaderAssemblyPrivateStaging.folderName)
        do {
            try HelperPrivateWorkDirectory.remove(attempt: attempt, folderName: DownloaderAssemblyPrivateStaging.folderName)
            stateQueue.sync { privateStagingAttempt = nil }
            emitSecurityLog("Private work directory removed: \(DiagnosticPath.name(url)).")
        } catch {
            emitSecurityLog("Private work directory could not be removed: \(DiagnosticPath.name(url)): \(error.localizedDescription)", isError: true)
        }
    }

    /// English diagnostic line forwarded to the app log (shown there with the downloader
    /// workflow label and the `[HELPER]` tag). It repeats the last status text so the status
    /// shown in the app does not change. Errors are also written to the system log.
    func emitSecurityLog(_ message: String, isError: Bool = false) {
        if isError {
            HelperDiagnosticLogging.error(message, stage: .downloader)
        }
        let status = stateQueue.sync { lastStatusText }
        emit(percent: nil, status: status, logLine: message)
    }
}

/// Raised when the helper refuses to work with a downloaded file or request.
struct DownloaderAssemblySecurityRejection: LocalizedError {
    let reason: String

    var errorDescription: String? {
        "Security check failed: \(reason)."
    }
}
