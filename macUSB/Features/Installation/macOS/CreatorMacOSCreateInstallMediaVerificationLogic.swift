import AppKit
import Foundation
import SwiftUI

/// Finish-screen descriptions for a standard workflow stopped by `createinstallmedia` verification.
enum CreatorMacOSCreateInstallMediaVerificationFinishKey: String {
    case autoCancelled = "finish.macos.createinstallmedia.verification.auto_cancelled.description"
    case changed = "finish.macos.createinstallmedia.verification.changed.description"
    case linkOutsideBundle = "finish.macos.createinstallmedia.verification.link_outside_bundle.description"
    case signatureLost = "finish.macos.createinstallmedia.verification.signature_lost.description"
    case sha256Unavailable = "finish.macos.createinstallmedia.verification.sha256_unavailable.description"
}

/// Presentation chosen from the helper's verification result.
enum CreatorMacOSCreateInstallMediaVerificationStop: Equatable {
    case autoCancelled
    case changed
    case signatureLost
    case linkOutsideBundle
    case sha256Unavailable

    init(_ payload: HelperCreateInstallMediaVerificationResultPayload) {
        if payload.outcome == "auto_cancelled" {
            self = .autoCancelled
        } else if payload.reasons.contains("changed_during_check") || payload.reasons.contains("sha256_mismatch") {
            self = .changed
        } else if payload.reasons.contains("signature_lost") {
            self = .signatureLost
        } else if payload.reasons.contains("link_outside_bundle") {
            self = .linkOutsideBundle
        } else {
            self = .sha256Unavailable
        }
    }

    var isAutomaticCancellation: Bool { self == .autoCancelled }

    var finishKey: CreatorMacOSCreateInstallMediaVerificationFinishKey {
        switch self {
        case .autoCancelled: .autoCancelled
        case .changed: .changed
        case .signatureLost: .signatureLost
        case .linkOutsideBundle: .linkOutsideBundle
        case .sha256Unavailable: .sha256Unavailable
        }
    }

    var alertTitle: String {
        switch self {
        case .autoCancelled:
            String(localized: "creator.macos.createinstallmedia.verification.auto_cancelled.title", table: "Creator")
        case .changed:
            String(localized: "creator.macos.createinstallmedia.verification.changed.title", table: "Creator")
        case .signatureLost:
            String(localized: "creator.macos.createinstallmedia.verification.signature_lost.title", table: "Creator")
        case .linkOutsideBundle:
            String(localized: "creator.macos.createinstallmedia.verification.link_outside_bundle.title", table: "Creator")
        case .sha256Unavailable:
            String(localized: "creator.macos.createinstallmedia.verification.sha256_unavailable.title", table: "Creator")
        }
    }

    var alertMessage: String {
        switch self {
        case .autoCancelled:
            String(localized: "creator.macos.createinstallmedia.verification.auto_cancelled.message", table: "Creator")
        case .changed:
            String(localized: "creator.macos.createinstallmedia.verification.changed.message", table: "Creator")
        case .signatureLost:
            String(localized: "creator.macos.createinstallmedia.verification.signature_lost.message", table: "Creator")
        case .linkOutsideBundle:
            String(localized: "creator.macos.createinstallmedia.verification.link_outside_bundle.message", table: "Creator")
        case .sha256Unavailable:
            String(localized: "creator.macos.createinstallmedia.verification.sha256_unavailable.message", table: "Creator")
        }
    }
}

extension UniversalInstallationView {
    /// Verification evidence from analysis, sent to the helper only for the standard workflow.
    var createInstallMediaVerificationRequestPayload: HelperCreateInstallMediaVerificationPayload? {
        guard let handoff = createInstallMediaAnalysisHandoff,
              handoff.sourceAppPath == sourceAppURL.path else { return nil }
        return HelperCreateInstallMediaVerificationPayload(
            analysisSignatureRule: handoff.signatureRule?.rawValue,
            analysisSHA256: handoff.sha256,
            consentToUnverifiedSignature: handoff.consentToUnrecognizedSignature,
            consentSHA256: handoff.consentToUnrecognizedSignature ? handoff.sha256 : nil
        )
    }

    /// Handles a standard workflow stopped by `createinstallmedia` verification.
    /// Returns `false` for every other result, leaving the existing completion path unchanged.
    func handleMacOSCreateInstallMediaVerificationResult(_ result: HelperWorkflowResultPayload) -> Bool {
        guard !result.success, let verification = result.createInstallMediaVerification else { return false }
        guard !navigateToFinish else { return true }

        let stop = CreatorMacOSCreateInstallMediaVerificationStop(verification)
        let reasons = verification.reasons.joined(separator: ", ")
        if stop.isAutomaticCancellation {
            log("createinstallmedia verification cancelled the workflow automatically: stage=\(verification.stage), reasons=\(reasons), afterFormatting=\(verification.afterFormatting).")
        } else {
            logError("createinstallmedia verification stopped the workflow: stage=\(verification.stage), reasons=\(reasons), afterFormatting=\(verification.afterFormatting).")
        }
        if let errorMessage = result.errorMessage {
            logError("Helper workflow failed: \(errorMessage)")
        }
        log("Workflow finished: success=false, cancelled=\(stop.isAutomaticCancellation), failedStage=\(result.failedStage ?? "none")")

        releaseUSBProcessSleepBlockIfNeeded()
        presentMacOSCreateInstallMediaVerificationAlert(stop, afterFormatting: verification.afterFormatting) {
            completeMacOSCreateInstallMediaVerificationStop(stop)
        }
        return true
    }

    private func presentMacOSCreateInstallMediaVerificationAlert(
        _ stop: CreatorMacOSCreateInstallMediaVerificationStop,
        afterFormatting: Bool,
        completion: @escaping () -> Void
    ) {
        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.alertStyle = stop.isAutomaticCancellation ? .informational : .critical
        alert.messageText = stop.alertTitle
        var message = stop.alertMessage
        if afterFormatting {
            message += "\n\n" + String(localized: "creator.macos.createinstallmedia.verification.after_formatting.message", table: "Creator")
        }
        alert.informativeText = message
        alert.addButton(withTitle: String(localized: "creator.macos.createinstallmedia.action.show_summary", table: "Creator"))

        if let window = NSApp.mainWindow ?? NSApp.windows.first(where: { $0.canBecomeMain }),
           window.attachedSheet == nil {
            alert.beginSheetModal(for: window) { _ in completion() }
        } else {
            _ = alert.runModal()
            completion()
        }
    }

    private func completeMacOSCreateInstallMediaVerificationStop(_ stop: CreatorMacOSCreateInstallMediaVerificationStop) {
        guard !navigateToFinish else { return }
        log("createinstallmedia verification alert closed; opening the finish screen.")
        workflowResultDetailMessage = stop.finishKey.rawValue
        workflowResultErrorPresentation = nil
        withAnimation(.easeInOut(duration: 0.4)) {
            didCancelCreation = stop.isAutomaticCancellation
            helperOperationFailed = !stop.isAutomaticCancellation
            cancellationRequestedBeforeWorkflowStart = false
            isProcessing = false
            isHelperWorking = false
            isCancelling = false
            navigateToFinish = true
        }
        finishUSBCreationOperationIfNeeded()
    }
}
