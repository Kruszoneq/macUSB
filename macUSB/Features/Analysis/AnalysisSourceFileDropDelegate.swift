import SwiftUI
import AppKit

/// Accepts a drag only when it carries exactly one supported source file, so any other
/// drag is refused by the system without highlighting the drop area.
struct AnalysisSourceFileDropDelegate: DropDelegate {
    @Binding var isTargeted: Bool
    let onDrop: (URL) -> Void

    /// `DropInfo` loads file URLs asynchronously, which is too late for validation during
    /// the drag, so the URL is read directly from the drag pasteboard.
    private var draggedSourceURL: URL? {
        let urls = NSPasteboard(name: .drag).readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL] ?? []
        guard urls.count == 1, let url = urls.first, AnalysisSourceFilePolicy.isSupported(url) else { return nil }
        return url
    }

    func validateDrop(info: DropInfo) -> Bool {
        draggedSourceURL != nil
    }

    func dropEntered(info: DropInfo) {
        isTargeted = true
    }

    func dropExited(info: DropInfo) {
        isTargeted = false
    }

    func performDrop(info: DropInfo) -> Bool {
        isTargeted = false
        guard let url = draggedSourceURL else { return false }
        onDrop(url)
        return true
    }
}
