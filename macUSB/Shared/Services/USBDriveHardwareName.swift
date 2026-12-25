import Foundation

/// User-facing hardware name of a physical disk. Some drives report only a
/// generic product such as "USB", so the vendor is included when it is known.
nonisolated enum USBDriveHardwareName {
    static func resolve(vendor: String?, product: String?, mediaName: String?) -> String? {
        let vendor = normalized(vendor)
        let product = normalized(product)
        if let vendor, let product {
            let repeatsVendor = product.range(of: vendor, options: [.caseInsensitive, .anchored]) != nil
            return repeatsVendor ? product : "\(vendor) \(product)"
        }
        return product ?? normalized(mediaName) ?? vendor
    }

    /// Hardware strings are padded to a fixed width and can contain control characters.
    private static func normalized(_ value: String?) -> String? {
        guard let value else { return nil }
        let words = value.components(separatedBy: .whitespacesAndNewlines.union(.controlCharacters))
            .filter { !$0.isEmpty }
        return words.isEmpty ? nil : words.joined(separator: " ")
    }
}
