import Foundation

struct MacOSRestoreImageLibrary: Decodable {
    struct Family: Decodable {
        let name: String
        let majorVersion: Int
    }

    struct Image: Decodable {
        let version: String
        let build: String
        let isBeta: Bool
        let modelSet: String
        let url: URL
    }

    let families: [Family]
    let modelSets: [String: [String]]
    let images: [Image]

    func familyName(forVersion version: String) -> String {
        let majorVersion = version.split(separator: ".").first.flatMap { Int($0) }
        return families.first { $0.majorVersion == majorVersion }?.name ?? "macOS"
    }
}

extension MacOSCatalogService {
    struct RestoreImageMetadata {
        let sizeBytes: Int64
        let sha256: String
    }

    func fetchRestoreImages(
        phase: @escaping PhaseSink
    ) async throws -> [MacOSInstallerEntry] {
        try Task.checkCancellation()

        phase(String(localized: "downloader.discovery.status.downloading_catalog", table: "Downloader"))
        let library = try loadRestoreImageLibrary()
        let latestEntries = try await fetchLatestRestoreImages(library: library)
        let latestBuilds = Set(latestEntries.map(\.build))
        let libraryEntries = library.images
            .filter { !latestBuilds.contains($0.build) }
            .map { image in
                restoreImageEntry(
                    version: image.version,
                    build: image.build,
                    url: image.url,
                    releaseChannel: image.isBeta ? .publicBeta : .stable,
                    compatibleModelIDs: library.modelSets[image.modelSet] ?? [],
                    library: library
                )
            }

        phase(String(localized: "downloader.ipsw.discovery.status.checking_files", table: "Downloader"))
        let candidates = latestEntries + libraryEntries
        let availableEntries = try await verifiableRestoreImages(candidates)
        AppLogging.info(
            "IPSW files with a server SHA-256 checksum: \(availableEntries.count) of \(candidates.count); latest index entries: \(latestEntries.count).",
            stage: .downloader, workflow: .discovery
        )
        return classifyingModelSpecificEntries(availableEntries)
    }

    func fetchRestoreImageManifest(
        for entry: MacOSInstallerEntry,
        phase: @escaping PhaseSink
    ) async throws -> DownloadManifest {
        phase(String(localized: "downloader.discovery.status.checking_file_sizes", table: "Downloader"))
        guard let metadata = try await fetchRestoreImageMetadataWithRetry(from: entry.sourceURL) else {
            throw DiscoveryError.invalidResponse(entry.sourceURL)
        }

        let item = DownloadManifestItem(
            order: 0,
            name: entry.sourceURL.lastPathComponent,
            url: entry.sourceURL,
            packageIdentifier: nil,
            expectedSizeBytes: metadata.sizeBytes,
            expectedDigest: metadata.sha256,
            digestAlgorithm: "SHA-256",
            integrityDataURL: nil
        )
        return DownloadManifest(
            productID: entry.id,
            systemName: entry.name,
            systemVersion: entry.version,
            systemBuild: entry.build,
            distributionURL: nil,
            items: [item],
            totalExpectedBytes: metadata.sizeBytes
        )
    }

    private func loadRestoreImageLibrary() throws -> MacOSRestoreImageLibrary {
        guard let url = Bundle.main.url(forResource: "RestoreImages", withExtension: "json") else {
            throw DiscoveryError.invalidCatalogFormat
        }
        return try JSONDecoder().decode(MacOSRestoreImageLibrary.self, from: Data(contentsOf: url))
    }

    private func fetchLatestRestoreImages(
        library: MacOSRestoreImageLibrary
    ) async throws -> [MacOSInstallerEntry] {
        let data = try await fetchData(from: Constants.restoreImageIndexURL)
        guard
            let index = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
            let indexVersions = index["MobileDeviceSoftwareVersionsByVersion"] as? [String: [String: Any]]
        else {
            throw DiscoveryError.invalidCatalogFormat
        }

        var modelIDsByURL: [URL: Set<String>] = [:]
        var descriptorsByURL: [URL: [String: String]] = [:]
        for indexVersion in indexVersions.values {
            let models = indexVersion["MobileDeviceSoftwareVersions"] as? [String: Any] ?? [:]
            for (modelID, modelNode) in models where !modelID.hasPrefix("VirtualMac") {
                for descriptor in restoreImageDescriptors(in: modelNode) {
                    guard
                        let url = descriptor["FirmwareURL"].flatMap(URL.init(string:)),
                        isAllowedHost(url), isDownloadAssetURL(url)
                    else {
                        continue
                    }
                    descriptorsByURL[url] = descriptor
                    modelIDsByURL[url, default: []].insert(modelID)
                }
            }
        }

        let entries = descriptorsByURL.compactMap { url, descriptor -> MacOSInstallerEntry? in
            guard let version = descriptor["ProductVersion"], let build = descriptor["BuildVersion"] else {
                return nil
            }
            return restoreImageEntry(
                version: version,
                build: build,
                url: url,
                releaseChannel: .stable,
                compatibleModelIDs: (modelIDsByURL[url] ?? []).sorted {
                    $0.localizedStandardCompare($1) == .orderedAscending
                },
                library: library
            )
        }
        guard !entries.isEmpty else {
            throw DiscoveryError.invalidCatalogFormat
        }
        return entries
    }

    private func restoreImageDescriptors(in node: Any) -> [[String: String]] {
        guard let dictionary = node as? [String: Any] else { return [] }
        if dictionary["FirmwareURL"] != nil {
            return [dictionary.compactMapValues { $0 as? String }]
        }
        return dictionary.values.flatMap(restoreImageDescriptors(in:))
    }

    private func restoreImageEntry(
        version: String,
        build: String,
        url: URL,
        releaseChannel: MacOSInstallerReleaseChannel,
        compatibleModelIDs: [String],
        library: MacOSRestoreImageLibrary
    ) -> MacOSInstallerEntry {
        let family = library.familyName(forVersion: version)
        return MacOSInstallerEntry(
            id: "ipsw|\(releaseChannel.rawValue)|\(family)|\(version)|\(build)",
            family: family,
            name: family,
            version: version,
            build: build,
            installerSizeText: nil,
            sourceURL: url,
            catalogProductID: nil,
            releaseChannel: releaseChannel,
            catalogURL: nil,
            compatibleModelIDs: compatibleModelIDs
        )
    }

    private func verifiableRestoreImages(
        _ candidates: [MacOSInstallerEntry]
    ) async throws -> [MacOSInstallerEntry] {
        var verifiableEntries: [MacOSInstallerEntry] = []
        var lastError: Error?
        var pendingCandidates = candidates.makeIterator()

        try await withThrowingTaskGroup(of: Result<MacOSInstallerEntry?, Error>.self) { group in
            for _ in 0..<Constants.maxRestoreImageProbeConcurrency {
                guard let candidate = pendingCandidates.next() else { break }
                group.addTask { try await self.probeRestoreImage(candidate) }
            }

            while let result = try await group.next() {
                switch result {
                case let .success(entry):
                    if let entry {
                        verifiableEntries.append(entry)
                    }
                case let .failure(error):
                    lastError = error
                }

                if let candidate = pendingCandidates.next() {
                    group.addTask { try await self.probeRestoreImage(candidate) }
                }
            }
        }

        if verifiableEntries.isEmpty, let lastError {
            throw lastError
        }
        return verifiableEntries
    }

    private func probeRestoreImage(
        _ entry: MacOSInstallerEntry
    ) async throws -> Result<MacOSInstallerEntry?, Error> {
        do {
            guard let metadata = try await fetchRestoreImageMetadataWithRetry(from: entry.sourceURL) else {
                AppLogging.info(
                    "IPSW file skipped because the server provides no SHA-256 checksum or size: \(entry.displayTitle).",
                    stage: .downloader, workflow: .discovery
                )
                return .success(nil)
            }
            return .success(entry.with(installerSizeText: formatSizeInGigabytes(bytes: metadata.sizeBytes)))
        } catch {
            try Task.checkCancellation()
            AppLogging.error(
                "IPSW file check failed for \(entry.displayTitle): \(error.localizedDescription)",
                stage: .downloader, workflow: .discovery
            )
            return .failure(error)
        }
    }

    private func fetchRestoreImageMetadataWithRetry(from url: URL) async throws -> RestoreImageMetadata? {
        for attempt in 1..<Constants.maxSizeProbeAttempts {
            do {
                return try await fetchRestoreImageMetadata(from: url)
            } catch {
                try Task.checkCancellation()
                guard isTransientProbeError(error) else { throw error }
                try await Task.sleep(nanoseconds: retryDelayNanoseconds(forAttempt: attempt))
            }
        }
        return try await fetchRestoreImageMetadata(from: url)
    }

    private func fetchRestoreImageMetadata(from url: URL) async throws -> RestoreImageMetadata? {
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.timeoutInterval = Constants.requestTimeout

        let (_, response) = try await session.data(for: request)
        guard
            let httpResponse = response as? HTTPURLResponse,
            (200...299).contains(httpResponse.statusCode),
            isAllowedHost(httpResponse.url ?? url),
            let sizeBytes = contentLength(from: httpResponse),
            let sha256 = httpResponse.value(forHTTPHeaderField: Constants.restoreImageChecksumHeader)?.lowercased(),
            sha256.count == 64, sha256.allSatisfy(\.isHexDigit)
        else {
            return nil
        }
        return RestoreImageMetadata(sizeBytes: sizeBytes, sha256: sha256)
    }
}
