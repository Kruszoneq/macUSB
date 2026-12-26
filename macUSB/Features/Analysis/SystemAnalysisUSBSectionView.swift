import SwiftUI

struct SystemAnalysisUSBSectionView: View {
    @ObservedObject var logic: AnalysisLogic
    let sectionIconFont: Font
    let isSelectionEnabled: Bool

    private var isSelectedTargetCapacityInsufficient: Bool {
        if case .insufficient = logic.usbTargetPresentationReadiness { return true }
        return false
    }

    /// An Option-selected volume is erased on its own; the rest of its disk stays intact.
    private var isSelectedTargetVolume: Bool {
        logic.selectedDrive?.isWholeDiskTarget == false
    }

    private var destructiveWarningTitle: LocalizedStringResource {
        isSelectedTargetVolume
            ? LocalizedStringResource("analysis.macos.usb.destructive.volume.title", table: "Analysis")
            : LocalizedStringResource("analysis.usb.destructive.title", table: "Analysis")
    }

    private var destructiveWarningDescription: LocalizedStringResource {
        isSelectedTargetVolume
            ? LocalizedStringResource("analysis.macos.usb.destructive.volume.description", table: "Analysis")
            : LocalizedStringResource("analysis.usb.destructive.description", table: "Analysis")
    }

    private var shouldShowWaitingForSystemDetectionCard: Bool {
        let isUSBConnected = !logic.presentedUSBTargets.isEmpty
        let isAwaitingSystemRecognition = logic.recognizedVersion.isEmpty || logic.isAnalyzing
        let isPreparingInitialTargetSnapshot = !logic.hasPreparedUSBTargetSnapshot
        return (isUSBConnected || isPreparingInitialTargetSnapshot)
            && isAwaitingSystemRecognition
            && !isSelectionEnabled
            && logic.usbDiscoveryNotice == nil
    }

    private func pickerDisplayName(for drive: USBDrive) -> String {
        if logic.usbDiscoveryPresentationState.failure != nil || logic.usbDiscoveryPresentationState.snapshot?.verification[drive.selectionID]?.problem != nil {
            return drive.displayName(detail: String(localized: "analysis.usb.discovery.unavailable.label", table: "Analysis"))
        }
        return drive.displayName
    }

    private var preservedPickerSelection: USBDrive? {
        guard let selectedDrive = logic.selectedDrive,
              logic.selectableUSBTargets.contains(where: { $0.selectionID == selectedDrive.selectionID }),
              !logic.presentedUSBTargets.contains(where: { $0.selectionID == selectedDrive.selectionID }) else {
            return nil
        }
        return selectedDrive
    }

    private var needsExplicitReselectionAction: Bool {
        guard let problem = logic.usbTargetPresentationReadiness.problem, logic.selectedDrive != nil else { return false }
        return problem != .query(.busy) && problem != .query(.cancelled) && problem != .confirmationExpired
    }

    /// Placeholder, a retained selection that left the presented list, then the
    /// presented targets. The disk that stores the source file is shown but blocked.
    private var targetSelectorItems: [AnalysisUSBTargetPopUpButton.Item] {
        let drives = (preservedPickerSelection.map { [$0] } ?? []) + logic.presentedUSBTargets
        let placeholder = AnalysisUSBTargetPopUpButton.Item(
            selectionID: nil,
            title: String(localized: "analysis.usb.target.placeholder", table: "Analysis"),
            isBlocked: false
        )
        return [placeholder] + drives.map { drive in
            let isBlocked = logic.isSourceMediaTarget(drive)
            let suffix = isBlocked ? " - " + String(localized: "analysis.usb.source_drive.label", table: "Analysis") : ""
            return AnalysisUSBTargetPopUpButton.Item(
                selectionID: drive.selectionID,
                title: pickerDisplayName(for: drive) + suffix,
                isBlocked: isBlocked
            )
        }
    }

    private func sectionDivider(_ title: LocalizedStringResource) -> some View {
        HStack(spacing: 10) {
            Capsule()
                .fill(Color.secondary.opacity(0.20))
                .frame(height: 1)
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            Capsule()
                .fill(Color.secondary.opacity(0.20))
                .frame(height: 1)
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 2)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MacUSBDesignTokens.sectionGroupSpacing) {
            sectionDivider(LocalizedStringResource("analysis.usb.section.title", table: "Analysis"))
            StatusCard(tone: .neutral, density: .compact) {
                HStack(alignment: .top) {
                    Image(systemName: "externaldrive.fill").font(sectionIconFont).foregroundColor(.secondary).frame(width: MacUSBDesignTokens.iconColumnWidth)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("analysis.usb.requirements.title", tableName: "Analysis").font(.headline)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(
                                String(
                                    format: String(localized: "analysis.usb.requirements.capacity", table: "Analysis"),
                                    logic.requiredUSBCapacityDisplayValue
                                )
                            )
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            Text("analysis.usb.requirements.speed", tableName: "Analysis").font(.subheadline).foregroundColor(.secondary)
                            if logic.shouldShowMacOSVolumeSelectionHint {
                                Text("analysis.macos.usb.volume_selection.hint", tableName: "Analysis")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .transition(.move(edge: .top).combined(with: .opacity))
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                if shouldShowWaitingForSystemDetectionCard {
                    StatusCard(tone: .subtle, density: .compact) {
                        HStack(alignment: .center, spacing: 10) {
                            Image(systemName: "hourglass.circle")
                                .font(sectionIconFont)
                                .foregroundColor(.secondary)
                                .frame(width: MacUSBDesignTokens.iconColumnWidth)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(String(localized: "analysis.usb.waiting_for_system_detection.title", table: "Analysis"))
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                Text(String(localized: "analysis.usb.waiting_for_system_detection.description", table: "Analysis"))
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer()
                        }
                    }
                } else {
                    Text("analysis.usb.target.label", tableName: "Analysis").font(.subheadline)
                    if !logic.hasPreparedUSBTargetSnapshot && logic.usbDiscoveryNotice == nil {
                        ProgressView()
                            .controlSize(.small)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else if logic.presentedUSBTargets.isEmpty && logic.usbDiscoveryPresentationState.hasCurrentSnapshot && logic.usbDiscoveryPresentationState.snapshot?.issues.isEmpty == true {
                        StatusCard(tone: .subtle, density: .compact) {
                            HStack(alignment: .center, spacing: 10) {
                                Image(systemName: "externaldrive.badge.questionmark")
                                    .font(sectionIconFont)
                                    .foregroundColor(.secondary)
                                    .frame(width: MacUSBDesignTokens.iconColumnWidth)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("analysis.usb.missing.title", tableName: "Analysis")
                                        .font(.headline)
                                        .foregroundColor(.primary)
                                    Text("analysis.usb.missing.description", tableName: "Analysis")
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer()
                            }
                        }
                    } else if !logic.presentedUSBTargets.isEmpty {
                        AnalysisUSBTargetPopUpButton(
                            items: targetSelectorItems,
                            selectionID: logic.selectedDriveSelectionID,
                            reselectsCurrentItem: needsExplicitReselectionAction,
                            onSelect: { logic.selectUSBTarget($0) }
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .disabled(!isSelectionEnabled)
            .opacity(isSelectionEnabled ? 1.0 : 0.5)

            if let notice = logic.usbDiscoveryNotice {
                AnalysisUSBDiscoveryNoticeView(logic: logic, notice: notice, sectionIconFont: sectionIconFont)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            if logic.selectedDrive != nil {
                if isSelectedTargetCapacityInsufficient {
                    StatusCard(tone: .error, density: .compact) {
                        HStack {
                            Image(systemName: "xmark.circle.fill").font(sectionIconFont).foregroundColor(.red).frame(width: MacUSBDesignTokens.iconColumnWidth)
                            VStack(alignment: .leading) {
                                if logic.selectedDrive?.isWholeDiskTarget == false {
                                    Text("analysis.usb.volume_capacity_too_small.title", tableName: "Analysis")
                                        .font(.headline).foregroundStyle(.macUSBStatusText(.error))
                                } else {
                                    Text("analysis.usb.capacity_too_small.title", tableName: "Analysis")
                                        .font(.headline).foregroundStyle(.macUSBStatusText(.error))
                                }
                                Text(
                                    String(
                                        format: String(localized: "analysis.usb.capacity_too_small.description", table: "Analysis"),
                                        logic.selectedDrive?.isWholeDiskTarget == false
                                            ? logic.requiredVolumeCapacityDisplayValue
                                            : logic.requiredUSBCapacityDisplayValue
                                    )
                                )
                                .font(.caption)
                                .foregroundStyle(.macUSBStatusText(.error))
                            }
                        }
                    }
                    .transition(.opacity)
                }
                if logic.isUSBAvailabilityConfirmationExpired {
                    StatusCard(tone: .warning, density: .compact) {
                        HStack(alignment: .center) {
                            Image(systemName: "exclamationmark.triangle.fill").font(sectionIconFont).foregroundColor(.orange).frame(width: MacUSBDesignTokens.iconColumnWidth)
                            VStack(alignment: .leading) {
                                Text("analysis.usb.discovery.availability.title", tableName: "Analysis").font(.headline).foregroundStyle(.macUSBStatusText(.warning))
                                Text("analysis.usb.discovery.availability.description", tableName: "Analysis").font(.subheadline).foregroundStyle(.macUSBStatusText(.warning))
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
                if !isSelectedTargetCapacityInsufficient {
                    VStack(alignment: .leading, spacing: 15) {
                        StatusCard(tone: .warning, density: .compact) {
                            HStack(alignment: .center) {
                                Image(systemName: "exclamationmark.triangle.fill").font(sectionIconFont).foregroundColor(.orange).frame(width: MacUSBDesignTokens.iconColumnWidth)
                                VStack(alignment: .leading) {
                                    Text(destructiveWarningTitle).font(.headline).foregroundStyle(.macUSBStatusText(.warning))
                                    Text(destructiveWarningDescription).font(.subheadline).foregroundStyle(.macUSBStatusText(.warning))
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
        }
        .animation(.easeInOut(duration: 0.24), value: logic.usbDiscoveryNotice)
        .animation(.easeInOut(duration: 0.24), value: logic.usbTargetPresentationReadiness)
        .animation(.easeInOut(duration: 0.24), value: logic.shouldShowMacOSVolumeSelectionHint)
    }
}
