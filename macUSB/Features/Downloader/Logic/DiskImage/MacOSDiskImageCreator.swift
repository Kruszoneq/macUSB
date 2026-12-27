import Foundation

extension MontereyDownloadFlowModel {
    func runDiskImageCreation(
        for entry: MacOSInstallerEntry
    ) async throws -> MacOSDiskImageCreationOutcome {
        guard let destination = diskImageDestination else {
            throw MacOSDiskImageCreationError.missingConfiguration
        }
        guard let installerURL = finalInstallerAppURL,
              FileManager.default.fileExists(atPath: installerURL.path)
        else {
            throw MacOSDiskImageCreationError.missingInstaller
        }
        guard let outputDirectoryURL = activeSessionOutputURL else {
            throw MacOSDiskImageCreationError.missingSessionOutput
        }

        currentStage = .creatingDiskImage
        diskImageStageStatus = .preparing

        let fileManager = FileManager.default
        let stagingDirectoryURL = outputDirectoryURL
            .appendingPathComponent("DiskImageContents", isDirectory: true)
        let stagedInstallerURL = stagingDirectoryURL
            .appendingPathComponent(installerURL.lastPathComponent, isDirectory: true)
        let temporaryImageURL = destination.directoryURL
            .appendingPathComponent(".macusb-dmg-\(UUID().uuidString.lowercased()).dmg")
        var installerWasStaged = false

        AppLogging.info(
            "DMG creation started; installer=\(DiagnosticPath.name(installerURL)), destination=\(DiagnosticPath.name(destination.url)).",
            stage: .downloader, workflow: loggingWorkflow
        )

        do {
            guard fileManager.fileExists(atPath: destination.directoryURL.path),
                  fileManager.isWritableFile(atPath: destination.directoryURL.path)
            else {
                throw MacOSDiskImageCreationError.destinationUnavailable
            }

            if fileManager.fileExists(atPath: stagingDirectoryURL.path) {
                try fileManager.removeItem(at: stagingDirectoryURL)
            }
            try fileManager.createDirectory(
                at: stagingDirectoryURL,
                withIntermediateDirectories: true
            )
            try fileManager.moveItem(at: installerURL, to: stagedInstallerURL)
            installerWasStaged = true
            finalInstallerAppURL = stagedInstallerURL

            diskImageStageStatus = .creating
            let processResult = try await diskImageProcessRunner.run(arguments: [
                "create",
                "-srcfolder", stagingDirectoryURL.path,
                "-format", "UDRO",
                "-volname", MacOSDiskImageNamingPolicy.baseName(for: entry),
                temporaryImageURL.path
            ])
            try Task.checkCancellation()

            let diagnostic = [processResult.standardOutput, processResult.standardError]
                .filter { !$0.isEmpty }
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard processResult.terminationStatus == 0 else {
                throw MacOSDiskImageCreationError.processFailed(
                    diagnostic.isEmpty
                        ? "hdiutil exited with status \(processResult.terminationStatus)"
                        : diagnostic
                )
            }

            let attributes = try fileManager.attributesOfItem(atPath: temporaryImageURL.path)
            guard let fileSize = attributes[.size] as? NSNumber,
                  fileSize.int64Value > 0
            else {
                throw MacOSDiskImageCreationError.invalidOutput
            }

            let destinationURL = try destination.moveIntoPlace(temporaryImageURL, fileManager: fileManager)
            finalDiskImageURL = destinationURL

            diskImageStageStatus = .removingSource
            do {
                try fileManager.removeItem(at: stagedInstallerURL)
                try? fileManager.removeItem(at: stagingDirectoryURL)
                finalInstallerAppURL = nil
                retainedSourceInstallerURL = nil
                diskImageStageStatus = .completed
                completedStages.insert(.creatingDiskImage)
                AppLogging.info(
                    "DMG creation succeeded; image=\(DiagnosticPath.name(destinationURL)).",
                    stage: .downloader, workflow: loggingWorkflow
                )
                return .success(diskImageURL: destinationURL)
            } catch {
                let retainedURL = try restoreStagedInstaller(
                    from: stagedInstallerURL,
                    preferredDestinationURL: installerURL
                )
                finalInstallerAppURL = retainedURL
                retainedSourceInstallerURL = retainedURL
                diskImageSourceRemovalWarning = true
                diskImageStageStatus = .completed
                completedStages.insert(.creatingDiskImage)
                AppLogging.error(
                    "DMG creation completed with source installer removal failure; image=\(DiagnosticPath.name(destinationURL)), retained installer=\(DiagnosticPath.name(retainedURL)), details=\(error.localizedDescription)",
                    stage: .downloader, workflow: loggingWorkflow
                )
                return .partialSuccess(
                    diskImageURL: destinationURL,
                    retainedInstallerURL: retainedURL
                )
            }
        } catch {
            let creationError = error
            if fileManager.fileExists(atPath: temporaryImageURL.path) {
                try? fileManager.removeItem(at: temporaryImageURL)
            }
            if installerWasStaged,
               fileManager.fileExists(atPath: stagedInstallerURL.path) {
                do {
                    let restoredURL = try restoreStagedInstaller(
                        from: stagedInstallerURL,
                        preferredDestinationURL: installerURL
                    )
                    finalInstallerAppURL = restoredURL
                } catch {
                    AppLogging.error(
                        "DMG creation failed; could not restore source installer: \(error.localizedDescription)",
                        stage: .downloader, workflow: loggingWorkflow
                    )
                    throw MacOSDiskImageCreationError.sourceRestoreFailed(
                        error.localizedDescription
                    )
                }
            }
            if creationError is CancellationError || Task.isCancelled {
                AppLogging.info(
                    "DMG creation cancelled.",
                    stage: .downloader, workflow: loggingWorkflow
                )
                throw CancellationError()
            }
            AppLogging.error(
                "DMG creation failed: \(diskImageTechnicalDescription(for: creationError))",
                stage: .downloader, workflow: loggingWorkflow
            )
            throw creationError
        }
    }

    private func restoreStagedInstaller(
        from stagedInstallerURL: URL,
        preferredDestinationURL: URL
    ) throws -> URL {
        let fileManager = FileManager.default
        let destinationURL: URL
        if fileManager.fileExists(atPath: preferredDestinationURL.path) {
            destinationURL = uniqueCollisionSafeURL(
                in: preferredDestinationURL.deletingLastPathComponent(),
                preferredFileName: preferredDestinationURL.lastPathComponent
            )
        } else {
            destinationURL = preferredDestinationURL
        }
        try fileManager.moveItem(at: stagedInstallerURL, to: destinationURL)
        try? fileManager.removeItem(at: stagedInstallerURL.deletingLastPathComponent())
        return destinationURL
    }
}
