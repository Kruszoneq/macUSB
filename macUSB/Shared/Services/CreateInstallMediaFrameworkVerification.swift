import Foundation
import Security

// Shared by the macUSB app and the macUSBHelper daemon. Keep this file free of
// UI code and of types that exist in only one of the two targets.

/// Apple requirements accepted for code bundled in an installer: frameworks and libraries in
/// `Contents/Frameworks`, and Mach-O files in `Contents/Resources`.
/// They mirror the `createinstallmedia` families without the identifier clause: Yosemite and
/// El Capitan installers are signed through Apple's Mac App Store certificate, and later
/// installers are signed with Apple's own anchor.
enum CreateInstallMediaFrameworkRequirement: String, CaseIterable {
    case appleAnchor = "apple_anchor"
    case appleMacAppStore = "apple_mac_app_store"

    var requirementText: String {
        switch self {
        case .appleAnchor:
            return "anchor apple"
        case .appleMacAppStore:
            return "anchor apple generic and certificate leaf[subject.CN] = \"3rd Party Mac Developer Application: Apple Inc. (K36BKF7T3D)\" and certificate leaf[subject.OU] = \"K36BKF7T3D\" and certificate 1[field.1.2.840.113635.100.6.2.1] exists"
        }
    }
}

enum CreateInstallMediaFrameworksOutcome: Equatable {
    /// Every framework and loose library found satisfied an accepted Apple requirement.
    case recognized(count: Int)
    /// The installer has no `Contents/Frameworks` folder, so `createinstallmedia` cannot load code from it.
    case noFrameworks
    /// The check could not be tied to an installer application (the file is not its `createinstallmedia`).
    case notApplicable
    /// At least one framework was rejected, or the folder could not be inspected safely.
    case notRecognized(reasons: [String])

    var isRecognized: Bool {
        if case .notRecognized = self { return false }
        return true
    }

    var diagnosticLabel: String {
        switch self {
        case .recognized(let count):
            return "recognized (\(count) bundled code items)"
        case .noFrameworks:
            return "no bundled frameworks"
        case .notApplicable:
            return "not applicable"
        case .notRecognized(let reasons):
            return "not recognized (\(reasons.joined(separator: "; ")))"
        }
    }
}

/// Checks the code that `createinstallmedia` can load from its installer: every framework
/// bundle physically inside `Contents/Frameworks`, nested frameworks included, and every
/// loose `.dylib` there. A framework's resource seal also covers the helper tools in its
/// `Resources`. Symbolic links are not followed, so a link cannot bring code from outside
/// the folder into the check.
enum CreateInstallMediaFrameworkVerifier {
    private static let frameworksRelativePath = "Contents/Frameworks"

    static func check(applicationAt appURL: URL?, diagnostics: inout [String]) -> CreateInstallMediaFrameworksOutcome {
        guard let appURL else { return .notApplicable }
        let frameworksURL = appURL.appendingPathComponent(frameworksRelativePath)

        var status = stat()
        guard lstat(frameworksURL.path, &status) == 0 else {
            if errno == ENOENT {
                diagnostics.append("Frameworks check: \(frameworksRelativePath) is not present; no bundled frameworks to verify.")
                return .noFrameworks
            }
            let reason = "\(frameworksRelativePath) could not be inspected: \(String(cString: strerror(errno)))"
            diagnostics.append("Frameworks check: \(reason).")
            return .notRecognized(reasons: [reason])
        }
        guard (status.st_mode & S_IFMT) == S_IFDIR else {
            let reason = "\(frameworksRelativePath) is not a real folder"
            diagnostics.append("Frameworks check: \(reason).")
            return .notRecognized(reasons: [reason])
        }

        let frameworks: [URL]
        do {
            frameworks = try codeItems(in: frameworksURL)
        } catch {
            let reason = "\(frameworksRelativePath) could not be listed: \(error.localizedDescription)"
            diagnostics.append("Frameworks check: \(reason).")
            return .notRecognized(reasons: [reason])
        }

        var rejected: [String] = []
        for frameworkURL in frameworks {
            let relative = relativePath(of: frameworkURL, in: appURL)
            if let reason = rejectionWithRetry(of: frameworkURL, relativePath: relative, diagnostics: &diagnostics) {
                rejected.append("\(relative): \(reason)")
            }
        }

        guard rejected.isEmpty else {
            diagnostics.append("Frameworks check: \(rejected.count) of \(frameworks.count) bundled code items did not satisfy an accepted Apple requirement.")
            return .notRecognized(reasons: rejected)
        }
        return .recognized(count: frameworks.count)
    }

    /// Framework bundles that are real directories under `rootURL`, and `.dylib` files outside
    /// any framework, found without following symbolic links. Nested frameworks are listed
    /// separately because a framework's own signature does not validate its nested code.
    private static func codeItems(in rootURL: URL) throws -> [URL] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .isRegularFileKey]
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

        let rootComponents = rootURL.standardizedFileURL.pathComponents
        var bundles: [URL] = []
        for case let url as URL in enumerator {
            switch url.pathExtension {
            case "framework":
                let values = try url.resourceValues(forKeys: Set(keys))
                guard values.isSymbolicLink != true, values.isDirectory == true else { continue }
                bundles.append(url)
            case "dylib":
                let values = try url.resourceValues(forKeys: Set(keys))
                let parentComponents = url.deletingLastPathComponent().standardizedFileURL.pathComponents
                let insideFramework = parentComponents.dropFirst(rootComponents.count).contains { $0.hasSuffix(".framework") }
                guard values.isSymbolicLink != true, values.isRegularFile == true, !insideFramework else { continue }
                bundles.append(url)
            default:
                continue
            }
        }
        if let enumerationError { throw enumerationError }
        return bundles.sorted { $0.path < $1.path }
    }

    /// Validates one code item against the accepted Apple requirements, retrying once after a
    /// technical failure. Returns `nil` when the item is accepted, otherwise the rejection detail.
    static func rejectionWithRetry(
        of codeURL: URL,
        relativePath: String,
        checkLabel: String = "Frameworks check",
        diagnostics: inout [String]
    ) -> String? {
        var lastTechnicalFailure = ""
        for attempt in 1...2 {
            switch evaluate(codeURL) {
            case .accepted:
                return nil
            case .rejected(let detail):
                diagnostics.append("\(checkLabel): \(relativePath) rejected (\(detail)).")
                return detail
            case .technicalFailure(let reason):
                lastTechnicalFailure = reason
                diagnostics.append("\(checkLabel): \(relativePath) attempt \(attempt) of 2 failed with a technical error: \(reason)")
            }
        }
        diagnostics.append("\(checkLabel): \(relativePath) treated as not recognized after two technical failures.")
        return lastTechnicalFailure
    }

    private enum Evaluation {
        case accepted
        case rejected(String)
        case technicalFailure(String)
    }

    private static func evaluate(_ frameworkURL: URL) -> Evaluation {
        var staticCode: SecStaticCode?
        let createStatus = SecStaticCodeCreateWithPath(frameworkURL as CFURL, SecCSFlags(), &staticCode)
        guard createStatus == errSecSuccess, let staticCode else {
            return .technicalFailure("SecStaticCodeCreateWithPath status=\(createStatus) (\(CreateInstallMediaVerifier.statusDescription(createStatus)))")
        }

        // Strict validation is not used here: genuine Apple installer frameworks from El Capitan
        // and from Big Sur on carry resource envelopes that strict mode reports as obsolete.
        // Default validation still checks the code, every architecture, and the resource seal.
        let flags = SecCSFlags(rawValue: UInt32(kSecCSCheckAllArchitectures))
        var verdictDetails: [String] = []
        var technicalDetails: [String] = []

        for requirementKind in CreateInstallMediaFrameworkRequirement.allCases {
            var requirement: SecRequirement?
            let requirementStatus = SecRequirementCreateWithString(requirementKind.requirementText as CFString, SecCSFlags(), &requirement)
            guard requirementStatus == errSecSuccess, let requirement else {
                technicalDetails.append("\(requirementKind.rawValue): SecRequirementCreateWithString status=\(requirementStatus)")
                continue
            }
            let status = SecStaticCodeCheckValidity(staticCode, flags, requirement)
            if status == errSecSuccess {
                return .accepted
            }
            let detail = "\(requirementKind.rawValue): status=\(status) (\(CreateInstallMediaVerifier.statusDescription(status)))"
            if CreateInstallMediaVerifier.isTechnicalFailure(status) {
                technicalDetails.append(detail)
            } else {
                verdictDetails.append(detail)
            }
        }

        if !verdictDetails.isEmpty {
            return .rejected((verdictDetails + technicalDetails).joined(separator: "; "))
        }
        return .technicalFailure(technicalDetails.joined(separator: "; "))
    }

    private static func relativePath(of url: URL, in appURL: URL) -> String {
        let base = appURL.standardizedFileURL.path
        let path = url.standardizedFileURL.path
        guard path.hasPrefix(base + "/") else { return url.lastPathComponent }
        return String(path.dropFirst(base.count + 1))
    }
}
