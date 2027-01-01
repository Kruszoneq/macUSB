# Permissions and Background Contract

## Runtime Prerequisites

The app requires:
- Full Disk Access for `macUSB`,
- App Background Activity approval for helper operation (System Settings → Login Items & Extensions).

Startup and helper readiness flows must surface missing prerequisites.

## Current Runtime Behavior

- Full Disk Access is checked without reading either the user or system TCC database.
- The check uses non-destructive access probes against resources protected by Full Disk Access:
  - `/Library/Preferences/com.apple.TimeMachine.plist` is the primary file probe,
  - the current user's Mail, Messages, Safari, and HomeKit Library directories are fallback directory probes when the primary result is inconclusive.
- Probe results use three internal states:
  - `granted` only after a protected read or directory listing succeeds,
  - `denied` when TCC returns `EPERM`,
  - `unknown` for missing resources, ordinary POSIX access errors, and other inconclusive failures.
- Only `granted` maps to `MenuState.hasFullDiskAccess = true`; both `denied` and `unknown` keep the existing missing-permission alert and warning behavior.
- Full Disk Access is checked during startup, app activation, installation-summary refresh, and immediately before opening its System Settings panel.
- When startup cannot confirm Full Disk Access, an app-icon NSAlert titled as a Full Disk Access requirement states that some macUSB features may not work correctly without it; the message names no System Settings path. `Open System Settings` opens the Full Disk Access panel and continues startup after the app is reactivated, `Not Now` continues startup, and `Learn More` opens `https://macusb.app/pages/info/full_disk_access.html` and presents the same alert again. The downloader warning action presents this same alert when Full Disk Access is the only missing prerequisite; there, `Open System Settings` only opens the panel.
- The pre-settings check acts as a best-effort registration probe so macOS can add macUSB to the Full Disk Access list before the user enables it. Since macOS 27.3 macOS no longer adds apps to the list automatically, so the user may have to add macUSB with `+`; the user-facing procedure is in `docs/FULL_DISK_ACCESS.md`.
- The Full Disk Access panel uses the current System Settings deep link for supported macOS versions, with the existing general System Settings fallback if the deep link cannot be opened.
- Helper background approval is checked at startup and in ensure-ready/repair flows.
- The registered LaunchDaemon runs on demand: startup readiness opens and retains an XPC connection for the lifetime of the app instead of relying on `RunAtLoad`.
- Normal app termination explicitly invalidates the XPC connection. A crash or Force Quit is detected by the helper through XPC connection loss.
- After the final client disconnects, the helper cancels cancellable work and exits once no privileged operation remains. Non-cancellable safety-critical work reaches its terminal state before exit.
- The helper remains registered and approved while its process is stopped, so the next app launch can start it through the Mach service without repeating approval.
- Downloader presentation and app reactivation passively refresh Full Disk Access, helper service approval, and XPC health without registering or repairing the helper.
- Downloader discovery remains available with missing prerequisites. A download session cannot start until helper readiness is confirmed; missing Full Disk Access keeps the downloader warning action visible but does not block the download.
- Downloader prerequisite alerts use the current System Settings terminology `Aktywność aplikacji w tle` / `App Background Activity` and open the corresponding settings panel directly.
- Missing prerequisites are visible and can block reliable helper operations.
- External drive support defaults to disabled on launch/termination unless explicitly enabled.
- `Options → Support External Hard Drives` is a checkmark toggle showing whether the support is on. Turning it on presents a confirmation NSAlert; only `Turn On` enables the support for the current session, while `Cancel` leaves it disabled and unchecked. Turning it off is immediate and requires no alert. The item is disabled from the installation summary until the finish screen closes, because the target is already handed off there.

## Optional Automatic Welcome Transition

- `Options → Skip Welcome Screen Automatically` is disabled by default. `MenuState.skipWelcomeEnabled` stores the choice under the stable `SkipWelcomeScreenV1` UserDefaults key; startup, termination, and app-version changes do not reset it.
- Enabling the option first presents an app-icon NSAlert explaining startup checks and the helper-update exception. Only `Skip Automatically` saves the enabled state; Cancel leaves it disabled. Once the confirmation closes, the current welcome screen may navigate if all prerequisites are already satisfied. Disabling is immediate and requires no alert.
- Confirming the option on analysis, USB creation, or any other non-Welcome screen only saves the preference for a later launch. It consumes any pending automatic transition in the current session and never navigates back to Welcome or replaces the current screen. Both the screen when the alert was opened and the screen at confirmation must be Welcome for immediate application. Returning to Welcome later in that session does not trigger automatic navigation.
- Welcome publishes its active/inactive lifecycle state to the coordinator. Prerequisite checks and automatic navigation both require active Welcome; results from checks started before a visibility change are discarded and refreshed only if Welcome is active again.
- `WelcomeStartupCoordinator` owns one startup sequence per app session, independently of Welcome view recreation: Full Disk Access prompt, helper bootstrap including any version/build-driven auto-repair, notification-state refresh without prompting, and app-update check.
- The welcome screen remains visible during this preparation. Automatic navigation uses the same analysis destination as the manual Start button.
- Navigation requires successful helper bootstrap without any required startup auto-repair/update, a successful update response confirming no newer version, confirmed Full Disk Access, and a fresh passive helper status/XPC health check. Denied or unknown access and missing background approval block it.
- Network/HTTP failures, invalid update metadata or app version, any newer app version (even after Ignore), failed helper bootstrap, and any required startup helper auto-repair/update (including automatic registration recovery) block automatic navigation for that session, including after a successful repair. The choice remains enabled for future launches; a later launch can navigate when the helper is already current and healthy. The manual Start action remains available.
- With the option enabled, permissions and helper health are rechecked after the startup update check. Returning from System Settings, regaining the key window after a dialog, changing the option, or changes in protected-operation activity refresh these prerequisites without rerunning bootstrap or the update request.
- Automatic navigation waits while the app is inactive, a modal window or sheet is open, or any protected operation is active. It happens at most once per launch; manual or automatic navigation consumes the opportunity, so Back and reset do not immediately navigate again.
- This option does not select an image, run analysis, or start USB creation. Existing destructive confirmation and notification authorization remain user-initiated.

## Logging and Diagnostics

Important startup and helper-approval milestones are logged via `AppLogging`.
Full Disk Access checks log:
- the check trigger,
- one generic line per executed probe with the check trigger, whether the read succeeded or failed, and the probe signal,
- the final aggregate status.

Probe lines never contain the probed path, the probed resource, or the POSIX `errno`.

These check and probe lines use English messages with the `[HH:MM:SS] [PERMISSIONS]` prefix.

Protected file contents are never logged.
Logs should clearly indicate which prerequisite is missing and what the app did next.
The automatic welcome transition records startup blockers, final Full Disk Access/helper readiness, and the actual transition through `AppLogging` under `[APP]`, in English. The transition entry is written immediately before navigation.

## Update Trigger

Update when permission prompts, startup gating order, or background-approval handling changes.
