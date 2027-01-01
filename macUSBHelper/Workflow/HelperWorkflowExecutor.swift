import Foundation
import Darwin
import os.log

final class HelperWorkflowExecutor {
    let monitor: USBTargetMonitor
    var cleanupSucceeded: Bool?
    private var interruption: (String, Bool)?
    private var modified = false

    func markWindowsFormatting() {
        stateQueue.sync { modified = true }
    }

    func snapshot() -> (String, Bool) {
        stateQueue.sync { interruption ?? (currentStageKey ?? "prepare_source", modified) }
    }

    func interrupt() {
        stateQueue.sync {
            if interruption == nil { interruption = (currentStageKey ?? "prepare_source", modified) }
        }
        _ = cancel(mandatory: true)
    }

    let request: HelperWorkflowRequestPayload
    let workflowID: String
    let sendEvent: (HelperProgressEventPayload) -> Void

    let fileManager = FileManager.default
    var isCancelled = false
    let stateQueue = DispatchQueue(label: "macUSB.helper.executor.state")
    var activeProcess: Process?
    var groupToDrain: pid_t?
    var catalinaVolume: USBTargetIdentity.Volume?
    var latestPercent: Double = 0
    var lastStageOutputLine: String?
    var linuxSourceImageSizeBytes: Int64?
    var linuxMountGuard: HelperWorkflowLinuxMountGuard?
    var windowsMountedByHelper = false
    var windowsImageEntry: UInt64?
    var windowsMountedImageDevice: String?
    var windowsActiveSourceMountPath: String?
    var windowsInstallWimPath: String?
    var windowsInstallWimRelativePath: String?
    var windowsInstallWimSizeBytes: Int64?
    var windowsShouldSplitWim = false
    var windowsInstallWimIsSolid = false
    var windowsHasInstallESD = false
    var windowsWimlibExecutablePath: String?
    var windowsPreparedTargetPartitionBSDName: String?
    var windowsPreparedTargetVolumePath: String?
    var windowsPreparedTargetVolumeUUID: String?
    var windowsCopyStageTotalBytes: Int64?
    var windowsRsyncProgressMode: String?
    var windowsLegacyRsyncCurrentFilePath: String?
    var windowsLegacyRsyncCurrentFileSizeBytes: Int64 = 0
    var windowsLegacyRsyncCompletedBytes: Int64 = 0
    var windowsLegacyRsyncToCheckUsesProcessedCount: Bool?
    var currentStageKey: String?
    var createInstallMediaVerificationSession: HelperCreateInstallMediaVerificationSession?
    var privateWorkDirectoryURL: URL?

    init(monitor: USBTargetMonitor, request: HelperWorkflowRequestPayload, workflowID: String, sendEvent: @escaping (HelperProgressEventPayload) -> Void) {
        self.monitor = monitor
        self.request = request
        self.workflowID = workflowID
        self.sendEvent = sendEvent
    }

    func cancel(mandatory: Bool = false) -> Bool {
        stateQueue.sync {
            guard mandatory || currentStageKey != "windows_install_macusboot" else {
                return false
            }
            isCancelled = true
            guard let process = activeProcess, process.isRunning else { return true }
            let pid = process.processIdentifier
            if getpgid(pid) == pid && pid != getpgrp() {
                groupToDrain = pid
                kill(-pid, SIGTERM)
            } else {
                process.terminate()
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + 5) {
                if self.stateQueue.sync(execute: { self.groupToDrain == pid }) {
                    kill(-pid, SIGKILL)
                } else if process.isRunning {
                    kill(pid, SIGKILL)
                }
            }
            return true
        }
    }

    func run() -> HelperWorkflowResultPayload {
        var linuxMountGuardReleaseReason: String?
        defer {
            waitForTargetChildren()
            stopLinuxMountGuardIfNeeded(reason: linuxMountGuardReleaseReason ?? "workflow_failed_pre_verify")
            attemptLinuxTargetMountAfterWorkflowIfNeeded()
        }

        do {
            try throwIfCancelled()
            let context = try prepareWorkflowContext()
            let stages = try buildStages(using: context)
            try startLinuxMountGuardIfNeeded(stages: stages)

            for stage in stages {
                if shouldSkipWindowsStage(stage) {
                    continue
                }
                stateQueue.sync {
                    currentStageKey = stage.key
                    if ["preformat", "ppc_format", "linux_raw_copy",
                        "restore", "ppc_restore", "createinstallmedia"].contains(stage.key) { modified = true }
                }
                try throwIfCancelled()
                if stage.key == "catalina_copy" {
                    let transitionMessage = "Catalina: createinstallmedia completed; starting ditto copy."
                    emit(stage: stage, percent: stage.startPercent, statusKey: stage.statusKey, logLine: transitionMessage)
                } else {
                    emit(stage: stage, percent: stage.startPercent, statusKey: stage.statusKey)
                }

                if stage.key == "linux_verify_write" {
                    linuxMountGuard?.markVerifyWindowActive()
                }

                try runStage(stage)
                emit(stage: stage, percent: stage.endPercent, statusKey: stage.statusKey)

                if stage.key == "linux_verify_write" {
                    linuxMountGuardReleaseReason = "verify_success"
                    stopLinuxMountGuardIfNeeded(reason: "verify_success")
                }
            }

            stateQueue.sync {
                currentStageKey = "finalize"
            }
            runBestEffortTempCleanupStage()
            runFinalizeStage()

            return HelperWorkflowResultPayload(
                workflowID: workflowID,
                success: true,
                failedStage: nil,
                errorCode: nil,
                errorMessage: nil,
                isUserCancelled: false
            )
        } catch HelperExecutionError.cancelled {
            linuxMountGuardReleaseReason = currentStageKey == "linux_verify_write"
                ? "verify_cancelled"
                : "workflow_failed_pre_verify"
            if linuxMountGuardReleaseReason == "verify_cancelled" {
                stopLinuxMountGuardIfNeeded(reason: "verify_cancelled")
            }
            runBestEffortTempCleanupStage()
            return HelperWorkflowResultPayload(
                workflowID: workflowID,
                success: false,
                failedStage: "cancelled",
                errorCode: nil,
                errorMessage: "Operacja została anulowana przez użytkownika.",
                isUserCancelled: true
            )
        } catch HelperExecutionError.failed(let stage, let exitCode, let description) {
            linuxMountGuardReleaseReason = stage == "linux_verify_write"
                ? "verify_failed"
                : "workflow_failed_pre_verify"
            if linuxMountGuardReleaseReason == "verify_failed" {
                stopLinuxMountGuardIfNeeded(reason: "verify_failed")
            }
            if !shouldDeferCleanupForLinuxUnmountPrompt(failedStage: stage, description: description)
                && !shouldDeferCleanupForWindowsUnmountPrompt(failedStage: stage, description: description) {
                runBestEffortTempCleanupStage()
            }
            return HelperWorkflowResultPayload(
                workflowID: workflowID,
                success: false,
                failedStage: stage,
                errorCode: Int(exitCode),
                errorMessage: description,
                isUserCancelled: false
            )
        } catch let stop as HelperCreateInstallMediaVerificationStop {
            linuxMountGuardReleaseReason = "workflow_failed_pre_verify"
            runBestEffortTempCleanupStage()
            var result = HelperWorkflowResultPayload(
                workflowID: workflowID,
                success: false,
                failedStage: "createinstallmedia_verification",
                errorCode: nil,
                errorMessage: stop.diagnosticMessage,
                isUserCancelled: false
            )
            result.createInstallMediaVerification = stop.payload
            return result
        } catch HelperExecutionError.invalidRequest(let message) {
            linuxMountGuardReleaseReason = "workflow_failed_pre_verify"
            runBestEffortTempCleanupStage()
            return HelperWorkflowResultPayload(
                workflowID: workflowID,
                success: false,
                failedStage: "request",
                errorCode: nil,
                errorMessage: message,
                isUserCancelled: false
            )
        } catch {
            linuxMountGuardReleaseReason = currentStageKey == "linux_verify_write"
                ? "verify_failed"
                : "workflow_failed_pre_verify"
            if linuxMountGuardReleaseReason == "verify_failed" {
                stopLinuxMountGuardIfNeeded(reason: "verify_failed")
            }
            runBestEffortTempCleanupStage()
            return HelperWorkflowResultPayload(
                workflowID: workflowID,
                success: false,
                failedStage: "unknown",
                errorCode: nil,
                errorMessage: error.localizedDescription,
                isUserCancelled: false
            )
        }
    }

    private func startLinuxMountGuardIfNeeded(stages: [WorkflowStage]) throws {
        guard request.workflowKind == .linux else { return }
        guard stages.contains(where: { $0.key == "linux_unmount_target" }) else { return }

        let targetWholeDisk = try resolveLinuxTargetWholeDiskName()
        let guardInstance = HelperWorkflowLinuxMountGuard(
            monitor: monitor,
            targetWholeDisk: targetWholeDisk,
            log: { [weak self] message in
                guard let self else { return }
                self.emitProgress(
                    stageKey: "linux_unmount_target",
                    titleKey: HelperWorkflowLocalizationKeys.linuxUnmountTargetTitle,
                    percent: self.latestPercent,
                    statusKey: HelperWorkflowLocalizationKeys.linuxUnmountTargetStatus,
                    logLine: message,
                    shouldAdvancePercent: false
                )
            }
        )

        do {
            try guardInstance.start()
            linuxMountGuard = guardInstance
        } catch {
            throw HelperExecutionError.failed(
                stage: "linux_unmount_target",
                exitCode: -1,
                description: "Nie udało się aktywować blokady auto-mount Linux: \(error.localizedDescription)"
            )
        }
    }

    private func stopLinuxMountGuardIfNeeded(reason: String) {
        linuxMountGuard?.stop(reason: reason)
        linuxMountGuard = nil
    }

    private func attemptLinuxTargetMountAfterWorkflowIfNeeded() {
        guard request.workflowKind == .linux else { return }

        guard monitor.check() else { return }
        guard let targetWholeDisk = try? resolveLinuxTargetWholeDiskName() else {
            HelperDiagnosticLogging.info("Linux post-mount attempt skipped: cannot resolve target whole disk", stage: .usb)
            emitLinuxPostMountDiagnostic("Raw-copy post-mount attempt: skipped because target whole disk could not be resolved.")
            return
        }

        let targetDevice = "/dev/\(targetWholeDisk)"
        let commandExecutable: String
        var commandArguments: [String]

        if let requesterUID = request.requesterUID, requesterUID > 0 {
            commandExecutable = "/bin/launchctl"
            commandArguments = ["asuser", "\(requesterUID)", "/usr/sbin/diskutil", "mountDisk", targetDevice]
        } else {
            commandExecutable = "/usr/sbin/diskutil"
            commandArguments = ["mountDisk", targetDevice]
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: commandExecutable)
        process.arguments = commandArguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try launchChecked(process, allowManualCancellation: true)
            process.waitUntilExit()
            HelperDiagnosticLogging.info("Linux post-mount attempt finished: target=\(targetDevice) exitCode=\(process.terminationStatus)", stage: .usb)
            emitLinuxPostMountDiagnostic("Raw-copy post-mount attempt: target=\(targetDevice), exitCode=\(process.terminationStatus).")
        } catch {
            HelperDiagnosticLogging.error("Linux post-mount attempt failed to start: target=\(targetDevice) error=\(error.localizedDescription)", stage: .usb)
            emitLinuxPostMountDiagnostic("Raw-copy post-mount attempt: target=\(targetDevice), launchError=\(error.localizedDescription).")
        }
    }

    private func emitLinuxPostMountDiagnostic(_ message: String) {
        emitProgress(
            stageKey: "finalize",
            titleKey: HelperWorkflowLocalizationKeys.finalizeTitle,
            percent: latestPercent,
            statusKey: HelperWorkflowLocalizationKeys.finalizeStatus,
            logLine: message,
            shouldAdvancePercent: false
        )
    }
}
