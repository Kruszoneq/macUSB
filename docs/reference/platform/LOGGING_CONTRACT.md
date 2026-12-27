# Diagnostic Logging Contract

This reference describes the diagnostic logging currently emitted by the app and privileged helper. Feature references define which events and details are recorded. The current workflow-label and source-output exceptions are stated below.

## Language

- App- and helper-authored diagnostic messages and stage labels use English, regardless of the selected UI language. Diagnostic messages are not localized.
- Raw output from external tools, system error descriptions, file names, and other source data can retain their original language. Exported lines identify their stage; application-authored explanations around source data are in English. The legacy downloader assembly output normalization is described under Current Exceptions.
- Keep messages readable and useful in exported diagnostics. Important app-side runtime events go through `AppLogging`.

## Export Buffer and Session Files

`AppLogging` retains the most recent 10,000 appended entries in memory for current-session export. Older entries leave that buffer, but the session file on disk is never rewritten from it. Current-session export saves a UTF-8 `.log` file named `macUSB-yymmdd-hhmmss.log` by default. After the user confirms the Save panel, the app appends `[HH:MM:SS] [APP] Diagnostic log generated for export.` to the buffer and uses it as the final line of the exported snapshot.

Each launch creates a new file under `~/Library/Application Support/<bundle identifier>/DiagnosticLogs/`, named `log-yymmdd-hhmmss.log` using the local launch time. If that name is taken, a numeric suffix such as `log-yymmdd-hhmmss-2.log` prevents overwriting it. Entries are queued for append to the active file. Normal termination appends an `[APP]` separator and the final result, `Application terminated successfully.` or `Application terminated with cleanup errors.`, then closes the file without rewriting it. The latter result means temporary-directory removal, source-image discovery, or image detachment failed; these errors do not prevent exit. An interrupted session retains entries already written to its file but has no termination result marker. Pending asynchronous appends may be absent after an abrupt process exit.

At launch, the newest nonempty earlier session file becomes the previous session. The app creates the new file before deleting older session files, then retains only the active and previous files. An empty file left by an interrupted startup is ignored and removed at the next successful launch. Existing `current-session.log` and `previous-session.log` files are considered during the first launch after this change; the selected previous file is renamed to the new scheme when possible, using its last modification time because its original launch time is unavailable. If a new file cannot be created, the prior log is left available and older files are not deleted. Failed removal of an older file is reported in the system log.

The Help menu offers previous-session export directly below current-session export and disables it when there are no earlier stored logs. Previous-session export copies the retained file without loading it all into memory or adding the current session's export marker. Its suggested name is `macUSB-prev-yymmdd-hhmmss.log`. Unlike the current-session snapshot, it contains every entry written to the retained file, including the startup block when present.

## Line Format

- Keep the existing 24-hour local-time prefix `[HH:MM:SS]`.
- Immediately after the time prefix, add a space and a bracketed, uppercase English stage label. Follow it with a space and the English message:

  `[HH:MM:SS] [STAGE] Message`

- When a call supplies a workflow, `AppLogging` appends its uppercase name to the stage with an underscore: `[STAGE_WORKFLOW]`. Calls without a workflow use the base `[STAGE]`. Most workflow-specific event and error calls supply the selected workflow; protected-operation token exceptions are described below.
- Direct helper diagnostics and helper progress or tool-output lines forwarded into the app carry a separate `[HELPER]` tag after the stage. This tag identifies the source, not the operation. App-side registration, XPC, and repair logs use the `HELPER` stage without the extra source tag. If a direct helper diagnostic also has the `HELPER` stage, it carries both tags: `[HELPER] [HELPER]`. App-side error wrappers containing a helper result description are described under Current Exceptions.
- For a message containing multiple physical lines, repeat the time, stage, and optional helper-origin prefix on every line while keeping each line's source content intact apart from the path replacement described in File Locations.
- Stage and workflow names use uppercase English letters (`A`–`Z`), with one underscore between the stage and workflow. Do not use lowercase or title case.
- Use a stage label that identifies the operation producing the event, rather than the Swift file or logger implementation.
- Examples:

  `[14:32:08] [PERMISSIONS] Full Disk Access check started.`

  `[14:32:11] [ANALYSIS_MACOS] Selected source is a macOS installer image.`

  `[14:33:20] [ANALYSIS_WINDOWS] Windows installer image detected.`

  `[14:35:42] [USB_WINDOWS] Target disk validation passed.`

  `[14:35:47] [USB_WINDOWS] [HELPER] Target format completed.`

## Stage Labels

The app currently emits `APP` for startup, application lifecycle, update checks, and default protected-operation tokens; `PERMISSIONS` for access and background-approval checks; `ANALYSIS` for source detection and compatibility; `USB` for target validation and media creation or cleanup; `DOWNLOADER` for installer discovery and download; and `HELPER` for helper registration, XPC readiness, and repair. Notification authorization and delivery currently emit no dedicated diagnostic lines or `NOTIFICATIONS` stage.

Choose the workflow suffix from the actual branch of work. Examples include `ANALYSIS_LINUX`, `USB_MACOS`, and `USB_PPC`; use the same pattern for other workflows.

The stage describes the work, even when a different component emits the line. For example, a helper diagnostic from a Windows USB creation workflow uses `USB_WINDOWS` plus the `HELPER` source tag; an app-side helper connection diagnostic uses the `HELPER` stage alone.

## File Locations

Logs never contain the location of a file, folder, or volume, only its name:

- A file, folder, application, or mounted volume is identified by its last path component, for example `Selected file: ubuntu.iso`.
- An item in a temporary location is written as `[lokalizacja_tymczasowa]/<name>`, and the temporary folder itself as `[lokalizacja_tymczasowa]`. This covers `/var/folders`, `/tmp`, `/var/tmp`, and the current process's temporary directory, so it includes `macUSB_temp` and the helper's private work directories. The marker is a fixed literal, not localized UI text, and is the one intentional exception to the English rule above.
- Device nodes such as `/dev/disk4`, web addresses, and paths relative to an installer application or image (for example `sources/install.wim`) are not file system locations and stay unchanged.

`DiagnosticPath` in `macUSB/Shared/Services/DiagnosticPathRedaction.swift` implements the rule for the app and the helper. Authored messages pass known paths through `DiagnosticPath.name(_:)` and command arguments through `DiagnosticPath.arguments(_:)`. `AppLogging`, `HelperDiagnosticLogging`, and the repair-details text also apply `DiagnosticPath.redact(_:)` to every message, which replaces paths embedded in tool output and error descriptions. That step recognizes paths by the top-level macOS folders and has to infer where an unquoted path with spaces ends, so it does not replace the explicit call in authored messages. Only log text is changed: error payloads, alerts, and IPC fields keep their content.

## Startup Block

Near startup, the application records one English `APP` block in the session file. Every line carries the same local timestamp and stage prefix. The labels are aligned for scanning, and the values report the application version and build, macOS version, Mac model, and physical Mac architecture. Current-session export may omit this block after its 10,000-entry memory buffer fills; previous-session export copies the retained file and includes it when it was recorded:

```text
[14:32:08] [APP] ┌─ macUSB session started
[14:32:08] [APP] │ App version   : 2.0 (123)
[14:32:08] [APP] │ macOS version : 26.0
[14:32:08] [APP] │ Mac model     : Mac16,1
[14:32:08] [APP] │ Architecture  : Apple Silicon (ARM64)
[14:32:08] [APP] └────────────────────────────────────
```

Use `Unknown` if the Mac architecture or model cannot be identified.

Full Disk Access check/probe lines, automatic helper update lifecycle lines, app-side XPC helper code-signing requirement diagnostics, and ensure-ready XPC health checks use the line format above. Analysis-screen diagnostics, including source selection, macOS/Windows/Linux recognition, manual raw-image selection, SHA-256 calculation, source-image cleanup, and USB target selection/validation, use that format. Manual and automatic full helper repair diagnostics use English `[HELPER_REPAIR]` lines; its separate technical-details alert uses the same prefix. Localized repair messages remain presentation data.

Startup and menu update checks use English `[APP]` diagnostics for start, newer-version detection, no-newer-version results, and request or metadata failures. Their alerts remain localized.

Daemon-side system log messages use the same timestamp, operation stage, and `[HELPER]` source tag. XPC trust and process lifecycle use `[HELPER] [HELPER]`. Direct Rosetta and Linux post-mount diagnostics use `[USB] [HELPER]` because the daemon does not receive the app-only presentation workflow label; the corresponding forwarded USB progress and results receive their selected workflow suffix in the app's exported log. For the same reason, direct downloader assembly and cleanup refusals use `[DOWNLOADER] [HELPER]`; forwarded downloader verification lines receive the selected downloader workflow suffix.

Helper readiness and IPC reload diagnostics use English `[HELPER]` lines. `SMAppService` status values in those lines use English diagnostic names; localized status descriptions remain in the UI. App termination coordination and cleanup lifecycle use English `[APP]` lines. Source-image registration uses `[ANALYSIS_WINDOWS]` or `[ANALYSIS_LINUX]` when the image family is known; shared source-image detach events use the base `[ANALYSIS]` label. Protected-operation token start and finish lines use the stage and workflow supplied by their caller; without either override they use `[APP]`. USB creation, helper repair, finish cleanup, and USB eject supply their operation labels.

USB creation diagnostics from the installation summary through the finish screen use `USB` with the selected workflow suffix. macOS suffixes are `MACOS`, `SIERRA`, `CATALINA`, `LEGACYRESTORE`, `MAVERICKS`, and `PPC`; Windows uses `WINDOWS`, recognized Linux uses `LINUX`, and manual raw-image writing uses `RAW`. App-side creation and finish events pass through `AppLogging`. Privileged USB workflow event lines, including external tool output, receive the same workflow suffix and the `[HELPER]` source tag when forwarded by the app. Helper IPC payloads and localized UI messages remain unchanged.

Downloader event diagnostics use `DOWNLOADER` for window and prerequisite events before a workflow is identified, `DOWNLOADER_DISCOVERY` for installer and IPSW discovery, `DOWNLOADER_MODERN`, `DOWNLOADER_LEGACY`, or `DOWNLOADER_OLDEST` for the selected installer distribution workflow, and `DOWNLOADER_IPSW` for an IPSW download. App-side lines pass through `AppLogging`; forwarded helper assembly and tool-output lines append `[HELPER]`. A missing helper-cleanup confirmation produces an English app-authored error and, when available, a separate `[HELPER]` line containing the helper's original error text. UI localization keys and helper status payloads remain presentation data.

## New Logging Paths

When adding a feature or a logging path:

- Send app-side diagnostics through `AppLogging`; let it add the timestamp, stage, workflow suffix, and per-line prefix. Use `HelperDiagnosticLogging` for direct daemon system logs.
- Write app- and helper-authored diagnostic text in English, independently of the UI language. Keep localized UI text out of diagnostic messages. Retain raw tool output, system error descriptions, and other source data in their original form, except for paths, and identify their source.
- Pass every file, folder, or volume path in a message through `DiagnosticPath.name(_:)`, as described in File Locations.
- Choose the stage for the operation being performed. Pass its workflow suffix to every log once the workflow is known, including errors, cleanup, and protected-operation token start and finish. Use the base stage only before workflow identification or for work that genuinely spans workflows.
- Mark every new helper-origin diagnostic forwarded into the app with `helperOrigin: true`, including progress, tool output, and result details. Direct daemon diagnostics carry the same source tag. App-authored helper registration, XPC, and repair diagnostics use the `HELPER` stage without a helper-origin tag.
- Record enough context to explain the operation and its result without using diagnostic output as the source of UI stage or status text. Update the relevant feature reference when the new path changes which events or details are logged.

The exceptions below document existing paths; they are not templates for new logging code.

## Current Exceptions

- The protected-operation registry defaults to `[APP]` when a caller supplies no stage or workflow. Its analysis and manual SHA-256 tokens, tracked-source-image cleanup token, downloader-window token, downloader assembly and cleanup tokens, Rosetta tokens, and app-termination cleanup token currently use that default. Their related event logs may carry `ANALYSIS`, `DOWNLOADER`, `USB`, or another operation stage.
- The app-side legacy downloader assembly process combines captured standard output and standard error with a newline and trims leading and trailing whitespace before logging the result. The logged content is therefore not a byte-for-byte copy of the original process output.
- On a failed USB workflow result, the app writes `Helper workflow failed: <errorMessage>` with the selected `[USB_WORKFLOW]` label and no separate `[HELPER]` tag. The embedded helper result description is source data and can retain its original language. Some app-side Rosetta failure lines similarly include a helper or system error description without the source tag.
- If decoding a helper progress event or result fails, the app logs the error under the base `[USB]` or `[DOWNLOADER]` label, without a workflow suffix or `[HELPER]` source tag.

## Update Trigger

Update when the log language, exported line format, session-file lifecycle, retention, file-location rule, or stage-label policy changes. Keep feature-specific logging expectations in their existing references.
