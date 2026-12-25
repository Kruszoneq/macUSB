import SwiftUI
import AppKit

extension MacOSDownloaderWindowShellView {
    var installerSelectionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                Text(String(localized: "downloader.selection.title", table: "Downloader"))
                    .font(.headline)

                Spacer()

                if prerequisiteController.snapshot?.requiresWarning == true {
                    Button {
                        handlePrerequisiteWarningTap()
                    } label: {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                    }
                    .macUSBSecondaryButtonStyle()
                    .tint(.orange)
                    .disabled(isDiscoveryInProgress || prerequisiteController.isChecking)
                    .opacity(
                        isDiscoveryInProgress || prerequisiteController.isChecking
                            ? 0.65
                            : 1.0
                    )
                    .help(String(localized: "downloader.prerequisites.warning_help", table: "Downloader"))
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
                }

                Button {
                    logic.startDiscovery()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                }
                .macUSBSecondaryButtonStyle()
                .disabled(isDiscoveryInProgress)
                .opacity(isDiscoveryInProgress ? 0.65 : 1.0)
                .help(String(localized: "downloader.selection.refresh.help", table: "Downloader"))

                Button {
                    isOptionsPresented = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "slider.horizontal.3")
                        Text(String(localized: "downloader.options.button.title", table: "Downloader"))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                }
                .macUSBSecondaryButtonStyle()
                .disabled(isDiscoveryInProgress)
                .opacity(isDiscoveryInProgress ? 0.65 : 1.0)
            }
            .animation(
                .easeInOut(duration: 0.22),
                value: prerequisiteController.snapshot?.requiresWarning == true
            )

            installerListArea
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    var isDiscoveryInProgress: Bool {
        switch logic.state {
        case .idle, .loading:
            return true
        case .cancelled, .failed, .loaded:
            return false
        }
    }

    var installerListArea: some View {
        ZStack(alignment: .topLeading) {
            if isDiscoveryInProgress {
                discoveryStatusView
                    .transition(.move(edge: .top).combined(with: .opacity))
            } else {
                postDiscoveryContent
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: isDiscoveryInProgress)
        .padding(MacUSBDesignTokens.panelInnerPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .macUSBPanelSurface(.neutral)
        .clipped()
    }

    @ViewBuilder
    var postDiscoveryContent: some View {
        switch logic.state {
        case .cancelled:
            if logic.familyGroups.isEmpty {
                listMessageView(
                    title: String(localized: "downloader.discovery.cancelled.title", table: "Downloader"),
                    description: String(localized: "downloader.discovery.cancelled.message", table: "Downloader")
                )
            } else {
                installerSectionsView
            }
        case .failed:
            discoveryFailureView
        case .loaded:
            if logic.familyGroups.isEmpty {
                listMessageView(
                    title: String(localized: "downloader.discovery.empty.title", table: "Downloader"),
                    description: isRestoreImageMode
                        ? String(localized: "downloader.ipsw.discovery.empty.message", table: "Downloader")
                        : String(localized: "downloader.discovery.empty.message", table: "Downloader")
                )
            } else {
                installerSectionsView
            }
        case .idle, .loading:
            EmptyView()
        }
    }

    var discoveryStatusView: some View {
        VStack {
            Spacer(minLength: 0)

            VStack(alignment: .center, spacing: 0) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 64, height: 64)
                    .cornerRadius(14)

                Text(String(localized: "downloader.discovery.progress.title", table: "Downloader"))
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .padding(.top, 16)

                Spacer()
                    .frame(height: 10)

                ProgressView()
                    .progressViewStyle(.linear)
                    .frame(maxWidth: 360)

                Text(
                    logic.statusText.isEmpty
                        ? (isRestoreImageMode
                            ? String(localized: "downloader.ipsw.discovery.status.searching", table: "Downloader")
                            : String(localized: "downloader.discovery.status.searching", table: "Downloader"))
                        : logic.statusText
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.top, 12)
            }
            .frame(maxWidth: 420)
            .frame(maxWidth: .infinity)

            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .macUSBPanelSurface(.subtle)
    }

    var discoveryFailureView: some View {
        let isOffline = isDiscoveryOfflineFailure()
        let title = isOffline
            ? String(localized: "downloader.discovery.network_unavailable.title", table: "Downloader")
            : String(localized: "downloader.discovery.failed.title", table: "Downloader")
        let description = isOffline
            ? String(localized: "downloader.discovery.network_unavailable.message", table: "Downloader")
            : String(localized: "downloader.discovery.failed.message", table: "Downloader")

        return StatusCard(tone: .warning, density: .compact) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.title3)
                    .foregroundStyle(.orange)

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.macUSBStatusText(.warning))
                    Text(description)
                        .font(.caption)
                        .foregroundStyle(.macUSBStatusText(.warning))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    func isDiscoveryOfflineFailure() -> Bool {
        guard let errorText = logic.errorText?.lowercased() else {
            return false
        }

        let offlineMarkers = [
            "not connected to internet",
            "network connection was lost",
            "cannot find host",
            "cannot connect to host",
            "dns lookup failed",
            "połączenie internetowe",
            "połączenie z internetem",
            "połączenie sieciowe",
            "brak internetu",
            "brak połączenia",
            "połączenie zostało utracone",
            "nsurlerrordomain -1009",
            "nsurlerrordomain -1005",
            "nsurlerrordomain -1003",
            "nsurlerrordomain -1004",
            "nsurlerrordomain -1006"
        ]

        return offlineMarkers.contains { marker in
            errorText.contains(marker)
        }
    }

    var installerSectionsView: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(visibleFamilyGroups) { group in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(group.family)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)

                        ForEach(group.entries) { entry in
                            installerEntryRow(entry)
                        }
                    }
                }
            }
        }
    }

    func installerEntryRow(_ entry: MacOSInstallerEntry) -> some View {
        let isSelected = selectedInstallerID == entry.id
        let supportsProductionDownload = supportsProductionDownload(entry)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                installerIconView(for: entry)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 7) {
                        Text(String(
                            format: String(localized: "downloader.installer.identity.format", table: "Downloader"),
                            entry.family,
                            entry.version
                        ))
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)

                        betaBadge(for: entry, isSelected: isSelected)
                        downloadedBadge(for: entry)
                        modelSpecificBadge(for: entry)
                    }

                    if let secondaryText = entrySecondaryText(for: entry) {
                        Text(secondaryText)
                            .font(.caption2.italic())
                            .foregroundStyle(isSelected ? AnyShapeStyle(.macUSBStatusSecondaryText) : AnyShapeStyle(.secondary))
                    }

                    if isSelected, entry.isModelSpecific {
                        Text(String(
                            format: String(
                                localized: "downloader.model_specific.supported_models.format",
                                table: "Downloader"
                            ),
                            entry.compatibleModelIDs.joined(separator: ", ")
                        ))
                            .font(.caption2)
                            .foregroundStyle(.macUSBStatusSecondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 2)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                .textSelection(.disabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)

            if isSelected {
                HStack {
                    Spacer()

                    Button {
                        handleDownloadTap(for: entry)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.down.circle.fill")
                            Text(String(localized: "downloader.selection.download.action", table: "Downloader"))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                    }
                    .macUSBPrimaryButtonStyle()
                    .disabled(
                        !supportsProductionDownload || prerequisiteController.isChecking
                    )
                    .opacity(
                        supportsProductionDownload && !prerequisiteController.isChecking
                            ? 1
                            : 0.6
                    )
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .macUSBPanelSurface(isSelected ? .active : .subtle)
        .overlay(
            RoundedRectangle(
                cornerRadius: MacUSBDesignTokens.panelCornerRadius(for: currentVisualMode()),
                style: .continuous
            )
                .stroke(Color.accentColor.opacity(isSelected ? 0.55 : 0), lineWidth: 1.1)
        )
        .contentShape(
            RoundedRectangle(
                cornerRadius: MacUSBDesignTokens.panelCornerRadius(for: currentVisualMode()),
                style: .continuous
            )
        )
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.18)) {
                if selectedInstallerID == entry.id {
                    selectedInstallerID = nil
                } else {
                    selectedInstallerID = entry.id
                }
            }
        }
    }

    var visibleFamilyGroups: [MacOSInstallerFamilyGroup] {
        let channelFilteredGroups: [MacOSInstallerFamilyGroup] =
            logic.familyGroups.compactMap { group -> MacOSInstallerFamilyGroup? in
                let entries = group.entries.filter { entry in
                    showBetaVersions || entry.releaseChannel == .stable
                }
                guard !entries.isEmpty else { return nil }
                return MacOSInstallerFamilyGroup(
                    family: group.family,
                    entries: entries
                )
            }

        guard !showAllAvailableVersions else {
            return channelFilteredGroups
        }

        return channelFilteredGroups.compactMap { group in
            let defaultVisibleEntries = MacOSInstallerListVisibilityPolicy.defaultVisibleEntries(
                in: group.entries
            )
            guard !defaultVisibleEntries.isEmpty else { return nil }
            return MacOSInstallerFamilyGroup(
                family: group.family,
                entries: defaultVisibleEntries
            )
        }
    }

    @ViewBuilder
    func installerIconView(for entry: MacOSInstallerEntry) -> some View {
        if let image = resolveInstallerIcon(for: entry) {
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: 36, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        } else {
            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: 30))
                .foregroundStyle(.secondary)
                .frame(width: 36, height: 36)
        }
    }

    func resolveInstallerIcon(for entry: MacOSInstallerEntry) -> NSImage? {
        let versionKey = normalizedVersionKey(from: entry.version)
        let majorVersionKey = normalizedMajorVersionKey(from: entry.version)
        let nameKey = normalizedSystemNameKey(from: entry.family)
        let nameAliases = iconNameAliases(for: nameKey)

        for alias in nameAliases {
            if let image = loadIcon(named: "os_\(versionKey)_\(alias)") {
                return image
            }
            if let image = loadIcon(named: "os_\(majorVersionKey)_\(alias)") {
                return image
            }
        }

        let iconPaths = Bundle.main.paths(forResourcesOfType: "icns", inDirectory: "Icons/OS")
            + Bundle.main.paths(forResourcesOfType: "icns", inDirectory: nil)

        let fileNames = iconPaths.map({ URL(fileURLWithPath: $0).lastPathComponent })
        for alias in nameAliases {
            if let fileName = fileNames.first(where: {
                matchesMajorVersionIconFile($0, majorVersionKey: majorVersionKey, alias: alias)
            }), let image = loadIcon(named: String(fileName.dropLast(".icns".count))) {
                return image
            }
        }

        return nil
    }

    func loadIcon(named resourceName: String) -> NSImage? {
        if let nestedURL = Bundle.main.url(forResource: resourceName, withExtension: "icns", subdirectory: "Icons/OS") {
            return NSImage(contentsOf: nestedURL)
        }
        if let rootURL = Bundle.main.url(forResource: resourceName, withExtension: "icns") {
            return NSImage(contentsOf: rootURL)
        }
        return nil
    }

    func normalizedVersionKey(from version: String) -> String {
        let parts = version.split(separator: ".")
        guard let major = parts.first else { return version.replacingOccurrences(of: ".", with: "_") }

        if parts.count >= 2 {
            return "\(major)_\(parts[1])"
        }
        return String(major)
    }

    func normalizedMajorVersionKey(from version: String) -> String {
        let major = version.split(separator: ".").first ?? Substring(version)
        return String(major)
    }

    func normalizedSystemNameKey(from name: String) -> String {
        let stripped = name.replacingOccurrences(
            of: #"^(Install\s+)?(Mac\s+OS\s+X|OS\s+X|macOS)\s+"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        .lowercased()

        let components = stripped.split { !$0.isLetter && !$0.isNumber }
        return components.joined(separator: "_")
    }

    func iconNameAliases(for key: String) -> [String] {
        if key == "mavericks" {
            return ["mavericks", "maverics"]
        }
        return [key]
    }

    @ViewBuilder
    func betaBadge(for entry: MacOSInstallerEntry, isSelected: Bool) -> some View {
        if entry.isBeta {
            Text(verbatim: "BETA")
                .font(.caption2.weight(.bold))
                .foregroundStyle(isSelected ? AnyShapeStyle(.macUSBStatusText(.active)) : AnyShapeStyle(Color.secondary))
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(
                    Capsule(style: .continuous)
                        .fill(
                            isSelected
                                ? Color.accentColor.opacity(0.14)
                                : Color.secondary.opacity(0.08)
                        )
                )
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(
                            isSelected
                                ? Color.accentColor.opacity(0.46)
                                : Color.secondary.opacity(0.36),
                            lineWidth: 0.7
                        )
                )
        }
    }

    @ViewBuilder
    func downloadedBadge(for entry: MacOSInstallerEntry) -> some View {
        if entry.isDownloaded {
            Text(String(localized: "downloader.local_installers.downloaded_badge", table: "Downloader"))
                .font(.caption2.weight(.bold))
                .foregroundStyle(.macUSBStatusText(.active))
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.accentColor.opacity(0.14))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(Color.accentColor.opacity(0.46), lineWidth: 0.7)
                )
        }
    }

    @ViewBuilder
    func modelSpecificBadge(for entry: MacOSInstallerEntry) -> some View {
        if entry.isModelSpecific {
            Text(String(localized: "downloader.model_specific.badge", table: "Downloader"))
                .font(.caption2.weight(.bold))
                .foregroundStyle(.macUSBStatusText(.warning))
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.orange.opacity(0.14))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(Color.orange.opacity(0.46), lineWidth: 0.7)
                )
        }
    }

    func shouldShowBuild(_ build: String) -> Bool {
        let trimmed = build.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed.caseInsensitiveCompare("N/A") != .orderedSame
    }

    func entrySecondaryText(for entry: MacOSInstallerEntry) -> String? {
        let sizeText = entry.installerSizeText?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedSize = (sizeText?.isEmpty == false) ? sizeText : nil
        let buildText = shouldShowBuild(entry.build) ? entry.build : nil

        switch (normalizedSize, buildText) {
        case let (.some(size), .some(build)):
            return "\(size) - \(build)"
        case let (.some(size), nil):
            return size
        case let (nil, .some(build)):
            return build
        case (nil, nil):
            return nil
        }
    }

    func matchesMajorVersionIconFile(_ fileName: String, majorVersionKey: String, alias: String) -> Bool {
        guard fileName.hasPrefix("os_"), fileName.hasSuffix(".icns") else { return false }

        let core = String(fileName.dropFirst(3).dropLast(".icns".count))
        let components = core.split(separator: "_")
        guard let first = components.first, first == Substring(majorVersionKey) else { return false }

        let nameStartIndex: Int
        if components.count > 1, Int(components[1]) != nil {
            nameStartIndex = 2
        } else {
            nameStartIndex = 1
        }

        guard components.count > nameStartIndex else { return false }
        let parsedAlias = components[nameStartIndex...].joined(separator: "_")
        return parsedAlias == alias
    }

    func listMessageView(title: String, description: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            Text(description)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
