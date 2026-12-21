import SwiftUI
import Combine

@MainActor
final class MacOSDownloaderLogic: ObservableObject {
    @Published private(set) var state: DownloaderDiscoveryState = .idle
    @Published private(set) var familyGroups: [MacOSInstallerFamilyGroup] = []
    @Published private(set) var statusText: String = ""
    @Published private(set) var errorText: String?
    @Published private(set) var unrecognizedLocalInstallerCount = 0
    @Published private(set) var downloadKind: MacOSDownloadKind

    var isLoading: Bool {
        state == .loading
    }

    private var discoveryTask: Task<Void, Never>?
    private let catalogService: MacOSCatalogService
    private var localInstallerSnapshot: MacOSLocalInstallerDiscoverySnapshot?

    init(downloadKind: MacOSDownloadKind = .installer, session: URLSession = .shared) {
        self.downloadKind = downloadKind
        self.catalogService = MacOSCatalogService(session: session)
    }

    func startDiscovery() {
        cancelDiscovery(updateState: false)
        state = .loading
        errorText = nil
        if localInstallerSnapshot == nil {
            unrecognizedLocalInstallerCount = 0
        }
        statusText = String(localized: "downloader.connection.status.connecting", table: "Downloader")

        AppLogging.info("Installer discovery started.", stage: .downloader, workflow: .discovery)
        AppLogging.info("Started checking available macOS/OS X installers.", stage: .downloader, workflow: .discovery)

        discoveryTask = Task { [weak self] in
            guard let self else { return }
            await self.runDiscovery()
        }
    }

    func switchDownloadKind(to downloadKind: MacOSDownloadKind) {
        guard downloadKind != self.downloadKind else { return }
        self.downloadKind = downloadKind
        familyGroups = []
        startDiscovery()
    }

    func cancelDiscovery(updateState: Bool = true) {
        guard let discoveryTask else { return }
        discoveryTask.cancel()
        self.discoveryTask = nil

        if updateState {
            state = .cancelled
            statusText = ""
            AppLogging.info("Cancelled discovery of available system versions.", stage: .downloader, workflow: .discovery)
        }
    }

    func prepareDownloadManifest(
        for entry: MacOSInstallerEntry,
        phase: @escaping @Sendable (String) -> Void
    ) async throws -> DownloadManifest {
        try await catalogService.fetchDownloadManifest(for: entry, phase: phase)
    }

    func isOldestDownloadTarget(_ entry: MacOSInstallerEntry) -> Bool {
        catalogService.isOldestInstallerTarget(entry)
    }

    func isLegacyAssemblyTarget(_ entry: MacOSInstallerEntry) -> Bool {
        catalogService.isLegacyAssemblyTarget(entry)
    }

    func loggingWorkflow(for entry: MacOSInstallerEntry) -> AppLogging.Workflow {
        if entry.isRestoreImage { return .ipsw }
        if isOldestDownloadTarget(entry) { return .oldest }
        return isLegacyAssemblyTarget(entry) ? .legacy : .modern
    }

    func supportsProductionDownload(_ entry: MacOSInstallerEntry) -> Bool {
        catalogService.isSupportedDownloadTarget(entry)
    }

    private func runDiscovery() async {
        do {
            let result = try await discoverEntries()
            try Task.checkCancellation()

            familyGroups = Self.makeGroups(from: result.entries)
            unrecognizedLocalInstallerCount = result.unrecognizedLocalInstallerCount
            state = .loaded
            statusText = ""
            discoveryTask = nil

            AppLogging.info(
                "Discovery completed successfully. Found \(result.entries.count) entries; unrecognized local installers: \(result.unrecognizedLocalInstallerCount).",
                stage: .downloader, workflow: .discovery
            )
        } catch is CancellationError {
            state = .cancelled
            statusText = ""
            discoveryTask = nil
            AppLogging.info("Discovery cancelled by the user.", stage: .downloader, workflow: .discovery)
        } catch {
            state = .failed
            statusText = ""
            errorText = error.localizedDescription
            discoveryTask = nil
            AppLogging.error(
                "System version discovery failed: \(error.localizedDescription)",
                stage: .downloader, workflow: .discovery
            )
        }
    }

    private func discoverEntries() async throws -> MacOSInstallerDiscoveryResult {
        let updateStatus: MacOSCatalogService.PhaseSink = { [weak self] phase in
            Task { @MainActor [weak self] in
                self?.statusText = phase
            }
        }

        if downloadKind == .restoreImage {
            return MacOSInstallerDiscoveryResult(
                entries: try await catalogService.fetchRestoreImages(phase: updateStatus),
                unrecognizedLocalInstallerCount: 0
            )
        }

        let localSnapshot: MacOSLocalInstallerDiscoverySnapshot
        if let localInstallerSnapshot {
            localSnapshot = localInstallerSnapshot
            AppLogging.info(
                "Reusing local installer discovery result from the active downloader session.",
                stage: .downloader, workflow: .discovery
            )
        } else {
            statusText = String(
                localized: "downloader.local_installers.discovery_status", table: "Downloader"
            )
            AppLogging.info(
                "Started local installer discovery on opening downloader.",
                stage: .downloader, workflow: .discovery
            )
            let discoveredSnapshot = try await catalogService.discoverLocalInstallers()
            try Task.checkCancellation()
            localInstallerSnapshot = discoveredSnapshot
            unrecognizedLocalInstallerCount =
                discoveredSnapshot.unrecognizedInstallerCount
            localSnapshot = discoveredSnapshot
        }

        let entries = try await catalogService.fetchInstallers(phase: updateStatus)

        try Task.checkCancellation()

        return catalogService.applyingLocalInstallerSnapshot(
            localSnapshot,
            to: entries
        )
    }
}
