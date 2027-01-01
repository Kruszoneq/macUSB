import Foundation
import SwiftUI

extension UniversalInstallationView {
    private func acquireUSBProcessSleepBlockIfNeeded() {
        guard usbProcessSleepBlockToken == nil else { return }
        usbProcessSleepBlockToken = SystemSleepBlocker.shared.begin(
            reason: "USB creation",
            loggingStage: .usb,
            loggingWorkflow: creationLogWorkflow
        )
    }

    func releaseUSBProcessSleepBlockIfNeeded() {
        guard let token = usbProcessSleepBlockToken else { return }
        SystemSleepBlocker.shared.end(token)
        usbProcessSleepBlockToken = nil
    }

    func startCreationProcessEntry() {
        if isLinuxWorkflow {
            startLinuxCreationProcessWithHelper()
            return
        }
        if isWindowsWorkflow {
            startWindowsCreationProcessWithHelper()
            return
        }
        startCreationProcessWithHelper()
    }

    func startCreationProcessWithHelper() {
        guard usbMonitor?.check(original: true) == true else { return }
        guard let drive = targetDrive else {
            navigateToCreationProgress = false
            errorMessage = String(localized: "creator.error.target_missing", table: "Creator")
            finishUSBCreationOperationIfNeeded()
            return
        }

        acquireUSBProcessSleepBlockIfNeeded()
        usbProcessStartedAt = Date()

        withAnimation(.easeInOut(duration: 0.4)) {
            isTabLocked = true
            isProcessing = true
        }

        processingTitle = String(localized: "creator.progress.preparing.title", table: "Creator")
        processingSubtitle = String(localized: "creator.progress.preparing.description", table: "Creator")
        isHelperWorking = false
        errorMessage = ""
        workflowResultDetailMessage = nil
        workflowResultErrorPresentation = nil
        navigateToFinish = false
        didCancelCreation = false
        cancellationRequestedBeforeWorkflowStart = false
        helperOperationFailed = false
        processingIcon = "lock.shield.fill"
        isCancelled = false
        helperProgressPercent = 0
        helperStageTitleKey = HelperWorkflowLocalizationKeys.startingTitle
        helperStatusKey = HelperWorkflowLocalizationKeys.startingStatus
        helperCurrentStageKey = ""
        helperWriteSpeedText = "- MB/s"
        helperCopyProgressPercent = 0
        helperCopiedBytes = 0
        helperTransferStageTotals = [:]
        helperTransferBaselineBytes = -1
        helperTransferStageForBaseline = ""
        helperTransferMonitorFailureCount = 0
        helperTransferMonitorFailureStageKey = ""
        helperTransferFallbackBytes = 0
        helperTransferFallbackStageKey = ""
        helperTransferFallbackLastSampleAt = nil
        helperTransferMonitoringRequestedBSDName = ""
        helperTransferMonitoringWholeDiskBSDName = ""
        helperTransferMonitoringTargetVolumePath = ""
        helperTransferMonitoringLastKnownPath = ""
        MenuState.shared.updateDebugCopiedData(bytes: 0)
        stopHelperWriteSpeedMonitoring()

        do {
            try preflightTargetVolumeWriteAccess(drive.url)
        } catch {
            guard usbMonitor?.loss == nil else { return }
            logError("Target volume write preflight failed: name=\(DiagnosticPath.name(drive.url)), error=\(error.localizedDescription)")
            if cancellationRequestedBeforeWorkflowStart {
                completeCancellationFlow()
                return
            }
            releaseUSBProcessSleepBlockIfNeeded()
            withAnimation {
                isProcessing = false
                isHelperWorking = false
                isTabLocked = false
                navigateToCreationProgress = false
                startUSBMonitoring()
                stopHelperWriteSpeedMonitoring()
                usbProcessStartedAt = nil
                errorMessage = error.localizedDescription
            }
            finishUSBCreationOperationIfNeeded()
            return
        }

        HelperServiceManager.shared.ensureReadyForPrivilegedWork { ready, failureReason in
            guard usbMonitor?.check(original: true) == true else { return }
            guard ready else {
                logError("Helper readiness check failed: \(failureReason ?? "no details")")
                if cancellationRequestedBeforeWorkflowStart {
                    completeCancellationFlow()
                    return
                }
                releaseUSBProcessSleepBlockIfNeeded()
                withAnimation {
                    isProcessing = false
                    isHelperWorking = false
                    isTabLocked = false
                    navigateToCreationProgress = false
                    startUSBMonitoring()
                    stopHelperWriteSpeedMonitoring()
                    usbProcessStartedAt = nil
                    errorMessage = failureReason ?? String(localized: "creator.error.helper_not_ready", table: "Creator")
                }
                finishUSBCreationOperationIfNeeded()
                return
            }

            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    guard usbMonitor?.check(original: true) == true else { return }
                    try FileManager.default.createDirectory(at: tempWorkURL, withIntermediateDirectories: true)
                    var workflowRequest = try prepareHelperWorkflowRequest(for: drive)
                    if !isWindowsWorkflow && !isLinuxWorkflow {
                        log("Workflow selected: kind=\(workflowRequest.workflowKind.rawValue), source=\(DiagnosticPath.name(workflowRequest.sourceAppPath)), target=\(workflowRequest.targetBSDName), preformat=\(workflowRequest.needsPreformat), catalina=\(workflowRequest.isCatalina), sierra=\(workflowRequest.isSierra).")
                    }
                    let transferTotals = calculateTransferStageTotals(for: workflowRequest)
                    DispatchQueue.main.async {
                        guard usbMonitor?.check(original: true) == true else { return }
                        helperTransferMonitoringRequestedBSDName = workflowRequest.targetBSDName
                        helperTransferMonitoringWholeDiskBSDName = extractWholeDiskName(from: workflowRequest.targetBSDName)
                        helperTransferMonitoringTargetVolumePath = workflowRequest.targetVolumePath
                        helperTransferMonitoringLastKnownPath = workflowRequest.targetVolumePath

                        withAnimation {
                            isProcessing = false
                            isHelperWorking = true
                            helperProgressPercent = 0
                            helperStageTitleKey = HelperWorkflowLocalizationKeys.startingTitle
                            helperStatusKey = HelperWorkflowLocalizationKeys.initializingStatus
                            helperTransferStageTotals = transferTotals
                        }

                        let failWorkflowStart: (String) -> Void = { message in
                            activeHelperWorkflowID = nil
                            if cancellationRequestedBeforeWorkflowStart {
                                completeCancellationFlow()
                                return
                            }
                            logError("Helper workflow start failed: \(message)")
                            releaseUSBProcessSleepBlockIfNeeded()
                            withAnimation {
                                isProcessing = false
                                isHelperWorking = false
                                isTabLocked = false
                                navigateToCreationProgress = false
                                startUSBMonitoring()
                                stopHelperWriteSpeedMonitoring()
                                usbProcessStartedAt = nil
                                errorMessage = message
                            }
                            finishUSBCreationOperationIfNeeded()
                        }

                        func startHelperWorkflow(_ allowCompatibilityRecovery: Bool) {
                            guard let usbMonitor, usbMonitor.check(original: true),
                                  workflowRequest.targetBSDName == usbMonitor.target.disk,
                                  usbMonitor.target.volume == nil || (!workflowRequest.needsPreformat && workflowRequest.targetVolumePath == usbMonitor.target.volume?.path)
                            else { self.usbMonitor?.invalidate(.identity); return }
                            awaitingUSBResult = true
                            PrivilegedOperationClient.shared.startWorkflow(
                                monitor: usbMonitor,
                                onTransportLoss: {
                                    transportPending = true
                                    isCancelling = true
                                    if interruption == nil {
                                        interruption = CreatorTargetInterruption(.transport, stage: helperCurrentStageKey, modified: nil)
                                    }
                                    logError("USB helper transport lost. Waiting for terminal status.")
                                },
                                onTimeout: {
                                    DispatchQueue.main.async {
                                        guard awaitingUSBResult, !navigateToFinish else { return }
                                        CreatorTargetAlert.waiting(usbMonitor.target.attempt)
                                    }
                                },
                                request: workflowRequest,
                                logWorkflow: creationLogWorkflow,
                                onEvent: { event in
                                    guard !transportPending, usbMonitor.loss == nil, event.workflowID == activeHelperWorkflowID else { return }
                                    if shouldIgnoreLinuxMountGuardStageEvent(event) {
                                        return
                                    }

                                    let normalizedStageKey = canonicalStageKeyForPresentation(event.stageKey)
                                    let previousStageKey = helperCurrentStageKey
                                    helperCurrentStageKey = normalizedStageKey
                                    updateWorkflowCleanupOperation(for: normalizedStageKey)
                                    if isLinuxWorkflow, previousStageKey != normalizedStageKey {
                                        log(
                                            "Stage transition: \(previousStageKey.isEmpty ? "<start>" : previousStageKey) -> \(normalizedStageKey)",
                                            category: "LinuxInstallFlow"
                                        )
                                    }
                                    if isWindowsWorkflow, previousStageKey != normalizedStageKey {
                                        log(
                                            "Stage transition: \(previousStageKey.isEmpty ? "<start>" : previousStageKey) -> \(normalizedStageKey)",
                                            category: "WindowsInstallFlow"
                                        )
                                    }
                                    if !isLinuxWorkflow && !isWindowsWorkflow && previousStageKey != normalizedStageKey {
                                        log("Stage transition: \(previousStageKey.isEmpty ? "<start>" : previousStageKey) -> \(normalizedStageKey)")
                                    }
                                    helperProgressPercent = max(helperProgressPercent, min(event.percent, 100))
                                    if let localization = HelperWorkflowLocalizationKeys.presentation(for: normalizedStageKey) {
                                        helperStageTitleKey = localization.titleKey
                                        helperStatusKey = event.statusKey
                                    } else {
                                        helperStageTitleKey = event.stageTitleKey
                                        helperStatusKey = event.statusKey
                                    }

                                    if isWindowsWorkflow {
                                        updateWindowsCopyProgressFromHelperPercent(
                                            stageKey: normalizedStageKey,
                                            overallPercent: event.percent
                                        )
                                    } else {
                                        handleTransferStageTransition(
                                            from: previousStageKey,
                                            to: normalizedStageKey,
                                            drive: drive
                                        )

                                        if isFormattingHelperStage(normalizedStageKey) {
                                            helperWriteSpeedText = "- MB/s"
                                        } else if isFormattingHelperStage(previousStageKey) {
                                            sampleHelperStageMetrics(for: drive)
                                        }
                                    }
                                },
                                onCompletion: { result in
                                    guard result.workflowID == activeHelperWorkflowID else { return }

                                    awaitingUSBResult = false
                                    activeHelperWorkflowID = nil
                                    isHelperWorking = false
                                    stopHelperWriteSpeedMonitoring()
                                    finishWorkflowCleanupOperationIfNeeded()

                                    helperCleanupSucceeded = result.cleanupSucceeded
                                    log("Helper terminal result: execution=\(result.workflowID), stage=\(result.interruptionStage ?? helperCurrentStageKey), modified=\(result.mayHaveWritten), cleanup=\(String(describing: result.cleanupSucceeded)).")
                                    if let loss = result.loss {
                                        if interruption == nil || interruption?.modified == nil {
                                            interruption = CreatorTargetInterruption(usbMonitor.loss ?? loss, stage: result.interruptionStage ?? helperCurrentStageKey,
                                                                                    modified: result.mayHaveWritten)
                                        }
                                        usbMonitor.invalidate(loss)
                                    }
                                    if transportPending { usbMonitor.invalidate(.transport) }
                                    if !usbMonitor.check(), interruption == nil {
                                        interruption = CreatorTargetInterruption(usbMonitor.loss ?? .identity, stage: helperCurrentStageKey,
                                                                                modified: result.mayHaveWritten)
                                    }
                                    guard usbMonitor.check() else { finishTargetLoss(); return }
                                    if result.isUserCancelled || isCancelled {
                                        completeCancellationFlow()
                                        return
                                    }
                                    if handleMacOSCreateInstallMediaVerificationResult(result) {
                                        return
                                    }

                                    if shouldPromptLinuxForceUnmountAlert(for: result) {
                                        showLinuxForceUnmountAlert(
                                            onForce: {
                                                workflowResultDetailMessage = nil
                                                workflowResultErrorPresentation = nil
                                                let forcedRequest = makeLinuxForceUnmountRequest(from: workflowRequest)
                                                workflowRequest = forcedRequest
                                                helperStageTitleKey = HelperWorkflowLocalizationKeys.startingTitle
                                                helperStatusKey = HelperWorkflowLocalizationKeys.initializingStatus
                                                helperCurrentStageKey = ""
                                                helperProgressPercent = 0
                                                helperCopyProgressPercent = 0
                                                helperWriteSpeedText = "- MB/s"
                                                withAnimation {
                                                    isHelperWorking = true
                                                }
                                                log("User approved forced target unmount.", category: "LinuxInstallFlow")
                                                startHelperWorkflow(true)
                                            },
                                            onCancel: {
                                                workflowResultDetailMessage = String(localized: "creator.unmount.cancelled.description", table: "Creator")
                                                log("User declined forced target unmount.", category: "LinuxInstallFlow")
                                                performLinuxUnmountDeclinedCleanupAndCancel()
                                            }
                                        )
                                        return
                                    }
                                    if shouldPromptWindowsForceUnmountAlert(for: result) {
                                        showWindowsForceUnmountAlert(
                                            onForce: {
                                                workflowResultDetailMessage = nil
                                                workflowResultErrorPresentation = nil
                                                let forcedRequest = makeWindowsForceUnmountRequest(from: workflowRequest)
                                                workflowRequest = forcedRequest
                                                helperStageTitleKey = HelperWorkflowLocalizationKeys.startingTitle
                                                helperStatusKey = HelperWorkflowLocalizationKeys.initializingStatus
                                                helperCurrentStageKey = ""
                                                helperProgressPercent = 0
                                                helperCopyProgressPercent = 0
                                                helperWriteSpeedText = "- MB/s"
                                                withAnimation {
                                                    isHelperWorking = true
                                                }
                                                log("User approved forced target unmount.", category: "WindowsInstallFlow")
                                                startHelperWorkflow(true)
                                            },
                                            onCancel: {
                                                workflowResultDetailMessage = String(localized: "creator.unmount.cancelled.description", table: "Creator")
                                                log("User declined forced target unmount.", category: "WindowsInstallFlow")
                                                performWindowsUnmountDeclinedCleanupAndCancel()
                                            }
                                        )
                                        return
                                    }

                                    helperOperationFailed = !result.success
                                    if result.success {
                                        workflowResultDetailMessage = nil
                                        workflowResultErrorPresentation = nil
                                    } else if isLinuxWorkflow {
                                        workflowResultDetailMessage = nil
                                        workflowResultErrorPresentation = LinuxWorkflowErrorMapper.presentation(for: result)
                                    } else if let macUSBootMessage = windowsMacUSBootErrorMessage(for: result) {
                                        workflowResultDetailMessage = macUSBootMessage
                                        workflowResultErrorPresentation = nil
                                    } else if let copyErrorKey = windowsCopyErrorKey(for: result) {
                                        workflowResultDetailMessage = copyErrorKey
                                        workflowResultErrorPresentation = nil
                                    } else {
                                        workflowResultDetailMessage = result.errorMessage
                                        workflowResultErrorPresentation = nil
                                    }

                                    if !result.success, let errorMessageText = result.errorMessage {
                                        logError("Helper workflow failed: \(errorMessageText)")
                                    }
                                    if !isLinuxWorkflow && !isWindowsWorkflow {
                                        log("Workflow finished: success=\(result.success), cancelled=\(result.isUserCancelled), failedStage=\(result.failedStage ?? "none")")
                                    }
                                    if isLinuxWorkflow {
                                        log(
                                            "Workflow finished: success=\(result.success), cancelled=\(result.isUserCancelled), failedStage=\(result.failedStage ?? "none"), errorCode=\(result.errorCode.map(String.init) ?? "none").",
                                            category: "LinuxInstallFlow"
                                        )
                                    }
                                    if isWindowsWorkflow {
                                        log(
                                            "Workflow finished: success=\(result.success), cancelled=\(result.isUserCancelled), failedStage=\(result.failedStage ?? "none"), errorCode=\(result.errorCode.map(String.init) ?? "none").",
                                            category: "WindowsInstallFlow"
                                        )
                                    }

                                    releaseUSBProcessSleepBlockIfNeeded()
                                    withAnimation {
                                        navigateToFinish = true
                                    }
                                    finishUSBCreationOperationIfNeeded()
                                },
                                onStartError: { message in
                                    awaitingUSBResult = false
                                    guard usbMonitor.check(original: true) else { finishTargetLoss(); return }
                                    guard allowCompatibilityRecovery, message == "usb.target.incompatible" else {
                                        failWorkflowStart(message == "usb.target.incompatible" ? String(localized: "summary.windows.error.helper_refresh_failed", table: "Summary") : message)
                                        return
                                    }

                                    log("Helper IPC contract mismatch detected; reloading the helper.")
                                    helperStageTitleKey = HelperWorkflowLocalizationKeys.startingTitle
                                    helperStatusKey = HelperWorkflowLocalizationKeys.startingStatus

                                    HelperServiceManager.shared.forceReloadForIPCContractMismatch { ready, recoveryMessage in
                                        guard usbMonitor.check(original: true) else { return }
                                        guard ready else {
                                            failWorkflowStart(recoveryMessage ?? String(localized: "summary.windows.error.helper_refresh_failed", table: "Summary"))
                                            return
                                        }

                                        helperStageTitleKey = HelperWorkflowLocalizationKeys.startingTitle
                                        helperStatusKey = HelperWorkflowLocalizationKeys.startingStatus
                                        startHelperWorkflow(false)
                                    }
                                },
                                onStarted: { workflowID in
                                    activeHelperWorkflowID = workflowID
                                    if usbMonitor.loss != nil { PrivilegedOperationClient.shared.invalidateTarget(workflowID); return }
                                    if cancellationRequestedBeforeWorkflowStart {
                                        cancelHelperWorkflowIfNeeded { cancellationAccepted in
                                            if cancellationAccepted {
                                                log(
                                                    "Helper accepted pending cancellation; waiting for the final workflow result.",
                                                    category: isWindowsWorkflow ? "WindowsInstallFlow" : "Installation"
                                                )
                                            } else {
                                                cancellationRequestedBeforeWorkflowStart = false
                                                withAnimation(.easeInOut(duration: 0.2)) {
                                                    isCancelling = false
                                                }
                                                log(
                                                    "Helper rejected pending cancellation; the workflow remains active.",
                                                    category: isWindowsWorkflow ? "WindowsInstallFlow" : "Installation"
                                                )
                                            }
                                        }
                                        return
                                    }
                                    helperStageTitleKey = HelperWorkflowLocalizationKeys.startingTitle
                                    helperStatusKey = HelperWorkflowLocalizationKeys.initializingStatus
                                    helperCurrentStageKey = ""
                                    helperCopyProgressPercent = 0
                                    helperCopiedBytes = 0
                                    helperTransferBaselineBytes = -1
                                    helperTransferStageForBaseline = ""
                                    helperTransferMonitorFailureCount = 0
                                    helperTransferMonitorFailureStageKey = ""
                                    helperTransferFallbackBytes = 0
                                    helperTransferFallbackStageKey = ""
                                    helperTransferFallbackLastSampleAt = nil
                                    helperTransferMonitoringRequestedBSDName = workflowRequest.targetBSDName
                                    helperTransferMonitoringWholeDiskBSDName = extractWholeDiskName(from: workflowRequest.targetBSDName)
                                    helperTransferMonitoringTargetVolumePath = workflowRequest.targetVolumePath
                                    helperTransferMonitoringLastKnownPath = workflowRequest.targetVolumePath
                                    MenuState.shared.updateDebugCopiedData(bytes: 0)
                                    startHelperWriteSpeedMonitoring(for: drive)
                                    log("Helper workflow submitted: \(workflowID)")
                                }
                            )
                        }

                        startHelperWorkflow(true)
                    }
                } catch {
                    DispatchQueue.main.async {
                        guard usbMonitor?.loss == nil else { return }
                        logError("Helper workflow request preparation failed: \(error.localizedDescription)")
                        if cancellationRequestedBeforeWorkflowStart {
                            completeCancellationFlow()
                            return
                        }
                        releaseUSBProcessSleepBlockIfNeeded()
                        withAnimation {
                            isProcessing = false
                            isHelperWorking = false
                            isTabLocked = false
                            navigateToCreationProgress = false
                            startUSBMonitoring()
                            stopHelperWriteSpeedMonitoring()
                            usbProcessStartedAt = nil
                            errorMessage = error.localizedDescription
                        }
                        finishUSBCreationOperationIfNeeded()
                    }
                }
            }
        }
    }

    private func prepareHelperWorkflowRequest(for drive: USBDrive) throws -> HelperWorkflowRequestPayload {
        if isLinuxWorkflow {
            return try prepareLinuxHelperWorkflowRequest(for: drive)
        }
        if isWindowsWorkflow {
            return prepareWindowsHelperWorkflowRequest(for: drive)
        }

        let fileManager = FileManager.default
        let requesterUID = Int(getuid())

        let canReuseMacOSVolume = !isPPC
            && !drive.isWholeDiskTarget
            && drive.partitionScheme == .gpt
            && drive.fileSystemFormat == .hfsPlus
        let shouldPreformat = !isPPC && !canReuseMacOSVolume
        let preparedTargetLabel = shouldPreformat ? "mac_USB" : drive.url.lastPathComponent
        let helperTargetBSDName = resolveHelperTargetBSDName(for: drive)

        if isRestoreLegacy {
            let sourceESD = sourceAppURL.appendingPathComponent("Contents/SharedSupport/InstallESD.dmg")
            guard fileManager.fileExists(atPath: sourceESD.path) else {
                throw NSError(
                    domain: "macUSB",
                    code: 404,
                    userInfo: [NSLocalizedDescriptionKey: String(localized: "creator.macos.error.install_esd_missing", table: "Creator")]
                )
            }

            return HelperWorkflowRequestPayload(
                workflowKind: .legacyRestore,
                systemName: systemName,
                sourceAppPath: sourceAppURL.path,
                originalImagePath: nil,
                tempWorkPath: tempWorkURL.path,
                targetVolumePath: drive.url.path,
                targetBSDName: helperTargetBSDName,
                targetLabel: preparedTargetLabel,
                needsPreformat: shouldPreformat,
                isCatalina: false,
                isSierra: false,
                needsCodesign: false,
                requiresApplicationPathArg: false,
                requesterUID: requesterUID,
                linuxForceUnmount: false,
                windowsForceUnmount: false,
                windowsMountedSourcePath: nil
            )
        }

        if isMavericks {
            let sourceImage = originalImageURL ?? sourceAppURL
            guard fileManager.fileExists(atPath: sourceImage.path) else {
                throw NSError(
                    domain: "macUSB",
                    code: 404,
                    userInfo: [NSLocalizedDescriptionKey: String(localized: "creator.macos.error.source_image_missing", table: "Creator")]
                )
            }

            return HelperWorkflowRequestPayload(
                workflowKind: .mavericks,
                systemName: systemName,
                sourceAppPath: sourceAppURL.path,
                originalImagePath: sourceImage.path,
                tempWorkPath: tempWorkURL.path,
                targetVolumePath: drive.url.path,
                targetBSDName: helperTargetBSDName,
                targetLabel: preparedTargetLabel,
                needsPreformat: shouldPreformat,
                isCatalina: false,
                isSierra: false,
                needsCodesign: false,
                requiresApplicationPathArg: false,
                requesterUID: requesterUID,
                linuxForceUnmount: false,
                windowsForceUnmount: false,
                windowsMountedSourcePath: nil
            )
        }

        if isPPC {
            return HelperWorkflowRequestPayload(
                workflowKind: .ppc,
                systemName: systemName,
                sourceAppPath: sourceAppURL.path,
                originalImagePath: originalImageURL?.path,
                tempWorkPath: tempWorkURL.path,
                targetVolumePath: drive.url.path,
                targetBSDName: helperTargetBSDName,
                targetLabel: drive.url.lastPathComponent,
                needsPreformat: false,
                isCatalina: false,
                isSierra: false,
                needsCodesign: false,
                requiresApplicationPathArg: false,
                requesterUID: requesterUID,
                linuxForceUnmount: false,
                windowsForceUnmount: false,
                windowsMountedSourcePath: nil
            )
        }

        return HelperWorkflowRequestPayload(
            workflowKind: .standard,
            systemName: systemName,
            sourceAppPath: sourceAppURL.path,
            originalImagePath: originalImageURL?.path,
            tempWorkPath: tempWorkURL.path,
            targetVolumePath: drive.url.path,
            targetBSDName: helperTargetBSDName,
            targetLabel: preparedTargetLabel,
            needsPreformat: shouldPreformat,
            isCatalina: isCatalina,
            isSierra: isSierra,
            needsCodesign: needsCodesign,
            requiresApplicationPathArg: isLegacySystem || isSierra,
            requesterUID: requesterUID,
            linuxForceUnmount: false,
            windowsForceUnmount: false,
            windowsMountedSourcePath: nil,
            createInstallMediaVerification: createInstallMediaVerificationRequestPayload
        )
    }

    func resolveHelperTargetBSDName(for drive: USBDrive) -> String {
        // Never redirect consent through a newly resolved APFS store.
        USBDriveLogic.wholeDiskName(from: drive.device)
    }

    private func preflightTargetVolumeWriteAccess(_ volumeURL: URL) throws {
        guard let usbMonitor, usbMonitor.check(original: true) else { throw USBTargetLoss.identity }
        guard let volume = usbMonitor.target.volume else { return }
        // Check access without creating or removing anything on a pathname.
        let fd = open(volumeURL.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw POSIXError(.EACCES) }
        defer { close(fd) }
        guard volume.path == volumeURL.path,
              usbMonitor.target.mountedBSD(volume.path, descriptor: fd) == volume.bsd,
              usbMonitor.check(original: true) else {
            usbMonitor.invalidate(.identity)
            throw USBTargetLoss.identity
        }
        guard faccessat(fd, ".", W_OK, 0) == 0 else {
            throw NSError(domain: "macUSB", code: Int(errno), userInfo: [
                NSLocalizedDescriptionKey: String(localized: "creator.error.target_write_permission", table: "Creator")
            ])
        }
    }

    func cancelHelperWorkflowIfNeeded(completion: @escaping (Bool) -> Void) {
        guard let workflowID = activeHelperWorkflowID else {
            releaseUSBProcessSleepBlockIfNeeded()
            completion(true)
            return
        }

        log("Sending helper workflow cancellation request: \(workflowID)")

        PrivilegedOperationClient.shared.cancelWorkflow(workflowID) { cancelled, errorMessage in
            guard cancelled else {
                if let errorMessage {
                    logError(
                        "Helper workflow cancellation request failed: \(errorMessage)",
                        category: "Installation"
                    )
                }
                completion(false)
                return
            }

            log("Helper accepted cancellation; waiting for the final workflow result.")
            completion(true)
        }
    }

    private func startHelperWriteSpeedMonitoring(for drive: USBDrive) {
        let preservedRequestedBSD = helperTransferMonitoringRequestedBSDName
        let preservedWholeDisk = helperTransferMonitoringWholeDiskBSDName
        let preservedTargetPath = helperTransferMonitoringTargetVolumePath
        let preservedLastKnownPath = helperTransferMonitoringLastKnownPath

        stopHelperWriteSpeedMonitoring(resetText: false)
        helperCurrentStageKey = ""
        helperWriteSpeedText = "- MB/s"
        helperCopyProgressPercent = 0
        helperCopiedBytes = 0
        helperTransferBaselineBytes = -1
        helperTransferStageForBaseline = ""
        helperTransferMonitorFailureCount = 0
        helperTransferMonitorFailureStageKey = ""
        helperTransferFallbackBytes = 0
        helperTransferFallbackStageKey = ""
        helperTransferFallbackLastSampleAt = nil
        helperTransferMonitoringRequestedBSDName = preservedRequestedBSD
        helperTransferMonitoringWholeDiskBSDName = preservedWholeDisk
        helperTransferMonitoringTargetVolumePath = preservedTargetPath
        helperTransferMonitoringLastKnownPath = preservedLastKnownPath
        MenuState.shared.updateDebugCopiedData(bytes: 0)

        helperWriteSpeedTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { _ in
            sampleHelperStageMetrics(for: drive)
        }
    }

    func stopHelperWriteSpeedMonitoring(resetText: Bool = true) {
        helperWriteSpeedTimer?.invalidate()
        helperWriteSpeedTimer = nil
        helperWriteSpeedSampleInFlight = false
        helperCurrentStageKey = ""
        helperCopyProgressPercent = 0
        helperCopiedBytes = 0
        helperTransferBaselineBytes = -1
        helperTransferStageForBaseline = ""
        helperTransferMonitorFailureCount = 0
        helperTransferMonitorFailureStageKey = ""
        helperTransferFallbackBytes = 0
        helperTransferFallbackStageKey = ""
        helperTransferFallbackLastSampleAt = nil
        helperTransferMonitoringRequestedBSDName = ""
        helperTransferMonitoringWholeDiskBSDName = ""
        helperTransferMonitoringTargetVolumePath = ""
        helperTransferMonitoringLastKnownPath = ""
        MenuState.shared.updateDebugCopiedData(bytes: 0)
        if resetText {
            helperWriteSpeedText = "- MB/s"
        }
    }

    private func sampleHelperStageMetrics(for drive: USBDrive) {
        guard isHelperWorking else { return }
        guard !helperCurrentStageKey.isEmpty else { return }
        let monitoredWholeDisk = helperTransferMonitoringWholeDiskBSDName.isEmpty
            ? extractWholeDiskName(from: drive.device)
            : helperTransferMonitoringWholeDiskBSDName

        sampleHelperWriteSpeed(for: monitoredWholeDisk)
        // Windows uses helper-reported determinate progress for copy/split stages,
        // so skip speed-based transfer fallback updates that could overwrite it.
        if isWindowsWorkflow {
            return
        }
        sampleHelperTransferProgress(stageKey: helperCurrentStageKey)
    }

    private func sampleHelperWriteSpeed(for wholeDisk: String) {
        guard isHelperWorking else { return }
        guard !helperCurrentStageKey.isEmpty else { return }
        guard !isFormattingHelperStage(helperCurrentStageKey) else {
            helperWriteSpeedText = "- MB/s"
            return
        }
        guard !helperWriteSpeedSampleInFlight else { return }
        helperWriteSpeedSampleInFlight = true

        DispatchQueue.global(qos: .utility).async {
            let measured = fetchWriteSpeedMBps(for: wholeDisk)
            DispatchQueue.main.async {
                helperWriteSpeedSampleInFlight = false
                guard isHelperWorking else { return }
                if let measured {
                    helperWriteSpeedText = String(format: "%.2f MB/s", measured)
                } else {
                    helperWriteSpeedText = "- MB/s"
                }
            }
        }
    }

    private func sampleHelperTransferProgress(stageKey: String) {
        guard isHelperWorking else { return }
        guard isTransferTrackedStage(stageKey) else {
            helperCopyProgressPercent = 0
            helperCopiedBytes = 0
            helperTransferMonitorFailureCount = 0
            helperTransferMonitorFailureStageKey = ""
            helperTransferFallbackBytes = 0
            helperTransferFallbackStageKey = ""
            helperTransferFallbackLastSampleAt = nil
            MenuState.shared.updateDebugCopiedData(bytes: 0)
            return
        }

        guard let totalBytes = helperTransferStageTotals[stageKey], totalBytes > 0 else {
            helperCopyProgressPercent = 0
            helperCopiedBytes = 0
            recordTransferMonitorFailure(
                stageKey: stageKey,
                reason: "brak rozmiaru danych źródłowych dla etapu transferu",
                totalBytes: nil
            )
            MenuState.shared.updateDebugCopiedData(bytes: 0)
            return
        }

        let measuredSpeed = currentMeasuredWriteSpeedMBps()

        guard measuredSpeed != nil else {
            recordTransferMonitorFailure(
                stageKey: stageKey,
                reason: "brak próbki prędkości zapisu (fallback speed-based)",
                totalBytes: totalBytes
            )
            advanceTransferUsingSpeedEstimate(
                stageKey: stageKey,
                totalBytes: totalBytes,
                measuredSpeedMBps: nil
            )
            return
        }

        recordTransferMonitorRecoveryIfNeeded(stageKey: stageKey)
        advanceTransferUsingSpeedEstimate(
            stageKey: stageKey,
            totalBytes: totalBytes,
            measuredSpeedMBps: measuredSpeed
        )
    }

    private func handleTransferStageTransition(from previousStage: String, to currentStage: String, drive: USBDrive) {
        guard previousStage != currentStage else { return }

        if isTransferTrackedStage(currentStage) {
            helperCopyProgressPercent = 0
            helperCopiedBytes = 0
            helperTransferMonitorFailureCount = 0
            helperTransferMonitorFailureStageKey = ""
            helperTransferFallbackBytes = 0
            helperTransferFallbackStageKey = currentStage
            helperTransferFallbackLastSampleAt = Date()
            let defaultWholeDisk = extractWholeDiskName(from: drive.device)
            let wholeDisk = resolveStageMonitoringWholeDisk(defaultWholeDisk: defaultWholeDisk) ?? defaultWholeDisk
            helperTransferBaselineBytes = -1
            helperTransferStageForBaseline = currentStage
            helperTransferMonitoringWholeDiskBSDName = wholeDisk
            MenuState.shared.updateDebugCopiedData(bytes: 0)
            sampleHelperTransferProgress(stageKey: currentStage)
            return
        }

        if isTransferTrackedStage(previousStage) {
            helperCopyProgressPercent = 0
            helperCopiedBytes = 0
            helperTransferBaselineBytes = -1
            helperTransferStageForBaseline = ""
            helperTransferMonitorFailureCount = 0
            helperTransferMonitorFailureStageKey = ""
            helperTransferFallbackBytes = 0
            helperTransferFallbackStageKey = ""
            helperTransferFallbackLastSampleAt = nil
            helperTransferMonitoringLastKnownPath = helperTransferMonitoringTargetVolumePath
            MenuState.shared.updateDebugCopiedData(bytes: 0)
        }
    }

    private func resolveStageMonitoringWholeDisk(defaultWholeDisk: String) -> String? {
        if !helperTransferMonitoringWholeDiskBSDName.isEmpty {
            return helperTransferMonitoringWholeDiskBSDName
        }

        if !helperTransferMonitoringRequestedBSDName.isEmpty {
            return extractWholeDiskName(from: helperTransferMonitoringRequestedBSDName)
        }

        return defaultWholeDisk
    }

    private func isFormattingHelperStage(_ stageKey: String) -> Bool {
        stageKey == "preformat" || stageKey == "ppc_format"
    }

    private func isTransferTrackedStage(_ stageKey: String) -> Bool {
        if CreationProgressLinuxMapping.isTransferStage(stageKey) {
            return true
        }

        switch stageKey {
        case "restore", "ppc_restore", "createinstallmedia", "catalina_copy":
            return true
        default:
            return false
        }
    }

    private func calculateTransferStageTotals(for request: HelperWorkflowRequestPayload) -> [String: Int64] {
        var totals: [String: Int64] = [:]

        switch request.workflowKind {
        case .legacyRestore:
            let restorePath = URL(fileURLWithPath: request.sourceAppPath)
                .appendingPathComponent("Contents/SharedSupport/InstallESD.dmg")
                .path
            if let bytes = sizeInBytes(at: restorePath) {
                totals["restore"] = bytes
            }

        case .mavericks:
            let restorePath = request.originalImagePath ?? request.sourceAppPath
            if let bytes = sizeInBytes(at: restorePath) {
                totals["restore"] = bytes
            }

        case .ppc:
            let ppcSourceCandidates = [request.originalImagePath, request.sourceAppPath]
                .compactMap { $0 }

            for candidatePath in ppcSourceCandidates {
                guard !candidatePath.hasPrefix("/Volumes/") else { continue }
                if let bytes = sizeInBytes(at: candidatePath) {
                    totals["ppc_restore"] = bytes
                    break
                }
            }

        case .standard:
            if let appBytes = sizeInBytes(at: request.sourceAppPath) {
                totals["createinstallmedia"] = appBytes
                if request.isCatalina {
                    totals["catalina_copy"] = appBytes
                }
            }

        case .linux:
            if let imageBytes = sizeInBytes(at: request.sourceAppPath) {
                totals["linux_raw_copy"] = imageBytes
            }

        case .windows:
            break
        }

        return totals
    }

    private func sizeInBytes(at path: String) -> Int64? {
        guard FileManager.default.fileExists(atPath: path) else { return nil }

        var isDirectory = ObjCBool(false)
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) else {
            return nil
        }

        if isDirectory.boolValue {
            return directorySizeInBytes(at: path)
        }

        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              let size = attributes[.size] as? NSNumber else {
            return nil
        }

        return size.int64Value
    }

    private func directorySizeInBytes(at path: String) -> Int64? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/du")
        process.arguments = ["-sk", path]

        let outputPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = Pipe()

        do {
            try process.run()
        } catch {
            return nil
        }

        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            return nil
        }

        let data = outputPipe.fileHandleForReading.readDataToEndOfFile()
        guard let output = String(data: data, encoding: .utf8),
              let firstLine = output.split(separator: "\n").first,
              let firstToken = firstLine.split(separator: "\t").first,
              let kilobytes = Int64(String(firstToken)) else {
            return nil
        }

        return kilobytes * 1024
    }

    private func currentMeasuredWriteSpeedMBps() -> Double? {
        let normalized = helperWriteSpeedText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        let rawValue = normalized.split(separator: " ").first.map(String.init) ?? ""

        guard let measured = Double(rawValue), measured.isFinite, measured > 0 else {
            return nil
        }
        return measured
    }

    private func advanceTransferUsingSpeedEstimate(
        stageKey: String,
        totalBytes: Int64,
        measuredSpeedMBps: Double?
    ) {
        guard totalBytes > 0 else { return }
        let now = Date()

        if helperTransferFallbackStageKey != stageKey {
            helperTransferFallbackStageKey = stageKey
            helperTransferFallbackBytes = helperCopiedBytes
            helperTransferFallbackLastSampleAt = now
        }

        let previousSampleAt = helperTransferFallbackLastSampleAt ?? now.addingTimeInterval(-2)
        helperTransferFallbackLastSampleAt = now

        if let measuredSpeedMBps {
            let elapsedSeconds = max(0, now.timeIntervalSince(previousSampleAt))
            let bytesIncrement = Int64(measuredSpeedMBps * elapsedSeconds * 1_048_576)
            if bytesIncrement > 0 {
                helperTransferFallbackBytes = min(totalBytes, helperTransferFallbackBytes + bytesIncrement)
            }
        }

        helperCopiedBytes = max(helperCopiedBytes, helperTransferFallbackBytes)
        let calculatedPercent = (Double(helperCopiedBytes) / Double(totalBytes)) * 100.0
        helperCopyProgressPercent = max(helperCopyProgressPercent, min(max(calculatedPercent, 0), 99))
        MenuState.shared.updateDebugCopiedData(bytes: helperCopiedBytes)
    }

    private func recordTransferMonitorFailure(
        stageKey: String,
        reason: String,
        totalBytes: Int64?
    ) {
        if helperTransferMonitorFailureStageKey != stageKey {
            helperTransferMonitorFailureStageKey = stageKey
            helperTransferMonitorFailureCount = 0
        }

        helperTransferMonitorFailureCount += 1
        let failureCount = helperTransferMonitorFailureCount
        guard failureCount == 3 || failureCount % 10 == 0 else {
            return
        }

        let speedSnapshot = currentMeasuredWriteSpeedMBps()
            .map { String(format: "%.2f", $0) }
            ?? "n/a"
        let stagePercentSnapshot = String(format: "%.2f", helperProgressPercent)
        let totalBytesSnapshot = totalBytes.map(String.init) ?? "n/a"
        let copiedBytesSnapshot = String(helperCopiedBytes)

        AppLogging.info(
            "Transfer monitor fallback (\(reason)); stage=\(stageKey), requestedBSD=\(helperTransferMonitoringRequestedBSDName), targetVolume=\(DiagnosticPath.name(helperTransferMonitoringTargetVolumePath)), failures=\(failureCount), speedSnapshotMBps=\(speedSnapshot), stagePercentSnapshot=\(stagePercentSnapshot), copiedBytes=\(copiedBytesSnapshot), totalBytes=\(totalBytesSnapshot)",
            stage: .usb,
            workflow: creationLogWorkflow
        )
    }

    private func recordTransferMonitorRecoveryIfNeeded(stageKey: String) {
        guard helperTransferMonitorFailureStageKey == stageKey else {
            helperTransferMonitorFailureCount = 0
            helperTransferMonitorFailureStageKey = ""
            return
        }

        let previousFailures = helperTransferMonitorFailureCount
        guard previousFailures >= 3 else {
            helperTransferMonitorFailureCount = 0
            helperTransferMonitorFailureStageKey = ""
            return
        }

        AppLogging.info(
            "Transfer monitor recovery; stage=\(stageKey), requestedBSD=\(helperTransferMonitoringRequestedBSDName), targetVolume=\(DiagnosticPath.name(helperTransferMonitoringTargetVolumePath)), previousFailures=\(previousFailures)",
            stage: .usb,
            workflow: creationLogWorkflow
        )

        helperTransferMonitorFailureCount = 0
        helperTransferMonitorFailureStageKey = ""
    }

    private func canonicalStageKeyForPresentation(_ stageKey: String) -> String {
        let windowsCanonical = CreationProgressWindowsMapping.canonicalStageKey(stageKey)
        if windowsCanonical != stageKey {
            return windowsCanonical
        }

        let linuxCanonical = CreationProgressLinuxMapping.canonicalStageKey(stageKey)
        if linuxCanonical != stageKey {
            return linuxCanonical
        }

        switch stageKey {
        case "ditto", "catalina_ditto":
            return "catalina_copy"
        case "catalina_finalize":
            return "catalina_cleanup"
        case "asr_imagescan":
            return "imagescan"
        case "asr_restore":
            return "restore"
        default:
            return stageKey
        }
    }

    private func shouldIgnoreLinuxMountGuardStageEvent(_ event: HelperProgressEventPayload) -> Bool {
        guard isLinuxWorkflow else { return false }
        guard let logLine = event.logLine?.trimmingCharacters(in: .whitespacesAndNewlines), !logLine.isEmpty else {
            return false
        }
        return logLine.hasPrefix("Linux mount guard:")
            || logLine.hasPrefix("Raw-copy mount guard:")
            || logLine.hasPrefix("Raw-copy post-mount attempt:")
    }

    private func fetchWriteSpeedMBps(for wholeDisk: String) -> Double? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/iostat")
        process.arguments = ["-Id", wholeDisk, "1", "2"]

        var env = ProcessInfo.processInfo.environment
        env["LC_ALL"] = "C"
        env["LANG"] = "C"
        process.environment = env

        let outputPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = Pipe()

        do {
            try process.run()
        } catch {
            return nil
        }

        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            return nil
        }

        let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
        guard let output = String(data: outputData, encoding: .utf8) else {
            return nil
        }

        let lines = output
            .split(separator: "\n")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .filter { $0.range(of: #"\d"#, options: .regularExpression) != nil }
            .filter { !$0.contains("KB/t") && !$0.contains("xfrs") && !$0.lowercased().contains("disk") }

        guard let lastDataLine = lines.last else {
            return nil
        }

        guard let regex = try? NSRegularExpression(pattern: #"[0-9]+(?:[.,][0-9]+)?"#) else {
            return nil
        }
        let nsRange = NSRange(lastDataLine.startIndex..<lastDataLine.endIndex, in: lastDataLine)
        let matches = regex.matches(in: lastDataLine, options: [], range: nsRange)
        guard let lastMatch = matches.last,
              let range = Range(lastMatch.range, in: lastDataLine) else {
            return nil
        }

        let rawValue = String(lastDataLine[range]).replacingOccurrences(of: ",", with: ".")
        guard let speed = Double(rawValue) else {
            return nil
        }

        return max(0, speed)
    }

    private func extractWholeDiskName(from device: String) -> String {
        if let range = device.range(of: #"^disk[0-9]+"#, options: .regularExpression) {
            return String(device[range])
        }
        return device
    }

}
