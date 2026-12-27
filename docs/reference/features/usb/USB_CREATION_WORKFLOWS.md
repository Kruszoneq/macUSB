# USB Creation Workflows Contract

## Core Rule

Start path is destructive and must require explicit confirmation.
Workflow selection must respect analyzed compatibility flags.

Continue arms a physical monitor from existing admission evidence. The analysis owner keeps it across summary and progress. Start rechecks the approved disk and Option volume after confirmation. The Option permission probe uses a directory descriptor and faccessat without creating a test file. Force Unmount and helper submission recheck the same attempt. Back closes it. A changed identity is terminal even during Rosetta preparation.

Every confirmed creation attempt owns one USB-creation token across macOS, Linux, and Windows branches. The token begins before workflow preflight and ends only on start failure, terminal success/failure, or confirmed terminal cancellation. An accepted helper cancellation request keeps the token active until the final helper result. Helper cleanup stages add a nested cleanup token.

## Workflow Families

- Standard `createinstallmedia` path
- Legacy restore-style path
- Mavericks restore path
- PPC dedicated formatting/restore path
- Catalina and Sierra dedicated handling where required
- Linux raw-copy path (`dd`) for recognized Linux `.iso` sources and manually selected raw `.iso`/`.img` sources
- Windows ISO copy path (FAT32/MBR + optional WIM split), with a conditional macUSBoot final write for BIOS media

## USB and SD Targets

All workflow families accept qualified USB or removable SD targets from the shared analysis catalog. Discovery, exact capacity checks, built-in-reader identification, and final registry verification are defined in [USB Validation and Capacity](USB_VALIDATION_AND_CAPACITY.md#sd-identification-and-built-in-readers).

SD targets use the same drive name, capacity, and BSD identifier label as USB targets in the analysis picker and installation summary. Identified SD cards do not trigger the USB 2.0 warning. Generic USB readers without positive SD evidence retain USB presentation only when they qualify as external USB storage.

SD classification is app-side metadata; `HelperWorkflowRequestPayload` has no SD-specific field or workflow kind. The helper receives the selected BSD device/volume path and executes the same source-dependent formatting, restore, copy, verification, and cleanup stages. macOS whole-disk preparation and its eligible GPT/HFS+ Option-volume override apply to SD targets under the same workflow rules as USB. Linux, Windows, and manual raw-image flows use whole disks. Successful media creation does not establish whether the destination firmware can boot from a particular card slot or reader.

## Workflow Execution

macOS target preparation:

- standard `createinstallmedia`, legacy restore, and Mavericks workflows receive a physical whole-disk target by default and always run the existing `preformat` stage as GPT/HFS+ with the `mac_USB` label,
- existing APFS, HFS+, FAT, NTFS, and other target formats do not bypass default whole-disk preparation,
- standard `createinstallmedia`, legacy restore, and Mavericks may skip `preformat` only for a mounted GPT/HFS+ volume selected through the analysis-screen Option override; the existing volume path is then passed directly to `createinstallmedia` or to `asr restore --target`, respectively,
- legacy restore and Mavericks keep their existing source staging and `imagescan -> restore` sequence; `asr imagescan` runs with `--nostream`, so it only writes checksums into the staged image and does not rewrite the image in multicast order (which would otherwise write a full new copy of the image, even when the staged image is an APFS clone); for an Option volume, the existing `needsPreformat=false` branch omits `partitionDisk` and uses `asr restore --erase` on the selected volume rather than repartitioning the whole disk,
- PPC receives a physical whole-disk target but remains exempt from standard `preformat`; its existing `ppc_format` stage continues to create APM/HFS+ media labeled `PPC`,
- workflow kinds and stage identifiers stay stable inside the monitored request.

macOS architecture preflight:

- standard `createinstallmedia` workflows require a readable Mach-O architecture classification before USB selection,
- Intel hosts reject ARM-only `createinstallmedia`,
- Apple Silicon hosts require available Rosetta at summary start for Yosemite–Catalina installers whose `createinstallmedia` is Intel-only,
- universal binaries do not require Rosetta,
- restore-legacy, Mavericks, and PPC workflow routing remains unchanged,
- Rosetta installation is a separate helper task before workflow start and does not change destructive workflow stages or cancellation semantics.

### createinstallmedia verification during creation

The standard workflow (`workflowKind: .standard`) carries the analysis evidence in the optional `createInstallMediaVerification` request field. The helper checks `Contents/Resources/createinstallmedia` with the shared `CreateInstallMediaVerifier` (SHA-256, signature, SHA-256) at these points; restore-legacy, Mavericks, PPC, Linux, and Windows workflows are unchanged:

| Source | `source` (before copy) | `copy` (right after `copyReplacingItem`) | `pre_launch` (in `runStage`, before launch) |
| --- | --- | --- | --- |
| Local `.app`, no copy | yes | – | yes (same file) |
| Unmodified copy, e.g. from a mounted DMG | yes | yes | yes (copy) |
| Copy modified by the existing workflow (Sierra, Catalina, `needsCodesign`) | yes | yes, before `plutil`/`xattr`/`codesign` | skipped and logged |
| Restore paths | – | – | – |

Helper decisions (no prompts in the helper):

- A SHA-256 that differs from the reference (analysis value, or the helper's first confirmed value), a change during one check, a SHA-256 still unavailable after the retry, or the loss of a previously confirmed signature rule (including a different rule) is a non-skippable error. All reasons are recorded.
- A recognized signature is stored as the confirmed rule, and the first confirmed SHA-256 becomes the reference when analysis had none. Neither is reported as a comparison.
- An unrecognized signature without analysis consent cancels the workflow automatically.
- An unrecognized signature with consent continues when the SHA-256 matches the value the consent was bound to. Consent bound to a SHA-256 other than the analysis value is treated as absent. Consent given without a SHA-256 makes the helper's first value the reference, and the log states that the consent covered a file without confirmed integrity.

On a stop the helper returns `failedStage: "createinstallmedia_verification"` with `createInstallMediaVerification` (`outcome` `failed` or `auto_cancelled`, `stage`, stable `reasons`, `afterFormatting`), runs the existing best-effort temp cleanup, and never launches `createinstallmedia`. `afterFormatting` is true for a `pre_launch` stop after `preformat` ran; the alert then adds that the drive was already formatted. The app shows one alert (`creator.macos.createinstallmedia.verification.*`, button `Show Summary`) and, after it closes, opens the finish screen as a failure or, for automatic cancellation, as a cancelled result. A user cancellation or target loss reported for the same result keeps precedence.

With a recognized signature and confirmed SHA-256 the stage order, progress percentages, existing messages, logs, and result are unchanged; only verification log lines are added. Verification lines are emitted as diagnostic-only progress events of the current stage (`prepare_source` or `createinstallmedia`) with `shouldAdvancePercent: false`.

Every check point also verifies the installer's bundled code in `Contents/Frameworks` and the Mach-O files in `Contents/Resources` (including `createinstallmedia.dylib`, which the Big Sur and later launcher loads) with the shared verifiers described in [createinstallmedia Verification](../analysis/ANALYSIS_COMPATIBILITY.md#createinstallmedia-verification). The signature counts as recognized only when `createinstallmedia` and all bundled code pass, so a framework that fails at a later point is reported as `signature_lost`, and a framework that failed during analysis is covered by the existing consent. The `copy` check runs before `plutil`/`xattr`/ad hoc `codesign`, so frameworks that the Catalina and `needsCodesign` paths re-sign ad hoc are verified with their Apple signatures first.

Copy flows (mounted image source, Sierra, Catalina, `needsCodesign`) also apply two link rules:

- The copy is made from the physical folder of the selected application (`realpath`), so a selected application that is itself a symbolic link is copied as a folder. The copy keeps the original application name, and flows without a copy still use the selected path unchanged.
- Right after `copyReplacingItem`, before the `copy` check, `HelperWorkflowInstallerLinkPolicy` walks the copy without following links. Each link is checked one hop at a time: the folder it points into is resolved physically and must be inside the copy. A dangling link is accepted only with a relative target without `..`. Links inside the bundle, such as `Versions/Current` in frameworks, are allowed. A violation stops the workflow with `outcome: failed`, `stage: copy`, `reasons: ["link_outside_bundle"]` before formatting, and the app shows `creator.macos.createinstallmedia.verification.link_outside_bundle.*` and the finish description `finish.macos.createinstallmedia.verification.link_outside_bundle.description`. A failure to inspect the copy is reported like a failed copy.

Because every link in the copy stays inside the private work directory, the skipped pre-launch check for a modified copy no longer leaves a path the user can change.

Remaining limits: a time-of-check/time-of-use window remains between the pre-launch check and the process start for a local `.app` launched without a copy; non-Mach-O bundle files and code outside `Contents/Resources` and `Contents/Frameworks` are not verified.

Linux raw-copy stages:
- `linux_unmount_target` — target USB unmount (indeterminate stage),
- `linux_raw_copy` — raw image copy to whole disk (`/dev/rdiskX`) with progress + write speed,
- `linux_verify_write` — post-write verification by comparing SHA-256 of source image with SHA-256 of first `N` bytes on target raw disk (`N = source image size`) (indeterminate stage),
- `cleanup_temp` — deterministic temp cleanup,
- `finalize` — terminal state transition.

Manual raw-image workflow contract:
- helper requests continue to use `workflowKind: .linux`; the monitored envelope uses the Linux stage keys, mount guard, descriptor-based dd and SHA-256 verification,
- `isRawImageSelection` exists only in app analysis/install context and selects neutral UI wording,
- progress overrides presentation only for `linux_raw_copy` and `linux_verify_write`, without changing the emitted stage keys,
- the finish screen uses neutral success/failure wording and omits Linux post-write guidance,
- the source is never mounted by this path and is not registered in `InstallerSourceImageUnmountRegistry`; recognized Linux `.iso` analysis retains its existing source cleanup.

Windows workflow stages:
- `windows_prepare_source` — source ISO validation, hidden mount, FAT32-limit scan, WIM split decision, and version-based solid-format classification with an estimated temp-volume space check when conversion is selected (indeterminate stage),
- `windows_prepare_target` — target USB unmount with retry/force prompt path and FAT32/MBR formatting (indeterminate stage),
- `windows_create_media` — ISO file copy to USB (`rsync`) with determinate progress + write speed,
- `windows_split_wim` — conditional oversized `install.wim` split via `wimlib-imagex` with determinate progress and target-disk speed; a source classified as solid-format is first exported to a temporary non-solid LZX WIM, then split, with best-effort removal of the export directory,
- `windows_create_autounattend` — conditional `Autounattend.xml` generation and XML validation (indeterminate stage; appears only when macUSB generates its own file),
- `windows_verify_media` — boot-mode-aware boot file and structure validation (`boot.wim`, BIOS or UEFI markers, `install.wim`/`install.swm`) (indeterminate stage),
- `windows_install_macusboot` — BIOS-only, non-cancellable macUSBoot artifact/layout/write/readback transaction after media verification and before cleanup (indeterminate stage),
- `windows_cleanup_temp` — deterministic cleanup of temp files and helper-managed hidden image mount,
- `finalize` — terminal state transition.

The exact split condition, solid-format detector, export commands, space estimates, progress interpretation, compatibility scope, and verification limits are defined in [Windows WIM Splitting](../windows/WINDOWS_WIM_SPLITTING.md). Solid mode is distinct from the LZMS compression algorithm; conversion support does not extend the tested source contract to UUP-generated or repacked images.

Linux auto-mount guard invariant:
- for Linux workflow, helper blocks system auto-mount for target whole-disk (`diskX` and `diskXsY`) from start of `linux_unmount_target` until `linux_verify_write` ends,
- guard is always released right after `linux_verify_write` terminal outcome (`success`, `failure`, `cancel`),
- if workflow fails before `linux_verify_write`, guard is released in terminal failure cleanup path.

Linux summary screen (`UniversalInstallationView`) should show an informational card before the process-stages section:
- card is visible only for Linux workflow,
- card uses accent tone (`.active`) with SF Symbol `info.circle.fill`,
- copy explains that macOS may show an unreadable-disk dialog and user should choose `Ignore`,
- manual raw images use neutral image wording, the selected filename, and `opticaldisc.fill`; automatically recognized Linux retains Linux presentation.

For a macOS installer classified as prerelease during analysis:

- summary and creation-progress system cards show a separate `BETA` badge next to the normalized system name,
- badge tint follows the tone of the status card in which it appears,
- prerelease state is presentation metadata only and does not change helper requests or workflow stage sequencing.

Windows summary screen (`UniversalInstallationView`) shows boot-mode information before the process-stages section:
- all variants use an accent card (`.active`) with SF Symbol `info.circle.fill`,
- `Vista`, `7`, and `Server 2008 R2` show a BIOS-only informational card,
- `8` through `10` and `Server 2012` through `Server 2022` show a segmented BIOS/UEFI control driven by analyzed eligible modes,
- dual-mode selection defaults to UEFI; a single eligible mode remains selected in a disabled control,
- `11` and `Server 2025` retain the UEFI-only informational card,
- the selected mode is session-only, logged, and included in the helper request as required `windowsBootMode` for Windows workflows,
- BIOS summary states that macUSBoot will be installed and includes the conditional stage in progress UI; UEFI does not show or execute that stage.

Windows source trust boundary:

- the tested creation contract covers original Microsoft Windows ISO images,
- modified or repacked images are outside the tested compatibility scope,
- structural analysis and boot-marker verification do not certify image provenance; selecting an appropriate, independently verified ISO remains the user's responsibility.

Windows automatic configuration card:
- card is visible only for recognized desktop Windows 10 64-bit and Windows 11 images; Windows 10 32-bit, Windows 10 ARM, and Windows Server do not show this card,
- when the card appears together with the configurable BIOS/UEFI selector, the generic process-duration card is omitted to keep the fixed-height summary within the visible area,
- state is session-only and keyed to the selected ISO path plus file identity when available,
- Windows 10 64-bit and Windows 11 offer automatic BitLocker device-encryption prevention, privacy data-collection opt-out, Wi-Fi/network setup skip, Microsoft-account requirement bypass, local-account options, and language/region transfer from the current Mac,
- only Windows 11 offers the combined TPM 2.0/Secure Boot/RAM hardware-bypass option,
- language/region transfer reads the current macOS preferred language and locale, verifies the language against `sources/lang.ini` immediately after a supported automatic-configuration image is detected, uses the language tag as Windows `InputLocale` so Windows picks its default keyboard for that language, and is shown disabled when the ISO language cannot be verified,
- local-account creation accepts a Windows display name in the UI; the final display name must be non-empty, max 256 characters, not `NONE`, and contain only letters, digits, and spaces; when the field contains an invalid character, the options sheet shows an orange validation message, and the `Done` action and workflow start stay blocked; app side derives a separate local account `Name` from it using only ASCII letters and digits, max 20 characters, with a deterministic ASCII fallback when the display name contains no usable characters,
- Wi-Fi/network setup skip automatically enables Microsoft-account requirement bypass and locks that option while selected,
- automatic local-account creation is available only after Microsoft-account requirement bypass is selected,
- if the mounted source already contains a root-level `Autounattend.xml` or `sources/$OEM$/$$/Panther/unattend.xml` with any casing and automatic configuration is enabled, app-side pre-start flow must show a warning alert before destructive confirmation,
- choosing the source file sends no autounattend payload and hides `windows_create_autounattend`,
- choosing the macUSB file sends the autounattend payload and helper writes the answer file after media copy and optional WIM split, before media verification.

Windows summary pre-start prerequisites:
- BIOS selection queries helper capability `windows.macusboot.v1` before destructive confirmation; the helper exposes it only when the bundled macUSBoot artifact resolves and validates successfully. App version/build fingerprint changes re-register updated helper builds. A missing artifact or stale/incompatible helper is reloaded once and queried again, then start remains blocked with the existing helper-repair guidance if capability validation still fails.
- an `install.wim` split does not require any user-installed tool; the summary shows no wimlib prerequisite and does not block start for it.

## Helper and Privilege Invariants

The complete pre-start summary, start confirmation, prerequisites, Windows configuration sheets, BIOS capability preflight error, and Rosetta UI use `Summary.xcstrings`. Execution/progress, cancellation, unmount recovery, helper titles/statuses, and raw-image progress overrides use `Creator.xcstrings`. Workflow-specific identifiers include `macos`, `windows`, `linux`, or `raw_image` under the owning stage prefix; shared controls and stages use universal identifiers. Catalog ownership and helper compatibility handling are defined in `docs/reference/platform/LOCALIZATION_CONTRACT.md`.

- Privileged operations must run through helper (`SMAppService + XPC`).
- No terminal fallback privileged execution path.
- Stage progression shown in UI must remain deterministic.
- Pending and completed progress cards remain at `0.98` scale, while the active card uses `1.0`. Each helper-reported stage change animates the completed and newly active cards together with the shared stage-transition motion. The animation is presentation-only and does not delay or reorder helper events.
- Every Windows helper request must contain `windowsBootMode`; a missing mode is rejected before stage execution.
- Standard `createinstallmedia` workflows require the `createinstallmedia-verification-v3` helper capability in the existing start preflight; a helper without it takes the existing incompatible-helper reload path. Other workflows do not require it.
- Linux raw-copy must target whole-disk device, never a partition node.
- Windows file copy uses the ISO payload without UEFI fallback file synthesis. An oversized `install.wim` is excluded from copy and replaced by SWM parts through the documented WIM preparation path; explicitly enabled automatic configuration can also generate or replace the selected answer-file location.
- Windows ISO copy must use only the system-provided `/usr/bin/rsync`; the privileged helper must not execute user-managed Homebrew or MacPorts `rsync` binaries.
- Windows `install.wim` export and split must use only the `wimlib-imagex` bundled in `Contents/Library/Helpers`. The helper runs it only from a private copy that passed code-signature verification; it never searches `PATH`, Homebrew, or MacPorts. Details are in [Windows WIM Splitting](../windows/WINDOWS_WIM_SPLITTING.md#bundled-wimlib-imagex).
- Windows ISO copy uses explicit recursive/link/time preservation (`-rlt`) instead of archive mode so POSIX ownership, group, permissions, device, and special-file metadata are not requested for the FAT32 target.
- Windows BIOS source and target verification require case-insensitive `BOOTMGR`, `boot/BCD`, and `sources/boot.wim`. UEFI verification retains the EFI-directory plus accepted EFI-loader-marker contract and also requires `sources/boot.wim` on target media.
- `windows_install_macusboot` is appended only for BIOS after `windows_verify_media` and before `windows_cleanup_temp`; the UEFI stage graph and media contents remain unchanged.
- macUSBoot accepts only the pinned, exact three-file bundled resource set and the supported 512-byte logical-sector MBR layout. It writes StageTwo first, synchronizes and fully reads it back, then writes the MBR boot-code bytes while preserving the target partition table/signature bytes, synchronizes and reads back again, and finally verifies the protected range.
- macUSBoot has no retry, rollback, or checkpoint. Manual cancellation is disabled and manual requests are rejected while this stage is active. The app rechecks this gate before dispatch and remains in the active workflow when the helper rejects a racing cancellation request; it must not present a cancelled result. The Disk Arbitration guard and raw descriptor are released on every terminal path, followed by one whole-disk mount attempt only with valid continuity.
- Windows automatic configuration may add or replace only the Windows answer-file location selected by the generated passes, when explicitly enabled by the user. If the generated XML contains `windowsPE`, helper writes root-level `Autounattend.xml`; otherwise it writes `sources/$OEM$/$$/Panther/unattend.xml` so Windows Setup copies it to `%WINDIR%/Panther/unattend.xml` for later passes. The `windowsPE` pass is generated for options that require Windows PE setup data, such as the Windows 11 hardware-requirements bypass. Windows 10 64-bit automatic configuration does not generate the TPM 2.0/Secure Boot/RAM bypass. When automatic BitLocker device-encryption prevention is enabled, macUSB writes a `specialize` pass command that sets `HKLM\SYSTEM\CurrentControlSet\Control\BitLocker\PreventDeviceEncryption` to `1`.
- Windows automatic configuration may set `Microsoft-Windows-International-Core` language, input, system locale, and user locale values in `oobeSystem` when Mac language/region transfer is enabled.
- Windows automatic configuration may set `OOBE/ProtectYourPC` to `3` when privacy data-collection opt-out is enabled.
- Windows automatic configuration may set `OOBE/HideWirelessSetupInOOBE` to `true` when Wi-Fi/network setup skip is enabled.
- Windows automatic local-account creation writes both `Name` and `DisplayName` for `Microsoft-Windows-Shell-Setup/UserAccounts/LocalAccounts/LocalAccount`; `DisplayName` preserves the user-entered display name, while `Name` is generated without spaces or special characters and limited to 20 ASCII letters/digits.
- Windows target format must be `MS-DOS (FAT32)` + `MBR`.
- After formatting, the helper resolves the Windows target from the exact selected whole-disk identifier through `AllDisksAndPartitions`, validates the FAT32 child partition, its exact `ParentWholeDisk`, mount point, and volume UUID, and uses that verified mount point for copy, WIM split, answer-file generation, and media verification. The user-facing volume label must never be used to address the target path.
- Windows target volume labels are selected from the detected family:
  - desktop: `WINXP-MU`, `WINVS-MU`, `WIN7-MU`, `WIN8-MU`, `WIN81-MU`, `WIN10-MU`, or `WIN11-MU`,
  - server: `SRV03-MU`, `SRV08-MU`, `SRV12-MU`, `SRV16-MU`, `SRV19-MU`, `SRV22-MU`, or `SRV25-MU`,
  - Server 2012 and Server 2012 R2 share `SRV12-MU`,
  - XP and Server 2003 labels are reserved for future workflow support; both families remain unsupported by the current support gate.

## Power Management Invariant

- Idle sleep is blocked for the full USB creation runtime.
- Sleep blocker is activated at creation process start.
- Sleep blocker is released on every terminal path: success, failure, and cancellation.
- Activation and release diagnostics use the selected `USB_WORKFLOW` label and an English reason.
- The USB-creation token follows the same terminal coverage but is independent from the sleep blocker.

## Logging and Diagnostics

Creation workflow logs should include:
- branch selection reason,
- stage transitions,
- helper progress mapping,
- cancellation/failure shaping,
- critical command outcomes used for diagnosis.

Protected-operation start and finish diagnostics for a selected creation workflow, its helper activity, cleanup, and finish-screen eject use the same `[USB_WORKFLOW]` label. Their kind, context, identifier, and duration remain in the message.

A failed terminal helper result is logged by the app as `Helper workflow failed: <errorMessage>` under the selected USB label without an extra `[HELPER]` tag; the embedded result description may retain its original language. If a helper progress event or workflow result cannot be decoded, the app logs the decode error under the base `[USB]` label without a workflow suffix or `[HELPER]` tag.

From summary entry through helper completion, macOS creation diagnostics use English `AppLogging` lines labeled `[USB_MACOS]`, `[USB_SIERRA]`, `[USB_CATALINA]`, `[USB_LEGACYRESTORE]`, `[USB_MAVERICKS]`, or `[USB_PPC]` according to the selected branch. Forwarded helper progress events and tool output append `[HELPER]` after that label. Logging labels do not alter helper workflow kinds, stage keys, or localized presentation keys.

Standard macOS workflows additionally log `createinstallmedia verification [source|copy|pre_launch]` helper lines (file name, SHA-256 values, signature rule or `not recognized`, reference and consent handling, skip reasons, stop outcome) with `[HELPER]`, and app lines for the stop outcome, reasons, `afterFormatting`, and alert closing.

Copy-based standard workflows also log `Private work directory` helper lines: the prepared folder as `[lokalizacja_tymczasowa]/<name>`, removed leftover entries, the removal during `cleanup_temp`, and a failed removal.

Windows summary logs additionally include boot-mode initialization, user selection changes, helper capability preflight/reload outcomes, and the boot mode sent in the request.
Windows creation diagnostics use English `[USB_WINDOWS]` lines from summary entry through the finish screen. They include the resolved BIOS/UEFI mode, WIM-split decision, generated answer-file option flags without account names, conflict resolution for a source answer file, force-unmount decision, stage transitions, and the terminal result. Forwarded helper progress diagnostics and raw tool output use `[USB_WINDOWS] [HELPER]`. The diagnostic labels and option summaries do not change the selected mode, answer-file payload, stage graph, or localized UI.

Windows macUSBoot helper logs additionally include:
- semantic phase transitions and artifact identity/hash validation,
- full logical `diskutil` commands with safe arguments, exit status, and bounded output,
- raw-device open/close, logical sector geometry, layout checks, write/sync/readback phases, and final protected-range verification,
- Disk Arbitration guard lifecycle and the single final mount result,
- no binary payload contents.

Linux workflow logs should additionally include:
- source image path and size,
- resolved target whole-disk identifier,
- raw-copy progress and speed metrics,
- verification summary (source hash preview vs target hash preview, compared byte count, pass/fail),
- terminal result (`success/fail/cancel`) and failed stage when present.

Recognized Linux creation uses English `[USB_LINUX]` diagnostics; the manually selected raw-image path uses `[USB_RAW]` for the same helper `dd` and SHA-256 stages. Forwarded helper lines, including raw command output, mount-guard activity, verification hashes, and the best-effort post-workflow mount attempt, append `[HELPER]`. The app ignores mount-guard and post-mount diagnostic-only progress events when mapping visible stages, so those logs do not change progress presentation or the terminal result.

## Attempt ownership

The application creates macUSB_temp/<attempt UUID> for USB work. The helper validates the directory name, owner and physical location using Darwin realpath so /var and /private/var resolve consistently. A rejected work directory is logged separately from target identity failures and does not invalidate the media monitor. A confirmed busy result allows a new execution ID for the same attempt. An uncertain reply allows status queries only. A lost session cannot be revived by a delayed Start, Rosetta or unmount response.

Standard macOS workflows that copy the installer (mounted image source, Sierra, Catalina, `needsCodesign`) do not use that directory for the copy. The helper places it in its private work directory, `macUSB_work/<attempt UUID>` inside the helper's own temporary directory (for the root daemon a `root:wheel` 0700 folder under `/private/var/folders`), through `HelperPrivateWorkDirectory`:

- Before the copy, the temporary directory must be a real directory owned by the helper's user and not writable by others; `macUSB_work` and the attempt folder must be real directories owned by that user with mode 0700. Symbolic links are rejected. Any violation fails `prepare_source` before anything is copied.
- Entries left in `macUSB_work` by earlier attempts (for example after a helper crash) are removed when the next copy-based attempt starts. The helper runs one workflow at a time, so no active attempt is affected.
- The copy check, `plutil`/`xattr`/ad hoc `codesign`, the pre-launch check, and the `createinstallmedia` launch all use the copy in that folder. Catalina post-install stages still read the original source.
- The existing `cleanup_temp` stage removes the attempt folder on success, failure, verification stop, and cancellation, before the app-owned directory. A failed removal is logged and reported as an unsuccessful cleanup. The app's own cleanup paths still remove only `macUSB_temp`.
- Workflows without a copy (a local `.app`) do not create the folder.
- Downloader assembly uses the same mechanism with its own folder name, `macUSB_downloader_work`, so its leftovers never affect `macUSB_work`; see [Helper-side package verification](../downloader/DOWNLOADER.md#helper-side-package-verification).

## Update Trigger

Update when stage sequencing, branching, or helper interaction semantics change.

## Target checks during execution

HelperWorkflowTargetGuard checks the original physical IOMedia before command launch. macOS and PPC use the mounted HFS+ child of that physical disk, and Option requires the original volume before restore or createinstallmedia. Catalina follow-up operations bind the resulting child. Windows checks the mounted partition for copying, splitting and XML output. Linux and manual images use dd with a validated raw descriptor as stdout and stderr for progress. Verification validates its own read descriptor.

Mandatory loss cancels the active child, signals its private process group when available and suppresses target remounts. The executor waits for child exit and tracked group termination. Already submitted system calls and independently opened paths in diskutil, asr, createinstallmedia, rsync and wimlib cannot be made atomic by an IOKit notification. Detached descendants outside the owned group and hardware-specific registry behavior need separate verification.
