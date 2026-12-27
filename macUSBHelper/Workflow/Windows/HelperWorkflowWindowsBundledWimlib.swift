import Darwin
import Foundation
import Security

/// The `wimlib-imagex` program embedded in the app bundle next to the helper.
///
/// The app bundle can belong to the logged-in user, so the helper never runs the bundled file
/// in place. It copies the file into its private `root:wheel` 0700 work directory (see
/// `HelperPrivateWorkDirectory`), verifies the code signature of that copy, and runs only the
/// copy. The helper does not search `PATH`, Homebrew, or MacPorts locations for the program.
enum HelperWorkflowWindowsBundledWimlib {
    static let executableName = "wimlib-imagex"
    static let codeIdentifier = "com.kruszoneq.macusb.thirdparty.wimlib-imagex"

    static var codeRequirement: String {
        "anchor apple generic and certificate leaf[subject.OU] = \"\(HelperConnectionSecurityPolicy.teamIdentifier)\" and identifier \"\(codeIdentifier)\""
    }

    private static let processPathBufferSize = 4_096

    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    /// Bundled program in the folder that contains the running helper executable
    /// (`macUSB.app/Contents/Library/Helpers`).
    static func bundledExecutableURL() throws -> URL {
        var buffer = [CChar](repeating: 0, count: processPathBufferSize)
        let length = buffer.withUnsafeMutableBufferPointer { pointer in
            proc_pidpath(getpid(), pointer.baseAddress, UInt32(pointer.count))
        }
        guard length > 0 else {
            throw Failure(description: "proc_pidpath failed: \(String(cString: strerror(errno)))")
        }
        let helperURL = URL(fileURLWithPath: String(cString: buffer))
        return helperURL.deletingLastPathComponent().appendingPathComponent(executableName)
    }

    /// Makes the private copy executable by its owner only.
    static func restrictToOwnerExecution(_ url: URL) throws {
        guard chmod(url.path, 0o700) == 0 else {
            throw Failure(description: "chmod failed for \(url.path): \(String(cString: strerror(errno)))")
        }
    }

    /// Verifies every architecture of the file against the team and code identifier requirement.
    static func verifySignature(of url: URL) throws {
        var staticCode: SecStaticCode?
        let createStatus = SecStaticCodeCreateWithPath(url as CFURL, [], &staticCode)
        guard createStatus == errSecSuccess, let staticCode else {
            throw Failure(description: "cannot read the code signature of \(url.path): \(statusDescription(createStatus))")
        }

        var requirement: SecRequirement?
        let requirementStatus = SecRequirementCreateWithString(codeRequirement as CFString, [], &requirement)
        guard requirementStatus == errSecSuccess, let requirement else {
            throw Failure(description: "cannot create the code requirement: \(statusDescription(requirementStatus))")
        }

        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate)
        let validityStatus = SecStaticCodeCheckValidity(staticCode, flags, requirement)
        guard validityStatus == errSecSuccess else {
            throw Failure(description: "code signature of \(url.path) does not satisfy the requirement: \(statusDescription(validityStatus))")
        }
    }

    private static func statusDescription(_ status: OSStatus) -> String {
        let message = SecCopyErrorMessageString(status, nil) as String? ?? "unknown error"
        return "\(message) (\(status))"
    }
}

extension HelperWorkflowExecutor {
    /// Copies the bundled `wimlib-imagex` into the helper's private work directory, verifies
    /// the copy, and returns its path. Runs before the target is formatted, so a missing or
    /// rejected program stops the workflow without changing the USB drive.
    func prepareWindowsBundledWimlibExecutable(stage: WorkflowStage) throws -> String {
        do {
            let workDirectory = try windowsPrivateWorkDirectory(stage: stage)
            let bundledURL = try HelperWorkflowWindowsBundledWimlib.bundledExecutableURL()
            let staged = try DownloaderAssemblyPrivateStaging.stage(bundledURL, into: workDirectory)
            try HelperWorkflowWindowsBundledWimlib.restrictToOwnerExecution(staged.url)
            try HelperWorkflowWindowsBundledWimlib.verifySignature(of: staged.url)
            emitWindowsBundledWimlibLog(
                "Bundled wimlib-imagex verified: source=\(DiagnosticPath.name(bundledURL)), copy=\(DiagnosticPath.name(staged.url)), mode=\(staged.mode.rawValue), identifier=\(HelperWorkflowWindowsBundledWimlib.codeIdentifier)",
                stage: stage
            )
            return staged.url.path
        } catch {
            emitWindowsBundledWimlibLog("Bundled wimlib-imagex rejected: \(error)", stage: stage, isError: true)
            throw HelperExecutionError.failed(
                stage: stage.key,
                exitCode: -1,
                description: HelperWindowsWimErrorLocalizationKey.bundledToolUnavailable.rawValue
            )
        }
    }

    /// Private work directory of this attempt, created on first use. The temp cleanup stage
    /// removes it.
    private func windowsPrivateWorkDirectory(stage: WorkflowStage) throws -> URL {
        if let privateWorkDirectoryURL {
            return privateWorkDirectoryURL
        }
        let prepared = try HelperPrivateWorkDirectory.prepare(attempt: monitor.target.attempt)
        privateWorkDirectoryURL = prepared.url
        if !prepared.removedEntries.isEmpty {
            emitWindowsBundledWimlibLog(
                "Private work directory: removed entries left by earlier attempts: \(prepared.removedEntries.joined(separator: ", ")).",
                stage: stage
            )
        }
        emitWindowsBundledWimlibLog(
            "Private work directory ready: \(DiagnosticPath.name(prepared.url)) (owner-only, not accessible to other users).",
            stage: stage
        )
        return prepared.url
    }

    private func emitWindowsBundledWimlibLog(_ message: String, stage: WorkflowStage, isError: Bool = false) {
        if isError {
            HelperDiagnosticLogging.error(message, stage: .usb)
        } else {
            HelperDiagnosticLogging.info(message, stage: .usb)
        }
        emitProgress(
            stageKey: stage.key,
            titleKey: stage.titleKey,
            percent: latestPercent,
            statusKey: stage.statusKey,
            logLine: message,
            shouldAdvancePercent: false
        )
    }
}
