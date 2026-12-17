import Foundation

/// Containment rule for symbolic links in an installer copy placed in the helper's private
/// work directory. `FileManager.copyItem` keeps links as links, so a link that resolves
/// outside the copy would let files the user can change be checked and launched from it.
/// Links that stay inside the copy, such as `Versions/Current` in frameworks, are allowed.
enum HelperWorkflowInstallerLinkPolicy {
    struct Violation: Error, CustomStringConvertible {
        let relativePath: String
        let target: String
        let reason: String

        var description: String { "\(relativePath) -> \(target) (\(reason))" }
    }

    /// Returns every link whose first hop leaves the bundle at `bundleURL`. Each link is
    /// checked one hop at a time: the folder it points into is resolved physically and must be
    /// inside the bundle, and a link that lands on another link is accepted only because that
    /// link is checked the same way. A chain can therefore never pass through a location
    /// outside the bundle. The bundle itself must be a real folder.
    static func violations(inBundleAt bundleURL: URL) throws -> [Violation] {
        var status = stat()
        guard lstat(bundleURL.path, &status) == 0 else {
            throw CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: bundleURL.path, NSLocalizedDescriptionKey: "lstat failed: \(String(cString: strerror(errno)))"])
        }
        guard (status.st_mode & S_IFMT) == S_IFDIR, let bundleRoot = physicalPath(bundleURL.path) else {
            return [Violation(relativePath: ".", target: bundleURL.path, reason: "the copied application is not a real folder")]
        }

        let keys: [URLResourceKey] = [.isSymbolicLinkKey]
        var enumerationError: Error?
        guard let enumerator = FileManager.default.enumerator(
            at: URL(fileURLWithPath: bundleRoot, isDirectory: true),
            includingPropertiesForKeys: keys,
            options: [],
            errorHandler: { _, error in
                enumerationError = error
                return false
            }
        ) else {
            throw CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: bundleRoot])
        }

        var violations: [Violation] = []
        for case let url as URL in enumerator {
            guard try url.resourceValues(forKeys: Set(keys)).isSymbolicLink == true else { continue }
            let linkPath = url.path
            let relative = linkPath.hasPrefix(bundleRoot + "/") ? String(linkPath.dropFirst(bundleRoot.count + 1)) : linkPath
            let target = try FileManager.default.destinationOfSymbolicLink(atPath: linkPath)
            if let reason = escapeReason(linkPath: linkPath, target: target, bundleRoot: bundleRoot) {
                violations.append(Violation(relativePath: relative, target: target, reason: reason))
            }
        }
        if let enumerationError { throw enumerationError }
        return violations
    }

    private static func escapeReason(linkPath: String, target: String, bundleRoot: String) -> String? {
        let linkFolder = (linkPath as NSString).deletingLastPathComponent
        let hop = target.hasPrefix("/") ? target : (linkFolder as NSString).appendingPathComponent(target)

        let lastComponent = (hop as NSString).lastPathComponent
        let folderPart: String
        let namePart: String?
        if lastComponent == ".." || lastComponent == "." || lastComponent.isEmpty || lastComponent == "/" {
            folderPart = hop
            namePart = nil
        } else {
            folderPart = (hop as NSString).deletingLastPathComponent
            namePart = lastComponent
        }

        guard let resolvedFolder = physicalPath(folderPart) else {
            // The folder does not exist. Nothing outside the bundle can be reached through a
            // relative target without "..", because every existing step stays inside.
            let components = target.split(separator: "/", omittingEmptySubsequences: true)
            if target.hasPrefix("/") || components.contains("..") {
                return "dangling target outside the link's folder"
            }
            return nil
        }

        let resolved = namePart.map { (resolvedFolder as NSString).appendingPathComponent($0) } ?? resolvedFolder
        if resolved == bundleRoot || resolved.hasPrefix(bundleRoot + "/") {
            return nil
        }
        return "resolves outside the application"
    }

    private static func physicalPath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }
}
