import Foundation
import Darwin

final class DownloaderAssemblyExecutor {
    let request: DownloaderAssemblyRequestPayload
    let workflowID: String
    /// Effective user of the XPC connection that sent the request.
    let connectionUID: uid_t?
    let sendProgress: (DownloaderAssemblyProgressPayload) -> Void

    let stateQueue = DispatchQueue(label: "macUSB.helper.downloaderAssembly.state")
    var activeProcess: Process?
    var isCancelled = false
    var assemblyPackageName: String = "InstallAssistant.pkg"
    /// Attempt of the private work directory that holds this assembly's copies.
    var privateStagingAttempt: UUID?
    /// Status text of the latest progress event, repeated by diagnostic-only events.
    var lastStatusText = "Przygotowywanie aplikacji instalatora..."

    init(
        request: DownloaderAssemblyRequestPayload,
        workflowID: String,
        connectionUID: uid_t?,
        sendProgress: @escaping (DownloaderAssemblyProgressPayload) -> Void
    ) {
        self.request = request
        self.workflowID = workflowID
        self.connectionUID = connectionUID
        self.sendProgress = sendProgress
    }

    func cancel() {
        stateQueue.sync {
            isCancelled = true
            guard let process = activeProcess, process.isRunning else { return }
            process.terminate()
            let pid = process.processIdentifier
            DispatchQueue.global().asyncAfter(deadline: .now() + 5) {
                if process.isRunning {
                    kill(pid, SIGKILL)
                }
            }
        }
    }

    func run() -> DownloaderAssemblyResultPayload {
        let outputDirectoryPath = URL(fileURLWithPath: request.outputDirectoryPath, isDirectory: true)
        let sessionRootDirectory = outputDirectoryPath.deletingLastPathComponent()
        let cleanupRequested = request.cleanupSessionFiles

        var flowSuccess = false
        var outputAppPath: String?
        var flowErrorMessage: String?
        var flowErrorKey: String?

        do {
            try throwIfCancelled()
            emit(percent: 0.02, status: "Przygotowywanie aplikacji instalatora...")
            try validateRequestOrigin()

            let packageURL = URL(fileURLWithPath: request.packagePath)
            guard FileManager.default.fileExists(atPath: packageURL.path) else {
                throw NSError(
                    domain: "macUSBHelper",
                    code: 404,
                    userInfo: [NSLocalizedDescriptionKey: "Nie znaleziono pakietu instalatora w sesji pobierania (\(packageURL.lastPathComponent))."]
                )
            }
            assemblyPackageName = packageURL.lastPathComponent

            try FileManager.default.createDirectory(at: outputDirectoryPath, withIntermediateDirectories: true)

            let assembledAppURL: URL
            if packageURL.pathExtension.caseInsensitiveCompare("dist") == .orderedSame {
                #if DEBUG
                emit(percent: 0.10, status: "Instalowanie składników systemu...")
                assembledAppURL = try runLegacyDistributionAndLocateApp(
                    distributionURL: packageURL,
                    sessionRootDirectory: sessionRootDirectory,
                    patchLegacyDistribution: request.patchLegacyDistributionInDebug
                )
                #else
                // The app never requests .dist assembly, and this path has no private copy or
                // signature check, so Release helpers refuse it.
                emitSecurityLog("Request rejected: .dist assembly is available only in Debug builds.", isError: true)
                throw DownloaderAssemblySecurityRejection(reason: "the requested assembly input is not supported")
                #endif
            } else if packageURL.pathExtension.caseInsensitiveCompare("dmg") == .orderedSame {
                guard isInstallerBasedOldestAssemblyRequest else {
                    throw NSError(
                        domain: "macUSBHelper",
                        code: 400,
                        userInfo: [NSLocalizedDescriptionKey: "Obraz .dmg jest wspierany tylko dla assembly Yosemite/El Capitan/Sierra w downloaderze."]
                    )
                }
                let privateWorkDirectory = try preparePrivateStaging()
                let stagedDiskImageURL = try stagePrivateCopy(of: packageURL, into: privateWorkDirectory)
                emit(percent: 0.10, status: "Otwieranie obrazu instalatora...")
                assembledAppURL = try runInstallerBasedOldestDiskImageAssemblyAndLocateApp(
                    diskImageURL: stagedDiskImageURL,
                    sessionRootDirectory: privateWorkDirectory
                )
            } else {
                let privateWorkDirectory = try preparePrivateStaging()
                let stagedPackageURL = try stagePrivateCopy(of: packageURL, into: privateWorkDirectory)
                try verifyApplePackageSignature(at: stagedPackageURL)
                emitSecurityLog("Installer input: \(DiagnosticPath.name(stagedPackageURL)).")
                emit(percent: 0.10, status: "Instalowanie składników systemu...")
                assembledAppURL = try runInstallerAndLocateApp(
                    packageURL: stagedPackageURL,
                    applyLegacyCompatibilityEnvironment: assemblyPackageName.caseInsensitiveCompare("InstallAssistantAuto.pkg") == .orderedSame
                )
            }

            try throwIfCancelled()
            let finalDestinationURL = assembledAppURL
            try rewriteInstallerOwnershipToRequesterIfNeeded(installerAppURL: finalDestinationURL)
            emit(
                percent: 0.95,
                status: "Instalator gotowy",
                logLine: "assembly output-ready name=\(DiagnosticPath.name(finalDestinationURL))"
            )

            if request.cleanupSessionFiles {
                emit(percent: 0.98, status: "Czyszczenie plików tymczasowych sesji")
            }

            emit(percent: 1.0, status: "Instalator przygotowany")
            flowSuccess = true
            outputAppPath = finalDestinationURL.path
        } catch {
            flowSuccess = false
            flowErrorMessage = (error as NSError).localizedDescription
            if error is DownloaderAssemblySecurityRejection {
                flowErrorKey = HelperDownloaderErrorLocalizationKey.securityCheckFailed.rawValue
            }
        }

        removePrivateStagingIfNeeded()

        var cleanupSucceeded = false
        var cleanupErrorMessage: String?
        if cleanupRequested {
            do {
                try cleanupSessionDirectory(sessionRootDirectory)
                cleanupSucceeded = true
            } catch {
                cleanupSucceeded = false
                cleanupErrorMessage = error.localizedDescription
            }
        }

        if !flowSuccess, let cleanupErrorMessage, cleanupRequested {
            flowErrorMessage = "\(flowErrorMessage ?? "Nieznany błąd"). Dodatkowo cleanup sesji nie powiódł się: \(cleanupErrorMessage)"
        }

        return DownloaderAssemblyResultPayload(
            workflowID: workflowID,
            success: flowSuccess,
            outputAppPath: outputAppPath,
            errorMessage: flowErrorMessage,
            cleanupRequested: cleanupRequested,
            cleanupSucceeded: cleanupSucceeded,
            cleanupErrorMessage: cleanupErrorMessage,
            errorKey: flowErrorKey
        )
    }

    var isInstallerBasedOldestAssemblyRequest: Bool {
        let expected = request.expectedAppName.lowercased()
        return expected.contains("yosemite")
            || expected.contains("el capitan")
            || expected.contains("sierra")
    }
}
