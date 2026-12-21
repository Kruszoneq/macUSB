import AppKit
import SwiftUI

/// Target selector of the analysis screen. AppKit draws a blocked row in the
/// disabled text color while it stays choosable, so choosing it can explain why it
/// can't be selected. NSPopUpButton sends its action for every choice, including
/// the current row, which keeps a failed selection actionable as well.
struct AnalysisUSBTargetPopUpButton: NSViewRepresentable {
    struct Item: Equatable {
        let selectionID: String?
        let title: String
        let isBlocked: Bool
    }

    let items: [Item]
    let selectionID: String?
    /// Choosing the current row again repeats selection handling (failed selection).
    let reselectsCurrentItem: Bool
    let onSelect: (String?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSPopUpButton {
        let button = NSPopUpButton(frame: .zero, pullsDown: false)
        button.autoenablesItems = false
        button.target = context.coordinator
        button.action = #selector(Coordinator.choose(_:))
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return button
    }

    func updateNSView(_ button: NSPopUpButton, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        button.isEnabled = context.environment.isEnabled
        if coordinator.items != items {
            coordinator.items = items
            button.removeAllItems()
            for item in items {
                let menuItem = NSMenuItem(title: item.title, action: nil, keyEquivalent: "")
                if item.isBlocked {
                    menuItem.attributedTitle = NSAttributedString(string: item.title, attributes: [
                        .font: button.font ?? NSFont.menuFont(ofSize: 0),
                        .foregroundColor: NSColor.disabledControlTextColor,
                    ])
                }
                button.menu?.addItem(menuItem)
            }
        }
        coordinator.selectCurrentItem(in: button)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView button: NSPopUpButton, context: Context) -> CGSize? {
        let fitting = button.intrinsicContentSize
        return CGSize(width: proposal.width ?? fitting.width, height: fitting.height)
    }

    final class Coordinator: NSObject {
        var parent: AnalysisUSBTargetPopUpButton
        var items: [Item] = []

        init(_ parent: AnalysisUSBTargetPopUpButton) {
            self.parent = parent
        }

        func selectCurrentItem(in button: NSPopUpButton) {
            let index = items.firstIndex { $0.selectionID == parent.selectionID } ?? 0
            if button.indexOfSelectedItem != index, items.indices.contains(index) {
                button.selectItem(at: index)
            }
        }

        @objc func choose(_ sender: NSPopUpButton) {
            let index = sender.indexOfSelectedItem
            guard items.indices.contains(index) else { return }
            let item = items[index]
            if item.isBlocked {
                // A blocked row never becomes the shown selection.
                selectCurrentItem(in: sender)
            } else if item.selectionID == parent.selectionID && !parent.reselectsCurrentItem {
                return
            }
            parent.onSelect(item.selectionID)
        }
    }
}
