import AppKit
import UserNotifications

@MainActor
enum CreatorTargetAlert {
    private static weak var current: NSAlert?
    private static var owner: UUID?

    static func title(_ reason: USBTargetLoss) -> String {
        switch reason {
        case .disconnected: String(localized: "creator.disconnected.title", table: "Creator")
        case .identity: String(localized: "creator.identity.title", table: "Creator")
        case .transport: String(localized: "creator.transport.title", table: "Creator")
        }
    }

    static func waiting(_ attempt: UUID) { present(.transport, attempt: attempt) }

    static func present(_ reason: USBTargetLoss = .identity, attempt: UUID = UUID()) {
        let waiting = reason == .transport
        let message = waiting
            ? String(localized: "creator.transport.waiting.description", table: "Creator")
            : String(localized: "creator.disconnected.alert.description", table: "Creator")
        if let existing = current, owner == attempt, existing.window.isVisible {
            if !waiting { existing.messageText = title(reason) }
            existing.informativeText += "\n" + message
            existing.layout()
            return
        }
        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.messageText = title(reason)
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: waiting
            ? String(localized: "creator.transport.waiting.action", table: "Creator")
            : String(localized: "app.action.close", table: "App"))
        guard let window = NSApp.mainWindow ?? NSApp.windows.first(where: { $0.canBecomeMain }) else {
            alert.window.makeKeyAndOrderFront(nil)
            return
        }
        owner = attempt
        current = alert
        if let sheet = window.attachedSheet { window.endSheet(sheet, returnCode: .abort) }
        alert.beginSheetModal(for: window) { [alert] _ in
            if current === alert { current = nil }
        }
    }

    static func notifyIfInactive(_ reason: USBTargetLoss, attempt: UUID) {
        guard !NSApp.isActive else { return }
        let content = UNMutableNotificationContent()
        content.title = title(reason)
        content.body = String(localized: "finish.summary.cancelled.title", table: "FinishUSB")
        content.sound = .default
        NotificationPermissionManager.shared.shouldDeliverInAppNotification { allowed in
            guard allowed else { return }
            UNUserNotificationCenter.current().add(.init(identifier: attempt.uuidString, content: content, trigger: nil))
        }
    }
}
