import Foundation

extension MontereyDownloadFlowModel {
    /// Sampled transfer time required before the remaining time is shown.
    static let remainingTimeMinimumSampledSeconds: TimeInterval = 5

    func runFileDownloads(manifest: DownloadManifest) async throws {
        currentStage = .downloading
        downloadCurrentIndex = 0
        downloadTotal = manifest.items.count
        downloadProgress = 0
        totalDownloadedBytes = 0
        downloadSpeedText = "0.0 MB/s"
        downloadRemainingTimeText = nil
        downloadTransferredText = "0.0MB/0.0MB"

        let totalExpectedBytes = max(manifest.totalExpectedBytes, 1)
        var downloadedOverallBytes: Int64 = 0
        // Running totals of every speed sample across all files; reconnect waits are excluded by the sample baseline.
        var sampledTransferSeconds: TimeInterval = 0
        var sampledTransferBytes: Int64 = 0

        for (index, item) in manifest.items.enumerated() {
            try Task.checkCancellation()
            guard let payloadURL = activeSessionPayloadURL else {
                throw DownloadFailureReason.sessionInitializationFailed(String(localized: "downloader.transfer.error.missing_payload_directory", table: "Downloader"))
            }

            downloadCurrentIndex = index + 1
            downloadFileName = String(
                format: String(localized: "downloader.transfer.status.downloading_file", table: "Downloader"),
                item.name
            )

            let itemDestinationURL = payloadURL.appendingPathComponent(
                destinationFileName(for: item, index: index, manifest: manifest)
            )
            let startedAt = Date()
            var lastSampleDate = startedAt
            var lastSampleBytes: Int64 = 0

            let bytesDownloaded = try await downloadItemWithRetry(
                item,
                destinationURL: itemDestinationURL,
                maxFailuresWithoutProgress: 3,
                progressBaseline: { startBytes in
                    // Keep the reconnect wait and the resumed offset out of the speed samples.
                    lastSampleDate = Date()
                    lastSampleBytes = startBytes
                }
            ) { [weak self] receivedBytes, expectedBytes in
                guard let self else { return }
                let fileExpected = max(expectedBytes, item.expectedSizeBytes, 1)
                let now = Date()

                self.downloadTransferredText = self.formatTransferStatus(
                    downloadedBytes: receivedBytes,
                    totalBytes: fileExpected
                )

                let combinedReceived = downloadedOverallBytes + receivedBytes
                self.downloadProgress = min(
                    1.0,
                    Double(combinedReceived) / Double(totalExpectedBytes)
                )

                let elapsed = now.timeIntervalSince(lastSampleDate)
                if elapsed >= 2 {
                    let deltaBytes = max(0, receivedBytes - lastSampleBytes)
                    let speedMBps = (Double(deltaBytes) / 1_000_000) / elapsed
                    self.downloadSpeedText = "\(self.formatDecimal(speedMBps, fractionDigits: 1)) MB/s"
                    self.speedSamplesMBps.append(speedMBps)
                    lastSampleDate = now
                    lastSampleBytes = receivedBytes

                    sampledTransferSeconds += elapsed
                    sampledTransferBytes += deltaBytes
                    if sampledTransferSeconds >= Self.remainingTimeMinimumSampledSeconds, sampledTransferBytes > 0 {
                        let averageBytesPerSecond = Double(sampledTransferBytes) / sampledTransferSeconds
                        let remainingBytes = max(0, totalExpectedBytes - combinedReceived)
                        self.downloadRemainingTimeText = self.formatRemainingTime(
                            Double(remainingBytes) / averageBytesPerSecond
                        )
                    }
                }
            }

            downloadedOverallBytes += bytesDownloaded
            downloadedFileURLsByItemID[item.id] = itemDestinationURL
        }

        totalDownloadedBytes = downloadedOverallBytes
        downloadProgress = 1.0
        completedStages.insert(.downloading)
    }

    func downloadItem(
        _ item: DownloadManifestItem,
        to destinationURL: URL,
        resumeData: Data?,
        progressBaseline: @escaping @MainActor (_ startBytes: Int64) -> Void,
        progress: @escaping @MainActor (_ receivedBytes: Int64, _ expectedBytes: Int64) -> Void
    ) async throws -> Int64 {
        try Task.checkCancellation()
        let workflow = loggingWorkflow
        let delegate = FileDownloadTaskDelegate(
            expectedBytesFallback: item.expectedSizeBytes,
            destinationURL: destinationURL,
            fileName: item.name,
            progressHandler: { received, expected in
                Task { @MainActor in
                    progress(received, expected)
                }
            },
            resumeHandler: { offset, expected in
                Task { @MainActor in
                    progressBaseline(offset)
                    AppLogging.info(
                        "Download of \(item.name) resumed at offset \(offset) of \(expected) bytes.",
                        stage: .downloader, workflow: workflow
                    )
                }
            }
        )

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 60
        configuration.timeoutIntervalForResource = 86_400
        let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
        activeDownloadSession = session
        activeDownloadTaskDelegate = delegate
        defer {
            // A replaced workflow may already own the active references.
            if activeDownloadSession === session {
                activeDownloadTask = nil
                activeDownloadSession = nil
                activeDownloadTaskDelegate = nil
            }
            session.invalidateAndCancel()
        }

        let task: URLSessionDownloadTask
        if let resumeData {
            task = session.downloadTask(withResumeData: resumeData)
        } else {
            var request = URLRequest(url: item.url)
            request.timeoutInterval = 60
            request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
            task = session.downloadTask(with: request)
        }
        activeDownloadTask = task

        let fileSize: Int64 = try await withTaskCancellationHandler(operation: {
            try await delegate.run(task: task)
        }, onCancel: {
            // Cancel this attempt's own transfer, never one started by a newer workflow. Producing resume data
            // puts the partial file name in the cancellation error, so the retry loop can remove that file.
            task.cancel(byProducingResumeData: { _ in })
            session.invalidateAndCancel()
        })

        return max(0, fileSize)
    }
}

final class FileDownloadTaskDelegate: NSObject, URLSessionDownloadDelegate {
    private let expectedBytesFallback: Int64
    private let destinationURL: URL
    private let fileName: String
    private let progressHandler: (_ receivedBytes: Int64, _ expectedBytes: Int64) -> Void
    private let resumeHandler: (_ offset: Int64, _ expectedBytes: Int64) -> Void
    private var continuation: CheckedContinuation<Int64, Error>?

    init(
        expectedBytesFallback: Int64,
        destinationURL: URL,
        fileName: String,
        progressHandler: @escaping (_ receivedBytes: Int64, _ expectedBytes: Int64) -> Void,
        resumeHandler: @escaping (_ offset: Int64, _ expectedBytes: Int64) -> Void
    ) {
        self.expectedBytesFallback = expectedBytesFallback
        self.destinationURL = destinationURL
        self.fileName = fileName
        self.progressHandler = progressHandler
        self.resumeHandler = resumeHandler
    }

    func run(task: URLSessionDownloadTask) async throws -> Int64 {
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            task.resume()
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let expected = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : expectedBytesFallback
        progressHandler(max(0, totalBytesWritten), max(1, expected))
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didResumeAtOffset fileOffset: Int64,
        expectedTotalBytes: Int64
    ) {
        let expected = expectedTotalBytes > 0 ? expectedTotalBytes : expectedBytesFallback
        resumeHandler(max(0, fileOffset), max(1, expected))
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        guard
            let response = downloadTask.response as? HTTPURLResponse,
            (200...299).contains(response.statusCode)
        else {
            // URLSession leaves the received file in the temporary directory unless it is moved here.
            try? FileManager.default.removeItem(at: location)
            continuation?.resume(
                throwing: DownloadFailureReason.downloadFailed(
                    String(
                        format: String(localized: "downloader.transfer.error.invalid_response", table: "Downloader"),
                        fileName
                    )
                )
            )
            continuation = nil
            return
        }

        do {
            let destinationDirectory = destinationURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(
                at: destinationDirectory,
                withIntermediateDirectories: true,
                attributes: nil
            )

            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }

            try FileManager.default.moveItem(at: location, to: destinationURL)

            let fileSize = (try? FileManager.default.attributesOfItem(atPath: destinationURL.path)[.size] as? NSNumber)?
                .int64Value ?? expectedBytesFallback
            continuation?.resume(returning: max(0, fileSize))
        } catch {
            try? FileManager.default.removeItem(at: location)
            continuation?.resume(
                throwing: DownloadFailureReason.downloadFailed(
                    String(
                        format: String(localized: "downloader.transfer.error.file_write", table: "Downloader"),
                        fileName,
                        error.localizedDescription
                    )
                )
            )
        }
        continuation = nil
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        if let urlError = error as? URLError {
            continuation?.resume(throwing: urlError)
        } else {
            continuation?.resume(throwing: DownloadFailureReason.downloadFailed(error.localizedDescription))
        }
        continuation = nil
    }
}
