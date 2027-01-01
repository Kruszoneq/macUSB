import Foundation

/// Verification evidence for `createinstallmedia` captured during analysis and handed to
/// the installation summary. It is valid only for the analyzed source and the current attempt.
struct MacOSCreateInstallMediaAnalysisHandoff: Equatable {
    let sourceAppPath: String
    /// Rule recognized during analysis; `nil` when no Apple requirement was satisfied.
    let signatureRule: CreateInstallMediaSignatureRule?
    /// First SHA-256 computed successfully during analysis; `nil` when both reads failed.
    let sha256: String?
    /// The user explicitly accepted running a file whose Apple signature was not recognized.
    let consentToUnrecognizedSignature: Bool
}

enum MacOSCreateInstallMediaAnalysisAlertKind: Equatable {
    case signatureNotRecognized
    /// `createinstallmedia` was recognized, but other installer code it can load was not.
    case bundledCodeNotRecognized
    case sha256Unavailable
    case signatureNotRecognizedAndSHA256Unavailable
    case fileChangedDuringCheck
}

struct MacOSCreateInstallMediaAnalysisAlertRequest: Equatable {
    let id: UUID
    let kind: MacOSCreateInstallMediaAnalysisAlertKind
}

enum MacOSCreateInstallMediaVerificationState: Equatable {
    case notApplicable
    case pending(id: UUID, sourceAppPath: String)
    case awaitingDecision(id: UUID, handoff: MacOSCreateInstallMediaAnalysisHandoff, kind: MacOSCreateInstallMediaAnalysisAlertKind)
    case accepted(MacOSCreateInstallMediaAnalysisHandoff)
    case declined(sourceAppPath: String)
    case changedDuringCheck(sourceAppPath: String)
}

extension AnalysisLogic {
    /// True when the current analysis result routes to the standard `createinstallmedia` workflow.
    /// Restore-legacy, Mavericks, PPC, Windows, and Linux paths never run `createinstallmedia`.
    var requiresMacOSCreateInstallMediaVerification: Bool {
        sourceAppURL != nil
            && isSystemDetected
            && !isPPC
            && !isRestoreLegacy
            && !isMavericks
            && !isLinuxDetected
            && !isWindowsWorkflowSupported
    }

    /// Verification evidence for the current source, when analysis accepted it.
    var macOSCreateInstallMediaAnalysisHandoff: MacOSCreateInstallMediaAnalysisHandoff? {
        guard requiresMacOSCreateInstallMediaVerification,
              case .accepted(let handoff) = macOSCreateInstallMediaVerification,
              handoff.sourceAppPath == sourceAppURL?.path else { return nil }
        return handoff
    }

    /// Additional gate for leaving analysis. Other workflows are never affected.
    var macOSCreateInstallMediaVerificationAllowsProceed: Bool {
        guard requiresMacOSCreateInstallMediaVerification else { return true }
        return macOSCreateInstallMediaAnalysisHandoff != nil
    }

    /// True after the user declined, or after the file changed during the analysis check.
    var macOSCreateInstallMediaVerificationBlocksSource: Bool {
        guard requiresMacOSCreateInstallMediaVerification, let path = sourceAppURL?.path else { return false }
        switch macOSCreateInstallMediaVerification {
        case .declined(let sourceAppPath), .changedDuringCheck(let sourceAppPath):
            return sourceAppPath == path
        default:
            return false
        }
    }

    var macOSCreateInstallMediaVerificationChangedDuringCheck: Bool {
        guard macOSCreateInstallMediaVerificationBlocksSource,
              case .changedDuringCheck = macOSCreateInstallMediaVerification else { return false }
        return true
    }

    func resetMacOSCreateInstallMediaVerification() {
        macOSCreateInstallMediaVerification = .notApplicable
        macOSCreateInstallMediaAlertRequest = nil
    }

    /// Starts the analysis check after a supported standard-workflow result has been applied.
    func beginMacOSCreateInstallMediaVerificationIfNeeded() {
        guard requiresMacOSCreateInstallMediaVerification, let appURL = sourceAppURL else {
            resetMacOSCreateInstallMediaVerification()
            return
        }

        let id = UUID()
        let fileURL = CreateInstallMediaVerifier.executableURL(inApplicationAt: appURL)
        macOSCreateInstallMediaVerification = .pending(id: id, sourceAppPath: appURL.path)
        macOSCreateInstallMediaAlertRequest = nil
        logMacOS("createinstallmedia verification [analysis] started: \(DiagnosticPath.name(fileURL))")

        DispatchQueue.global(qos: .userInitiated).async {
            let report = CreateInstallMediaVerifier.check(fileAt: fileURL)
            DispatchQueue.main.async {
                self.applyMacOSCreateInstallMediaVerificationReport(report, id: id, appURL: appURL)
            }
        }
    }

    private func applyMacOSCreateInstallMediaVerificationReport(
        _ report: CreateInstallMediaCheckReport,
        id: UUID,
        appURL: URL
    ) {
        guard case .pending(let pendingID, let pendingPath) = macOSCreateInstallMediaVerification,
              pendingID == id,
              pendingPath == appURL.path,
              sourceAppURL?.path == appURL.path,
              requiresMacOSCreateInstallMediaVerification else {
            logMacOS("createinstallmedia verification [analysis]: ignoring a result for a source that is no longer current.")
            return
        }

        for line in report.diagnostics {
            logMacOSError("createinstallmedia verification [analysis]: \(line)")
        }
        logMacOS("createinstallmedia verification [analysis]: signature \(report.signature.diagnosticLabel) (createinstallmedia \(report.executableSignature.diagnosticLabel); bundled frameworks \(report.frameworks.diagnosticLabel); Resources code \(report.resourceCode.diagnosticLabel)).")

        if report.changedDuringCheck {
            logMacOSError(
                "createinstallmedia verification [analysis]: SHA-256 changed during the check (first=\(report.firstSHA256 ?? "none"), second=\(report.secondSHA256 ?? "none")). The file must be analyzed again."
            )
            macOSCreateInstallMediaVerification = .changedDuringCheck(sourceAppPath: appURL.path)
            clearUSBSelectionForMacOSCreateInstallMediaVerification()
            macOSCreateInstallMediaAlertRequest = MacOSCreateInstallMediaAnalysisAlertRequest(id: id, kind: .fileChangedDuringCheck)
            return
        }

        if let sha256 = report.confirmedSHA256 {
            logMacOS("createinstallmedia verification [analysis]: SHA-256 \(sha256) (two matching reads). Reference value established during analysis.")
        } else if let sha256 = report.firstAvailableSHA256 {
            logMacOSError("createinstallmedia verification [analysis]: SHA-256 could be read only once (\(sha256)); integrity was not confirmed. This value remains the reference for later checks.")
        } else {
            logMacOSError("createinstallmedia verification [analysis]: SHA-256 unavailable after two attempts for each read; no reference value was established.")
        }

        let handoff = MacOSCreateInstallMediaAnalysisHandoff(
            sourceAppPath: appURL.path,
            signatureRule: report.signature.rule,
            sha256: report.firstAvailableSHA256,
            consentToUnrecognizedSignature: false
        )

        let kind: MacOSCreateInstallMediaAnalysisAlertKind
        switch (report.signature.rule != nil, report.confirmedSHA256 != nil) {
        case (true, true):
            macOSCreateInstallMediaVerification = .accepted(handoff)
            logMacOS("createinstallmedia verification [analysis]: passed.")
            return
        case (false, true):
            kind = report.bundledCodeAloneNotRecognized ? .bundledCodeNotRecognized : .signatureNotRecognized
        case (true, false):
            kind = .sha256Unavailable
        case (false, false):
            kind = .signatureNotRecognizedAndSHA256Unavailable
        }

        macOSCreateInstallMediaVerification = .awaitingDecision(id: id, handoff: handoff, kind: kind)
        macOSCreateInstallMediaAlertRequest = MacOSCreateInstallMediaAnalysisAlertRequest(id: id, kind: kind)
        logMacOS("createinstallmedia verification [analysis]: user decision required (\(kind)).")
    }

    /// Applies the answer from the analysis alert. `continueAnyway` is ignored for the
    /// informational changed-file alert.
    func resolveMacOSCreateInstallMediaAlert(_ request: MacOSCreateInstallMediaAnalysisAlertRequest, continueAnyway: Bool) {
        guard macOSCreateInstallMediaAlertRequest == request else { return }
        macOSCreateInstallMediaAlertRequest = nil

        guard case .awaitingDecision(let id, let handoff, let kind) = macOSCreateInstallMediaVerification,
              id == request.id,
              handoff.sourceAppPath == sourceAppURL?.path else {
            if request.kind == .fileChangedDuringCheck {
                logMacOS("createinstallmedia verification [analysis]: changed-file alert closed; analysis remains blocked for this source.")
            }
            return
        }

        guard continueAnyway else {
            macOSCreateInstallMediaVerification = .declined(sourceAppPath: handoff.sourceAppPath)
            clearUSBSelectionForMacOSCreateInstallMediaVerification()
            logMacOS("createinstallmedia verification [analysis]: user canceled (\(kind)). Staying on the analysis screen; this source cannot continue until it is selected or analyzed again.")
            return
        }

        let consent = handoff.signatureRule == nil
        let accepted = MacOSCreateInstallMediaAnalysisHandoff(
            sourceAppPath: handoff.sourceAppPath,
            signatureRule: handoff.signatureRule,
            sha256: handoff.sha256,
            consentToUnrecognizedSignature: consent
        )
        macOSCreateInstallMediaVerification = .accepted(accepted)
        if consent {
            if let sha256 = handoff.sha256 {
                logMacOS("createinstallmedia verification [analysis]: user chose Continue Anyway. Consent to run the unrecognized file as root applies only to SHA-256 \(sha256) in this attempt.")
            } else {
                logMacOS("createinstallmedia verification [analysis]: user chose Continue Anyway. Consent to run the unrecognized file as root also covers the missing SHA-256; the helper's first SHA-256 will become the reference.")
            }
        } else {
            logMacOS("createinstallmedia verification [analysis]: user chose Continue Anyway without a confirmed SHA-256. The Apple signature was recognized (\(handoff.signatureRule?.diagnosticLabel ?? "none")).")
        }
    }

    private func clearUSBSelectionForMacOSCreateInstallMediaVerification() {
        selectedDrive = nil
        selectedDriveSelectionID = nil
        usbTargetReadiness = .noSelection
    }
}
