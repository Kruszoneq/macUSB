# File Structure Reference

## Core docs

- `docs/AGENTS.md` — process rules for agents.
- `docs/reference/README.md` — runtime documentation map.
- `docs/CHANGELOG.md` — release notes of released versions, updated by the maintainer at release time.
- `docs/FULL_DISK_ACCESS.md` — user-facing explanation of why macUSB requires Full Disk Access; linked from the root `README.md`.

## Runtime areas

- `macUSB/Features/Analysis/*` — source analysis and compatibility routing.
- `macUSB/Features/Installation/*` — USB creation summary/start/progress orchestration.
- `macUSB/Features/Finish/*` — result and cleanup UX.
- `macUSB/Features/Downloader/*` — downloader coordinator + UI + logic split.

### App layout

- `macUSB/App/macUSBApp.swift` — app entry point, `AppDelegate` lifecycle hooks, and the Options, Tools, Help, and DEBUG menu commands.
- `macUSB/App/ContentView.swift` — root navigation routes, fixed flow-window sizing and configuration, and language/layout-direction injection.

### Welcome layout

- `macUSB/Features/Welcome/AppBranding.swift` — app name and Touch Bar slogan text.
- `macUSB/Features/Welcome/WelcomeView.swift` — welcome UI, manual and optional automatic analysis navigation.
- `macUSB/Features/Welcome/WelcomeAutoSkipPreferences.swift` — NSAlert confirmation before persisting the automatic welcome-skip preference.
- `macUSB/Features/Welcome/WelcomeStartupCoordinator.swift` — session-owned startup orchestration, prerequisite gating, and one-shot automatic navigation.
- `macUSB/Features/Welcome/WelcomeStartupUpdateChecker.swift` — startup update request, metadata validation, existing update alert, and explicit up-to-date/update-available/failure result.

### Analysis layout

- `macUSB/Features/Analysis/SystemAnalysisView.swift` — analysis UI screen and navigation/lifecycle wiring.
- `macUSB/Features/Analysis/SystemAnalysisUSBSectionView.swift` — existing USB requirements, prepared target selector and capacity/destructive-warning presentation.
- `macUSB/Features/Analysis/AnalysisUSBTargetPopUpButton.swift` — AppKit pop-up target selector; draws the source-drive row in the disabled text color while keeping it choosable for its explanation alert.
- `macUSB/Features/Analysis/AnalysisUSBDiscoveryPresentation.swift` — error/waiting cards, actual verified-alternative hint and deliberate-selection NSAlert.
- `macUSB/Features/Analysis/AnalysisLogic.swift` — analysis state + facade API for UI bindings.
- `macUSB/Features/Analysis/AnalysisCreateInstallMediaVerificationPresentation.swift` — `createinstallmedia` consent/changed-file NSAlert and the blocked-source card.
- `macUSB/Features/Analysis/AnalysisSelectionHandoff.swift` — handoff bridge for pending installer URL from downloader flow.
- `macUSB/Features/Analysis/AnalysisNotifications.swift` — shared `Notification.Name` constants used by analysis/flow wiring.
- `macUSB/Features/Analysis/Checksums/*` — manual post-analysis SHA-256 checksum action for successful non-`.app` source-file flows, including POSIX streaming service, sheet state model, and SwiftUI views.
- `macUSB/Features/Analysis/AnalysisSourceFileDropDelegate.swift` — drag validation, drop-area highlight state, and handoff of a dropped source file.
- `macUSB/Features/Analysis/Logic/AnalysisSourceFilePolicy.swift` — file extensions accepted by standard source selection.
- `macUSB/Features/Analysis/Logic/AnalysisLogicFileSelection.swift` — source selection state reset, open panel, and downloader handoff logic.
- `macUSB/Features/Analysis/Logic/AnalysisLogicAnalysisFlow.swift` — orchestration of analysis execution for `.app` and image sources.
- `macUSB/Features/Analysis/Logic/AnalysisLogicSourceCapacityPolicy.swift` — image and `.app` source-size resolution, exact USB capacity requirement, display class, and fallback policy.
- `macUSB/Features/Analysis/Logic/macOS/AnalysisLogicMacOSCompatibility.swift` — macOS-only compatibility/version-family detection rules and flag mapping.
- `macUSB/Features/Analysis/Logic/macOS/AnalysisLogicMacOSArchitectureCompatibility.swift` — host/`createinstallmedia` architecture policy and Rosetta requirement handoff.
- `macUSB/Features/Analysis/Logic/macOS/AnalysisLogicMacOSCreateInstallMediaVerification.swift` — analysis-time `createinstallmedia` signature/SHA-256 check, decision state, and summary handoff.
- `macUSB/Features/Analysis/Logic/macOS/MacOSCreateInstallMediaArchitecture.swift` — CoreFoundation-backed local executable architecture inspection and normalized Apple Silicon/Intel/universal classification.
- `macUSB/Features/Analysis/Logic/macOS/AnalysisLogicMacOSImageMounting.swift` — image mounting + mounted-source guard + legacy image read logic.
- `macUSB/Features/Analysis/Logic/macOS/AnalysisLogicMacOSInstallerMetadata.swift` — installer metadata and marketing-version parsing.
- `macUSB/Features/Analysis/Logic/macOS/AnalysisLogicMacOSInstallerValidation.swift` — `.app` installer bundle inspection and invalid-installer state.
- `macUSB/Features/Analysis/Logic/macOS/AnalysisLogicMacOSInstallerIcon.swift` — installer icon discovery.
- `macUSB/Features/Analysis/Logic/AnalysisLogicUSBAdmission.swift` — final asynchronous read-only target identity/capacity check before handoff, without subprocesses or new prompts; it also re-resolves the source drive.
- `macUSB/Features/Analysis/Logic/AnalysisLogicSourceMedia.swift` — source-drive exclusion: resolves the disks that store the selected source, blocks their targets, clears a blocked selection and presents the source-drive NSAlert.
- `macUSB/Features/Analysis/Logic/AnalysisLogicUsbDrives.swift` — serialized USB refresh orchestration, snapshot/selection reconciliation and target-readiness policy.
- `macUSB/Features/Analysis/Logic/AnalysisOperationActivity.swift` — active-operation token for running source analysis.
- `macUSB/Features/Analysis/Logic/macOS/AnalysisLogicMacOSLifecycle.swift` — reset/cleanup/manual Tiger flow helpers.
- `macUSB/Features/Analysis/Logic/Windows/AnalysisLogicWindowsBootMarkers.swift` — bounded, case-insensitive BIOS/UEFI marker indexing for mounted Windows ISO sources.
- `macUSB/Features/Analysis/Logic/Windows/AnalysisLogicWindowsBootPolicy.swift` — Windows family/architecture policy that maps detected boot markers to eligible boot modes.
- `macUSB/Features/Analysis/Logic/Windows/AnalysisLogicWindowsTypes.swift` — Windows family, architecture, boot-mode, support-reason, detection-result, and metadata types.
- `macUSB/Features/Analysis/Logic/Windows/AnalysisLogicWindowsDetection.swift` — Windows detection entrypoint for mounted image sources.
- `macUSB/Features/Analysis/Logic/Windows/AnalysisLogicWindowsMetadata.swift` — Windows metadata reads from mounted image sources.
- `macUSB/Features/Analysis/Logic/Windows/AnalysisLogicWindowsClassification.swift` — Windows family, version, and architecture classification from metadata.
- `macUSB/Features/Analysis/Logic/Windows/AnalysisLogicWindowsLifecycle.swift` — Windows detection state reset/apply and system icon selection.
- `macUSB/Features/Analysis/Logic/Linux/AnalysisLogicLinuxDetection.swift` — Linux fallback entrypoint and result shaping.
- `macUSB/Features/Analysis/Logic/Linux/AnalysisLogicLinuxMetadata.swift` — bounded Linux metadata reads from mounted ISO/CDR.
- `macUSB/Features/Analysis/Logic/Linux/AnalysisLogicLinuxArchiveReader.swift` — timeout-bounded Linux image archive indexing and text-file reads.
- `macUSB/Features/Analysis/Logic/Linux/AnalysisLogicLinuxClassification.swift` — Linux distro/version/edition classification rules.
- `macUSB/Features/Analysis/Logic/Linux/AnalysisLogicLinuxArchitecture.swift` — Linux architecture normalization and ARM flag mapping.
- `macUSB/Features/Analysis/Logic/Linux/AnalysisLogicLinuxDisplayName.swift` — final Linux display-name formatting policy.
- `macUSB/Features/Analysis/Logic/Linux/AnalysisLogicLinuxLifecycle.swift` — Linux state reset/apply helpers and system icon loading.
- `macUSB/Features/Analysis/Logic/Linux/AnalysisLogicLinuxInstallationHandoff.swift` — Linux install context handoff for USB creation flow.
- `macUSB/Features/Analysis/Logic/Linux/AnalysisLogicRawLinuxImageLifecycle.swift` — manual `.iso`/`.img` raw-image state handoff without analysis or source mounting.
- `macUSB/Features/Analysis/RawLinuxImage/RawLinuxImageSelectionCoordinator.swift` — Tools-menu warning and dedicated raw-image picker.

### Installation layout

- `macUSB/Features/Installation/UniversalInstallationView.swift` — shared summary screen before start.
- `macUSB/Features/Installation/CreationProgressView.swift` — shared stage/progress UI.
- `macUSB/Features/Installation/CreatorLogic.swift` — shared install actions/cancel/cleanup orchestration, including app-side non-cancellable macUSBoot gating.
- `macUSB/Features/Installation/CreatorHelperLogic.swift` — shared helper workflow orchestration, authoritative cancellation-response handling, and transfer metrics.
- `macUSB/Features/Installation/CreatorOperationActivity.swift` — active-operation tokens for USB creation and workflow cleanup.
- `macUSB/Features/Installation/macOS/CreatorMacOSCreateInstallMediaVerificationLogic.swift` — verification evidence for the helper request, stop alert, and finish-screen keys.
- `macUSB/Features/Installation/macOS/CreatorMacOSRosettaLogic.swift` — summary-side Rosetta check, license confirmation, installation, and bounded post-install verification.
- `macUSB/Features/Installation/macOS/CreatorMacOSRosettaCardView.swift` — localized Rosetta status card and retry actions.
- `macUSB/Features/Installation/Linux/LinuxInstallationFlowContext.swift` — Linux flow context payload with app-only manual raw-image presentation state.
- `macUSB/Features/Installation/Linux/CreatorLinuxLogic.swift` — Linux-specific summary/cleanup helpers.
- `macUSB/Features/Installation/Linux/CreatorLinuxHelperLogic.swift` — Linux helper request construction and start routing.
- `macUSB/Features/Installation/Linux/CreatorLinuxUnmountRecoveryLogic.swift` — Linux force-unmount prompt, retry request, and declined-unmount cleanup.
- `macUSB/Features/Installation/Linux/LinuxWorkflowErrorPresentation.swift` — Linux helper-result error mapping to localized presentation, with extraction anchors.
- `macUSB/Features/Installation/Linux/CreationProgressLinuxMapping.swift` — Linux stage mapping and neutral manual raw-image title/status overrides for shared progress UI.
- `macUSB/Features/Installation/Windows/CreatorWindowsLabelLogic.swift` — Windows target volume-label mapping policy.
- `macUSB/Features/Installation/Windows/CreatorWindowsBootModeCardView.swift` — Windows summary BIOS/UEFI presentation, session selection, and logging.
- `macUSB/Features/Installation/Windows/CreatorWindowsHelperLogic.swift` — Windows helper request construction and workflow start routing.
- `macUSB/Features/Installation/Windows/Autounattend/*` — unattended-setup configuration and persistence, existing-file decision, source language inspection, summary card, and options sheet.
- `macUSB/Features/Installation/Windows/CreatorWindowsMacUSBootPreflightLogic.swift` — BIOS-only helper capability preflight and one-shot helper reload recovery before destructive confirmation.
- `macUSB/Features/Installation/Windows/CreatorWindowsCopyErrorLogic.swift` — localized Windows file copy failure key, including the Full Disk Access condition.
- `macUSB/Features/Installation/Windows/CreatorWindowsMacUSBootErrorLogic.swift` — localized macUSBoot stage-failure presentation.
- `macUSB/Features/Installation/Windows/CreatorWindowsUnmountRecoveryLogic.swift` — Windows unmount-busy prompt/retry recovery flow.
- `macUSB/Features/Installation/Windows/CreationProgressWindowsMapping.swift` — Windows stage mapping for shared progress UI.

### Shared UI layout

- `macUSB/Shared/UI/TouchBar/TouchbarSupport.swift` — global, fixed Touch Bar configuration (app branding).
- `macUSB/Shared/UI/LiquidGlassCompatibility.swift` — visual-mode detection and the `macUSBPanelSurface`, `macUSBDockedBarSurface`, `macUSBPrimaryButtonStyle`, `macUSBSecondaryButtonStyle`, and `macUSBButtonStyle(isPrimary:)` wrappers.
- `macUSB/Shared/UI/DesignTokens.swift` — `MacUSBDesignTokens` spacing, corner radii, and scale values.
- `macUSB/Shared/UI/BottomActionBar.swift` — shared bottom action zone container.
- `macUSB/Shared/UI/StatusCard.swift` — shared status card and macOS beta badge.
- `macUSB/Shared/UI/StatusTextStyle.swift` — `macUSBStatusText` and `macUSBStatusSecondaryText` text colors for tinted status cards and badges.
- `macUSB/Shared/UI/AppToastCenter.swift` — app-wide toast state and overlay for helper auto-update progress.

### Shared models

- `macUSB/Shared/Models/Models.swift` — sidebar items and USB drive, port speed, partition scheme, and file-system models.
- `macUSB/Shared/Models/USBTargetMediaKind.swift` — physical target kind (USB or SD card); shared with the helper.

### Shared platform services

- `macUSB/Shared/Services/Logging.swift` — `AppLogging` session files, stage and workflow labels, and log export.
- `macUSB/Shared/Services/DiagnosticPathRedaction.swift` — replacement of file system locations with item names in diagnostic logs, compiled into both the app and the helper.
- `macUSB/Shared/Services/LanguageManager.swift` — supported languages, app language selection, and the early `AppleLanguages` override.
- `macUSB/Shared/Services/MenuState.swift` — observable menu state for external drives, downloader access, language locking, and DEBUG counters.
- `macUSB/Shared/Services/ExternalDriveSupportPreferences.swift` — NSAlert confirmation before turning on external hard drive support and immediate turn-off.
- `macUSB/Shared/Services/NotificationPermissionManager.swift` — notification authorization state, menu-initiated permission prompt, and delivery gating.
- `macUSB/Shared/Services/SystemSleepBlocker.swift` — token-counted idle-sleep prevention for long operations.
- `macUSB/Shared/Services/UpdateChecker.swift` — menu-initiated update check against `version.json`: uncached request, response validation, and separate alerts for an available update, no newer version, and a failed check with retry.

- `macUSB/Shared/Services/AppActiveOperationRegistry.swift` — thread-safe token registry and diagnostic snapshots for protected runtime work.
- `macUSB/Shared/Services/AppTerminationCoordinator.swift` — shared quit and main-window close decision, blocked-exit alert, and diagnostic reporting.
- `macUSB/Shared/Services/AppTerminationCleanup.swift` — idempotent cleanup executed before allowed application exit.
- `macUSB/Shared/Services/AppWindowCloseGuard.swift` — main-window delegate forwarding close requests to the termination coordinator.
- `macUSB/Shared/Services/MacHardwareArchitecture.swift` — physical Mac architecture detection independent of the current process architecture.
- `macUSB/Shared/Services/RosettaAvailabilityProbe.swift` — execution-based Rosetta availability probe.
- `macUSB/Shared/Services/CreateInstallMediaFrameworkVerification.swift` — Apple requirement check for the installer's bundled frameworks and loose libraries, compiled into both the app and the helper.
- `macUSB/Shared/Services/CreateInstallMediaResourceCodeVerification.swift` — Apple signature check for every Mach-O file in the installer's `Contents/Resources`, compiled into both the app and the helper.
- `macUSB/Shared/Services/CreateInstallMediaVerification.swift` — Apple signature rules and SHA-256 check for `createinstallmedia`, compiled into both the app and the helper.

- `macUSB/Shared/Services/USBDiscoveryModels.swift` — structured scan outcomes, per-target verification, discovery activity and selected-target readiness.
- `macUSB/Shared/Services/USBTargetDiscoveryService.swift` — analysis-only physical USB/SD qualification and prepared Option snapshots.
- `macUSB/Shared/Services/USBDiscoveryRegistryProbe.swift` — balanced IOKit ownership, current media identity and independent physical USB/SD evidence; shared with the helper.
- `macUSB/Shared/Services/USBRegistryTraversal.swift` — IORegistry parent traversal without consuming the caller's reference.
- `macUSB/Shared/Services/USBSystemDiskProbe.swift` — whole disks the running system depends on, or that store any mounted path; shared with the helper.
- `macUSB/Shared/Services/USBSourceMediaProbe.swift` — whole disks that store a source file, following the backing files of mounted disk images; shared with the helper.
- `macUSB/Shared/Services/USBTargetQualification.swift` — external USB / removable SD qualification rules shared by discovery and the helper.
- `macUSB/Shared/Services/USBDiscoveryVolumeCollector.swift` — current GPT/HFS+ Option-volume metadata, identity and capacity collection.
- `macUSB/Shared/Services/USBDiscoveryDiagnostics.swift` — bounded, coalesced discovery diagnostics.
- `macUSB/Shared/Services/USBDiscoveryProcessRunner.swift` — shared read-only subprocess exclusion, bounded I/O/cancellation/cleanup and query reports.
- `macUSB/Shared/Services/USBDriveRefreshPolicy.swift` — visible/active 2.5-second scheduling with duplicate-request exclusion.
- `macUSB/Shared/Services/USBDriveHardwareName.swift` — user-facing drive name composed from registry vendor/product strings and the diskutil media name.
- `macUSB/Shared/Services/USBDriveLogic.swift` — existing USB utilities and legacy enumeration contracts for callers outside analysis.

### Permissions layout

- `macUSB/Shared/Services/FullDiskAccessPermissionManager.swift` — Full Disk Access state orchestration, the Full Disk Access alert shared by startup and the downloader, System Settings opening, and app-state publication.
- `macUSB/Shared/Services/FullDiskAccessProbe.swift` — non-destructive POSIX probes for Full Disk Access-protected files and directories.
- `macUSB/Shared/Services/FullDiskAccessTypes.swift` — internal Full Disk Access statuses, triggers, probe signals, and evaluation result types.

### Analysis docs

- `docs/reference/features/analysis/ANALYSIS_COMPATIBILITY.md` — analysis contract and routing invariants.
- `docs/reference/features/analysis/LINUX_ANALYSIS_FLOW.md` — detailed Linux fallback flow and rule set.

### Downloader layout

- `macUSB/Features/Downloader/MacOSDownloaderCoordinator.swift`
- `macUSB/Features/Downloader/Logic/MacOSDownloaderPrerequisites.swift` — combines Full Disk Access and passive helper readiness into the downloader warning state, gates downloads on helper readiness, and rejects stale checks.
- `macUSB/Features/Downloader/UI/*`
- `macUSB/Features/Downloader/UI/MacOSDownloaderPrerequisiteAlerts.swift` — helper prerequisite alerts with direct System Settings actions, and routing of missing Full Disk Access to the shared startup alert.
- `macUSB/Features/Downloader/UI/MacOSDownloaderDiskImageOptionsView.swift` — list filters, IPSW mode toggle, and session-only DMG toggle.
- `macUSB/Features/Downloader/UI/MacOSDownloaderDiskImageAlerts.swift` — destination-access and volume-specific capacity alerts for DMG and IPSW preflight.
- `macUSB/Features/Downloader/UI/MacOSDownloaderDestinationPanel.swift` — save panel for DMG and IPSW output.
- `macUSB/Features/Downloader/UI/MacOSDownloaderRestoreImagePresentation.swift` — IPSW mode switching and summary information card.
- `macUSB/Features/Downloader/Logic/RestoreImages.json` — bundled list of earlier IPSW releases and betas.
- `macUSB/Features/Downloader/Logic/Discovery/*`
- `macUSB/Features/Downloader/Logic/Download/*`
- `macUSB/Features/Downloader/Logic/DiskImage/*` — session-only DMG output models, naming, volume-aware preflight, cancellable `hdiutil` execution, staging, rollback, and source-app removal.
- `macUSB/Features/Downloader/Logic/Assembly/*`
- `macUSB/Features/Downloader/Logic/MacOSVerificationLogic.swift`
- `macUSB/Features/Downloader/Logic/MacOSCleanupLogic.swift`

### Helper (app-side)

- `macUSB/Shared/Services/Helper/HelperIPC.swift`
- `macUSB/Shared/Services/Helper/PrivilegedOperationClient.swift`
- `macUSB/Shared/Services/Helper/PrivilegedOperationClientCapabilities.swift` — helper capability query used by BIOS preflight.
- `macUSB/Shared/Services/Helper/PrivilegedOperationClientRosetta.swift` — app-side Rosetta installation IPC wrapper.
- `macUSB/Shared/Services/Helper/PrivilegedOperationClientActivity.swift` — lifecycle tokens for long USB and downloader helper tasks.
- `macUSB/Shared/Services/Helper/PrivilegedOperationClientDownloaderEarlyDelivery.swift` — downloader helper events and results that arrive before their workflow is registered.
- `macUSB/Shared/Services/Helper/HelperConnectionSecurityPolicy.swift` — app-side XPC code-signing requirement, trust-failure detection, and diagnostics.
- `macUSB/Shared/Services/Helper/HelperServiceManager.swift`
- `macUSB/Shared/Services/Helper/HelperService/*`
- `macUSB/Shared/Services/Helper/HelperService/HelperServicePassiveReadiness.swift` — passive `SMAppService` status and XPC health snapshot without recovery side effects.
- `macUSB/Shared/Services/InstallerSourceImageUnmountRegistry.swift` — central registry that tracks mounted ISO sources (Windows/Linux) and unmounts them when the app closes; manual raw sources are not registered.

### Helper (daemon)

- `macUSBHelper/main.swift`
- `macUSBHelper/IPC/*`
- `macUSBHelper/Security/HelperConnectionSecurityPolicy.swift` — listener code-signing requirement and accepted-connection logging.
- `macUSBHelper/Service/*`
- `macUSBHelper/Service/HelperProcessLifecycle.swift` — tracks XPC connections and privileged operations so the launch-on-demand helper exits safely after normal app termination, crash, or Force Quit.
- `macUSBHelper/Workflow/*`
- `macUSBHelper/Workflow/HelperWorkflowCreateInstallMediaVerification.swift` — `source`/`copy`/`pre_launch` checks and stop decisions for standard workflows.
- `macUSBHelper/Workflow/HelperWorkflowInstallerLinkPolicy.swift` — rejects symbolic links that resolve outside an installer copy in the private work directory.
- `macUSBHelper/Workflow/HelperPrivateWorkDirectory.swift` — private work directory for standard-workflow installer copies and the Windows bundled `wimlib-imagex` copy and, under its own folder name, downloader assembly copies.
- `macUSBHelper/Workflow/Linux/*` — Linux raw-copy stage builder, parser, and disk ops.
- `macUSBHelper/Workflow/Windows/*` — Windows ISO-copy stage builder, exact formatted-target partition and mount-point resolution, boot-mode-aware source/target validation, progress parsing, and verification.
- `macUSBHelper/Workflow/Windows/HelperWorkflowWindowsCopyErrorLogic.swift` — denied-target detection in `rsync` output and the copy failure key.
- `macUSBHelper/Workflow/Windows/HelperWorkflowWindowsBundledWimlib.swift` — private copy and code-signature verification of the bundled `wimlib-imagex` before a WIM split.
- `macUSBHelper/Workflow/Windows/MacUSBoot/*` — BIOS-only macUSBoot artifact validation, Disk Arbitration guard, raw-disk layout validation, transaction, disk operations, and orchestration.
- `macUSBHelper/DownloaderAssembly/*`
- `macUSBHelper/DownloaderAssembly/DownloaderAssemblyPrivateStaging.swift` — private clone or copy of downloaded installer files, also used for the bundled `wimlib-imagex`.
- `macUSBHelper/DownloaderAssembly/DownloaderAssemblyPackageVerification.swift` — Apple installer signature check of downloaded packages.
- `macUSBHelper/DownloaderAssembly/DownloaderSessionPathPolicy.swift` — requester user and download session path rules.
- `macUSBHelper/DownloaderAssembly/DownloaderSessionRemoval.swift` — session removal that does not follow symbolic links.
- `macUSBHelper/Rosetta/HelperRosettaInstaller.swift` — fixed-command, root-only Rosetta installer with bounded diagnostics.
- `macUSBHelper/Service/HelperDiagnosticLogging.swift` — shared stage and source-tag formatting for daemon system logs.

## Localization catalogs

- `macUSB/Resources/App.xcstrings` — Welcome, system menus and related app/helper messages, permission/notification prompts, update checks, startup toasts, log export, and the Tools raw-image picker, selected through `App`.
- `macUSB/Resources/Analysis.xcstrings` — all localized analysis/source/USB selection and manual checksum presentation, selected through `Analysis`.
- `macUSB/Resources/Summary.xcstrings` — complete pre-start summary, workflow-specific prerequisite/configuration cards, options sheets, Rosetta UI, and destructive confirmation, selected through `Summary`.
- `macUSB/Resources/Localizable.xcstrings` — residual shared/legacy entries and areas without a dedicated catalog.
- `macUSB/Resources/Downloader.xcstrings` — downloader-owned text and feature-specific copies of shared labels, selected through the `Downloader` table.
- `macUSB/Resources/Creator.xcstrings` — the `Creator` table for USB execution/progress, cancellation/unmount recovery, and macOS, Windows, Linux, and raw-image helper workflow presentation.
- `macUSB/Resources/FinishUSB.xcstrings` — the `FinishUSB` table for results, final error cards, cleanup, guidance, ejection, and USB completion notifications.
- `macUSB/Shared/Localization/HelperWorkflowLocalizationKeys.swift` — shared app/daemon workflow presentation identifiers, legacy identifier normalization, stage mapping, and `Creator` extraction anchors.
- `macUSB/Shared/Localization/LocalizedValueFormatter.swift` — sizes, decimal numbers, and durations shown in the UI, with region separators, app-language units, and Latin digits.

## Bundled bootloader resources

- `macUSB/Resources/Bootloaders/macUSBoot/*` — pinned macUSBoot binary, manifest, and SHA-256 checksum bundled at `Contents/Resources/macUSBoot`.

## Third-party components

- `ThirdParty/wimlib/*` — unmodified wimlib source archive, upstream license files, notice, prebuilt universal `wimlib-imagex`, and its build and embed scripts. The `Embed wimlib-imagex` build phase signs the program into `Contents/Library/Helpers`; the license files and notice are copied to `Contents/Resources/ThirdPartyLicenses/wimlib`. Module details are in `ThirdParty/wimlib/README.md`.

CreatorTargetAlert.swift presents asynchronous loss and transport alerts. HelperWorkflowTargetGuard.swift checks command targets and raw descriptors and waits for interrupted child groups.

## Update Trigger

Update when file responsibilities move, module boundaries change, or new runtime modules are introduced.
- USBTargetMonitor.swift in macUSB/Shared/Services is compiled into both the app and daemon for physical identity checks and IOKit termination events.
- USBSourceMediaProbe.swift in macUSB/Shared/Services is compiled into both the app and daemon, so analysis and helper admission resolve the source drive the same way.
- USBTargetMediaKind.swift (macUSB/Shared/Models) and USBRegistryTraversal.swift, USBDiscoveryRegistryProbe.swift, USBSystemDiskProbe.swift, and USBTargetQualification.swift (macUSB/Shared/Services) are compiled into both the app and daemon, so discovery and helper target eligibility apply the same rules.
- CreatorTargetMonitoring.swift handles interruption in installation. PrivilegedOperationClientTarget.swift manages monitored submission and status recovery. HelperTargetRegistry.swift owns cross-connection admission and terminal evidence. HelperTargetEligibility.swift confirms at admission that the requested whole disk is external USB or removable SD media and does not hold the running system. HelperTargetSourceSeparation.swift then refuses a target that stores the request's source files.
