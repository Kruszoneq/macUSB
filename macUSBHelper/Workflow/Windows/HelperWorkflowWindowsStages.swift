import Foundation

extension HelperWorkflowExecutor {
    func buildWindowsWorkflowStages(using _: PreparedWorkflowContext) throws -> [WorkflowStage] {
        guard let windowsBootMode = request.windowsBootMode else {
            throw HelperExecutionError.invalidRequest("Brak wymaganego trybu rozruchu dla workflow Windows.")
        }
        var stages: [WorkflowStage] = [
            WorkflowStage(
                key: "windows_prepare_source",
                titleKey: HelperWorkflowLocalizationKeys.windowsPrepareSourceTitle,
                statusKey: HelperWorkflowLocalizationKeys.windowsPrepareSourceStatus,
                startPercent: 10,
                endPercent: 30,
                executable: "/usr/bin/true",
                arguments: [],
                parseToolPercent: false
            ),
            WorkflowStage(
                key: "windows_prepare_target",
                titleKey: HelperWorkflowLocalizationKeys.windowsPrepareTargetTitle,
                statusKey: HelperWorkflowLocalizationKeys.windowsPrepareTargetStatus,
                startPercent: 30,
                endPercent: 40,
                executable: "/usr/bin/true",
                arguments: [],
                parseToolPercent: false
            ),
            WorkflowStage(
                key: "windows_create_media",
                titleKey: HelperWorkflowLocalizationKeys.windowsCreateMediaTitle,
                statusKey: HelperWorkflowLocalizationKeys.windowsCreateMediaStatus,
                startPercent: 40,
                endPercent: 80,
                executable: "/usr/bin/true",
                arguments: [],
                parseToolPercent: true
            )
        ]

        stages.append(
            WorkflowStage(
                key: "windows_split_wim",
                titleKey: HelperWorkflowLocalizationKeys.windowsSplitWimTitle,
                statusKey: HelperWorkflowLocalizationKeys.windowsSplitWimStatus,
                startPercent: 80,
                endPercent: 95,
                executable: "/usr/bin/true",
                arguments: [],
                parseToolPercent: true
            )
        )

        stages.append(
            WorkflowStage(
                key: "windows_verify_media",
                titleKey: HelperWorkflowLocalizationKeys.windowsVerifyMediaTitle,
                statusKey: HelperWorkflowLocalizationKeys.windowsVerifyMediaStatus,
                startPercent: request.windowsAutounattendConfiguration?.shouldGenerateFile == true ? 97 : 95,
                endPercent: 98,
                executable: "/usr/bin/true",
                arguments: [],
                parseToolPercent: false
            )
        )

        if request.windowsAutounattendConfiguration?.shouldGenerateFile == true {
            stages.insert(
                WorkflowStage(
                    key: "windows_create_autounattend",
                    titleKey: HelperWorkflowLocalizationKeys.windowsCreateAutounattendTitle,
                    statusKey: HelperWorkflowLocalizationKeys.windowsCreateAutounattendStatus,
                    startPercent: 95,
                    endPercent: 97,
                    executable: "/usr/bin/true",
                    arguments: [],
                    parseToolPercent: false
                ),
                at: stages.count - 1
            )
        }

        if windowsBootMode == .bios {
            stages.append(
                WorkflowStage(
                    key: "windows_install_macusboot",
                    titleKey: HelperWorkflowLocalizationKeys.windowsInstallMacUSBootTitle,
                    statusKey: HelperWorkflowLocalizationKeys.windowsInstallMacUSBootCheckingArtifact,
                    startPercent: 98,
                    endPercent: 99,
                    executable: "/usr/bin/true",
                    arguments: [],
                    parseToolPercent: false
                )
            )
        }

        return stages
    }

    func shouldSkipWindowsStage(_ stage: WorkflowStage) -> Bool {
        guard request.workflowKind == .windows else { return false }
        return stage.key == "windows_split_wim" && !windowsShouldSplitWim
    }

    func runWindowsCreateMediaStage(_ stage: WorkflowStage) throws {
        let sourceMountPath = try ensureWindowsSourceMountPathForCopy(stage: stage)
        let targetVolumePath = try ensureWindowsTargetMountPathForCopy(stage: stage)
        let sourceCanonicalPath = URL(fileURLWithPath: sourceMountPath).resolvingSymlinksInPath().path
        let targetCanonicalPath = URL(fileURLWithPath: targetVolumePath).resolvingSymlinksInPath().path

        if sourceCanonicalPath == targetCanonicalPath {
            throw HelperExecutionError.failed(
                stage: stage.key,
                exitCode: -1,
                description: "Nieprawidłowa konfiguracja kopiowania: źródło i cel wskazują na ten sam katalog (\(sourceCanonicalPath))."
            )
        }

        guard isWindowsSourceDirectoryStructureValid(sourceCanonicalPath) else {
            throw HelperExecutionError.failed(
                stage: stage.key,
                exitCode: -1,
                description: "Źródło kopiowania nie jest poprawnym katalogiem obrazu Windows: \(sourceCanonicalPath)."
            )
        }

        guard isWindowsMountedDirectoryUsable(targetCanonicalPath) else {
            throw HelperExecutionError.failed(
                stage: stage.key,
                exitCode: -1,
                description: "Katalog docelowy nośnika USB nie istnieje lub nie jest katalogiem: \(targetCanonicalPath)."
            )
        }

        guard let sourceDevice = deviceIdentifierForMountPath(sourceCanonicalPath),
              let targetDevice = deviceIdentifierForMountPath(targetCanonicalPath) else {
            throw HelperExecutionError.failed(
                stage: stage.key,
                exitCode: -1,
                description: "Nie udało się ustalić identyfikatorów urządzeń dla kopiowania (source=\(sourceCanonicalPath), target=\(targetCanonicalPath))."
            )
        }

        let sourceWholeDisk = try extractWholeDiskName(from: sourceDevice)
        let targetWholeDisk = try extractWholeDiskName(from: targetDevice)
        if sourceWholeDisk == targetWholeDisk {
            throw HelperExecutionError.failed(
                stage: stage.key,
                exitCode: -1,
                description: "Nośnik źródłowy i docelowy wskazują na to samo urządzenie (\(sourceWholeDisk)). Wybierz inny dysk docelowy USB."
            )
        }

        let rsyncPlan = systemRsyncExecutionPlan()
        windowsRsyncProgressMode = rsyncPlan.mode
        windowsLegacyRsyncCurrentFilePath = nil
        windowsLegacyRsyncCurrentFileSizeBytes = 0
        windowsLegacyRsyncCompletedBytes = 0
        windowsLegacyRsyncToCheckUsesProcessedCount = nil
        var createArguments = rsyncPlan.arguments

        if windowsShouldSplitWim, let relativeWimPath = windowsInstallWimRelativePath {
            createArguments.append("--exclude=/\(relativeWimPath)")
        }

        createArguments.append("\(sourceCanonicalPath)/")
        createArguments.append("\(targetCanonicalPath)/")

        emitProgress(
            stageKey: stage.key,
            titleKey: stage.titleKey,
            percent: latestPercent,
            statusKey: stage.statusKey,
            logLine: "Windows copy command: \(DiagnosticPath.arguments([rsyncPlan.executable] + createArguments)) [sourceDevice=\(sourceDevice), targetDevice=\(targetDevice), mode=\(rsyncPlan.mode)]",
            shouldAdvancePercent: false
        )

        try runWindowsCopyCommand(
            stage: stage,
            executable: rsyncPlan.executable,
            arguments: createArguments,
            targetPath: targetCanonicalPath
        )
    }

    func runWindowsSplitWimStage(_ stage: WorkflowStage) throws {
        guard windowsShouldSplitWim else { return }
        guard let installWimPath = windowsInstallWimPath,
              let wimlibPath = windowsWimlibExecutablePath else {
            throw HelperExecutionError.failed(
                stage: stage.key,
                exitCode: -1,
                description: "Brak danych wymaganych do podziału install.wim."
            )
        }

        let targetVolumePath = try requireWindowsPreparedTargetVolumePath(stage: stage)
        let relativeWimPath = windowsInstallWimRelativePath ?? "sources/install.wim"
        let sourcesSubdirectory = (relativeWimPath as NSString).deletingLastPathComponent
        let targetSplitPath = URL(fileURLWithPath: targetVolumePath)
            .appendingPathComponent(sourcesSubdirectory)
            .appendingPathComponent("install.swm")
            .path

        guard windowsInstallWimIsSolid else {
            try runWindowsStreamingStageCommand(
                stage: stage,
                executable: wimlibPath,
                arguments: ["split", installWimPath, targetSplitPath, "3800"]
            )
            return
        }

        let exportDirectoryPath = try prepareWindowsWimExportDirectory(stage: stage)
        defer { try? fileManager.removeItem(atPath: exportDirectoryPath) }
        let exportPath = URL(fileURLWithPath: exportDirectoryPath)
            .appendingPathComponent("install-nonsolid.wim")
            .path
        let midpointPercent = (stage.startPercent + stage.endPercent) / 2

        emitProgress(
            stageKey: stage.key,
            titleKey: stage.titleKey,
            percent: latestPercent,
            statusKey: stage.statusKey,
            logLine: "Solid install.wim detected; converting to non-solid LZX before split: \(DiagnosticPath.name(exportPath))",
            shouldAdvancePercent: false
        )

        try runWindowsStreamingStageCommand(
            stage: windowsSplitWimSubstage(of: stage, startPercent: stage.startPercent, endPercent: midpointPercent),
            executable: wimlibPath,
            arguments: ["export", installWimPath, "all", exportPath, "--compress=LZX"]
        )

        try runWindowsStreamingStageCommand(
            stage: windowsSplitWimSubstage(of: stage, startPercent: midpointPercent, endPercent: stage.endPercent),
            executable: wimlibPath,
            arguments: ["split", exportPath, targetSplitPath, "3800"]
        )
    }

    /// Creates the export folder inside the helper's private `root:wheel` 0700 work directory of
    /// this attempt. Processes of the logged-in user cannot reach it, so the converted WIM cannot
    /// be redirected or replaced, and no ownership change is needed.
    private func prepareWindowsWimExportDirectory(stage: WorkflowStage) throws -> String {
        let exportDirectoryName = "windows_wim_export"
        do {
            guard let workDirectory = privateWorkDirectoryURL else {
                throw HelperPrivateWorkDirectory.InvalidLocation(
                    path: exportDirectoryName,
                    reason: "private work directory was not prepared"
                )
            }
            let exportDirectory = try HelperPrivateWorkDirectory.prepareSubdirectory(
                named: exportDirectoryName,
                in: workDirectory
            )
            emitProgress(
                stageKey: stage.key,
                titleKey: stage.titleKey,
                percent: latestPercent,
                statusKey: stage.statusKey,
                logLine: "WIM export directory ready in the private work directory: \(DiagnosticPath.name(exportDirectory)) (owner-only).",
                shouldAdvancePercent: false
            )
            return exportDirectory.path
        } catch {
            emitProgress(
                stageKey: stage.key,
                titleKey: stage.titleKey,
                percent: latestPercent,
                statusKey: stage.statusKey,
                logLine: "WIM export temporary directory preparation failed: name=\(exportDirectoryName), error=\(error)",
                shouldAdvancePercent: false
            )
            throw HelperExecutionError.failed(
                stage: stage.key,
                exitCode: -1,
                description: HelperWindowsWimErrorLocalizationKey.directoryCreation.rawValue
            )
        }
    }

    private func windowsSplitWimSubstage(of stage: WorkflowStage, startPercent: Double, endPercent: Double) -> WorkflowStage {
        WorkflowStage(
            key: stage.key,
            titleKey: stage.titleKey,
            statusKey: stage.statusKey,
            startPercent: startPercent,
            endPercent: endPercent,
            executable: stage.executable,
            arguments: stage.arguments,
            parseToolPercent: stage.parseToolPercent
        )
    }

    private func ensureWindowsSourceMountPathForCopy(stage: WorkflowStage) throws -> String {
        if let currentPath = windowsActiveSourceMountPath,
           isWindowsMountedDirectoryUsable(currentPath) {
            return currentPath
        }

        let attachResult = try attachWindowsSourceISO(stage: stage)
        windowsMountedByHelper = true
        windowsMountedImageDevice = attachResult.device
        windowsActiveSourceMountPath = attachResult.mountPath

        emitProgress(
            stageKey: stage.key,
            titleKey: stage.titleKey,
            percent: latestPercent,
            statusKey: stage.statusKey,
            logLine: "Windows source remounted before copy: \(DiagnosticPath.name(attachResult.mountPath))",
            shouldAdvancePercent: false
        )

        return attachResult.mountPath
    }

    private func ensureWindowsTargetMountPathForCopy(stage: WorkflowStage) throws -> String {
        try requireWindowsPreparedTargetVolumePath(stage: stage)
    }

    private func isWindowsMountedDirectoryUsable(_ path: String) -> Bool {
        var isDirectory = ObjCBool(false)
        return fileManager.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    private func isWindowsSourceDirectoryStructureValid(_ sourcePath: String) -> Bool {
        let sourceURL = URL(fileURLWithPath: sourcePath)
        let sourcesLower = sourceURL.appendingPathComponent("sources").path
        let sourcesUpper = sourceURL.appendingPathComponent("Sources").path
        return isWindowsMountedDirectoryUsable(sourcePath)
            && (fileManager.fileExists(atPath: sourcesLower) || fileManager.fileExists(atPath: sourcesUpper))
    }

    private func deviceIdentifierForMountPath(_ mountPath: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/diskutil")
        process.arguments = ["info", "-plist", mountPath]
        process.standardOutput = Pipe()
        process.standardError = Pipe()

        do {
            try validateWindowsMount()
            try launchChecked(process)
        } catch {
            return nil
        }

        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            return nil
        }

        let data = (process.standardOutput as? Pipe)?.fileHandleForReading.readDataToEndOfFile() ?? Data()
        guard !data.isEmpty,
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dictionary = plist as? [String: Any],
              let deviceIdentifier = dictionary["DeviceIdentifier"] as? String,
              !deviceIdentifier.isEmpty else {
            return nil
        }

        return deviceIdentifier
    }

    private func systemRsyncExecutionPlan() -> (executable: String, arguments: [String], mode: String) {
        ("/usr/bin/rsync", ["-rlt", "-h", "--progress"], "legacy-progress")
    }

    func runWindowsStreamingStageCommand(
        stage: WorkflowStage,
        executable: String,
        arguments: [String],
        onOutputLine: (String) -> Void = { _ in }
    ) throws {
        let process = Process()
        if let requesterUID = request.requesterUID, requesterUID > 0 {
            process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
            process.arguments = ["asuser", "\(requesterUID)", executable] + arguments
        } else {
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
        }
        var env = ProcessInfo.processInfo.environment
        env["LC_ALL"] = "C"
        env["LANG"] = "C"
        process.environment = env

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        stateQueue.sync {
            activeProcess = process
        }

        var buffer = Data()

        do {
            try validateWindowsMount()
            try launchChecked(process)
        } catch {
            stateQueue.sync {
                activeProcess = nil
            }
            emitProgress(
                stageKey: stage.key,
                titleKey: stage.titleKey,
                percent: latestPercent,
                statusKey: stage.statusKey,
                logLine: "Windows command launch failed: executable=\(DiagnosticPath.name(executable)), error=\(error)",
                shouldAdvancePercent: false
            )
            throw HelperExecutionError.failed(
                stage: stage.key,
                exitCode: -1,
                description: "Nie udało się uruchomić polecenia \(executable): \(error.localizedDescription)"
            )
        }

        let handle = pipe.fileHandleForReading
        while true {
            let chunk = handle.availableData
            if chunk.isEmpty {
                break
            }
            buffer.append(chunk)
            drainBufferedOutputLines(from: &buffer) { line in
                onOutputLine(line)
                handleOutputLine(line, stage: stage)
            }
        }

        if !buffer.isEmpty,
           let line = String(data: buffer, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !line.isEmpty {
            onOutputLine(line)
            handleOutputLine(line, stage: stage)
        }

        process.waitUntilExit()

        stateQueue.sync {
            activeProcess = nil
        }

        try throwIfCancelled()

        guard process.terminationStatus == 0 else {
            var description = "Polecenie \(executable) zakończyło się błędem (kod \(process.terminationStatus))."
            if let lastLine = lastStageOutputLine {
                description += " Ostatni komunikat: \(lastLine)"
            }
            if !arguments.isEmpty {
                description += " Args: \(arguments.joined(separator: " "))"
            }
            throw HelperExecutionError.failed(
                stage: stage.key,
                exitCode: process.terminationStatus,
                description: description
            )
        }
    }
}
