import SwiftUI
import AppKit

// Shared installation utilities used by the helper-only flow
extension UniversalInstallationView {
    func showStartCreationAlert() {
        guard usbMonitor?.check(original: true) == true else { return }
        beginUSBCreationOperationIfNeeded()
        guard windowsMacUSBootPreflightRequired else {
            continueStartCreationAlert()
            return
        }

        runWindowsMacUSBootPreflight { ready, message in
            guard usbMonitor?.check(original: true) == true else { return }
            guard ready else {
                errorMessage = message ?? String(localized: "summary.windows.error.helper_refresh_failed", table: "Summary")
                finishUSBCreationOperationIfNeeded()
                return
            }
            continueStartCreationAlert()
        }
    }

    private func continueStartCreationAlert() {
        guard usbMonitor?.check(original: true) == true else { return }
        guard resolveWindowsAutounattendStartReadiness() else {
            finishUSBCreationOperationIfNeeded()
            return
        }

        resolveWindowsAutounattendExistingFileIfNeeded { shouldContinue in
            guard usbMonitor?.check(original: true) == true else { return }
            guard shouldContinue else {
                self.finishUSBCreationOperationIfNeeded()
                return
            }
            self.showConfirmedStartCreationAlert()
        }
    }

    private func showConfirmedStartCreationAlert() {
        guard usbMonitor?.check(original: true) == true else { return }
        guard let drive = targetDrive else {
            finishUSBCreationOperationIfNeeded()
            return
        }
        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.alertStyle = .warning
        if isTargetVolumeSelection {
            alert.messageText = String(
                format: String(localized: "summary.macos.start.alert.volume.title", table: "Summary"),
                drive.name
            )
            alert.informativeText = String(
                format: String(localized: "summary.macos.start.alert.volume.description", table: "Summary"),
                drive.name, drive.device, drive.physicalDriveName
            )
        } else {
            alert.messageText = String(
                format: String(localized: "summary.start.alert.title", table: "Summary"),
                drive.physicalDriveName
            )
            alert.informativeText = String(
                format: String(localized: "summary.start.alert.description", table: "Summary"),
                drive.physicalDriveName, drive.device
            )
        }
        // No default button: erasing the drive must be chosen deliberately, and Escape cancels.
        let eraseButton = alert.addButton(withTitle: String(localized: "summary.start.alert.confirm", table: "Summary"))
        eraseButton.keyEquivalent = ""
        eraseButton.hasDestructiveAction = true
        let cancelButton = alert.addButton(withTitle: String(localized: "summary.action.cancel", table: "Summary"))
        cancelButton.keyEquivalent = "\u{1b}"

        let completionHandler = { (response: NSApplication.ModalResponse) in
            guard !self.isUSBDisconnectedLock else { return }
            guard response == .alertFirstButtonReturn else {
                self.abandonConfirmedStart()
                return
            }
            // The sheet can stay open while the target is unplugged and another
            // disk takes its BSD name, so verify it in the same turn as the start.
            if let reason = self.confirmedTargetBlockReason() {
                self.logError("Start confirmation blocked: target=\(self.targetDrive?.device ?? "none"), reason=\(reason).")
                self.abandonConfirmedStart()
                if !self.isUSBDisconnectedLock {
                    self.usbMonitor?.invalidate(.identity)
                }
                return
            }
            withAnimation(.easeInOut(duration: 0.2)) {
                self.navigateToCreationProgress = true
            }
            self.startCreationProcessEntry()
        }

        if let window = NSApp.windows.first {
            alert.beginSheetModal(for: window, completionHandler: completionHandler)
        } else {
            let response = alert.runModal()
            completionHandler(response)
        }
    }

    private func abandonConfirmedStart() {
        if isWindowsWorkflow {
            windowsAutounattendConfiguration.existingFileDecision = nil
            persistWindowsAutounattendConfiguration()
        }
        finishUSBCreationOperationIfNeeded()
    }

    /// Compares the physical parent with the registry identity verified at the
    /// analysis handoff. Replugging the same disk also changes this identity.
    private func confirmedTargetBlockReason() -> String? {
        if usbMonitor?.check(original: true) != true || isUSBDisconnectedLock {
            return "disconnect detected"
        }
        guard let drive = targetDrive,
              let expectedParent = targetDriveIdentity?.components(separatedBy: ":").first else {
            return "target identity unavailable"
        }
        let wholeDisk = USBDriveLogic.wholeDiskName(from: drive.device)
        let currentParent = USBDiscoveryRegistryProbe.media(named: wholeDisk).map { String($0.identity) }
        guard currentParent == expectedParent else {
            return "identity changed (expected=\(expectedParent), current=\(currentParent ?? "none"))"
        }
        return nil
    }

    var creationLogWorkflow: AppLogging.Workflow {
        if isWindowsWorkflow { return .windows }
        if isLinuxWorkflow { return linuxFlowContext?.isRawImageSelection == true ? .raw : .linux }
        if isPPC { return .ppc }
        if isMavericks { return .mavericks }
        if isRestoreLegacy { return .legacyRestore }
        if isCatalina { return .catalina }
        if isSierra { return .sierra }
        return .macos
    }

    func log(_ message: String, category: String = "Installation") {
        AppLogging.info(message, stage: .usb, workflow: creationLogWorkflow)
    }

    func logError(_ message: String, category: String = "Installation") {
        AppLogging.error(message, stage: .usb, workflow: creationLogWorkflow)
    }

    func resetFlowToStartImmediately() {
        NotificationCenter.default.post(name: .macUSBResetToStart, object: nil)
        isTabLocked = false
        rootIsActive = false
    }

    func returnToAnalysisViewPreservingSelection() {
        usbMonitor?.close()
        isTabLocked = false
        rootIsActive = false
    }

    func showCreationProgressCancelAlert() {
        guard !transportPending, !isUSBDisconnectedLock, !navigateToFinish else { return }
        guard !isWindowsMacUSBootCancellationBlocked else {
            log(
                "Cancellation confirmation skipped: the macUSBoot stage cannot be interrupted.",
                category: "WindowsInstallFlow"
            )
            return
        }

        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.alertStyle = .warning
        alert.messageText = String(localized: "creator.cancel.alert.title", table: "Creator")
        alert.informativeText = String(localized: "creator.cancel.alert.description", table: "Creator")
        alert.addButton(withTitle: String(localized: "creator.action.continue", table: "Creator"))
        let stopButton = alert.addButton(withTitle: String(localized: "creator.action.stop", table: "Creator"))
        stopButton.hasDestructiveAction = true

        let completionHandler = { (response: NSApplication.ModalResponse) in
            guard response == .alertSecondButtonReturn else { return }
            guard !self.isWindowsMacUSBootCancellationBlocked else {
                self.log(
                    "Cancellation confirmation rejected: the helper entered the non-cancellable macUSBoot stage.",
                    category: "WindowsInstallFlow"
                )
                return
            }

            withAnimation(.easeInOut(duration: 0.35)) {
                self.isCancelling = true
            }
            self.performCancellationAndNavigateToFinish()
        }

        if let window = NSApp.windows.first {
            alert.beginSheetModal(for: window, completionHandler: completionHandler)
        } else {
            let response = alert.runModal()
            completionHandler(response)
        }
    }

    func performCancellationAndNavigateToFinish() {
        guard !transportPending, !isUSBDisconnectedLock, !navigateToFinish else { return }
        guard !isWindowsMacUSBootCancellationBlocked else {
            cancellationRequestedBeforeWorkflowStart = false
            withAnimation(.easeInOut(duration: 0.2)) {
                isCancelling = false
            }
            log(
                "Cancellation request skipped: the macUSBoot stage cannot be interrupted.",
                category: "WindowsInstallFlow"
            )
            return
        }


        if activeHelperWorkflowID == nil {
            cancellationRequestedBeforeWorkflowStart = true
            return
        }

        cancelHelperWorkflowIfNeeded { cancellationAccepted in
            DispatchQueue.main.async {
                if cancellationAccepted {
                    self.log(
                        "Helper accepted cancellation; waiting for the final workflow result.",
                        category: self.isWindowsWorkflow ? "WindowsInstallFlow" : "Installation"
                    )
                } else {
                    self.cancellationRequestedBeforeWorkflowStart = false
                    withAnimation(.easeInOut(duration: 0.2)) {
                        self.isCancelling = false
                    }
                    self.log(
                        "Helper rejected cancellation; the workflow remains active.",
                        category: self.isWindowsWorkflow ? "WindowsInstallFlow" : "Installation"
                    )
                }
            }
        }
    }

    var isWindowsMacUSBootCancellationBlocked: Bool {
        isWindowsWorkflow
            && helperCurrentStageKey == CreationProgressWindowsMapping.installMacUSBootStageKey
    }

    func completeCancellationFlow() {
        guard !navigateToFinish else { return }
        if usbMonitor?.loss != nil { finishTargetLoss(); return }
        log("Workflow cancelled; opening the finish screen.")
        if let token = usbProcessSleepBlockToken {
            SystemSleepBlocker.shared.end(token)
            usbProcessSleepBlockToken = nil
        }
        withAnimation(.easeInOut(duration: 0.4)) {
            didCancelCreation = true
            cancellationRequestedBeforeWorkflowStart = false
            helperOperationFailed = false
            isProcessing = false
            isHelperWorking = false
            isCancelling = false
            navigateToFinish = true
        }
        finishUSBCreationOperationIfNeeded()
    }
}
