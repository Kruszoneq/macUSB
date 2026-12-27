# Analysis and Compatibility Contract

Current implementation scope includes:

- macOS analysis path (primary, workflow-driving),
- Windows image recognition fallback path (between macOS and Linux),
- Linux image recognition fallback path with USB-creation handoff.

Linux-specific behavior details are documented in:

- `docs/reference/features/analysis/LINUX_ANALYSIS_FLOW.md`

Windows-specific behavior details are documented in:

- `docs/reference/features/analysis/WINDOWS_ANALYSIS_FLOW.md`

## Localization Ownership

All localized source/target selection, requirements, recognition/results, compatibility/capacity alerts, actions, transitions, and checksum presentation use `Analysis.xcstrings`. Discovery error/waiting presentation and deliberate-selection alerts use `analysis.usb.discovery.*` in the same explicit table; indirectly resolved reason/title keys are manually managed. Workflow-specific keys include their family under `analysis.`; shared controls and USB requirements use universal analysis keys. The Tools-menu raw-image warning and picker belong to `App.xcstrings`. Table selection, naming, and source-language details are defined in `docs/reference/platform/LOCALIZATION_CONTRACT.md`.

## USB Admission Boundary

Prepared physical and Option target presentation, per-device partial failures, retry/lifecycle state, identity verification and selected-target readiness are defined in `../usb/USB_VALIDATION_AND_CAPACITY.md`. Ordinary discovery remains automatic at 2.5-second intervals; the 0.5-second UI tick and immediate Option presentation stay separate. Only a currently verified selected target with known sufficient capacity and target-specific monotonic evidence younger than 20 seconds is passed to the existing installation summary. The existing tick evaluates freshness even while discovery is running or blocked. A selected target shows the capacity error when insufficient, otherwise the destructive warning. Lifecycle suspension retains the last messages separately from admission, so inactivity and initial rechecking do not replace a capacity error with the destructive warning or temporarily remove existing discovery errors or the empty-catalog card. The bounded presentation grace and its invalidation rules are defined in the USB reference. Prolonged active loss of confirmation retains the selection and adds the `analysis.usb.discovery.availability.title` / `.description` card in `Analysis` above the destructive warning, using the same warning styling; inline discovery cards have no retry action and the generic notice does not duplicate it. Same-identity recovery restores readiness automatically, while replacement identity requires deliberate reselection. Continue still performs its exact final identity/capacity check. Continue passes the armed physical monitor to the summary. Destructive confirmation remains separate from admission.

## Standard Source Selection

The open panel, drag and drop, and the downloader handoff accept `.dmg`, `.iso`, `.cdr`, and `.app` sources, with case-insensitive extension matching defined in `AnalysisSourceFilePolicy`.

A drag is validated before it is dropped. Only a drag with exactly one supported file highlights the source section and can be dropped. Any other drag, including several files at once, is refused without a highlight or message.

Selecting or dropping a different file while analysis is running ends that analysis: `isAnalyzing` and its operation token are cleared, the late result is ignored, and an image mounted for the replaced source is detached. The new file then waits for `Analyze`. Selecting the file that is already being analyzed keeps the current analysis running.

The highlight extends `10 pt` past the sides of the source section, so the section content keeps the same width as the USB section.

## Detection Source of Truth

Analysis flags are the source of truth for workflow branch selection.
Unsupported detection outcomes must be clearly surfaced and must block unsupported paths.

Analysis owns a protected-operation token whenever `isAnalyzing` is active. The token covers supported, unsupported, failure, already-mounted-source, and global-timeout outcomes. Manual SHA-256 calculation uses a separate analysis token until completion, cancellation, failure, or sheet teardown. Starting analysis or applying a manual analysis override locks language changes for the current flow.

For selected macOS `.app` sources and macOS `.app` bundles found inside mounted `.dmg`, `.iso`, and `.cdr` sources:

- analysis must read installer metadata from `Contents/Info.plist`,
- prerelease state is detected from prerelease markers in `CFBundleDisplayName` (`Beta`, `Seed`, `Preview`, `Release Candidate`, or `RC`) and from the Apple seed-bundle identifier marker in `CFBundleIdentifier`,
- a detected prerelease installer keeps the normalized system name free of prerelease suffixes and exposes a separate `BETA` badge in the analysis result and every subsequent main-flow screen through finish,
- Golden Gate metadata is normalized to the user-facing name `macOS 27 Golden Gate`, regardless of the internal installer-app version, and Golden Gate is routed as a modern installer,
- analysis must inspect installer payload markers before accepting the app as a valid source:
  - `Contents/Resources/createinstallmedia` must exist as a file for standard app-installer workflows,
  - `Contents/SharedSupport/InstallESD.dmg` must exist as a file and is sufficient only for restore-legacy metadata (`Lion` / `Mountain Lion`, `10.7` / `10.8`),
- standard app-installer workflows inspect `Contents/Resources/createinstallmedia` locally through the system `CFBundleCopyExecutableArchitecturesForURL` API, without launching external tools or requiring Xcode Command Line Tools,
- CoreFoundation handles thin and Fat/Universal Mach-O formats; analysis normalizes the returned `x86_64` and ARM64 CPU types, treats `arm64e` as Apple Silicon, and fails closed for unreadable, unsupported, or non-Mach-O results,
- the physical Mac architecture is detected through `hw.optional.arm64` with a controlled `uname` fallback; compile-time or current-process architecture must not drive compatibility,
- Intel Mac plus ARM-only `createinstallmedia` is an unsupported result that blocks USB selection and cannot be bypassed through manual analysis skipping,
- an unreadable/unknown `createinstallmedia` architecture, or unknown physical host architecture when a decision is required, fails closed,
- Apple Silicon plus Intel-only `createinstallmedia` for Yosemite through Catalina creates a Rosetta summary requirement; universal and ARM-capable tools do not,
- Rosetta availability is probed by executing `/usr/bin/arch -x86_64 /usr/bin/true`; `EBADARCH`/`Bad CPU type in executable` means missing, and any other nonzero outcome is indeterminate,
- after a successful in-app Rosetta installation and availability probe, the summary warning card keeps its title and description, transitions to a green success state, replaces the warning symbol with a success checkmark, shows a disabled localized confirmation action, remains visible for 3 seconds, and then dismisses with the global contextual-card animation,
- mounted images may accept legacy Mac OS X installer apps without these payload markers only when the mounted image exposes `System/Library/CoreServices/SystemVersion.plist` with `ProductUserVisibleVersion` from `10.3` through `10.6`; Panther remains an unsupported detection outcome,
- bundle identifier is diagnostic metadata only and must not be treated as proof that the app contains installer payload,
- invalid `.app` selections must keep the selected source visible but clear install-handoff state (`sourceAppURL`, detected icon, USB section, target selection, capacity result, and workflow flags),
- invalid `.app` bundles found inside mounted images must not set macOS install-handoff state; `.iso` sources may still continue into Windows/Linux fallback when no valid macOS app is accepted,
- explicitly recognized unsupported macOS outcomes, including Panther, remain unsupported detection results rather than generic invalid-app results.

For a supported macOS result, USB capacity is derived from the originally selected source: the image file size for `.dmg`, `.iso`, and `.cdr`, or the total logical regular-file size inside a directly selected `.app`. The target threshold is that size plus 5%, rounded up to a byte. A source-size failure uses a visible fallback alert; macOS major version 15 or later uses the `32 GB` class and a `28_000_000_000`-byte threshold, and older versions use the `16 GB` class and a `15_000_000_000`-byte threshold. Unsupported or invalid installer outcomes do not present a source-size fallback alert.

For Windows fallback:

- fallback entry is limited to `.iso` sources,
- fallback runs only when macOS installer metadata is not detected from mounted image,
- Windows detection uses mounted-image metadata only (no weak volume-label fallback),
- Windows detection independently records case-insensitive BIOS and UEFI marker evidence,
- detected boot modes are filtered by family/architecture policy and handed to the installation summary together with the detected family,
- recognized Windows result may be marked unsupported by support gate,
- current summary-handoff support gate requires at least one eligible mode for a supported family:
  - `Vista`, `7`, `Server 2008 R2`: BIOS,
  - `8` through `10`, `Server 2012` through `Server 2022`: BIOS or UEFI,
  - `11`, `Server 2025`: UEFI,
  - `XP`, `Server 2003`: unsupported,

For Linux fallback:

- fallback entry is limited to `.iso` sources,
- detection is considered successful when Linux is recognized, including unknown distro case,
- recognized Linux result unlocks shared install flow (`UniversalInstallationView -> CreationProgressView -> FinishUSBView`),
- detected Linux state presents the shared `Tux.svg` icon for every distribution, with an SF Symbol as the UI fallback.
- manual raw-image selection from `Tools → Write Raw Image to USB Drive…` is a separate exceptional entry point for `.iso` and `.img`; it is not part of standard source selection or fallback detection and enters the existing Linux workflow without content inspection or source mounting.
- selecting `.iso` through the standard `Wybierz` action remains part of normal macOS/Windows/Linux analysis.

## Current Supported Routing Families

Standard `createinstallmedia`, restore-legacy (Lion/Mountain Lion), and Mavericks share the existing analysis-screen Option override for eligible mounted GPT/HFS+ targets. Restore workflows qualify without requiring a `createinstallmedia` executable. They retain the selected volume through installation handoff; only PPC requires macOS volume selection to normalize to its physical parent. Discovery, capacity and identity admission rules are defined in `../usb/USB_VALIDATION_AND_CAPACITY.md`.

- modern
- legacy
- restore-legacy
- PPC
- Sierra-specific
- Catalina-specific
- Mavericks-specific
- Linux raw-copy

Panther remains explicitly unsupported.

Tiger, Leopard, and Snow Leopard are classified as supported PPC results. Their detection sets the general supported-system state together with the PPC workflow flag, so USB target enumeration stays on the physical whole-disk path instead of falling back to mounted-volume discovery. Panther remains excluded from this classification.

Linux fallback routing includes:

- recognized Linux distro,
- Linux with unknown distro (`Linux - nierozpoznana dystrybucja`).
- manually selected raw image (selected filename with neutral presentation).

Windows fallback routing includes:

- recognized Windows families:
  - desktop: `XP`, `Vista`, `7`, `8`, `8.1`, `10`, `11`,
  - server: `Server 2003`, `Server 2008 R2`, `Server 2012`, `Server 2012 R2`, `Server 2016`, `Server 2019`, `Server 2022`, `Server 2025`,
- optional Service Pack extraction when deterministically available (for legacy families),
- architecture normalization to `32-bit` / `64-bit` / `ARM` / `unknown`,
- BIOS detection from `bootmgr` + `boot/BCD` + `sources/boot.wim`, with additional diagnostic BIOS markers,
- UEFI detection from the existing EFI directory/boot-marker rule,
- eligible boot-mode mapping:
  - `Vista`, `7`, and `Server 2008 R2`: BIOS,
  - `8` through `10` and `Server 2012` through `Server 2022`: every detected mode,
  - `11` and `Server 2025`: UEFI only,
  - `XP` and `Server 2003`: no eligible modes,
  - ARM: UEFI only when otherwise eligible for its Windows family,
- unsupported result for `XP` and `Server 2003`,
- unsupported result for any otherwise supported family with no eligible boot mode,
- summary boot-mode presentation and pre-start behavior:
  - `Vista`, `7`, and `Server 2008 R2`: BIOS-only informational card,
  - `8` through `10` and `Server 2012` through `Server 2022`: segmented BIOS/UEFI control driven by eligible modes; UEFI is the dual-mode default and a single eligible mode locks the control,
  - `11` and `Server 2025`: existing UEFI-only informational card,
  - selected mode is session-only, logged, and sent through helper/XPC as required `windowsBootMode`,
  - BIOS selection runs the `windows.macusboot.v1` helper capability preflight before destructive confirmation; one controlled helper reload is attempted when needed, and start remains blocked with repair guidance only if the capability is still unavailable,
  - UEFI selection uses the existing Windows media-creation path without loading or installing macUSBoot.

## Special Blocking Rule

For `.cdr` and `.iso` sources:
- if the image is already manually mounted in macOS,
- analysis must stop and instruct user to unmount and retry.

This rule applies to macOS image analysis and additionally protects Linux fallback entry for `.iso`.
It also applies to Windows fallback entry for `.iso`.

## Global Image Analysis Timeout

For `.dmg`, `.iso`, and `.cdr` sources:

- the full image-analysis session is guarded by a global 20-second timeout,
- if recognition does not complete within 20 seconds, analysis is force-finished as unrecognized (`Nie rozpoznano instalatora`),
- when timeout is hit, app must force-detach the mounted source image used for analysis (if present),
- timeout finish keeps existing UI behavior (no new messages/views), and blocks supported-flow routing as for other unrecognized outcomes,
- delayed callbacks from expired analysis sessions must be ignored and must not overwrite state after timeout.

Global app-termination cleanup invariant for ISO analysis:

- when analysis touches `.iso` source, app registers source-image path for centralized exit cleanup,
- on app termination, centralized cleanup force-detaches tracked Linux/Windows source-image entities (by `image-path` match from `hdiutil info -plist`),
- this termination cleanup runs even if user exits during analysis before workflow start.

Manual raw-image selection does not register the source in `InstallerSourceImageUnmountRegistry`, because this path neither mounts nor inspects the source. Automatically analyzed Linux `.iso` sources retain centralized termination cleanup.

For Linux fallback on `.iso`:

- cleanup scope includes all image entities captured from `hdiutil info -plist` for the selected `image-path`,
- cleanup is not limited to one mount-point; it must include all captured `dev-entry` and fallback `mount-point` detach attempts,
- Linux entity cleanup must run on Linux success, Linux failure, timeout, cancel, and reset paths.

## Manual Source Checksum Action

After a successful analysis result for a selected source file, the analysis success area exposes a manual SHA-256 checksum action for supported non-`.app` source formats.
This action is optional and user-triggered only; it must not run during automatic analysis and must not affect compatibility flags, USB target validation, workflow routing, downloader behavior, helper behavior, or USB creation.

Checksum calculation:

- is available for successful `.dmg`, `.iso`, `.cdr`, and manual raw-image selection, including raw `.iso`/`.img` selection,
- stays hidden for `.app` sources, unsupported results, unrecognized results, and active analysis,
- presents the checksum sheet only when the selected source URL is already bound, so the 420 px-wide sheet opens and starts calculation immediately while keeping a 240 px minimum height and allowing taller content,
- reads the source file in one pass with POSIX file I/O and a fixed 4 MiB buffer,
- runs in the app process as a background utility task,
- supports progress, cancellation, and cancellation on sheet dismissal.

## createinstallmedia Verification

Applies only when the analysis result routes to the standard `createinstallmedia` workflow (`sourceAppURL` present, system detected, and not PPC, restore-legacy, Mavericks, Linux, or Windows). Restore paths are neither checked nor changed. `Contents/Resources/createinstallmedia`, the bundled code in `Contents/Frameworks`, and every Mach-O file in `Contents/Resources` are verified; other bundle files, including `Contents/MacOS`, `Contents/PlugIns`, and `Contents/SharedSupport`, are out of scope.

- After the existing result and source-capacity requirement are applied, analysis runs one check on a background queue: SHA-256, Apple signature, SHA-256. Each SHA-256 read and the signature evaluation retry once on a technical error.
- The signature is accepted when the file satisfies any of three designated requirements (`yosemite_el_capitan`, `sierra_catalina`, `big_sur_and_later`) through `SecStaticCodeCheckValidity` with `kSecCSStrictValidate | kSecCSCheckAllArchitectures`. The rule is never chosen from `Info.plist` or the bundle name, and no `codesign` process is started. Expired Apple certificates are accepted exactly as by `codesign`.
- The same check verifies the installer's bundled code through `CreateInstallMediaFrameworkVerifier`: every framework bundle physically inside `Contents/Frameworks` (nested frameworks included) and every loose `.dylib` there, found without following symbolic links. Each item must satisfy `anchor apple` or the Apple Mac App Store certificate requirement used by Yosemite and El Capitan, through `SecStaticCodeCheckValidity` with `kSecCSCheckAllArchitectures` and the default resource-seal validation. Strict validation is not used for frameworks because genuine El Capitan and Big Sur-and-later frameworks carry resource envelopes that strict mode rejects as obsolete. A missing `Contents/Frameworks` (Yosemite) passes; a `Contents/Frameworks` that is a symbolic link or cannot be listed fails.
- The same check verifies the executable code in `Contents/Resources` through `CreateInstallMediaResourceCodeVerifier`. From Big Sur on, `createinstallmedia` is a launcher that loads `Contents/Resources/createinstallmedia.dylib`, and the installer application's own seal omits everything outside nested code, so each file there must carry its own Apple signature. The folder is walked recursively without following symbolic links; files are recognized by their Mach-O header (thin or universal; a Java class header with the same magic is ignored), not by name. Every Mach-O file, and the target of every link to a file, must satisfy the same two requirements with the same flags as frameworks. A link to a folder, an unreadable file, or a `Contents/Resources` that is not a real folder fails. `Contents/MacOS` is not checked because `createinstallmedia` does not load it and its signatures are bound to the application's `Info.plist`.
- The signature counts as recognized only when `createinstallmedia` and all bundled code (frameworks and `Resources` code) pass. When only bundled code fails, the decision alert uses `analysis.macos.createinstallmedia.bundled_code_unrecognized.message` with the existing title and buttons; consent and the handoff work exactly as for an unrecognized `createinstallmedia` signature.
- Recognized signature and two matching SHA-256 values: the result is accepted silently and USB selection stays unchanged.
- Signature not recognized, SHA-256 unavailable after both attempts, or both: one `NSAlert` with the app icon and no default button: `Continue Anyway` uses the destructive style and requires a deliberate click, and Escape triggers `Cancel`. It is shown right after the result, before USB selection is used.
- Different SHA-256 values within the check: informational alert; the source is blocked until it is selected or analyzed again.
- Declining keeps the analysis screen, clears the USB selection, disables USB selection and Continue for that source, and shows an orange card until the source is selected again or another file is chosen.
- `Continue` remains disabled while the check is pending or a decision is outstanding. Other workflows are never gated.
- Accepted evidence (`MacOSCreateInstallMediaAnalysisHandoff`: source path, recognized rule, first available SHA-256, and whether the unrecognized signature was explicitly accepted) is snapshotted when the summary opens. It is valid only for that source and attempt; starting analysis, changing the source, or resetting invalidates it, and late results for an older source are ignored.
- The helper repeats the check during USB creation; see `../usb/USB_CREATION_WORKFLOWS.md#createinstallmedia-verification-during-creation`.

## Logging and Diagnostics

Analysis-screen app diagnostics are written through `AppLogging` in English with `[HH:MM:SS] [ANALYSIS]` before the workflow is known, then `[ANALYSIS_MACOS]`, `[ANALYSIS_PPC]`, `[ANALYSIS_WINDOWS]`, `[ANALYSIS_LINUX]`, or `[ANALYSIS_RAW]` when a branch is known. The manual SHA-256 action uses the shared `ANALYSIS` stage because it applies across source workflows. Source-image registration diagnostics use `ANALYSIS_WINDOWS` or `ANALYSIS_LINUX` when the image family is known. Shared source-image discovery and detach diagnostics use the base `ANALYSIS` stage. Diagnostic fields, raw tool output, and system error descriptions remain available in the exported log; files and mounted volumes appear by name only, as defined in `../../platform/LOGGING_CONTRACT.md#file-locations`.

Analysis should log:
- selected source type,
- detected compatibility family/flags,
- macOS prerelease classification signals and decision,
- explicit block reasons (for example mounted image conflict),
- image-analysis timeout start/finish events for `.dmg`/`.iso`/`.cdr`,
- timeout-triggered image detach result (success/failure + mounted volume name),
- ignored stale callbacks when an expired image-analysis session returns results after timeout.
- `createinstallmedia verification [analysis]` lines under `[ANALYSIS_MACOS]`: start with the file name, every technical retry/failure, the matched rule or `not recognized`, SHA-256 values and whether a reference was established, the alert kind, the user's decision, and whether consent was bound to a SHA-256 or covered a missing one.

Manual source checksum action should additionally log:

- checksum start with selected source path and file size,
- POSIX cache policy result when `F_NOCACHE` is attempted,
- percentage progress at 25% bounded intervals,
- cancellation, failure, and final SHA-256 result.

Linux fallback should additionally log:

- fallback transition from macOS detection to Linux detection,
- fallback transition from mounted detection to `bsdtar` detection when needed,
- parsed Linux details (`distro`, `version`, `edition`, `arch`, `isARM`),
- Linux gate signals and classification source fields (`rule`, `matched_signal`, `version_source`),
- evidence summary used for recognition,
- Linux attach-session snapshot plus per-entity cleanup result and residual summary,
- archive-reader diagnostics relevant to bounded execution (`bsdtar` timeout/errors),
- install handoff readiness (`linuxSourceURL` present, capacity computed).
- manual raw `.iso`/`.img` selection diagnostics when the Tools-menu path is used.

Windows fallback should additionally log:

- fallback transition from macOS detection to Windows detection,
- parsed Windows details (`family`, `service_pack`, `arch`, `isARM`),
- support gate decision (`is_supported`, `support_reason`, `has_efi`),
- detected and eligible BIOS/UEFI modes after family/architecture qualification,
- present and missing required marker evidence for both boot modes,
- evidence summary used for recognition.

## Update Trigger

Update when detection heuristics, compatibility mapping, or blocking/handoff logic changes.
