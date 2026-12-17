import Foundation

enum HelperWorkflowKind: String, Codable {
    case standard
    case legacyRestore
    case mavericks
    case ppc
    case linux
    case windows
}

enum HelperWindowsBootMode: String, Codable {
    case bios
    case uefi
}

struct WindowsAutounattendConfigurationPayload: Codable {
    let skipHardwareRequirements: Bool
    let useMacLanguageAndRegion: Bool
    let languageTag: String?
    let regionLocaleTag: String?
    let preventDeviceEncryption: Bool
    let disableDataCollection: Bool
    let skipWirelessSetup: Bool
    let skipMicrosoftAccountRequirement: Bool
    let createLocalAccount: Bool
    let localAccountName: String?
    let localAccountDisplayName: String?

    init(
        skipHardwareRequirements: Bool,
        useMacLanguageAndRegion: Bool = false,
        languageTag: String? = nil,
        regionLocaleTag: String? = nil,
        preventDeviceEncryption: Bool = false,
        disableDataCollection: Bool = false,
        skipWirelessSetup: Bool = false,
        skipMicrosoftAccountRequirement: Bool = false,
        createLocalAccount: Bool,
        localAccountName: String?,
        localAccountDisplayName: String? = nil
    ) {
        self.skipHardwareRequirements = skipHardwareRequirements
        self.useMacLanguageAndRegion = useMacLanguageAndRegion
        self.languageTag = languageTag
        self.regionLocaleTag = regionLocaleTag
        self.preventDeviceEncryption = preventDeviceEncryption
        self.disableDataCollection = disableDataCollection
        self.skipWirelessSetup = skipWirelessSetup
        self.skipMicrosoftAccountRequirement = skipMicrosoftAccountRequirement
        self.createLocalAccount = createLocalAccount
        self.localAccountName = localAccountName
        self.localAccountDisplayName = localAccountDisplayName
    }

    private enum CodingKeys: String, CodingKey {
        case skipHardwareRequirements
        case useMacLanguageAndRegion
        case languageTag
        case regionLocaleTag
        case preventDeviceEncryption
        case disableDataCollection
        case skipWirelessSetup
        case skipMicrosoftAccountRequirement
        case createLocalAccount
        case localAccountName
        case localAccountDisplayName
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        skipHardwareRequirements = try container.decode(Bool.self, forKey: .skipHardwareRequirements)
        useMacLanguageAndRegion = try container.decodeIfPresent(Bool.self, forKey: .useMacLanguageAndRegion) ?? false
        languageTag = try container.decodeIfPresent(String.self, forKey: .languageTag)
        regionLocaleTag = try container.decodeIfPresent(String.self, forKey: .regionLocaleTag)
        preventDeviceEncryption = try container.decodeIfPresent(Bool.self, forKey: .preventDeviceEncryption) ?? false
        disableDataCollection = try container.decodeIfPresent(Bool.self, forKey: .disableDataCollection) ?? false
        skipWirelessSetup = try container.decodeIfPresent(Bool.self, forKey: .skipWirelessSetup) ?? false
        skipMicrosoftAccountRequirement = try container.decodeIfPresent(Bool.self, forKey: .skipMicrosoftAccountRequirement) ?? false
        createLocalAccount = try container.decode(Bool.self, forKey: .createLocalAccount)
        localAccountName = try container.decodeIfPresent(String.self, forKey: .localAccountName)
        localAccountDisplayName = try container.decodeIfPresent(String.self, forKey: .localAccountDisplayName)
    }
}

struct HelperTargetRequest: Codable {
    static let capability = "usb.target.identity.v1"
    let target: USBTargetIdentity
    let execution: UUID
    let request: HelperWorkflowRequestPayload
    var id: String { target.attempt.uuidString + ":" + execution.uuidString }
}

struct HelperTargetStatus: Codable {
    enum Phase: String, Codable { case starting, running, stopping, finished, unknown }
    let id: String
    let phase: Phase
    let result: HelperWorkflowResultPayload?
}

/// Analysis evidence for `createinstallmedia`, sent only for the standard macOS workflow.
/// Helpers advertise support with `capability`.
struct HelperCreateInstallMediaVerificationPayload: Codable {
    static let capability = "createinstallmedia-verification-v2"
    /// Raw value of the Apple requirement rule recognized during analysis, if any.
    let analysisSignatureRule: String?
    /// First SHA-256 computed during analysis, if any.
    let analysisSHA256: String?
    /// The user accepted running a file whose Apple signature was not recognized.
    let consentToUnverifiedSignature: Bool
    /// SHA-256 the consent is bound to; `nil` when the consent also covered a missing SHA-256.
    let consentSHA256: String?
}

/// Reported by the helper when `createinstallmedia` verification stopped a standard workflow.
struct HelperCreateInstallMediaVerificationResultPayload: Codable {
    /// `failed` for a verification error, `auto_cancelled` for a missing analysis consent.
    let outcome: String
    /// `source`, `copy`, or `pre_launch`.
    let stage: String
    /// Stable reason identifiers, for example `sha256_mismatch` or `signature_lost`.
    let reasons: [String]
    /// The target had already been formatted by the workflow when the check stopped it.
    let afterFormatting: Bool
}

struct HelperWorkflowRequestPayload: Codable {
    let workflowKind: HelperWorkflowKind
    let systemName: String
    let sourceAppPath: String
    let originalImagePath: String?
    let tempWorkPath: String
    let targetVolumePath: String
    let targetBSDName: String
    let targetLabel: String
    let needsPreformat: Bool
    let isCatalina: Bool
    let isSierra: Bool
    let needsCodesign: Bool
    let requiresApplicationPathArg: Bool
    let requesterUID: Int?
    let linuxForceUnmount: Bool
    let windowsForceUnmount: Bool
    let windowsMountedSourcePath: String?
    let windowsAutounattendConfiguration: WindowsAutounattendConfigurationPayload?
    let windowsBootMode: HelperWindowsBootMode?
    let createInstallMediaVerification: HelperCreateInstallMediaVerificationPayload?

    init(
        workflowKind: HelperWorkflowKind,
        systemName: String,
        sourceAppPath: String,
        originalImagePath: String?,
        tempWorkPath: String,
        targetVolumePath: String,
        targetBSDName: String,
        targetLabel: String,
        needsPreformat: Bool,
        isCatalina: Bool,
        isSierra: Bool,
        needsCodesign: Bool,
        requiresApplicationPathArg: Bool,
        requesterUID: Int?,
        linuxForceUnmount: Bool,
        windowsForceUnmount: Bool,
        windowsMountedSourcePath: String?,
        windowsAutounattendConfiguration: WindowsAutounattendConfigurationPayload? = nil,
        windowsBootMode: HelperWindowsBootMode? = nil,
        createInstallMediaVerification: HelperCreateInstallMediaVerificationPayload? = nil
    ) {
        self.workflowKind = workflowKind
        self.systemName = systemName
        self.sourceAppPath = sourceAppPath
        self.originalImagePath = originalImagePath
        self.tempWorkPath = tempWorkPath
        self.targetVolumePath = targetVolumePath
        self.targetBSDName = targetBSDName
        self.targetLabel = targetLabel
        self.needsPreformat = needsPreformat
        self.isCatalina = isCatalina
        self.isSierra = isSierra
        self.needsCodesign = needsCodesign
        self.requiresApplicationPathArg = requiresApplicationPathArg
        self.requesterUID = requesterUID
        self.linuxForceUnmount = linuxForceUnmount
        self.windowsForceUnmount = windowsForceUnmount
        self.windowsMountedSourcePath = windowsMountedSourcePath
        self.windowsAutounattendConfiguration = windowsAutounattendConfiguration
        self.windowsBootMode = windowsBootMode
        self.createInstallMediaVerification = createInstallMediaVerification
    }
}

struct HelperProgressEventPayload: Codable {
    let workflowID: String
    let stageKey: String
    let stageTitleKey: String
    let percent: Double
    let statusKey: String
    let logLine: String?
    let timestamp: Date

    init(
        workflowID: String,
        stageKey: String,
        stageTitleKey: String,
        percent: Double,
        statusKey: String,
        logLine: String?,
        timestamp: Date
    ) {
        self.workflowID = workflowID
        self.stageKey = stageKey
        self.stageTitleKey = stageTitleKey
        self.percent = percent
        self.statusKey = statusKey
        self.logLine = logLine
        self.timestamp = timestamp
    }

    private enum CodingKeys: String, CodingKey {
        case workflowID
        case stageKey
        case stageTitleKey
        case stageTitle
        case percent
        case statusKey
        case statusText
        case logLine
        case timestamp
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        workflowID = try container.decode(String.self, forKey: .workflowID)
        stageKey = try container.decode(String.self, forKey: .stageKey)
        percent = try container.decode(Double.self, forKey: .percent)
        logLine = try container.decodeIfPresent(String.self, forKey: .logLine)
        timestamp = try container.decode(Date.self, forKey: .timestamp)

        let decodedStageTitle =
            try container.decodeIfPresent(String.self, forKey: .stageTitleKey) ??
            container.decode(String.self, forKey: .stageTitle)

        let decodedStatus =
            try container.decodeIfPresent(String.self, forKey: .statusKey) ??
            container.decode(String.self, forKey: .statusText)

        // Compatibility bridge:
        // older helper builds may still send user-facing strings instead of stable technical keys.
        // Stage key is stable across versions, so prefer canonical keys when available.
        if let localization = HelperWorkflowLocalizationKeys.presentation(for: stageKey) {
            stageTitleKey = localization.titleKey
            let catalogStatus = HelperWorkflowLocalizationKeys.catalogKey(for: decodedStatus)
            statusKey = catalogStatus.hasPrefix("creator.")
                ? catalogStatus
                : localization.statusKey
        } else {
            stageTitleKey = HelperWorkflowLocalizationKeys.catalogKey(for: decodedStageTitle)
            statusKey = HelperWorkflowLocalizationKeys.catalogKey(for: decodedStatus)
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(workflowID, forKey: .workflowID)
        try container.encode(stageKey, forKey: .stageKey)
        try container.encode(stageTitleKey, forKey: .stageTitleKey)
        try container.encode(percent, forKey: .percent)
        try container.encode(statusKey, forKey: .statusKey)
        try container.encodeIfPresent(logLine, forKey: .logLine)
        try container.encode(timestamp, forKey: .timestamp)
    }
}

struct HelperWorkflowResultPayload: Codable {
    var loss: USBTargetLoss? = nil
    var interruptionStage: String? = nil
    var mayHaveWritten: Bool = false
    var cleanupSucceeded: Bool? = nil
    let workflowID: String
    let success: Bool
    let failedStage: String?
    let errorCode: Int?
    var errorMessage: String?
    let isUserCancelled: Bool
    var createInstallMediaVerification: HelperCreateInstallMediaVerificationResultPayload? = nil
}

struct DownloaderAssemblyRequestPayload: Codable {
    let packagePath: String
    let outputDirectoryPath: String
    let expectedAppName: String
    let finalDestinationDirectoryPath: String
    let cleanupSessionFiles: Bool
    let requesterUID: UInt32
    let patchLegacyDistributionInDebug: Bool
}

struct DownloaderAssemblyProgressPayload: Codable {
    let workflowID: String
    let percent: Double
    let statusText: String
    let logLine: String?
}

struct DownloaderAssemblyResultPayload: Codable {
    let workflowID: String
    let success: Bool
    let outputAppPath: String?
    let errorMessage: String?
    let cleanupRequested: Bool
    let cleanupSucceeded: Bool
    let cleanupErrorMessage: String?
    /// Localization key (`HelperDownloaderErrorLocalizationKey`) for a failure the app presents
    /// with its own text. Absent for other failures and from older helpers.
    var errorKey: String? = nil
}

struct DownloaderCleanupRequestPayload: Codable {
    let sessionRootPath: String
}

struct DownloaderCleanupResultPayload: Codable {
    let success: Bool
    let errorMessage: String?
}

struct HelperCapabilitiesPayload: Codable {
    let capabilities: [String]
}

struct RosettaInstallationResultPayload: Codable {
    let success: Bool
    let terminationStatus: Int32
    let diagnosticMessage: String?
}

@objc(MacUSBPrivilegedHelperToolXPCProtocol)
protocol PrivilegedHelperToolXPCProtocol {
    func targetStatus(_ id: String, reply: @escaping (NSData?) -> Void)
    func invalidateTarget(_ id: String, reason: String)
    func startMonitoredWorkflow(_ requestData: NSData, reply: @escaping (NSString?, NSError?) -> Void)
    func cancelWorkflow(_ workflowID: String, reply: @escaping (Bool, NSError?) -> Void)
    func startDownloaderAssembly(_ requestData: NSData, reply: @escaping (NSString?, NSError?) -> Void)
    func cancelDownloaderAssembly(_ workflowID: String, reply: @escaping (Bool, NSError?) -> Void)
    func cleanupDownloaderSession(_ requestData: NSData, reply: @escaping (NSData?, NSError?) -> Void)
    func installRosetta(_ reply: @escaping (NSData?, NSError?) -> Void)
    func queryCapabilities(_ reply: @escaping (NSData?, NSError?) -> Void)
    func queryHealth(_ reply: @escaping (Bool, NSString) -> Void)
}

@objc(MacUSBPrivilegedHelperClientXPCProtocol)
protocol PrivilegedHelperClientXPCProtocol {
    func targetLost(_ id: String, reason: String, stage: String, modified: Bool)
    func receiveProgressEvent(_ eventData: NSData)
    func finishWorkflow(_ resultData: NSData)
    func receiveDownloaderAssemblyProgress(_ eventData: NSData)
    func finishDownloaderAssembly(_ resultData: NSData)
}

enum HelperXPCCodec {
    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(value)
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(type, from: data)
    }
}
