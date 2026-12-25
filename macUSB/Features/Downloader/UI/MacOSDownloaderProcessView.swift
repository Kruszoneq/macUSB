import SwiftUI

extension MacOSDownloaderWindowShellView {
    func downloaderProgressSection(for entry: MacOSInstallerEntry) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "downloader.process.title", table: "Downloader"))
                .font(.headline)

            ScrollView {
                VStack(alignment: .leading, spacing: MacUSBDesignTokens.sectionGroupSpacing) {
                    StatusCard(tone: .subtle, density: .compact) {
                        HStack(spacing: 12) {
                            installerIconView(for: entry)
                                .frame(width: 36, height: 36)

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 7) {
                                    Text(String(
                                        format: String(localized: "downloader.installer.identity.format", table: "Downloader"),
                                        entry.family,
                                        entry.version
                                    ))
                                        .font(.headline)
                                        .foregroundStyle(.primary)

                                    betaBadge(for: entry, isSelected: false)
                                }

                                if shouldShowBuild(entry.build) {
                                    Text(entry.build)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                        }
                    }

                    ZStack(alignment: .topLeading) {
                        if downloadFlowModel.isFinished {
                            downloadSummaryView
                                .transition(downloaderScreenTransition)
                        } else {
                            VStack(
                                alignment: .leading,
                                spacing: MacUSBDesignTokens.sectionGroupSpacing
                            ) {
                                if let networkWarningMessage = downloadFlowModel.networkWarningMessage,
                                   !networkWarningMessage.isEmpty {
                                    StatusCard(tone: .warning, density: .compact) {
                                        HStack(alignment: .top, spacing: 10) {
                                            Image(systemName: "exclamationmark.triangle.fill")
                                                .font(.title3)
                                                .foregroundStyle(.orange)

                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(String(localized: "downloader.network.warning.title", table: "Downloader"))
                                                    .font(.subheadline.weight(.semibold))
                                                    .foregroundStyle(.macUSBStatusText(.warning))
                                                Text(networkWarningMessage)
                                                    .font(.caption)
                                                    .foregroundStyle(.macUSBStatusText(.warning))
                                            }
                                            Spacer(minLength: 0)
                                        }
                                    }
                                }

                                if !downloadFlowModel.suppressInlineFailureMessage,
                                   let failureMessage = downloadFlowModel.failureMessage,
                                   !failureMessage.isEmpty {
                                    StatusCard(tone: .warning, density: .compact) {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(String(localized: "downloader.summary.failed.title", table: "Downloader"))
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.macUSBStatusText(.warning))
                                            Text(failureMessage)
                                                .font(.caption)
                                                .foregroundStyle(.macUSBStatusText(.warning))
                                        }
                                    }
                                }

                                downloadStageSectionDivider

                                VStack(spacing: 10) {
                                    ForEach(visibleDownloadStages, id: \.self) { stage in
                                        downloadStageRow(for: stage)
                                    }
                                }
                                .animation(
                                    MacUSBDesignTokens.stageTransitionAnimation,
                                    value: downloadStageMotionStates
                                )
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .transition(downloaderScreenTransition)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .animation(
                        MacUSBDesignTokens.stageTransitionAnimation,
                        value: downloadFlowModel.isFinished
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(MacUSBDesignTokens.panelInnerPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .macUSBPanelSurface(.neutral)
            .clipped()
#if swift(>=5.9)
            .scrollIndicators(.hidden)
#endif
        }
    }

    var downloadStageSectionDivider: some View {
        HStack(spacing: 10) {
            Capsule()
                .fill(Color.secondary.opacity(0.20))
                .frame(height: 1)
            Text(String(localized: "downloader.process.stages.title", table: "Downloader"))
                .font(.caption)
                .foregroundStyle(.secondary)
            Capsule()
                .fill(Color.secondary.opacity(0.20))
                .frame(height: 1)
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 2)
    }

    @ViewBuilder
    func downloadStageRow(for stage: MontereyDownloadFlowStage) -> some View {
        let stageState = downloadFlowModel.visualState(for: stage)

        Group {
            switch stageState {
            case .pending:
                StatusCard(tone: .subtle, density: .compact) {
                    HStack(spacing: 12) {
                        Image(systemName: pendingIconForDownloadStage(stage))
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .frame(width: 24)
                        Text(downloadStageTitle(for: stage))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }

            case .active:
                StatusCard(
                    tone: .active,
                    cornerRadius: MacUSBDesignTokens.prominentPanelCornerRadius(for: currentVisualMode())
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            Image(systemName: activeIconForDownloadStage(stage))
                                .font(.title3)
                                .foregroundColor(.accentColor)
                                .frame(width: 24)
                            Text(downloadStageTitle(for: stage))
                                .font(.headline)
                            Spacer()
                            if stage == .downloading {
                                Text(downloadProgressText())
                                    .font(.title3.monospacedDigit())
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.macUSBStatusText(.active))
                            }
                        }

                        if let description = downloadStageDescription(for: stage) {
                            Text(description)
                                .font(.subheadline)
                                .foregroundStyle(.macUSBStatusSecondaryText)
                        }

                        if let progress = downloadStageProgress(for: stage) {
                            ProgressView(value: progress)
                                .progressViewStyle(.linear)
                        } else {
                            ProgressView()
                                .progressViewStyle(.linear)
                        }

                        if stage == .downloading {
                            HStack {
                                Text(verbatim: downloadSpeedLabelText())
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(.macUSBStatusSecondaryText)
                                Spacer()
                                Text(downloadFlowModel.downloadTransferredText)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.macUSBStatusSecondaryText)
                            }

                            Text(verbatim: downloadRemainingTimeLabelText())
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.macUSBStatusSecondaryText)
                                .contentTransition(.opacity)
                                .animation(
                                    .easeInOut(duration: 0.24),
                                    value: downloadFlowModel.downloadRemainingSeconds == nil
                                )
                        }
                    }
                }

            case .completed:
                StatusCard(tone: .neutral, density: .compact) {
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3)
                            .foregroundColor(.green)
                            .frame(width: 24)
                        Text(downloadStageTitle(for: stage))
                            .font(.subheadline)
                        Spacer()
                    }
                }
            }
        }
        .id(stageState)
        .scaleEffect(MacUSBDesignTokens.stageScale(isActive: stageState == .active))
        .transition(MacUSBDesignTokens.stageCardTransition(isActive: stageState == .active))
    }

    private var downloadStageMotionStates: [DownloadStageVisualState] {
        visibleDownloadStages.map(downloadFlowModel.visualState(for:))
    }

    private var visibleDownloadStages: [MontereyDownloadFlowStage] {
        MontereyDownloadFlowStage.allCases.filter { stage in
            switch stage {
            case .buildingInstaller:
                return activeDownloadEntry?.isRestoreImage != true
            case .creatingDiskImage:
                return downloadFlowModel.diskImageDestination != nil
            case .savingRestoreImage:
                return activeDownloadEntry?.isRestoreImage == true
            case .connection, .downloading, .verifying, .cleanup:
                return true
            }
        }
    }

    func pendingIconForDownloadStage(_ stage: MontereyDownloadFlowStage) -> String {
        switch stage {
        case .connection:
            return "network"
        case .downloading:
            return "arrow.down.circle"
        case .verifying:
            return "checkmark.shield"
        case .buildingInstaller:
            return "shippingbox"
        case .creatingDiskImage:
            return "externaldrive.badge.plus"
        case .savingRestoreImage:
            return "folder"
        case .cleanup:
            return "checkmark.circle"
        }
    }

    func activeIconForDownloadStage(_ stage: MontereyDownloadFlowStage) -> String {
        switch stage {
        case .connection:
            return "network"
        case .downloading:
            return "arrow.down.circle.fill"
        case .verifying:
            return "checkmark.shield.fill"
        case .buildingInstaller:
            return "shippingbox.fill"
        case .creatingDiskImage:
            return "externaldrive.fill.badge.plus"
        case .savingRestoreImage:
            return "folder.fill"
        case .cleanup:
            return "checkmark.circle.fill"
        }
    }

    func downloadStageTitle(for stage: MontereyDownloadFlowStage) -> String {
        switch stage {
        case .connection:
            return String(localized: "downloader.connection.stage.title", table: "Downloader")
        case .downloading:
            return String(localized: "downloader.transfer.stage.title", table: "Downloader")
        case .verifying:
            return String(localized: "downloader.verification.stage.title", table: "Downloader")
        case .buildingInstaller:
            return String(
                format: String(localized: "downloader.assembly.stage.title", table: "Downloader"),
                installerFamilyLabelForBuildStage()
            )
        case .creatingDiskImage:
            return String(localized: "downloader.disk_image.stage.title", table: "Downloader")
        case .savingRestoreImage:
            return String(localized: "downloader.ipsw.save.stage.title", table: "Downloader")
        case .cleanup:
            return String(localized: "downloader.cleanup.stage.title", table: "Downloader")
        }
    }

    private func installerFamilyLabelForBuildStage() -> String {
        guard let entry = activeDownloadEntry else {
            return "macOS"
        }
        let parts = entry.version.split(separator: ".")
        guard let major = parts.first.flatMap({ Int($0) }) else {
            return "macOS"
        }
        let minor = parts.dropFirst().first.flatMap { Int($0) } ?? -1

        if major == 10, minor == 7 {
            return "Mac OS X"
        }
        if major == 10, (8...11).contains(minor) {
            return "OS X"
        }
        return "macOS"
    }

    func downloadStageDescription(for stage: MontereyDownloadFlowStage) -> String? {
        switch stage {
        case .connection:
            return downloadFlowModel.connectionStatusText
        case .downloading:
            return downloadFlowModel.downloadFileName
        case .verifying:
            let fileName = downloadFlowModel.verifyFileName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !fileName.isEmpty else { return nil }
            if fileName == String(localized: "downloader.transfer.status.waiting", table: "Downloader") {
                return fileName
            }
            return String(
                format: String(localized: "downloader.verification.status.checking_file", table: "Downloader"),
                fileName
            )
        case .buildingInstaller:
            return downloadFlowModel.buildStatusText
        case .creatingDiskImage:
            switch downloadFlowModel.diskImageStageStatus {
            case .preparing:
                return String(localized: "downloader.disk_image.stage.preparing", table: "Downloader")
            case .creating:
                return String(localized: "downloader.disk_image.stage.creating", table: "Downloader")
            case .removingSource:
                return String(localized: "downloader.disk_image.stage.removing_source", table: "Downloader")
            case .completed:
                return String(localized: "downloader.disk_image.stage.completed", table: "Downloader")
            }
        case .savingRestoreImage:
            return String(localized: "downloader.ipsw.save.status.moving", table: "Downloader")
        case .cleanup:
            return downloadFlowModel.cleanupStatusText
        }
    }

    func downloadStageProgress(for stage: MontereyDownloadFlowStage) -> Double? {
        switch stage {
        case .connection:
            return nil
        case .downloading:
            return downloadFlowModel.downloadProgress
        case .verifying:
            return activeDownloadEntry?.isRestoreImage == true ? downloadFlowModel.verifyProgress : nil
        case .buildingInstaller:
            return nil
        case .creatingDiskImage:
            return nil
        case .savingRestoreImage:
            return downloadFlowModel.restoreImageSaveProgress
        case .cleanup:
            return nil
        }
    }

    func downloadProgressText() -> String {
        let bounded = min(max(downloadFlowModel.downloadProgress, 0), 1)
        return "\(Int((bounded * 100).rounded()))%"
    }

    func downloadSpeedLabelText() -> String {
        let speed = downloadFlowModel.downloadSpeedText
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if speed.isEmpty {
            return String(localized: "downloader.transfer.speed.unavailable", table: "Downloader")
        }
        return String(
            format: String(localized: "downloader.transfer.speed.format", table: "Downloader"),
            speed
        )
    }

    private func remainingTimeText(_ format: String, _ count: Int) -> String {
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        return String(format: format, locale: Locale(identifier: "\(language)@numbers=latn"), count)
    }

    func downloadRemainingTimeLabelText() -> String {
        guard let seconds = downloadFlowModel.downloadRemainingSeconds, seconds.isFinite else {
            return String(localized: "downloader.transfer.remaining_time.estimating", table: "Downloader")
        }
        let bounded = min(max(seconds, 0), 999_999 * 86_400)

        let wholeSeconds = max(1, Int(bounded.rounded()))
        if wholeSeconds < 60 {
            return remainingTimeText(
                String(localized: "downloader.transfer.remaining_time.seconds", table: "Downloader"),
                wholeSeconds
            )
        }
        let wholeMinutes = max(1, Int((bounded / 60).rounded()))
        if wholeMinutes < 60 {
            return remainingTimeText(
                String(localized: "downloader.transfer.remaining_time.minutes", table: "Downloader"),
                wholeMinutes
            )
        }
        let wholeHours = max(1, Int((bounded / 3_600).rounded()))
        if wholeHours < 24 {
            return remainingTimeText(
                String(localized: "downloader.transfer.remaining_time.hours", table: "Downloader"),
                wholeHours
            )
        }
        return remainingTimeText(
            String(localized: "downloader.transfer.remaining_time.days", table: "Downloader"),
            max(1, Int((bounded / 86_400).rounded()))
        )
    }

}
