import CryptoKit
import Foundation
import Security

// Shared by the macUSB app and the macUSBHelper daemon. Keep this file free of
// UI code and of types that exist in only one of the two targets.

/// Apple designated-requirement families accepted for `Contents/Resources/createinstallmedia`.
/// A file is recognized when it satisfies any one of them; the rule is never chosen from
/// the installer name or `Info.plist`.
enum CreateInstallMediaSignatureRule: String, Codable, CaseIterable {
    case yosemiteElCapitan = "yosemite_el_capitan"
    case sierraCatalina = "sierra_catalina"
    case bigSurAndLater = "big_sur_and_later"

    var requirementText: String {
        switch self {
        case .yosemiteElCapitan:
            return "identifier \"com.apple.createinstallmedia\" and anchor apple generic and certificate leaf[subject.CN] = \"3rd Party Mac Developer Application: Apple Inc. (K36BKF7T3D)\" and certificate leaf[subject.OU] = \"K36BKF7T3D\" and certificate 1[field.1.2.840.113635.100.6.2.1] exists"
        case .sierraCatalina:
            return "anchor apple and identifier \"com.apple.createinstallmedia\""
        case .bigSurAndLater:
            return "anchor apple and identifier \"com.apple.InstallAssistant.createinstallmedia\""
        }
    }

    var diagnosticLabel: String {
        switch self {
        case .yosemiteElCapitan:
            return "\(rawValue) (10.10-10.11)"
        case .sierraCatalina:
            return "\(rawValue) (10.12-10.15)"
        case .bigSurAndLater:
            return "\(rawValue) (11 and later)"
        }
    }
}

enum CreateInstallMediaSignatureOutcome: Equatable {
    case recognized(CreateInstallMediaSignatureRule)
    case notRecognized

    var rule: CreateInstallMediaSignatureRule? {
        if case .recognized(let rule) = self { return rule }
        return nil
    }

    var diagnosticLabel: String {
        switch self {
        case .recognized(let rule):
            return "recognized, rule=\(rule.diagnosticLabel)"
        case .notRecognized:
            return "not recognized"
        }
    }
}

/// Result of one verification pass: SHA-256, signature, SHA-256 again.
struct CreateInstallMediaCheckReport {
    let firstSHA256: String?
    /// Apple signature of `createinstallmedia` itself.
    let executableSignature: CreateInstallMediaSignatureOutcome
    /// Apple signatures of the frameworks bundled in the installer's `Contents/Frameworks`.
    let frameworks: CreateInstallMediaFrameworksOutcome
    /// Apple signatures of the Mach-O files in the installer's `Contents/Resources`, including
    /// the `createinstallmedia.dylib` that the Big Sur and later launcher loads.
    let resourceCode: CreateInstallMediaResourceCodeOutcome
    let secondSHA256: String?
    /// English diagnostic lines, including retry attempts and error causes.
    let diagnostics: [String]

    /// The signature decision used by analysis and the helper. The installer counts as
    /// recognized only when `createinstallmedia`, every bundled framework, and every Mach-O
    /// file in `Contents/Resources` satisfy an accepted Apple requirement.
    var signature: CreateInstallMediaSignatureOutcome {
        isBundledCodeRecognized ? executableSignature : .notRecognized
    }

    /// Every framework and every Mach-O file in `Contents/Resources` was recognized.
    var isBundledCodeRecognized: Bool {
        frameworks.isRecognized && resourceCode.isRecognized
    }

    /// `createinstallmedia` was recognized, but other installer code it can load was not.
    var bundledCodeAloneNotRecognized: Bool {
        executableSignature.rule != nil && !isBundledCodeRecognized
    }

    /// Both reads succeeded and produced the same value.
    var confirmedSHA256: String? {
        guard let firstSHA256, let secondSHA256, firstSHA256 == secondSHA256 else { return nil }
        return firstSHA256
    }

    /// The first value computed successfully during this pass.
    var firstAvailableSHA256: String? { firstSHA256 ?? secondSHA256 }

    /// Every value computed successfully during this pass.
    var availableSHA256Values: [String] { [firstSHA256, secondSHA256].compactMap { $0 } }

    /// At least one of the two reads failed twice.
    var isSHA256Unavailable: Bool { firstSHA256 == nil || secondSHA256 == nil }

    /// Both reads succeeded but returned different values.
    var changedDuringCheck: Bool {
        guard let firstSHA256, let secondSHA256 else { return false }
        return firstSHA256 != secondSHA256
    }
}

enum CreateInstallMediaVerifier {
    private static let relativePath = "Contents/Resources/createinstallmedia"

    static func executableURL(inApplicationAt appURL: URL) -> URL {
        appURL.appendingPathComponent(relativePath)
    }

    /// Computes SHA-256, checks the Apple signature of `createinstallmedia`, of the installer's
    /// bundled frameworks, and of the Mach-O files in its `Contents/Resources`, and computes
    /// SHA-256 again.
    /// Each step is retried once after a technical failure.
    static func check(fileAt fileURL: URL) -> CreateInstallMediaCheckReport {
        var diagnostics: [String] = []
        let first = sha256WithRetry(of: fileURL, readLabel: "first read", diagnostics: &diagnostics)
        let signature = signatureWithRetry(of: fileURL, diagnostics: &diagnostics)
        let appURL = applicationURL(containingExecutableAt: fileURL)
        let frameworks = CreateInstallMediaFrameworkVerifier.check(applicationAt: appURL, diagnostics: &diagnostics)
        let resourceCode = CreateInstallMediaResourceCodeVerifier.check(applicationAt: appURL, diagnostics: &diagnostics)
        let second = sha256WithRetry(of: fileURL, readLabel: "second read", diagnostics: &diagnostics)
        return CreateInstallMediaCheckReport(
            firstSHA256: first,
            executableSignature: signature,
            frameworks: frameworks,
            resourceCode: resourceCode,
            secondSHA256: second,
            diagnostics: diagnostics
        )
    }

    /// The installer application that contains `fileURL`, when `fileURL` is its
    /// `Contents/Resources/createinstallmedia`.
    static func applicationURL(containingExecutableAt fileURL: URL) -> URL? {
        let components = fileURL.standardizedFileURL.pathComponents
        let suffix = relativePath.split(separator: "/").map(String.init)
        guard components.count > suffix.count + 1,
              Array(components.suffix(suffix.count)) == suffix else { return nil }
        return fileURL.standardizedFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    // MARK: - SHA-256

    private static func sha256WithRetry(of fileURL: URL, readLabel: String, diagnostics: inout [String]) -> String? {
        for attempt in 1...2 {
            do {
                return try sha256(of: fileURL)
            } catch {
                diagnostics.append("SHA-256 \(readLabel) attempt \(attempt) of 2 failed: \(error.localizedDescription)")
            }
        }
        return nil
    }

    private static func sha256(of fileURL: URL) throws -> String {
        let values = try fileURL.resourceValues(forKeys: [.isRegularFileKey])
        guard values.isRegularFile == true else {
            throw CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: fileURL.path, NSLocalizedDescriptionKey: "Not a regular file: \(fileURL.path)"])
        }
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 1 << 20) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Signature

    private enum SignatureAttempt {
        case verdict(CreateInstallMediaSignatureOutcome, detail: String)
        case technicalFailure(String)
    }

    private static func signatureWithRetry(of fileURL: URL, diagnostics: inout [String]) -> CreateInstallMediaSignatureOutcome {
        for attempt in 1...2 {
            switch evaluateSignature(of: fileURL) {
            case .verdict(let outcome, let detail):
                if case .notRecognized = outcome {
                    diagnostics.append("Signature check: no accepted Apple requirement matched (\(detail)).")
                }
                return outcome
            case .technicalFailure(let reason):
                diagnostics.append("Signature check attempt \(attempt) of 2 failed with a technical error: \(reason)")
            }
        }
        diagnostics.append("Signature check treated as not recognized after two technical failures.")
        return .notRecognized
    }

    private static func evaluateSignature(of fileURL: URL) -> SignatureAttempt {
        var staticCode: SecStaticCode?
        let createStatus = SecStaticCodeCreateWithPath(fileURL as CFURL, SecCSFlags(), &staticCode)
        guard createStatus == errSecSuccess, let staticCode else {
            return .technicalFailure("SecStaticCodeCreateWithPath status=\(createStatus) (\(statusDescription(createStatus)))")
        }

        let flags = SecCSFlags(rawValue: UInt32(kSecCSStrictValidate) | UInt32(kSecCSCheckAllArchitectures))
        var verdictDetails: [String] = []
        var technicalDetails: [String] = []

        for rule in CreateInstallMediaSignatureRule.allCases {
            var requirement: SecRequirement?
            let requirementStatus = SecRequirementCreateWithString(rule.requirementText as CFString, SecCSFlags(), &requirement)
            guard requirementStatus == errSecSuccess, let requirement else {
                technicalDetails.append("\(rule.rawValue): SecRequirementCreateWithString status=\(requirementStatus) (\(statusDescription(requirementStatus)))")
                continue
            }

            let status = SecStaticCodeCheckValidity(staticCode, flags, requirement)
            if status == errSecSuccess {
                return .verdict(.recognized(rule), detail: "")
            }
            let detail = "\(rule.rawValue): status=\(status) (\(statusDescription(status)))"
            if isTechnicalFailure(status) {
                technicalDetails.append(detail)
            } else {
                verdictDetails.append(detail)
            }
        }

        // Any definitive verdict (for example an unmet requirement or an invalid signature)
        // makes the result "not recognized"; only purely technical failures are retried.
        if !verdictDetails.isEmpty {
            return .verdict(.notRecognized, detail: (verdictDetails + technicalDetails).joined(separator: "; "))
        }
        return .technicalFailure(technicalDetails.joined(separator: "; "))
    }

    /// Status codes that describe a failure to read or evaluate the file rather than a
    /// signature that does not satisfy the requirement.
    static func isTechnicalFailure(_ status: OSStatus) -> Bool {
        switch status {
        case errSecCSStaticCodeNotFound,
             errSecCSInternalError,
             errSecCSInvalidObjectRef,
             errSecCSObjectRequired,
             errSecCSFileHardQuarantined:
            return true
        default:
            // POSIX/Carbon I/O errors are reported as small negative or positive values.
            return status > -1000 && status != errSecSuccess
        }
    }

    static func statusDescription(_ status: OSStatus) -> String {
        (SecCopyErrorMessageString(status, nil) as String?) ?? "unknown error"
    }
}
