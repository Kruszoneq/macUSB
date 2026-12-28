# macUSB Helper Reference

This document is a dedicated runtime and maintenance reference for the privileged helper in macUSB.

It is intentionally split from other docs:
- Process, commit, and release workflow rules are defined in `docs/AGENTS.md`.
- Global runtime documentation map is in `docs/reference/README.md`.
- This file focuses only on helper architecture, behavior, and safe change practices.

## Table of Contents
1. [Purpose and Scope](#1-purpose-and-scope)
2. [Quick Rules for Agents](#2-quick-rules-for-agents)
3. [Top Rule: Functional Isolation (MUST)](#3-top-rule-functional-isolation-must)
4. [Helper Architecture Overview](#4-helper-architecture-overview)
5. [IPC Contract and Types](#5-ipc-contract-and-types)
6. [Runtime Flows](#6-runtime-flows)
7. [File Structure and Responsibilities](#7-file-structure-and-responsibilities)
8. [Error Handling and Recovery](#8-error-handling-and-recovery)
9. [Logging and Diagnostics](#9-logging-and-diagnostics)
10. [DEBUG vs Release Behavior](#10-debug-vs-release-behavior)
11. [Change Checklists (Mandatory)](#11-change-checklists-mandatory)
12. [Verification Playbook (Smoke)](#12-verification-playbook-smoke)
13. [When to Update This Document](#13-when-to-update-this-document)
14. [Frequent AI Pitfalls](#14-frequent-ai-pitfalls)

---

## 1. Purpose and Scope

This reference is for safe, predictable helper work in macUSB.

It documents:
- helper architecture and boundaries,
- stable IPC contracts and payloads,
- runtime flows and invariants,
- safe verification after changes.

Out of scope:
- commit policy details,
- release/changelog policy details,
- non-helper product behavior outside helper touchpoints.

---

## 2. Quick Rules for Agents

- Read `docs/AGENTS.md` before any helper modification.
- Read helper-adjacent runtime files from `docs/reference/README.md` before changing behavior.
- Keep helper behavior and IPC semantics stable unless explicitly requested by the user.
- Treat helper and helper-related file operations as high-risk areas.
- Verify cross-feature safety after every helper change.

---

## 3. Top Rule: Functional Isolation (MUST)

**Every helper change must be functionally isolated.**

After each change, it is mandatory to verify that unrelated feature logic was not touched or regressed.

Examples:
- Downloader work must not change USB creation behavior.
- USB workflow work must not change downloader behavior.
- Repair UI changes must not alter repair logic.

---

## 4. Helper Architecture Overview

The helper system has two runtime layers:

- App-side integration in `macUSB/Shared/Services/Helper/*`.
- Privileged daemon runtime in `macUSBHelper/*`.

High-level model:
- App-side validates readiness, manages registration/repair, and communicates via XPC.
- Daemon executes privileged workflows and sends progress/result events back to app-side.
- The daemon is launch-on-demand and stays alive while the app holds its XPC connection.
- Normal termination explicitly closes that connection; crash and Force Quit are observed as connection loss by the daemon.
- With no client connection, cancellable work is cancelled and the daemon exits after all active privileged operations reach a terminal state.

Core invariant:
- No terminal fallback privileged path.
- Privileged operations must run through `SMAppService` plus launchd helper and XPC.
- The XPC channel is mutually code-signing-gated:
  - the daemon listener accepts only the signed macUSB app for the active build configuration,
  - the app-side connection trusts only the signed macUSB helper for the active build configuration.
  - Code-signing requirement failures must stop privileged work before helper service methods run.

---

## 5. IPC Contract and Types

Primary protocols:
- `MacUSBPrivilegedHelperToolXPCProtocol`
- `MacUSBPrivilegedHelperClientXPCProtocol`

Primary request types:
- `HelperWorkflowRequestPayload` for USB workflows.
- `HelperCreateInstallMediaVerificationPayload` as the optional `createInstallMediaVerification` field of standard workflow requests: analysis rule raw value, analysis SHA-256, consent to an unrecognized signature, and the SHA-256 the consent is bound to.
- `HelperWindowsBootMode` (`bios` / `uefi`) as the required `windowsBootMode` value for every Windows workflow request.
- `WindowsAutounattendConfigurationPayload` as an optional Windows workflow sub-payload for Windows answer-file generation, including separate local-account `Name` and `DisplayName` values when automatic local-account creation is enabled.
- `DownloaderAssemblyRequestPayload` for downloader `.pkg` to `.app` assembly.
- `DownloaderCleanupRequestPayload` for downloader session-temp cleanup.
- `installRosetta(_:)` accepts no executable path or arguments and returns an encoded `RosettaInstallationResultPayload`.

Primary progress/result types:
- `HelperProgressEventPayload`
- `HelperWorkflowResultPayload`, with optional `createInstallMediaVerification` (`HelperCreateInstallMediaVerificationResultPayload`: `outcome`, `stage`, `reasons`, `afterFormatting`) when verification stopped a standard workflow.
- `DownloaderAssemblyProgressPayload`
- `DownloaderAssemblyResultPayload`, with optional `errorKey` (`HelperDownloaderErrorLocalizationKey`) when the helper refused a downloaded file or request.
- `DownloaderCleanupResultPayload`
- `RosettaInstallationResultPayload` (`success`, termination status, and a bounded diagnostic tail).

Serialization:
- `HelperXPCCodec` (`JSONEncoder`/`JSONDecoder`, ISO-8601 dates).

Contract invariants:
- Stage keys and status keys are treated as stable technical identifiers.
- App-side localization rendering must stay compatible with helper payload content.
- Helper workflow `stageTitleKey` and `statusKey` values must be localization catalog keys only (no user-facing literal strings in payload fields).
- USB workflow presentation identifiers are `creator.*` keys shared through `HelperWorkflowLocalizationKeys.swift` and rendered from `Creator.xcstrings` by the app. The app decoder normalizes older `helper.workflow.*` identifiers, including macUSBoot phase statuses, into their current catalog keys. Stage identifiers retain their existing shape.
- IPC shape changes are major helper changes and require explicit confirmation before implementation.
- `queryCapabilities` returns `HelperCapabilitiesPayload`; a macUSBoot-compatible helper advertises `windows.macusboot.v1` only after the signed bundle resource set passes full artifact validation against names, sizes, and SHA-256 values compiled into the helper executable. The manifest and checksum file are consistency metadata and cannot authorize a different artifact. Capability versions describe functional contract compatibility; app version/build fingerprint changes remain responsible for helper re-registration.
- Every helper advertises `createinstallmedia-verification-v3`; the value changes whenever the verified scope grows (bundled frameworks and copy links, then `Resources` code), so an older helper takes the reload path instead of running a standard workflow without those checks. The app requires it in the USB start preflight only for `workflowKind: .standard`; a missing value uses the existing `failPreflight` / helper reload path. The new request and result fields are optional additions.

---

## 6. Runtime Flows

### Single Active Task Invariant
- Helper executes only one privileged task at a time across USB workflow, downloader assembly, downloader cleanup, and Rosetta installation requests.
- If another task is already active, the new request is rejected with conflict semantics and must be retried by app-side flow when appropriate.
- App-side active-operation tracking covers accepted USB workflow IDs, accepted downloader assembly IDs, downloader cleanup requests, and Rosetta installation requests.
- Health checks, capability queries, normal ensure-ready checks, and status reads do not create standalone helper-activity tokens.
- USB activity ends only on explicit rejection or a matching terminal result, including one recovered by status query; cancellation acknowledgement alone does not end USB helper activity.

### Ensure-Ready Flow
- Entry point: `HelperServiceManager` ensure-ready path.
- Checks app location and helper service status.
- Handles status states (`enabled`, `requiresApproval`, `notRegistered`, `notFound`).
- Performs health validation via XPC after configuring app-side helper code-signing requirements.
- The successful startup health validation creates the persistent app-lifetime XPC connection and starts the on-demand helper.
- Uses controlled recovery when enabled service is unhealthy.

### Process Lifecycle Flow
- LaunchDaemon plists advertise the XPC Mach service without `RunAtLoad`; registration and user approval persist independently of the helper process.
- `HelperProcessLifecycle` tracks accepted XPC connections and active privileged operations.
- The helper schedules a short idle exit when both counts reach zero. A new connection or operation cancels the pending exit.
- App termination explicitly invalidates its XPC connection after termination cleanup.
- XPC invalidation or interruption also covers app crash and Force Quit. USB owner loss mandates a stop, including during macUSBoot. Downloader cancellation and Rosetta keep their respective lifecycle policies.
- The helper process exiting does not unregister the service. A later Mach-service connection launches it again on demand.

### Passive Readiness Probe
- Downloader uses an app-side passive readiness probe that reads `SMAppService` status and performs a bounded XPC health check only when the service is enabled.
- The probe distinguishes user approval required from other helper unavailability.
- It never registers, repairs, reloads, or otherwise recovers the helper; normal ensure-ready and repair flows remain unchanged.

### Startup Auto-Repair Flow (version/build change)
- Entry point: `bootstrapIfNeededAtStartup`.
- After successful non-interactive ensure-ready, app compares current app fingerprint (`CFBundleShortVersionString` + `CFBundleVersion`) with last successful helper-repair fingerprint stored in `UserDefaults`.
- If fingerprint changed, or no previous fingerprint exists (upgrade from older app versions), app runs automatic full helper repair in background.
- Successful automatic repair updates stored fingerprint, remains visible in logs, and shows a short in-app toast at the bottom of the main window.
- Startup completion returns app-side `HelperStartupResult` with readiness and whether automatic repair/update was required, including automatic registration recovery during bootstrap and version/build repair decisions captured before repair changes the stored fingerprint. Welcome uses this result to block automatic navigation for that launch even after a successful repair; helper repair execution and XPC contracts are unchanged.
- Failed automatic repair presents one warning `NSAlert` with guidance to run `Tools → Repair Helper Tool` manually.
- Automatic update decision, start, completion, and failure lines use English messages with the `[HH:MM:SS] [HELPER]` prefix. The start line records whether the previous fingerprint was missing or changed.
- Automatic and manual full repair own a repair token from the start of unregister through the final registration health check.

### Hard-Repair Flow
- Triggered from Tools menu repair action.
- Full reset sequence: unregister, stabilization delay, teardown validation, register, health-check.
- `register`/`unregister` remain `SMAppService` lifecycle operations; trust verification is confirmed by the XPC health-check after registration.
- Includes bounded retry/backoff for transient registration/health race conditions.
- Produces detailed progress logs for diagnostics.
- UI surface uses `NSAlert`:
  - in-progress informational alert (non-dismissable action button while repair is running),
  - automatic transition to final status alert after completion,
  - failure path offers an additional details alert with technical repair logs in a fixed-size, vertically scrollable, selectable text view; long lines wrap instead of enlarging the alert,
  - progress, summary, and details sheets use the same owning app window, resolving any active sheet to its parent before presentation; details are presented on the next main-queue turn after the summary response so they cannot attach to the dismissing summary window.

### USB Workflow Flow
- The signed client verifies usb.target.identity.v1 on the submitting connection. startMonitoredWorkflow requires HelperTargetRequest wrapping the operation, immutable media identity and execution UUID. Events and results carry attempt UUID and execution UUID joined by a colon as workflowID. Force Unmount creates a new execution only after a terminal busy result.
- HelperTargetRegistry serializes admission across connections. A per-configuration atomic record under /private/var/db retains the latest starting or finished state without tool output. An unreadable or unfinished record at restart blocks new work. Missing state never confirms completion. Status queries do not initiate writes.
- Before any other admission check, `startMonitoredWorkflow` requires the request's `requesterUID` to equal the XPC connection's effective user, which the system reports for the connection. A missing connection user or a mismatch is rejected with `macUSB.target` code `403` before the work directory, target or registry are touched; the app shows its existing incompatible-request error. The verified value is the one later used for `launchctl asuser` and the work-directory owner check.
- After the work-directory check and before the target monitor starts, `HelperTargetEligibility` confirms that the requested whole disk is external physical USB or removable SD media and does not hold the running system. A rejection uses `macUSB.target` code `406`. `HelperTargetSourceSeparation` then rejects, with code `423`, a request whose source paths are stored on the target disk. The rules are defined in `../usb/USB_VALIDATION_AND_CAPACITY.md#helper-target-eligibility`.
- Owner interruption or invalidation triggers mandatory interruption even in BIOS. A missing start reply or transport failure discards the connection and retains activity tokens. The app polls matching status every second and warns once after 15 seconds without confirmation. The independent physical observer stays active.
- Daemon executes staged workflow (`prepare`, format/restore/createinstallmedia/copy/finalize patterns by workflow kind, plus Linux raw-copy branch).
- macOS legacy restore and Mavericks can reuse the existing `needsPreformat=false` execution branch for an analysis-selected GPT/HFS+ Option volume. The app sends its mount point as `targetVolumePath`; helper skips whole-disk `partitionDisk` and passes that path to `asr restore --target ... --erase`. Source staging, image scanning, restore arguments, IPC fields, stage keys, cancellation and cleanup remain the existing pipeline. Whole-disk targets still request preformat, and PPC retains its dedicated format/restore stages. Target eligibility and admission are defined in `../usb/USB_VALIDATION_AND_CAPACITY.md`.
- Progress events are emitted with stage/status keys and percent updates.
- Standard workflows that copy the installer copy it into the helper's private work directory (`HelperPrivateWorkDirectory.swift`) and remove that folder in `cleanup_temp`; see `../usb/USB_CREATION_WORKFLOWS.md#attempt-ownership`.
- Standard workflows verify `createinstallmedia` at `source`, `copy`, and `pre_launch` through `HelperWorkflowCreateInstallMediaVerification.swift`; points, decisions, and the stop result are defined in `../usb/USB_CREATION_WORKFLOWS.md#createinstallmedia-verification-during-creation`.
- Cancellation and failure return deterministic result payloads.
- Linux raw-copy branch uses helper-side Disk Arbitration mount guard for target USB (`diskX` and `diskXsY`) from `linux_unmount_target` start until `linux_verify_write` terminal outcome, then always releases guard immediately after verify.
- Manual `.iso`/`.img` raw-image writing reuses `workflowKind: .linux`, the same stage graph, `dd`, mount guard, and SHA-256 verification. The app-only presentation flag is not part of IPC, and no helper contract or stage key changes for this entry path.
- The manual raw-image source is a regular input file and is not mounted or registered for app-side source-unmount cleanup.
- Windows 10 64-bit and Windows 11 workflows may include optional `windowsAutounattendConfiguration`; when present, daemon inserts `windows_create_autounattend` after `windows_split_wim` if the split stage exists, otherwise after `windows_create_media`, and always before `windows_verify_media`.
- `windows_create_autounattend` writes the answer file through Foundation XML APIs, validates XML before and after writing, and media verification validates the saved file again. If the generated XML contains `windowsPE`, helper writes root-level `Autounattend.xml`; otherwise it writes `sources/$OEM$/$$/Panther/unattend.xml` for later setup passes. The `windowsPE` pass is generated for options that require Windows PE setup data, such as the Windows 11 hardware-requirements bypass; Windows 10 64-bit automatic configuration does not generate that bypass.
- Automatic local-account creation writes the generated local account `Name` separately from the user-facing `DisplayName`. The helper validates `Name` as non-empty ASCII letters/digits, max 20 characters, and not `NONE`; `DisplayName` is non-empty, max 256 characters, not `NONE`, and contains only letters, digits, and spaces.
- Mac language/region transfer receives app-side validated Windows locale tags, writes `Microsoft-Windows-International-Core` in `oobeSystem`, and uses the language tag as `InputLocale` so Windows selects its default keyboard for that language.
- Every Windows request must include `windowsBootMode`; the service rejects requests without it before creating an executor.
- After Windows target formatting, helper resolves the FAT32 partition from the exact requested whole disk, mounts that partition by device identifier when needed, and validates its partition identifier, exact parent whole disk, mount point, and volume UUID before every target-writing or target-verification stage. Volume labels remain presentation metadata and are not target paths.
- Windows media copy runs only the system-provided `/usr/bin/rsync` with explicit recursive/link/time preservation. The privileged helper does not execute user-managed Homebrew or MacPorts `rsync` binaries and does not request POSIX ownership metadata for the FAT32 target. A failed copy returns a `HelperWindowsCopyErrorLocalizationKey` value in the existing `errorMessage` field; its detection and presentation are defined in [Windows Copy Failure](../usb/FINISH_AND_CLEANUP.md#windows-copy-failure).
- Windows WIM export and split run only the `wimlib-imagex` bundled next to the helper in `Contents/Library/Helpers`. In `windows_prepare_source`, before target formatting, the helper clones or copies it into its private `root:wheel` 0700 work directory and verifies that copy against `anchor apple generic`, the team identifier, and the code identifier `com.kruszoneq.macusb.thirdparty.wimlib-imagex`. Only the verified copy runs; the helper never searches `PATH`, Homebrew, or MacPorts. The solid-WIM export folder is created in the same private work directory without any ownership change. The copy and the export folder are removed with the private work directory in `windows_cleanup_temp`.
- Windows WIM split decisions, solid-format classification, conversion commands, temporary-space estimates, progress, and validation limits are defined in [Windows WIM Splitting](../windows/WINDOWS_WIM_SPLITTING.md). The two conversion preflight/export-directory errors and the bundled-tool error use shared `HelperWindowsWimErrorLocalizationKey` values in the existing `errorMessage` field; their presentation and best-effort cleanup are defined in [Windows WIM Failure and Cleanup](../usb/FINISH_AND_CLEANUP.md#windows-wim-failure-and-cleanup).
- BIOS mode appends `windows_install_macusboot` after `windows_verify_media` and before cleanup. UEFI retains the existing stage graph.
- The BIOS stage validates the pinned bundled artifact and the target MBR gap, installs StageTwo at LBA 1...5 before MBR boot code, synchronizes and reads back each write, then verifies the full protected range. It blocks Disk Arbitration auto-mounts, rejects manual cancellation while active, and with valid continuity performs one final `mountDisk` attempt after releasing raw-device ownership.
- Full macUSBoot invariants and failure categories are defined in `docs/reference/features/windows/MACUSBOOT_INSTALLATION.md`.

### Downloader Assembly Flow
- App sends `DownloaderAssemblyRequestPayload`.
- Daemon requires `requesterUID` to match the XPC connection's effective user and the package and output paths to lie in that user's download session (`DownloaderSessionPathPolicy.swift`).
- For `InstallAssistant.pkg` and Yosemite–Sierra `.dmg` inputs, daemon clones the file (or copies it where cloning is unsupported) into its private work directory `macUSB_downloader_work/<attempt UUID>`, checks the Apple installer signature (`signed Apple Software`) on the copy or on the package inside the mounted copy, and installs only from it. Mount points and the working image of the `.dmg` path also live there; the folder is removed after every result.
- Daemon runs installer-based assembly and file operations.
- Daemon normalizes ownership of the final installer `.app` to requester UID.
- Progress and final result are reported over dedicated downloader assembly IPC methods. A refusal sets `errorKey` to `downloader.assembly.error.security_check_failed`.
- The daemon starts assembly as soon as it replies with the workflow ID, so progress events and even the final result can reach the app before the app has handled that reply. The app keeps such early events and results per workflow ID (`PrivilegedOperationClientDownloaderEarlyDelivery.swift`, at most 256 events per workflow and 8 workflows) and delivers them in arrival order right after registering the workflow; connection resets discard them.
- Rules, copy modes, and log lines are defined in [Helper-side package verification](../downloader/DOWNLOADER.md#helper-side-package-verification).

### Downloader Final Cleanup Flow
- App sends `DownloaderCleanupRequestPayload` in the final cleanup stage.
- Daemon removes the session temp directory only when it is a real directory of the connection user inside `/private/var/folders/…/macUSB_temp/downloads/<session UUID>`, and returns `DownloaderCleanupResultPayload`. Removal opens every path component with `O_NOFOLLOW` and deletes through descriptors (`DownloaderSessionRemoval.swift`), so a folder swapped for a link after the check, or a mount point inside the session, stops it. A refused or stopped cleanup returns `success=false`; a missing folder is reported as cleaned.
- Cleanup is executed as the last downloader stage before summary (not inside assembly stage).

### Rosetta Installation Flow

- App obtains explicit Apple software license acceptance before sending the request.
- Daemon requires effective UID 0, verifies Apple Silicon independently, and rejects a concurrent privileged task.
- Daemon runs only `/usr/sbin/softwareupdate --install-rosetta --agree-to-license`; the request cannot inject a path or arguments.
- stdout and stderr are continuously drained through a merged pipe; only a bounded diagnostic tail and termination status return to the app.
- Raw helper diagnostics are logged and never rendered directly in user-facing UI.
- Rosetta installation is non-cancellable and does not alter USB workflow payloads, downloader behavior, or their cancellation semantics.

---

## 7. File Structure and Responsibilities

App-side helper integration:

- `macUSB/Shared/Services/Helper/HelperIPC.swift`
  - app-side IPC contracts and compatibility decode logic.
- `macUSB/Shared/Services/Helper/HelperConnectionSecurityPolicy.swift`
  - app-side helper code-signing requirement, trust-failure diagnostics, and user-facing trust-failure text.
- `macUSB/Shared/Services/Helper/PrivilegedOperationClient.swift`
  - XPC connection handling, app-side helper trust requirement setup, and app-facing helper calls.
- `macUSB/Shared/Services/Helper/PrivilegedOperationClientActivity.swift`
  - app-side lifecycle tokens for accepted long-running USB and downloader helper tasks.
- `macUSB/Shared/Services/Helper/PrivilegedOperationClientDownloaderEarlyDelivery.swift`
  - downloader assembly events and results received before their workflow is registered.
- `macUSB/Shared/Services/Helper/PrivilegedOperationClientCapabilities.swift`
  - bounded helper capability query for the Windows BIOS preflight.
- `macUSB/Shared/Services/Helper/HelperServiceManager.swift`
  - central state/facade for helper lifecycle.
- `macUSB/Shared/Services/Helper/HelperService/HelperServiceBootstrap.swift`
  - startup bootstrap and approval-related helper lifecycle hooks.
- `macUSB/Shared/Services/Helper/HelperService/HelperServiceEnsureReadyFlow.swift`
  - readiness and registration flow.
- `macUSB/Shared/Services/Helper/HelperService/HelperServicePassiveReadiness.swift`
  - side-effect-free service-status and XPC-health snapshot used by downloader gating.
- `macUSB/Shared/Services/Helper/HelperService/HelperServiceRepairFlow.swift`
  - hard repair flow and retry/stabilization logic.
- `macUSB/Shared/Services/Helper/HelperService/HelperServiceStatusUI.swift`
  - helper status UI surfaces.
- `macUSB/Shared/Services/Helper/HelperService/HelperServiceRepairUI.swift`
  - repair alert orchestration logic (progress/status/details).
- `macUSB/Shared/Services/Helper/HelperService/HelperServiceRepairPanelView.swift`
  - legacy repair panel SwiftUI view and presentation model (not used in current repair UX flow).
- `macUSB/Shared/Services/Helper/HelperService/HelperServiceDiagnostics.swift`
  - diagnostic helpers and error interpretation.

Daemon helper runtime:

- `macUSBHelper/main.swift`
  - listener bootstrap entry only, including listener-side trust requirement configuration before `resume()`.
- `macUSBHelper/Security/HelperConnectionSecurityPolicy.swift`
  - daemon-side trusted-client code-signing requirement and XPC trust logging.
- `macUSBHelper/IPC/HelperIPC.swift`
  - daemon-side IPC contracts and payload types.
- `macUSBHelper/Service/PrivilegedHelperService.swift`
  - XPC service entrypoints and active executor lifecycle, including downloader session cleanup endpoint.
- `macUSBHelper/Service/HelperDiagnosticLogging.swift`
  - timestamped, stage-labeled system diagnostics emitted by the daemon.
- `macUSBHelper/Service/PrivilegedHelperServiceCapabilities.swift`
  - helper capability identifiers and advertised capability payload.
- `macUSBHelper/Service/HelperListenerDelegate.swift`
  - listener delegate, connection wiring, and client-disconnection handling.
- `macUSBHelper/Service/HelperProcessLifecycle.swift`
  - process-lifetime leases for XPC connections and privileged operations, including guarded idle exit.
- `macUSBHelper/Workflow/HelperWorkflowExecutor.swift`
  - USB workflow execution orchestration and cancellation.
- `macUSBHelper/Workflow/HelperWorkflowStages.swift`
  - context preparation and stage graph construction.
- `macUSBHelper/Workflow/HelperWorkflowProgressParsing.swift`
  - command output parsing to percent/status.
- `macUSBHelper/Workflow/HelperWorkflowDiskResolution.swift`
  - disk resolution and target mapping helpers.
- `macUSBHelper/Workflow/HelperWorkflowFileOperations.swift`
  - helper-side file operations and command wrappers.
- `macUSBHelper/Workflow/HelperWorkflowCreateInstallMediaVerification.swift`
  - standard-workflow `createinstallmedia` verification session, decisions, and stop error.
- `macUSBHelper/Workflow/HelperWorkflowInstallerLinkPolicy.swift`
  - containment rule for symbolic links in an installer copy in the private work directory.
- `macUSBHelper/Workflow/HelperPrivateWorkDirectory.swift`
  - private work directory for standard-workflow installer copies (`macUSB_work`) and, with its own folder name, downloader assembly copies (`macUSB_downloader_work`): location checks, leftover removal, and per-attempt cleanup.
- `macUSBHelper/DownloaderAssembly/DownloaderAssemblyPrivateStaging.swift`
  - downloader private work directory, clone or data copy of downloaded files, and detach of images left mounted by an interrupted assembly.
- `macUSBHelper/DownloaderAssembly/DownloaderAssemblyPackageVerification.swift`
  - Apple installer signature rule (`signed Apple Software`) and `pkgutil` check for downloader packages.
- `macUSBHelper/DownloaderAssembly/DownloaderSessionRemoval.swift`
  - descriptor-based removal of a checked download session without following symbolic links.
- `macUSBHelper/DownloaderAssembly/DownloaderSessionPathPolicy.swift`
  - requester user and download session path rules for assembly and cleanup.
- `macUSB/Shared/Services/CreateInstallMediaVerification.swift` (compiled into app and helper)
  - shared Apple signature rules, Security framework evaluation, and streamed SHA-256 for `createinstallmedia`.
- `macUSB/Shared/Services/CreateInstallMediaFrameworkVerification.swift` (compiled into app and helper)
  - Apple requirements and Security framework evaluation for the installer's bundled frameworks and loose libraries.
- `macUSB/Shared/Services/CreateInstallMediaResourceCodeVerification.swift` (compiled into app and helper)
  - Mach-O detection and Apple signature check for executable code in the installer's `Contents/Resources`.
- `macUSBHelper/Workflow/Linux/HelperWorkflowLinuxStages.swift`
  - Linux-specific stage graph (`linux_unmount_target`, `linux_raw_copy`).
- `macUSBHelper/Workflow/Linux/HelperWorkflowLinuxProgressParsing.swift`
  - Linux raw-copy (`dd`) progress parsing and percent mapping.
- `macUSBHelper/Workflow/Linux/HelperWorkflowLinuxDiskOps.swift`
  - Linux source/target disk resolution helpers.
- `macUSBHelper/Workflow/Linux/HelperWorkflowLinuxMountGuard.swift`
  - Linux Disk Arbitration mount-approval guard blocking target auto-mount until verify phase completes.
- `macUSBHelper/Workflow/Windows/Autounattend/*`
  - Windows `Autounattend.xml` configuration helpers, XML generation, and XML validation.
- `macUSBHelper/Workflow/Windows/HelperWorkflowWindowsSourceLogic.swift`
  - Windows source preparation, FAT32-limit scan, WIM classification, and conversion-space preflight.
- `macUSBHelper/Workflow/Windows/HelperWorkflowWindowsCopyErrorLogic.swift`
  - denied-target detection in `rsync` output and the localized copy failure key.
- `macUSBHelper/Workflow/Windows/HelperWorkflowWindowsStages.swift`
  - Windows stage graph, source copy, WIM export/split, and streaming command execution.
- `macUSBHelper/Workflow/Windows/HelperWorkflowWindowsWimSplitProgressParsing.swift`
  - shared export/split percentage parsing.
- `macUSBHelper/Workflow/Windows/HelperWorkflowWindowsValidationLogic.swift`
  - Windows target payload-marker validation and source-image detach.
- `macUSBHelper/Workflow/Windows/HelperWorkflowWindowsBootValidation.swift`
  - boot-mode-aware, case-insensitive BIOS/UEFI source and target marker validation.
- `macUSBHelper/Workflow/Windows/HelperWorkflowWindowsTargetResolution.swift`
  - exact whole-disk, FAT32 partition, mount-point, and volume-UUID resolution for the formatted Windows target.
- `macUSBHelper/Workflow/Windows/MacUSBoot/*`
  - macUSBoot artifact/parser, MBR-gap validation, exclusive raw-device I/O, Disk Arbitration guard, diskutil operations, write transaction, and stage orchestration.
- `macUSBHelper/DownloaderAssembly/DownloaderAssemblyExecutor.swift`
  - downloader assembly execution orchestration and final `.app` ownership normalization.
- `macUSBHelper/DownloaderAssembly/DownloaderAssemblyProcess.swift`
  - installer output handling, progress mapping, app location logic.

---

## 8. Error Handling and Recovery

Design expectations:
- Errors are explicit and stage-aware.
- Cancellation is deterministic and not treated as generic failure.
- Manual cancellation returns `false` and does not mutate cancellation state while `windows_install_macusboot` is active; the app also disables the cancel action for that stage, rechecks the stage before dispatch, and treats a rejected helper request as authoritative without clearing handlers or presenting a cancelled result.
- Recovery should be bounded and observable, not infinite retry loops.

Important behavior:
- Ensure-ready attempts recovery when health check fails after enabled status.
- Hard-repair validates teardown before register and validates health after register.
- USB and downloader assembly return structured result payloads.
- Cleanup remains deterministic in both success and failure paths.

---

## 9. Logging and Diagnostics

Rules:
- Important runtime events should be routed through `AppLogging` on app-side.
- App-side XPC helper code-signing requirement configuration and rejection lines use English messages with the `[HH:MM:SS] [HELPER]` prefix.
- Ensure-ready XPC health check lines use the same prefix. Successful checks include `uid`, `euid`, and `pid` when the helper supplies them; localized health details remain available to presentation flows.
- Ensure-ready and IPC reload lifecycle lines also use English `[HELPER]` diagnostics, including interactive mode and English `SMAppService` status values. Localized completion messages and alerts remain presentation data.
- Manual and automatic full repair write English `[HELPER_REPAIR]` operational logs through `AppLogging`; the repair-details alert uses the same label. Service status names in diagnostics are English, while repair alerts remain localized.
- Direct daemon system logs carry an operation stage and the separate `[HELPER]` source tag. XPC trust and process lifecycle use `[HELPER] [HELPER]`; Rosetta and Linux post-mount use `[USB] [HELPER]` before app-side workflow selection is available; downloader request, private-copy, signature, and cleanup refusals use `[DOWNLOADER] [HELPER]`.
- Helper live tool output is diagnostic and must not become the UI source of truth for stage semantics.
- Forwarded USB workflow progress diagnostics, including raw tool output, are recorded by app-side `AppLogging` with the operation's `USB` workflow label and a separate `[HELPER]` source tag. The app wraps a failed workflow result's `errorMessage` in a `[USB_WORKFLOW]` error line without that extra tag. App-side XPC diagnostics retain the base `HELPER` stage without the source tag; app-side repair uses `HELPER_REPAIR` without that source tag.
- Forwarded downloader assembly diagnostics, including helper tool output, are recorded by app-side `AppLogging` with the selected `DOWNLOADER_MODERN` or `DOWNLOADER_OLDEST` workflow label and a separate `[HELPER]` source tag. Helper-authored downloader messages are English; localized progress status remains presentation data.
- Direct and forwarded helper lines name files without their location and mark items in a temporary folder with `[temporary_location]`, as defined in `../../platform/LOGGING_CONTRACT.md#file-locations`. Error payloads returned to the app are not changed.
- macUSBoot phase status keys are stable localization identifiers carried in progress events; live log lines remain technical diagnostics and never include binary contents.

Diagnostics should allow answering:
- Which phase failed.
- What status the helper had at that moment.
- Whether XPC health passed or failed.
- Whether app-helper code-signing trust validation was configured and whether XPC rejected the connection for a requirement mismatch.
- Whether recovery was attempted and with what outcome.
- Whether startup auto-repair was triggered by app fingerprint change or by missing previous fingerprint.

---

## 10. DEBUG vs Release Behavior

- DEBUG-only helper/debug UI must not leak into Release.
- Runtime helper invariants are identical across build configurations.
- Any debug convenience path must not alter production helper semantics.
- DEBUG and Release must use isolated helper identity tuples (`bundle id`, daemon plist name, daemon label, mach service) to avoid BTM/TCC cross-environment collisions.
- DEBUG and Release also use isolated XPC code-signing requirements matching those identity tuples.

---

## 11. Change Checklists (Mandatory)

### Pre-Change Checklist
- [ ] Module boundaries are identified before edits.
- [ ] Scope is confirmed as helper-only or helper-related.
- [ ] No unrelated feature files are included in planned changes.
- [ ] IPC/stage/status compatibility impact is evaluated.

### Post-Change Checklist
- [ ] Debug build succeeds.
- [ ] Helper readiness flow works.
- [ ] Helper repair flow works end-to-end.
- [ ] USB helper workflow smoke path works.
- [ ] Downloader helper assembly smoke path works.
- [ ] Cross-feature safety is verified:
- [ ] Downloader logic unchanged when editing USB helper behavior.
- [ ] USB workflow logic unchanged when editing downloader/helper behavior.

### Documentation Checklist
- [ ] `docs/reference/README.md` and helper-related runtime docs remain consistent with helper behavior.
- [ ] Stage keys, status keys, and IPC names in docs match code.
- [ ] This `HELPER.md` file reflects current helper structure and flows.

---

## 12. Verification Playbook (Smoke)

Recommended baseline command:

```bash
xcodebuild -project macUSB.xcodeproj -scheme macUSB -configuration Debug -destination 'platform=macOS' build
```

Manual smoke path:
- Helper status check from app menu.
- Helper repair run from app menu.
- USB creation flow start and progress reporting sanity check.
- Downloader assembly flow sanity check.
- Cancel path sanity for active helper operations.

Expected result:
- No regressions in unrelated features.
- No IPC mismatches.
- Stage/status rendering remains coherent.

---

## 13. When to Update This Document

Update `HELPER.md` when:
- helper file layout changes,
- IPC contracts/types change,
- stage/status key semantics change (including Linux stage keys),
- repair lifecycle behavior changes,
- downloader assembly behavior in helper changes,
- helper verification procedure changes.

Do not duplicate process-policy details here; keep those in `docs/AGENTS.md`.

---

## 14. Frequent AI Pitfalls

- Mixing process rules (`AGENTS`) with runtime behavior docs (`reference`).
- Modifying helper-adjacent UI files and accidentally changing helper logic.
- Changing payload fields or stage/status semantics without coordinated app-side handling.
- Treating debug-only behavior as production behavior.
- Skipping cross-feature verification after helper modifications.

Use this document as the first checkpoint before any helper change and as a closure checklist after implementation.

Mandatory target or owner loss overrides the manual Stop gate. macUSBoot checks the opened character device and the monitored session before subsequent reads, writes and synchronization. It closes the descriptor and releases Disk Arbitration without a remount after loss. No rollback is performed.
