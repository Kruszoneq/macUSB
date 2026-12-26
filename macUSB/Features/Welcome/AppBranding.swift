import Foundation

enum MacUSBBranding {
    static let appName = "macUSB"

    // The Touch Bar has one line, so the line break of the welcome slogan becomes a space.
    // Directional isolates keep the Persian text in order after the Latin app name.
    static var touchBarSlogan: String {
        let slogan = String(localized: "app.welcome.hero.slogan", table: "App")
            .replacingOccurrences(of: "\n", with: " ")
        return "\u{2068}\(slogan)\u{2069}"
    }
}
