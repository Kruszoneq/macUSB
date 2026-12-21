import Foundation

struct MacOSRestoreImageDestination {
    let url: URL
    let replacesExistingFile: Bool
}

extension MacOSDiskImagePreflight {
    func verifyRestoreImageDestination(_ destinationURL: URL, fileBytes: Int64) throws {
        let directoryURL = destinationURL.deletingLastPathComponent()
        guard fileManager.isWritableFile(atPath: directoryURL.path) else {
            AppLogging.error(
                "IPSW destination directory unavailable or not writable: \(directoryURL.path).",
                stage: .downloader, workflow: workflow
            )
            throw MacOSDiskImagePreflightError.destinationUnavailable
        }

        let maximumFileSize = try directoryURL.resourceValues(
            forKeys: [.volumeMaximumFileSizeKey]
        ).volumeMaximumFileSize
        if let maximumFileSize, Int64(maximumFileSize) < fileBytes {
            AppLogging.error(
                "IPSW destination volume does not support files of this size: required=\(fileBytes), maximum=\(maximumFileSize).",
                stage: .downloader, workflow: workflow
            )
            throw MacOSDiskImagePreflightError.destinationUnavailable
        }

        let requiredBytes = scaledBytes(fileBytes, multiplier: 1.05)
        let systemVolume = try volumeSnapshot(for: fileManager.temporaryDirectory)
        let destinationVolume = try volumeSnapshot(for: directoryURL)
        try verifyCapacity(of: systemVolume, location: .systemVolume, requiredBytes: requiredBytes)
        if systemVolume.identifier != destinationVolume.identifier {
            try verifyCapacity(of: destinationVolume, location: .destinationVolume, requiredBytes: requiredBytes)
        }
    }

    private func verifyCapacity(
        of volume: VolumeSnapshot,
        location: MacOSDiskImageSpaceLocation,
        requiredBytes: Int64
    ) throws {
        logCapacityResult(
            location: location == .systemVolume ? "temporary directory volume" : "IPSW destination volume",
            requiredBytes: requiredBytes,
            availableBytes: volume.availableBytes
        )
        guard volume.availableBytes >= requiredBytes else {
            throw MacOSDiskImagePreflightError.insufficientSpace(
                location: location,
                requiredBytes: requiredBytes,
                availableBytes: volume.availableBytes
            )
        }
    }
}

extension MontereyDownloadFlowModel {
    func runRestoreImageVerification(manifest: DownloadManifest) async throws {
        currentStage = .verifying
        let (item, fileURL) = try downloadedRestoreImage(in: manifest)
        verifyCurrentIndex = 1
        verifyFileName = item.name

        let checksumService = AnalysisChecksumService(
            loggingStage: .downloader,
            loggingWorkflow: loggingWorkflow
        )
        let updateProgress: @Sendable (AnalysisChecksumProgress) -> Void = { [weak self] progress in
            Task { @MainActor [weak self] in
                self?.verifyProgress = progress.fraction
            }
        }
        let checksumTask = Task.detached(priority: .userInitiated) {
            try await checksumService.calculateSHA256(for: fileURL, progressHandler: updateProgress)
        }
        let checksum = try await withTaskCancellationHandler {
            try await checksumTask.value
        } onCancel: {
            checksumTask.cancel()
        }

        guard checksum == item.expectedDigest else {
            AppLogging.error(
                "SHA-256 mismatch for \(item.name): expected=\(item.expectedDigest ?? "none"), actual=\(checksum).",
                stage: .downloader, workflow: loggingWorkflow
            )
            throw DownloadFailureReason.verificationFailed(
                String(localized: "downloader.ipsw.verification.error.checksum_mismatch", table: "Downloader")
            )
        }

        AppLogging.info(
            "SHA-256 verification passed for \(item.name).",
            stage: .downloader, workflow: loggingWorkflow
        )
        verifyProgress = 1
        completedStages.insert(.verifying)
    }

    func runRestoreImageSave(manifest: DownloadManifest) async throws {
        currentStage = .savingRestoreImage
        let (_, fileURL) = try downloadedRestoreImage(in: manifest)
        guard let destination = restoreImageDestination else {
            throw DownloadFailureReason.unsupportedSelection
        }

        AppLogging.info(
            "Saving the verified IPSW file to \(destination.url.path).",
            stage: .downloader, workflow: loggingWorkflow
        )
        let updateProgress: @Sendable (Double) -> Void = { [weak self] fraction in
            Task { @MainActor [weak self] in
                self?.restoreImageSaveProgress = fraction
            }
        }
        do {
            finalRestoreImageURL = try await macOSLocalInstallerOffMain {
                try MacOSRestoreImageFileMover.move(fileURL, to: destination, progressHandler: updateProgress)
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw DownloadFailureReason.restoreImageSaveFailed(error.localizedDescription)
        }

        AppLogging.info(
            "IPSW file saved to \(finalRestoreImageURL?.path ?? "").",
            stage: .downloader, workflow: loggingWorkflow
        )
        completedStages.insert(.savingRestoreImage)
    }

    private func downloadedRestoreImage(
        in manifest: DownloadManifest
    ) throws -> (item: DownloadManifestItem, fileURL: URL) {
        guard let item = manifest.items.first, let fileURL = downloadedFileURLsByItemID[item.id] else {
            throw DownloadFailureReason.downloadFailed(
                String(localized: "downloader.transfer.error.missing_payload_directory", table: "Downloader")
            )
        }
        return (item, fileURL)
    }
}

private enum MacOSRestoreImageFileMover {
    nonisolated static func move(
        _ sourceURL: URL,
        to destination: MacOSRestoreImageDestination,
        progressHandler: @Sendable (Double) -> Void
    ) throws -> URL {
        let fileManager = FileManager.default
        let directoryURL = destination.url.deletingLastPathComponent()
        var stagedURL = sourceURL
        var stagingDirectoryURL: URL?
        defer {
            if let stagingDirectoryURL {
                try? fileManager.removeItem(at: stagingDirectoryURL)
            }
        }

        if try volumeIdentifier(of: sourceURL) != volumeIdentifier(of: directoryURL) {
            let replacementDirectoryURL = try fileManager.url(
                for: .itemReplacementDirectory,
                in: .userDomainMask,
                appropriateFor: directoryURL,
                create: true
            )
            stagingDirectoryURL = replacementDirectoryURL
            stagedURL = replacementDirectoryURL.appendingPathComponent(destination.url.lastPathComponent)
            try copy(sourceURL, to: stagedURL, progressHandler: progressHandler)
        }

        try Task.checkCancellation()

        guard fileManager.fileExists(atPath: destination.url.path) else {
            try fileManager.moveItem(at: stagedURL, to: destination.url)
            return destination.url
        }
        if destination.replacesExistingFile {
            return try fileManager.replaceItemAt(destination.url, withItemAt: stagedURL) ?? destination.url
        }
        let availableURL = MacOSDiskImageNamingPolicy.firstAvailableSuffixedURL(
            in: directoryURL,
            preferredFileName: destination.url.lastPathComponent
        )
        try fileManager.moveItem(at: stagedURL, to: availableURL)
        return availableURL
    }

    nonisolated private static func volumeIdentifier(of url: URL) throws -> String {
        let identifier = try url.resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier
        return String(describing: identifier)
    }

    nonisolated private static func copy(
        _ sourceURL: URL,
        to targetURL: URL,
        progressHandler: @Sendable (Double) -> Void
    ) throws {
        let source = try FileHandle(forReadingFrom: sourceURL)
        defer { try? source.close() }
        let totalBytes = try source.seekToEnd()
        try source.seek(toOffset: 0)

        try Data().write(to: targetURL)
        let target = try FileHandle(forWritingTo: targetURL)
        defer { try? target.close() }

        var copiedBytes: UInt64 = 0
        while try autoreleasepool(invoking: {
            try Task.checkCancellation()
            guard let chunk = try source.read(upToCount: 8 * 1_024 * 1_024), !chunk.isEmpty else {
                return false
            }
            try target.write(contentsOf: chunk)
            copiedBytes += UInt64(chunk.count)
            progressHandler(Double(copiedBytes) / Double(max(totalBytes, 1)))
            return true
        }) {}
        try target.synchronize()
    }
}
