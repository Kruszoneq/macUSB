import SwiftUI
import AppKit
import Foundation

final class UpdateChecker {
    static let shared = UpdateChecker()
    private init() {}

    private enum CheckFailure {
        case connection
        case invalidResponse

        var messageKey: LocalizedStringResource {
            switch self {
            case .connection:
                LocalizedStringResource("app.update.failure.connection.message", table: "App")
            case .invalidResponse:
                LocalizedStringResource("app.update.failure.response.message", table: "App")
            }
        }
    }

    private enum CheckResult {
        case updateAvailable(remoteVersion: String, downloadURL: URL, currentVersion: String)
        case upToDate(currentVersion: String)
        case failed(CheckFailure, currentVersion: String?)
    }

    private static let timeout: TimeInterval = 15

    private let versionURL = URL(string: "https://raw.githubusercontent.com/Kruszoneq/macUSB/main/version.json")!

    // A cached response would report a successful check while the Mac is offline.
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = UpdateChecker.timeout
        configuration.timeoutIntervalForResource = UpdateChecker.timeout
        return URLSession(configuration: configuration)
    }()

    // Accessed only on the main thread. Stays true until the result alert is closed.
    private var isChecking = false

    public func checkFromMenu() {
        guard !isChecking else { return }
        isChecking = true

        let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        AppLogging.info("Update check started: trigger=menu, currentVersion=\(currentVersion ?? "unknown").", stage: .app)

        session.dataTask(with: versionURL) { data, response, error in
            let result = self.evaluate(data: data, response: response, error: error, currentVersion: currentVersion)
            DispatchQueue.main.async {
                let shouldRetry = self.present(result)
                self.isChecking = false
                if shouldRetry {
                    self.checkFromMenu()
                }
            }
        }.resume()
    }

    private func evaluate(data: Data?, response: URLResponse?, error: Error?, currentVersion: String?) -> CheckResult {
        if let error {
            AppLogging.error("Update check failed: trigger=menu, details=\(error.localizedDescription).", stage: .app)
            return .failed(.connection, currentVersion: currentVersion)
        }

        guard let statusCode = (response as? HTTPURLResponse)?.statusCode, (200..<300).contains(statusCode) else {
            let status = (response as? HTTPURLResponse).map { String($0.statusCode) } ?? "unknown"
            AppLogging.error("Update check failed: trigger=menu, unsuccessful HTTP response, status=\(status).", stage: .app)
            return .failed(.invalidResponse, currentVersion: currentVersion)
        }

        guard let data,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let remoteVersion = json["version"] as? String,
              isValidVersion(remoteVersion),
              let downloadURLString = json["url"] as? String,
              let downloadURL = URL(string: downloadURLString),
              downloadURL.scheme == "https", downloadURL.host != nil else {
            AppLogging.error("Update check failed: trigger=menu, invalid update metadata.", stage: .app)
            return .failed(.invalidResponse, currentVersion: currentVersion)
        }

        guard let currentVersion, isValidVersion(currentVersion) else {
            AppLogging.error("Update check failed: trigger=menu, current application version unavailable or invalid, remoteVersion=\(remoteVersion).", stage: .app)
            return .failed(.invalidResponse, currentVersion: currentVersion)
        }

        if remoteVersion.compare(currentVersion, options: .numeric) == .orderedDescending {
            AppLogging.info("Update check completed: trigger=menu, newerVersion=\(remoteVersion), currentVersion=\(currentVersion).", stage: .app)
            return .updateAvailable(remoteVersion: remoteVersion, downloadURL: downloadURL, currentVersion: currentVersion)
        }

        AppLogging.info("Update check completed: trigger=menu, no newer version found, currentVersion=\(currentVersion), remoteVersion=\(remoteVersion).", stage: .app)
        return .upToDate(currentVersion: currentVersion)
    }

    private func isValidVersion(_ version: String) -> Bool {
        version.range(of: #"^[0-9]+(?:\.[0-9]+)*$"#, options: .regularExpression) != nil
    }

    /// Returns `true` when the user asks to repeat a failed check.
    private func present(_ result: CheckResult) -> Bool {
        switch result {
        case let .updateAvailable(remoteVersion, downloadURL, currentVersion):
            presentUpdateAlert(remoteVersion: remoteVersion, downloadURL: downloadURL, currentVersion: currentVersion)
            return false
        case let .upToDate(currentVersion):
            presentNoUpdateAlert(currentVersion: currentVersion)
            return false
        case let .failed(failure, currentVersion):
            return presentFailureAlert(failure, currentVersion: currentVersion)
        }
    }

    private func presentUpdateAlert(remoteVersion: String, downloadURL: URL, currentVersion: String) {
        let alert = NSAlert()
        alert.icon = NSApplication.shared.applicationIconImage
        alert.alertStyle = .informational
        alert.messageText = String(localized: "app.update.available.title", table: "App")
        let remoteVersionLine = String(format: String(localized: "app.update.available.message", table: "App"), remoteVersion)
        alert.informativeText = "\(remoteVersionLine)\n\(currentVersionLine(currentVersion))"
        alert.addButton(withTitle: String(localized: "app.update.action.download", table: "App"))
        alert.addButton(withTitle: String(localized: "app.action.not_now", table: "App"))
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(downloadURL)
        }
    }

    private func presentNoUpdateAlert(currentVersion: String) {
        let alert = NSAlert()
        alert.icon = NSApplication.shared.applicationIconImage
        alert.alertStyle = .informational
        alert.messageText = String(localized: "app.update.unavailable.title", table: "App")
        let baseLine = String(localized: "app.update.unavailable.message", table: "App")
        alert.informativeText = "\(baseLine)\n\(currentVersionLine(currentVersion))"
        alert.addButton(withTitle: String(localized: "app.action.close", table: "App"))
        alert.runModal()
    }

    private func presentFailureAlert(_ failure: CheckFailure, currentVersion: String?) -> Bool {
        let alert = NSAlert()
        alert.icon = NSApplication.shared.applicationIconImage
        alert.alertStyle = .warning
        alert.messageText = String(localized: "app.update.failure.title", table: "App")
        let baseLine = String(localized: failure.messageKey)
        alert.informativeText = currentVersion.map { "\(baseLine)\n\(currentVersionLine($0))" } ?? baseLine
        alert.addButton(withTitle: String(localized: "app.update.action.retry", table: "App"))
        let closeButton = alert.addButton(withTitle: String(localized: "app.action.close", table: "App"))
        closeButton.keyEquivalent = "\u{1b}"
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func currentVersionLine(_ currentVersion: String) -> String {
        String(format: String(localized: "app.update.current_version", table: "App"), currentVersion)
    }
}
