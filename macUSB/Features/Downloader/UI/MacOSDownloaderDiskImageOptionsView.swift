import SwiftUI

struct MacOSDownloaderDiskImageOptionsView: View {
    @Binding var showAllAvailableVersions: Bool
    @Binding var showBetaVersions: Bool
    @Binding var selectedDownloadKind: MacOSDownloadKind
    @Binding var createDiskImage: Bool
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
                    Text(String(localized: "downloader.options.done.action", table: "Downloader"))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                }
                .macUSBPrimaryButtonStyle()
            }
        }
        .padding(18)
        .frame(width: 420, height: 340)
    }

    private var restoreImageToggleBinding: Binding<Bool> {
        Binding(
            get: { selectedDownloadKind == .restoreImage },
            set: { selectedDownloadKind = $0 ? .restoreImage : .installer }
        )
    }

    private var diskImageToggleBinding: Binding<Bool> {
        Binding(
            get: { createDiskImage && selectedDownloadKind == .installer },
            set: { createDiskImage = $0 }
        )
    }
}
