import Foundation

extension MacOSCatalogService {
    /// Reads the hardware identifiers that the distribution's install check accepts.
    /// Modern distributions list Apple silicon `hw.target` values in `supportedDeviceIDs`
    /// and Intel board IDs in `supportedBoardIDs`; older ones list board IDs in `boardIds`.
    func compatibleModelIDs(fromDistribution text: String) -> [String] {
        let listPattern = #"var\s+(?:supportedDeviceIDs|supportedBoardIDs|boardIds)\s*=\s*\[([^\]]*)\]"#
        let identifierPattern = #"['"]([^'"]+)['"]"#
        guard
            let listRegex = try? NSRegularExpression(pattern: listPattern),
            let identifierRegex = try? NSRegularExpression(pattern: identifierPattern)
        else {
            return []
        }

        var identifiers: Set<String> = []
        let fullRange = NSRange(text.startIndex..<text.endIndex, in: text)
        for listMatch in listRegex.matches(in: text, range: fullRange) {
            guard let listRange = Range(listMatch.range(at: 1), in: text) else { continue }
            let listText = String(text[listRange])
            let listTextRange = NSRange(listText.startIndex..<listText.endIndex, in: listText)
            for identifierMatch in identifierRegex.matches(in: listText, range: listTextRange) {
                guard let identifierRange = Range(identifierMatch.range(at: 1), in: listText) else { continue }
                let identifier = listText[identifierRange].trimmingCharacters(in: .whitespacesAndNewlines)
                if !identifier.isEmpty {
                    identifiers.insert(identifier)
                }
            }
        }

        return identifiers.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Marks entries whose supported hardware list is far narrower than the broadest list
    /// in the same family, which identifies builds released only for specific Mac models.
    func classifyingModelSpecificEntries(_ entries: [MacOSInstallerEntry]) -> [MacOSInstallerEntry] {
        var broadestModelCountByFamily: [String: Int] = [:]
        for entry in entries {
            broadestModelCountByFamily[entry.family] = max(
                broadestModelCountByFamily[entry.family] ?? 0,
                entry.compatibleModelIDs.count
            )
        }

        return entries.map { entry in
            let modelCount = entry.compatibleModelIDs.count
            let broadestModelCount = broadestModelCountByFamily[entry.family] ?? 0
            let isModelSpecific = modelCount > 0 && modelCount * 2 < broadestModelCount
            if isModelSpecific {
                AppLogging.info(
                    "Model-specific installer detected: \(entry.name) \(entry.version) (\(entry.build)), channel=\(entry.releaseChannel.rawValue), models=\(entry.compatibleModelIDs.joined(separator: ", ")).",
                    stage: .downloader, workflow: .discovery
                )
            }
            return entry.with(isModelSpecific: isModelSpecific)
        }
    }
}

enum MacOSInstallerListVisibilityPolicy {
    /// Selects the entries shown when every available version is not requested:
    /// the newest general build of each channel; for each hardware set, the newest
    /// model-specific build unless that general build supports those models and supersedes it
    /// with a newer version or, for the same version, a newer build; and every downloaded entry.
    /// The input order is preserved.
    static func defaultVisibleEntries(in sortedEntries: [MacOSInstallerEntry]) -> [MacOSInstallerEntry] {
        var visibleEntryIDs: Set<String> = []
        let channels = Set(sortedEntries.map(\.releaseChannel))

        for channel in channels {
            let channelEntries = sortedEntries.filter { $0.releaseChannel == channel }
            let newestGeneralEntry = channelEntries.first { !$0.isModelSpecific }
            if let newestGeneralEntry {
                visibleEntryIDs.insert(newestGeneralEntry.id)
            }
            let generalModelIDs = Set(newestGeneralEntry?.compatibleModelIDs ?? [])

            var handledModelSets: Set<Set<String>> = []
            for entry in channelEntries where entry.isModelSpecific {
                let modelIDs = Set(entry.compatibleModelIDs)
                guard handledModelSets.insert(modelIDs).inserted else { continue }
                guard let newestGeneralEntry else {
                    visibleEntryIDs.insert(entry.id)
                    continue
                }
                if !modelIDs.isSubset(of: generalModelIDs)
                    || !isSuperseded(entry, by: newestGeneralEntry) {
                    visibleEntryIDs.insert(entry.id)
                }
            }
        }

        for entry in sortedEntries where entry.isDownloaded {
            visibleEntryIDs.insert(entry.id)
        }

        return sortedEntries.filter { visibleEntryIDs.contains($0.id) }
    }

    private static func isSuperseded(
        _ entry: MacOSInstallerEntry,
        by generalEntry: MacOSInstallerEntry
    ) -> Bool {
        switch entry.version.compare(generalEntry.version, options: .numeric) {
        case .orderedAscending:
            return true
        case .orderedDescending:
            return false
        case .orderedSame:
            return entry.build.compare(generalEntry.build, options: .numeric) == .orderedAscending
        }
    }
}
