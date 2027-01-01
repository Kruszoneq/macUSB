# User Flow and Navigation

## Main Flow Contract

The primary flow remains:
- `WelcomeView -> SystemAnalysisView -> UniversalInstallationView -> CreationProgressView -> FinishUSBView`

Destructive start requires explicit confirmation: the start alert offers `Erase` with the destructive style and `Cancel`, has no default button, and maps Escape to `Cancel`. Its title names the drive or volume being erased, and its message adds the BSD identifier. When the target is an Option-selected volume, the start alert and the summary's process list name that volume as the erased target, and the alert states that other volumes on its drive are not changed; whole-disk targets keep the drive-wide wording.

## Current Runtime Behavior

- Welcome optionally navigates to analysis automatically after successful startup checks when `Options → Skip Welcome Screen Automatically` is enabled. Enabling requires confirmation in an explanatory NSAlert before the preference is saved or navigation occurs. Enabling from any screen other than Welcome only saves the preference for the next launch and never changes the current screen. The preference persists across launches and updates, defaults to disabled, and is consumed at most once per app session. Required startup helper auto-repair/update (even if successful), failed helper preparation, unavailable permission/readiness, failed update checks, and available app updates block the automatic transition; manual Start remains available. Detailed gating is defined in `platform/PERMISSIONS_AND_BACKGROUND.md`.
- `Check for Updates…` in the app menu fetches `version.json` without using the URL cache and stops after 15 seconds. The no-updates alert appears only after a successful HTTP response with a valid version and HTTPS download address that is not newer than the running app. Any other outcome shows a separate failure alert: a request error points to the internet connection, while an unusable response suggests trying later. `Try Again` is its default button and Escape triggers `Close`. Further menu selections are ignored until the current check and its alert finish.
- User selects source and runs analysis.
- Analysis resolves compatibility flags and workflow branch.
- Supported-source analysis computes an exact USB capacity requirement from source size plus 5% and presents the smallest fitting drive class; unreadable source size triggers a fallback alert.
- For macOS installers, analysis also compares the physical Mac architecture with `createinstallmedia`; Intel hosts reject ARM-only tools and unreadable architectures fail closed.
- For standard `createinstallmedia` workflows, analysis verifies the tool's Apple signature and SHA-256. A recognized signature with matching hashes continues silently; otherwise an alert without a default button asks for consent, and declining blocks that source until it is selected again. The helper repeats the check before and during creation and stops or automatically cancels the workflow, with one alert and the finish screen, when it cannot continue (`features/analysis/ANALYSIS_COMPATIBILITY.md`, `features/usb/USB_CREATION_WORKFLOWS.md`).
- macOS, Windows, Linux, and manual raw-image workflows share physical USB/SD target discovery. A positively identified removable SD card can qualify in a built-in reader even when macOS reports `Internal=true`; it does not require enabling external hard-drive support. Detailed identification and admission rules are in [USB Validation and Capacity](../features/usb/USB_VALIDATION_AND_CAPACITY.md#sd-identification-and-built-in-readers).
- Recognized macOS workflows select physical USB or removable SD whole disks by default. The picker and the installation summary identify a target by drive name, capacity, and BSD identifier. Non-PPC whole-disk targets are prepared as GPT/HFS+ with the `mac_USB` label; standard `createinstallmedia`, restore-legacy (Lion/Mountain Lion), and Mavericks workflows can instead reuse a GPT/HFS+ volume selected through the Option override. Creation erases the selected volume without repartitioning its physical disk.
- Whole-disk capacity is checked against the exact byte requirement. An Option-selected volume is checked against its own total capacity, and its insufficient-capacity card displays the required decimal GB rounded up to one digit.
- User selects a USB or SD target and confirms destructive start.
- Progress screen reflects helper-driven stages.
- Stopping creation asks for confirmation: `Continue` is the default button and `Stop` uses the destructive style.
- When a Linux, raw-image, or Windows target is busy, the unmount recovery alert offers `Force Unmount` with the destructive style and `Cancel`; it has no default button, and Escape triggers `Cancel`.
- Finish screen reports success/failure/cancel plus cleanup status.
- Language changes are available on Welcome and on the analysis screen before analysis begins. Starting analysis, forcing an analysis result, or opening the downloader locks language changes until the flow returns to Welcome.
- Any active protected operation also disables language changes, including startup helper repair, cleanup, and USB ejection.
- `Command-Q` and main-window close use the same termination guard. Active work blocks exit with one warning; an idle app performs termination cleanup and exits.

Apple Silicon and Rosetta behavior:

- Yosemite through Catalina installers with Intel-only `createinstallmedia` continue to the summary with a Rosetta requirement,
- missing or indeterminate Rosetta availability blocks `Start`, while installer analysis itself remains successful,
- the summary requires explicit acceptance of Apple software license terms before the privileged helper runs the fixed Rosetta installation command,
- while installation or availability checking is active, both `Start` and `Back` are disabled,
- successful installation is followed by at most five availability probes; unresolved and failed outcomes remain blocked and expose a localized retry action.

Linux-specific runtime behavior:
- recognized Linux image (`.iso`) unlocks the same shared install flow,
- `Tools → Write Raw Image to USB Drive…` accepts `.iso` and `.img` from Welcome or an empty analysis screen after a warning and dedicated picker,
- manual raw-image selection skips content analysis and source mounting, displays the selected filename with neutral image wording, and enters the existing Linux raw-copy flow through app-only presentation state,
- USB/SD validation keeps capacity gating and Linux and manual raw images use physical `diskX` targets independently of the macOS preformat and Option-override policy,
- creation branch uses unchanged Linux raw-copy helper stages and hides Linux-specific post-write guidance for manual raw images.

Windows-specific runtime behavior:

- analysis recognizes supported Windows families from original `.iso` images and resolves eligible BIOS/UEFI modes from bounded boot-marker evidence,
- the summary presents the family-appropriate boot-mode state; dual-mode images default to UEFI and retain the user's session-only selection,
- the selected mode is sent to the helper as required `windowsBootMode`,
- BIOS selection validates helper capability `windows.macusboot.v1` before destructive confirmation; persistent capability failure blocks start with helper-repair guidance,
- BIOS execution appends the non-cancellable `windows_install_macusboot` transaction after media verification and before cleanup, while UEFI never loads or writes the macUSBoot artifact,
- if a cancellation request races with entry into macUSBoot, helper rejection keeps the progress flow active and must not produce a cancelled finish result.

## Tools Flow: Downloader

- `Tools → Download macOS Installer…` opens downloader window.
- The downloader window owns an active-operation token from presentation until the window is fully closed, including discovery, list, process, and summary states.
- `Tools → Write Raw Image to USB Drive…` is placed under the downloader action, separated by a divider, and is enabled only on Welcome or on `SystemAnalysisView` before any source file is selected.
- `SystemAnalysisView` also exposes `Pobierz` between `Wybierz` and `Analizuj` for direct downloader access.
- Downloader opening is blocked during USB creation operation stages (`UniversalInstallationView`, `CreationProgressView`, `FinishUSBView`), and `Tools → Download macOS Installer…` is disabled there.
- Discovery starts on entering downloader window (never on app startup).
- Downloader also passively checks Full Disk Access and helper XPC readiness on entry and app activation. Missing prerequisites do not block discovery or selection, but they surface an orange warning action. Missing App Background Activity approval or helper readiness blocks `Download` before any session begins; missing Full Disk Access does not.
- Selecting the prerequisite warning or attempting a blocked download presents an actionable app-icon alert; when only Full Disk Access is missing, the warning presents the app's startup Full Disk Access alert. Returning from System Settings refreshes the state without rerunning discovery or clearing selection.
- While discovery runs, header/options remain visible; list area shows scanning panel.
- After discovery completes, grouped systems list is shown.
- On downloader summary, when final `.app` or `.dmg` exists, the icon action can pass its path to analysis and trigger automatic analysis; from Welcome, app navigates to analysis first.
- Downloader options can enable session-only DMG output. The save location is selected after `Download` and before the workflow starts, and preflight checks the system and destination volumes before any session directory or payload download is started.
- Downloader options can also switch the window from installers to IPSW files. The choice lasts until the app quits, reloads the list after the options sheet closes, and disables DMG output. The save location is selected before the download starts; the finished file is verified with SHA-256, moved to that location, and cannot be passed to analysis.
- A DMG-enabled workflow adds an indeterminate disk-image stage after `.app` assembly. Success removes the source `.app`; cancellation or image-creation failure restores it.

Continue starts an attempt bound to the physical media instance. Loss in summary, confirmation or progress interrupts creation. After success, loss retains the result and disables ejection. Transport failure keeps progress active pending confirmation from the helper.

## Update Trigger

Update when flow order, transitions, or gate behavior changes.
