import Foundation

extension MontereyDownloadFlowModel {
    func downloadItemWithRetry(
        _ item: DownloadManifestItem,
        destinationURL: URL,
        maxFailuresWithoutProgress: Int,
        progressBaseline: @escaping @MainActor (_ startBytes: Int64) -> Void,
        progress: @escaping @MainActor (_ receivedBytes: Int64, _ expectedBytes: Int64) -> Void
    ) async throws -> Int64 {
        let failureLimit = max(1, maxFailuresWithoutProgress)
        var failuresWithoutProgress = 0
        var furthestReceivedBytes: Int64 = 0
        var attempt = 0
        var lastError: Error?
        var resumeData: Data?
        // URLSession keeps the partial file named by resume data until it is resumed; remove it on every exit
        // other than a completed transfer, which moves that file to the destination.
        defer { discardPartialDownloadFile(of: resumeData, itemName: item.name) }

        while failuresWithoutProgress < failureLimit {
            attempt += 1
            progressBaseline(0)
            let furthestBeforeAttempt = furthestReceivedBytes
            do {
                let bytesDownloaded = try await downloadItem(
                    item,
                    to: destinationURL,
                    resumeData: resumeData,
                    progressBaseline: progressBaseline
                ) { receivedBytes, expectedBytes in
                    furthestReceivedBytes = max(furthestReceivedBytes, receivedBytes)
                    progress(receivedBytes, expectedBytes)
                }
                resumeData = nil
                return bytesDownloaded
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                // Errors without resume data, such as HTTP or file failures, restart the file.
                // Read before the cancellation check: a stopped transfer also carries resume data naming its partial file.
                let attemptResumeData = (error as? URLError)?.downloadTaskResumeData
                discardPartialDownloadFile(of: resumeData, keeping: attemptResumeData, itemName: item.name)
                resumeData = attemptResumeData
                // Stopping the workflow cancels the transfer, which surfaces as URLError.cancelled.
                try Task.checkCancellation()
                lastError = error

                // A failed attempt counts only when the file did not get past the furthest byte received so far,
                // so restarts from the beginning that never get further still end the download.
                if furthestReceivedBytes <= furthestBeforeAttempt {
                    failuresWithoutProgress += 1
                }
                if failuresWithoutProgress >= failureLimit {
                    break
                }

                if isOfflineDownloadError(error) {
                    AppLogging.error(
                        "Internet connection lost while downloading \(item.name). Waiting up to 60 seconds for reconnection.",
                        stage: .downloader, workflow: loggingWorkflow
                    )
                    let recovered = try await waitForInternetReconnect(timeoutSeconds: internetReconnectTimeoutSeconds, probeURL: item.url)
                    if recovered {
                        networkWarningMessage = nil
                        downloadFileName = String(
                            format: String(localized: "downloader.transfer.status.downloading_file", table: "Downloader"),
                            item.name
                        )
                        AppLogging.info(
                            "Internet connection restored. Continuing download of \(item.name) \(retryStartDescription(resumeData)): attempt \(attempt + 1), failures without progress \(failuresWithoutProgress)/\(failureLimit).",
                            stage: .downloader, workflow: loggingWorkflow
                        )
                        continue
                    }

                    throw DownloadFailureReason.downloadFailed(String(localized: "downloader.network.error.reconnect_timeout", table: "Downloader"))
                }

                let backoffStep = UInt64(max(1, failuresWithoutProgress))
                let delayNanoseconds = 500_000_000 * backoffStep * backoffStep
                AppLogging.info(
                    "Retrying file download \(item.name) \(retryStartDescription(resumeData)): attempt \(attempt + 1), failures without progress \(failuresWithoutProgress)/\(failureLimit), delay \(delayNanoseconds / 1_000_000) ms.",
                    stage: .downloader, workflow: loggingWorkflow
                )
                try await Task.sleep(nanoseconds: delayNanoseconds)
            }
        }

        AppLogging.error(
            "Download of \(item.name) stopped after \(failureLimit) failed attempts without progress (\(attempt) attempts in total).",
            stage: .downloader, workflow: loggingWorkflow
        )
        throw lastError ?? DownloadFailureReason.downloadFailed(String(localized: "downloader.transfer.error.unknown", table: "Downloader"))
    }

    private func retryStartDescription(_ resumeData: Data?) -> String {
        guard let resumeData else { return "from the beginning" }
        return "with resume data (\(resumeData.count) bytes)"
    }

    func isOfflineDownloadError(_ error: Error) -> Bool {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                return true
            default:
                return false
            }
        }

        let message = (error as NSError).localizedDescription.lowercased()
        return message.contains("not connected to internet")
            || message.contains("network connection was lost")
            || message.contains("brak dostępu do internetu")
            || message.contains("brak dostepu do internetu")
            || message.contains("połączenie z siecią zostało utracone")
            || message.contains("polaczenie z siecia zostalo utracone")
    }

    func waitForInternetReconnect(timeoutSeconds: Int, probeURL: URL) async throws -> Bool {
        let start = Date()
        while Int(Date().timeIntervalSince(start)) < timeoutSeconds {
            try Task.checkCancellation()
            let elapsed = Int(Date().timeIntervalSince(start))
            let remaining = max(0, timeoutSeconds - elapsed)

            networkWarningMessage = String(
                format: String(localized: "downloader.network.warning.reconnect_countdown", table: "Downloader"),
                String(remaining)
            )
            downloadSpeedText = Self.formatTransferSpeed(0)
            downloadRemainingSeconds = nil

            if await probeReachability(url: probeURL) {
                return true
            }

            try await Task.sleep(nanoseconds: 2_000_000_000)
        }
        networkWarningMessage = nil
        return false
    }

    func probeReachability(url: URL) async -> Bool {
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 5
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData

        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else { return false }
            return (200...499).contains(httpResponse.statusCode)
        } catch {
            return false
        }
    }
}
