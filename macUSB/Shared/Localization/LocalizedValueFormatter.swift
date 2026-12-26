import Foundation

nonisolated enum LocalizedValueFormatter {
    static func byteCount(_ bytes: Int64) -> String {
        bytes.formatted(.byteCount(style: .file).locale(regionLocale))
    }

    static func gigabytes(_ bytes: Int64, fractionDigits: Int) -> String {
        size(bytes, unit: .gigabytes, fractionDigits: fractionDigits)
    }

    static func megabytes(_ bytes: Int64, fractionDigits: Int) -> String {
        size(bytes, unit: .megabytes, fractionDigits: fractionDigits)
    }

    static func decimal(_ value: Double, fractionDigits: Int) -> String {
        value.formatted(.number.precision(.fractionLength(fractionDigits)).locale(regionLocale))
    }

    static func duration(seconds: Int) -> String {
        Duration.seconds(max(0, seconds)).formatted(
            .units(allowed: [.hours, .minutes, .seconds], width: .abbreviated).locale(languageLocale)
        )
    }

    static var languageLocale: Locale {
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        return Locale(identifier: "\(language)@numbers=latn")
    }

    private static var regionLocale: Locale {
        var components = Locale.Components(locale: .current)
        components.numberingSystem = Locale.NumberingSystem("latn")
        return Locale(components: components)
    }

    private static func size(_ bytes: Int64, unit: UnitInformationStorage, fractionDigits: Int) -> String {
        Measurement(value: Double(bytes), unit: UnitInformationStorage.bytes)
            .converted(to: unit)
            .formatted(
                .measurement(
                    width: .abbreviated,
                    usage: .asProvided,
                    numberFormatStyle: .number.precision(.fractionLength(fractionDigits))
                )
                .locale(regionLocale)
            )
    }
}
