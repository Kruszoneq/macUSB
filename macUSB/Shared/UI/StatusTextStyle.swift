import SwiftUI

/// Text color for content on a tinted `StatusCard`: the card's own hue in a darker
/// shade in light mode and a lighter shade in dark mode, always fully opaque.
/// Icons and card tints keep using the plain system colors.
nonisolated struct MacUSBStatusTextStyle: ShapeStyle {
    let tone: MacUSBSurfaceTone

    func resolve(in environment: EnvironmentValues) -> Color {
        switch tone {
        case .neutral, .subtle:
            return .primary
        case .info:
            return Self.blue.color(in: environment)
        case .success:
            return Self.green.color(in: environment)
        case .warning:
            return Self.orange.color(in: environment)
        case .error:
            return Self.red.color(in: environment)
        case .active:
            return accentShade(in: environment)
        }
    }

    /// Follows the accent color chosen in System Settings, adjusted to the luminance of the blue shade.
    private func accentShade(in environment: EnvironmentValues) -> Color {
        let accent = Color.accentColor.resolve(in: environment)
        let target = Self.blue.color(in: environment).resolve(in: environment).relativeLuminance
        let endpoint: Float = environment.colorScheme == .dark ? 1 : 0

        var lower: Float = 0
        var upper: Float = 1
        for _ in 0..<10 {
            let fraction = (lower + upper) / 2
            let luminance = accent.mixed(with: endpoint, fraction: fraction).relativeLuminance
            let reachesTarget = endpoint == 0 ? luminance <= target : luminance >= target
            if reachesTarget {
                upper = fraction
            } else {
                lower = fraction
            }
        }
        return Color(accent.mixed(with: endpoint, fraction: upper))
    }

    private static let orange = Shades(light: 0x8A4800, dark: 0xFFC480, lightHighContrast: 0x5F3000, darkHighContrast: 0xFFE3C4)
    private static let green = Shades(light: 0x0C642A, dark: 0x8EECA8, lightHighContrast: 0x07451D, darkHighContrast: 0xC8F8D5)
    private static let red = Shades(light: 0xA81C16, dark: 0xFFB8B2, lightHighContrast: 0x7A100B, darkHighContrast: 0xFFDEDB)
    private static let blue = Shades(light: 0x004CA8, dark: 0xAAD6FF, lightHighContrast: 0x003474, darkHighContrast: 0xD6EBFF)
}

/// Gray supporting text on a tinted `StatusCard`. It is stronger than the system secondary
/// color, whose contrast is too low for small text on a tinted surface.
nonisolated struct MacUSBStatusSecondaryTextStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        Self.gray.color(in: environment)
    }

    private static let gray = Shades(light: 0x595959, dark: 0xC7C7C7, lightHighContrast: 0x3D3D3D, darkHighContrast: 0xE3E3E3)
}

extension ShapeStyle where Self == MacUSBStatusSecondaryTextStyle {
    nonisolated static var macUSBStatusSecondaryText: MacUSBStatusSecondaryTextStyle {
        MacUSBStatusSecondaryTextStyle()
    }
}

extension ShapeStyle where Self == MacUSBStatusTextStyle {
    nonisolated static func macUSBStatusText(_ tone: MacUSBSurfaceTone) -> MacUSBStatusTextStyle {
        MacUSBStatusTextStyle(tone: tone)
    }
}

private nonisolated struct Shades {
    let light: UInt32
    let dark: UInt32
    let lightHighContrast: UInt32
    let darkHighContrast: UInt32

    func color(in environment: EnvironmentValues) -> Color {
        let isHighContrast = environment.colorSchemeContrast == .increased
        let value = environment.colorScheme == .dark
            ? (isHighContrast ? darkHighContrast : dark)
            : (isHighContrast ? lightHighContrast : light)
        return Color(
            .sRGB,
            red: Double(value >> 16 & 0xFF) / 255,
            green: Double(value >> 8 & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

private nonisolated extension Color.Resolved {
    var relativeLuminance: Float {
        0.2126 * linearRed + 0.7152 * linearGreen + 0.0722 * linearBlue
    }

    func mixed(with endpoint: Float, fraction: Float) -> Color.Resolved {
        Color.Resolved(
            red: red + (endpoint - red) * fraction,
            green: green + (endpoint - green) * fraction,
            blue: blue + (endpoint - blue) * fraction
        )
    }
}
