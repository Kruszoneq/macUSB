import AppKit
import SwiftUI

struct CreatorTargetInterruption {
    var cause: USBTargetLoss
    let stage: String
    let modified: Bool?
    var cleaned = false

    init(_ reason: USBTargetLoss, stage: String, modified: Bool?) {
        self.cause = reason
        self.stage = stage
        self.modified = modified
    }

    var detail: String {
        if modified == false { return String(localized: "finish.interruption.before.description", table: "FinishUSB") }
        switch stage {
        case "preformat", "ppc_format", "windows_prepare_target":
            return String(localized: "finish.interruption.format.description", table: "FinishUSB")
        case "windows_verify_media", "linux_verify_write":
            return String(localized: "finish.interruption.verify.description", table: "FinishUSB")
        case "cleanup_temp", "windows_cleanup_temp", "finalize":
            return String(localized: "finish.interruption.finalize.description", table: "FinishUSB")
        default:
            return String(localized: "finish.interruption.write.description", table: "FinishUSB")
        }
    }
}

extension UniversalInstallationView {
    func startUSBMonitoring() {
        guard let usbMonitor else { return }
        usbMonitor.observe { _ in
            DispatchQueue.main.async {
                guard !usbMonitor.isClosed, rootIsActive, !navigateToFinish else { return }
                recordTargetLoss()
                if awaitingUSBResult {
                    if let id = activeHelperWorkflowID { PrivilegedOperationClient.shared.invalidateTarget(id) }
                } else {
                    finishTargetLoss()
                }
            }
        }
    }

    private func recordTargetLoss() {
        guard let usbMonitor, let cause = usbMonitor.loss else { return }
        guard !isUSBDisconnectedLock || (interruption?.cause == .transport && cause == .disconnected) else { return }
        isUSBDisconnectedLock = true
        isTabLocked = true
        isCancelling = true
        windowsAutounattendOptionsPresented = false
        if interruption == nil {
            let evidence = usbMonitor.evidence
            interruption = CreatorTargetInterruption(cause, stage: evidence?.0 ?? helperCurrentStageKey,
                                                     modified: evidence?.1 ?? (activeHelperWorkflowID == nil ? false : nil))
        }
        if cause != .transport {
            interruption?.cause = cause
            CreatorTargetAlert.notifyIfInactive(cause, attempt: usbMonitor.target.attempt)
            CreatorTargetAlert.present(cause, attempt: usbMonitor.target.attempt)
        }
        logError("USB attempt \(usbMonitor.target.attempt) interrupted: \(cause.rawValue), stage=\(interruption?.stage ?? "unknown").")
    }

    func finishTargetLoss() {
        guard !awaitingUSBResult, !navigateToFinish, !lossCleanupStarted, let usbMonitor else { return }
        recordTargetLoss()
        lossCleanupStarted = true
        stopHelperWriteSpeedMonitoring()
        beginUSBCreationOperationIfNeeded()
        updateWorkflowCleanupOperation(for: "cleanup_temp")
        helperCurrentStageKey = "cleanup_temp"
        helperStageTitleKey = HelperWorkflowLocalizationKeys.cleanupTempTitle
        helperStatusKey = HelperWorkflowLocalizationKeys.cleanupTempStatus
        navigateToCreationProgress = true
        let source = originalImageURL ?? (isWindowsWorkflow ? sourceAppURL : nil)
        let family: InstallerSourceImageFamily? = isWindowsWorkflow ? .windows : (isLinuxWorkflow ? .linux : nil)
        let detach = !isRawImageWorkflow && source?.pathExtension.lowercased() != "app"
        let temp = tempWorkURL
        let helperOK = helperCleanupSucceeded != false
        DispatchQueue.global(qos: .userInitiated).async {
            var cleaned = helperOK
            if detach, let source {
                cleaned = InstallerSourceImageUnmountRegistry.shared.detachConfirmedSource(source.path, family: family) && cleaned
            }
            if FileManager.default.fileExists(atPath: temp.path) {
                do { try FileManager.default.removeItem(at: temp) }
                catch { cleaned = false }
            }
            let success = cleaned
            DispatchQueue.main.async {
                log("USB interruption cleanup completed: attempt=\(usbMonitor.target.attempt), success=\(success).")
                interruption?.cleaned = success
                usbMonitor.close()
                releaseUSBProcessSleepBlockIfNeeded()
                isProcessing = false
                isHelperWorking = false
                isCancelling = false
                helperOperationFailed = true
                didCancelCreation = false
                navigateToFinish = true
                finishUSBCreationOperationIfNeeded()
            }
        }
    }
}
