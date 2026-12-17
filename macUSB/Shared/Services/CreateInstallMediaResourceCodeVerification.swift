import Foundation

// Shared by the macUSB app and the macUSBHelper daemon. Keep this file free of
// UI code and of types that exist in only one of the two targets.

enum CreateInstallMediaResourceCodeOutcome: Equatable {
    /// Every Mach-O file found in `Contents/Resources` satisfied an accepted Apple requirement.
    case recognized(count: Int)
    /// The check could not be tied to an installer application (the file is not its `createinstallmedia`).
    case notApplicable
    /// At least one Mach-O file was rejected, or the folder could not be inspected safely.
    case notRecognized(reasons: [String])

    var isRecognized: Bool {
        if case .notRecognized = self { return false }
        return true
    }

    var diagnosticLabel: String {
        switch self {
        case .recognized(let count):
            return "recognized (\(count) Mach-O files)"
        case .notApplicable:
            return "not applicable"
        case .notRecognized(let reasons):
            return "not recognized (\(reasons.joined(separator: "; ")))"
        }
    }
}

/// Checks the executable code in an installer's `Contents/Resources`. From Big Sur on,
/// `createinstallmedia` is a launcher that loads `createinstallmedia.dylib` from the same
/// folder, and the installer application's own seal does not cover `Resources`, so each
/// Mach-O file there must carry its own Apple signature. Files are recognized by their
/// Mach-O header, not by name or extension. Folders are walked without following symbolic
/// links; a link to a file is checked at its target, and a link to a folder is rejected
/// because its contents would escape the walk.
enum CreateInstallMediaResourceCodeVerifier {
    private static let resourcesRelativePath = "Contents/Resources"
    private static let checkLabel = "Resources code check"

    static func check(applicationAt appURL: URL?, diagnostics: inout [String]) -> CreateInstallMediaResourceCodeOutcome {
        guard let appURL else { return .notApplicable }
        let resourcesURL = appURL.appendingPathComponent(resourcesRelativePath)

        var status = stat()
        guard lstat(resourcesURL.path, &status) == 0 else {
            let reason = "\(resourcesRelativePath) could not be inspected: \(String(cString: strerror(errno)))"
            diagnostics.append("\(checkLabel): \(reason).")
            return .notRecognized(reasons: [reason])
        }
        guard (status.st_mode & S_IFMT) == S_IFDIR else {
            let reason = "\(resourcesRelativePath) is not a real folder"
            diagnostics.append("\(checkLabel): \(reason).")
            return .notRecognized(reasons: [reason])
        }

        let scan: Scan
        do {
            scan = try machOFiles(in: resourcesURL, appURL: appURL)
        } catch {
            let reason = "\(resourcesRelativePath) could not be listed: \(error.localizedDescription)"
            diagnostics.append("\(checkLabel): \(reason).")
            return .notRecognized(reasons: [reason])
        }

        var rejected = scan.problems
        for problem in scan.problems {
            diagnostics.append("\(checkLabel): \(problem).")
        }
        for item in scan.files {
            if let reason = CreateInstallMediaFrameworkVerifier.rejectionWithRetry(
                of: item.codeURL,
                relativePath: item.relativePath,
                checkLabel: checkLabel,
                diagnostics: &diagnostics
            ) {
                rejected.append("\(item.relativePath): \(reason)")
            }
        }

        guard rejected.isEmpty else {
            diagnostics.append("\(checkLabel): \(rejected.count) problem(s) among \(scan.files.count) Mach-O files.")
            return .notRecognized(reasons: rejected)
        }
        return .recognized(count: scan.files.count)
    }

    private struct Item {
        let relativePath: String
        /// The file to validate: the item itself, or the target of a link to a file.
        let codeURL: URL
    }

    private struct Scan {
        var files: [Item] = []
        var problems: [String] = []
    }

    private static func machOFiles(in rootURL: URL, appURL: URL) throws -> Scan {
        let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey]
        var enumerationError: Error?
        guard let enumerator = FileManager.default.enumerator(
            at: rootURL,
            includingPropertiesForKeys: keys,
            options: [],
            errorHandler: { _, error in
                enumerationError = error
                return false
            }
        ) else {
            throw CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: rootURL.path])
        }

        var scan = Scan()
        for case let url as URL in enumerator {
            let values = try url.resourceValues(forKeys: Set(keys))
            let relative = relativePath(of: url, in: appURL)

            let candidate: URL
            if values.isSymbolicLink == true {
                var target = stat()
                guard stat(url.path, &target) == 0 else { continue } // Dangling: nothing to load.
                switch target.st_mode & S_IFMT {
                case S_IFREG:
                    guard let resolved = realpath(url.path, nil) else { continue }
                    candidate = URL(fileURLWithPath: String(cString: resolved))
                    free(resolved)
                case S_IFDIR:
                    scan.problems.append("\(relative) is a link to a folder that is not inspected")
                    continue
                default:
                    continue
                }
            } else if values.isRegularFile == true {
                candidate = url
            } else {
                continue
            }

            switch machOHeader(at: candidate) {
            case .machO:
                scan.files.append(Item(relativePath: relative, codeURL: candidate))
            case .other:
                continue
            case .unreadable(let reason):
                scan.problems.append("\(relative) could not be read: \(reason)")
            }
        }
        if let enumerationError { throw enumerationError }
        scan.files.sort { $0.relativePath < $1.relativePath }
        return scan
    }

    private enum Header {
        case machO
        case other
        case unreadable(String)
    }

    private static let thinMagics: Set<UInt32> = [0xfeedface, 0xfeedfacf, 0xcefaedfe, 0xcffaedfe]
    private static let fatMagics: Set<UInt32> = [0xcafebabe, 0xcafebabf]

    /// Reads the first eight bytes of a regular file. A universal header is told apart from a
    /// Java class file (same magic) by its architecture count, which Java's version field exceeds.
    private static func machOHeader(at url: URL) -> Header {
        let descriptor = open(url.path, O_RDONLY | O_NONBLOCK | O_CLOEXEC | O_NOFOLLOW)
        guard descriptor >= 0 else { return .unreadable(String(cString: strerror(errno))) }
        defer { close(descriptor) }

        var status = stat()
        guard fstat(descriptor, &status) == 0 else { return .unreadable(String(cString: strerror(errno))) }
        guard (status.st_mode & S_IFMT) == S_IFREG else { return .other }

        var bytes = [UInt8](repeating: 0, count: 8)
        let count = read(descriptor, &bytes, bytes.count)
        guard count >= 0 else { return .unreadable(String(cString: strerror(errno))) }
        guard count >= 4 else { return .other }

        let bigEndianMagic = UInt32(bytes[0]) << 24 | UInt32(bytes[1]) << 16 | UInt32(bytes[2]) << 8 | UInt32(bytes[3])
        if thinMagics.contains(bigEndianMagic) { return .machO }
        if fatMagics.contains(bigEndianMagic) {
            guard count >= 8 else { return .other }
            let architectures = UInt32(bytes[4]) << 24 | UInt32(bytes[5]) << 16 | UInt32(bytes[6]) << 8 | UInt32(bytes[7])
            return architectures > 0 && architectures < 45 ? .machO : .other
        }
        let littleEndianMagic = bigEndianMagic.byteSwapped
        if fatMagics.contains(littleEndianMagic) {
            guard count >= 8 else { return .other }
            let architectures = UInt32(bytes[7]) << 24 | UInt32(bytes[6]) << 16 | UInt32(bytes[5]) << 8 | UInt32(bytes[4])
            return architectures > 0 && architectures < 45 ? .machO : .other
        }
        return .other
    }

    private static func relativePath(of url: URL, in appURL: URL) -> String {
        let base = appURL.standardizedFileURL.path
        let path = url.standardizedFileURL.path
        guard path.hasPrefix(base + "/") else { return url.lastPathComponent }
        return String(path.dropFirst(base.count + 1))
    }
}
