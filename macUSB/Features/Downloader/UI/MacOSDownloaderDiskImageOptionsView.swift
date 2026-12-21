import SwiftUI
import AppKit

struct MacOSDownloaderDiskImageOptionsView: View {
    @Binding var showAllAvailableVersions: Bool
    @Binding var showBetaVersions: Bool
    @Binding var selectedDownloadKind: MacOSDownloadKind
    @Binding var createDiskImage: Bool
    @Binding var diskImageDestinationDirectoryURL: URL?
    @Binding var preserveDownloadedFilesInDebug: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(String(localized: "downloader.options.title", table: "Downloader"))
                .font(.headline)

            Toggle(String(localized: "downloader.options.show_all_versions", table: "Downloader"), isOn: $showAllAvailableVersions)
                .toggleStyle(.checkbox)

            Toggle(
                String(localized: "downloader.options.showBetaVersions", table: "Downloader"),
                isOn: $showBetaVersions
            )
            .toggleStyle(.checkbox)

            Toggle(isOn: restoreImageToggleBinding) {
                Text("downloader.ipsw.option.title", tableName: "Downloader")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .toggleStyle(.checkbox)

            Toggle(isOn: diskImageToggleBinding) {
                Text("downloader.disk_image.option.title", tableName: "Downloader")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .toggleStyle(.checkbox)
            .disabled(selectedDownloadKind == .restoreImage)

            if savesDiskImage, let diskImageDestinationDirectoryURL {
                HStack(spacing: 10) {
                    Text(abbreviatedDestination(diskImageDestinationDirectoryURL))
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                        .help(diskImageDestinationDirectoryURL.path)

                    Spacer(minLength: 8)

                    Button {
                        chooseDiskImageDestination(isInitialSelection: false)
                    } label: {
                        Text("downloader.disk_image.folder.change", tableName: "Downloader")
                    }
                    .macUSBSecondaryButtonStyle()
                    .help(String(localized: "downloader.disk_image.folder.change_help", table: "Downloader"))
                }
                .padding(.leading, 22)
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            #if DEBUG
            HStack(spacing: 10) {
                Capsule()
                    .fill(Color.secondary.opacity(0.20))
                    .frame(height: 1)
                Text(verbatim: "Developer")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Capsule()
                    .fill(Color.secondary.opacity(0.20))
                    .frame(height: 1)
            }
            .padding(.vertical, 2)

            Toggle(isOn: $preserveDownloadedFilesInDebug) {
                Text(verbatim: "Save downloaded files (Debug)")
            }
            .toggleStyle(.checkbox)
            #endif

            Spacer(minLength: 0)

            HStack {
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Text(String(localized: "downloader.action.ok", table: "Downloader"))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                }
                .macUSBPrimaryButtonStyle()
            }
        }
        .animation(.easeInOut(duration: 0.24), value: savesDiskImage)
        .padding(18)
        .frame(width: 420, height: 360)
    }

    private var savesDiskImage: Bool {
        createDiskImage && selectedDownloadKind == .installer
    }

    private var restoreImageToggleBinding: Binding<Bool> {
        Binding(
            get: { selectedDownloadKind == .restoreImage },
            set: { selectedDownloadKind = $0 ? .restoreImage : .installer }
        )
    }

    private var diskImageToggleBinding: Binding<Bool> {
        Binding(
            get: { savesDiskImage },
            set: { newValue in
                if newValue {
                    chooseDiskImageDestination(isInitialSelection: true)
                } else {
                    withAnimation(.easeInOut(duration: 0.24)) {
                        createDiskImage = false
                    }
                }
            }
        )
    }

    private func chooseDiskImageDestination(isInitialSelection: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.title = String(localized: "downloader.disk_image.picker.title", table: "Downloader")
        panel.message = String(localized: "downloader.disk_image.picker.message", table: "Downloader")
        panel.prompt = String(localized: "downloader.disk_image.picker.prompt", table: "Downloader")
        if let diskImageDestinationDirectoryURL {
            panel.directoryURL = diskImageDestinationDirectoryURL
        }

        guard panel.runModal() == .OK, let selectedURL = panel.url else {
            if isInitialSelection, diskImageDestinationDirectoryURL == nil {
                createDiskImage = false
            }
            return
        }

        withAnimation(.easeInOut(duration: 0.24)) {
            diskImageDestinationDirectoryURL = selectedURL.standardizedFileURL
            createDiskImage = true
        }
    }

    private func abbreviatedDestination(_ url: URL) -> String {
        let lastComponent = url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent
        return "…/\(lastComponent)"
    }
}
