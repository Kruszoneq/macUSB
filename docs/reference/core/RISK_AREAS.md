# Delicate Areas and Known Risks

Keep this file current with operational hotspots that can cause regressions.

## High-Risk Areas

- Version/compatibility heuristics with many special cases.
- Physical host architecture and local Mach-O slice detection: process architecture is not authoritative when macUSB runs under Rosetta; CoreFoundation architecture results must be normalized consistently, and unknown `createinstallmedia` formats must fail closed.
- `createinstallmedia` verification: the three designated requirements and Security framework flags must stay aligned with all supported installers, including expired Apple certificates; analysis consent is bound to one source, attempt, and SHA-256; the helper must keep `source`/`copy`/`pre_launch` points, the confirmed rule, and the reference value consistent. Bundled frameworks and Mach-O files in `Contents/Resources` (where the Big Sur and later launcher loads `createinstallmedia.dylib`, outside the application's seal) use non-strict validation with two Apple requirements (`anchor apple`, Apple Mac App Store certificate) that must keep matching every supported installer; strict mode rejects genuine El Capitan and Big Sur-and-later frameworks. Copies must keep the link containment check right after the copy. The copy modified by the existing Sierra/Catalina/`needsCodesign` path is not re-verified after modification, and a time-of-check/time-of-use window remains before launch for a local `.app` without a copy.
- Downloader helper assembly: the helper installs only its private clone or copy of downloaded files and accepts only `pkgutil` status `signed Apple Software`; a future Apple installer signed differently would be refused rather than installed. The request user must match the XPC connection and paths must stay inside that user's `macUSB_temp/downloads/<session UUID>`; changing the app's session layout requires updating `DownloaderSessionPathPolicy`. The copy mode used where cloning is unsupported needs free space equal to the file size. Session removal must keep walking paths and deleting only through `O_NOFOLLOW` descriptors; a mount point left inside a session makes cleanup fail instead of deleting the mounted contents. The `.dist` assembly branch has no helper-side copy or signature check and is compiled only into Debug helpers.
- Bundled `wimlib-imagex`: the code identifier set by `ThirdParty/wimlib/EmbedWimlib.sh` and the team identifier must stay aligned with the helper requirement. Builds without a team signature get an ad hoc signature, so the helper rejects the program and oversized-WIM Windows creation fails in those builds. The verified copy still runs with root credentials through the existing streaming command path, so a wimlib parser defect triggered by a crafted `install.wim` would run as root.
- Rosetta installation through the privileged helper: license confirmation, fixed executable/arguments, one-task exclusion, pipe draining, and bounded post-install probes must remain aligned.
- USB/SD whole-disk enumeration, removable SD qualification in internal readers, Option-volume parent matching, workflow-driven selection normalization, and destructive target formatting.
- Shared USB target qualification: analysis discovery and `HelperTargetEligibility.swift` use the same `USBSystemDiskProbe`, `USBTargetQualification`, `USBDiscoveryRegistryProbe`, `USBRegistryTraversal`, and `USBTargetMediaKind`. These files must stay `nonisolated` and members of both the app and helper targets, so a qualification change reaches both sides at once. The helper fails closed when the running-system disk cannot be identified; discovery logs it and continues.
- Source-drive exclusion depends on the DiskImages drivers publishing a disk image's backing file (`DiskImageURL`, `image-path`, or the virtual interface location path); a driver that publishes none of them leaves a source inside a mounted image unmatched to the disk that stores the image file. The helper repeats the check at admission but accepts a request whose source paths it cannot resolve, so it is a floor only for paths it can read.
- Helper registration/signing/environment drift causing late-stage failures.
- Windows BIOS raw writes to MBR boot-code bytes and the post-MBR gap; artifact pinning, layout validation, write ordering, synchronization, and readback must stay aligned.
- Cancellation races at the non-cancellable macUSBoot boundary; a rejected helper request must never clear app handlers or produce a cancelled result.
- Localization key drift between helper emissions and app rendering.
- Notification/permission UX divergence across startup/menu/finish paths.
- Cross-feature leakage between downloader, analysis, and USB creation.
- Old Yosemite–Catalina installers may still fail after Rosetta removes `EBADARCH`; Rosetta availability is a prerequisite, not a guarantee of complete legacy installer compatibility.
- Termination during privileged or destructive work can leave media, mounts, or temporary data in an indeterminate state; every new long-running operation must acquire and release an active-operation token on all terminal paths.
- A helper cancellation acknowledgement is not a terminal workflow result. App-side USB and helper tokens remain active until matching terminal evidence is available, even across XPC invalidation.
- Helper process exit is gated by both client-connection and privileged-operation leases. App crash or Force Quit may request cancellation, but the daemon must not exit during a non-cancellable safety-critical stage.

## Mitigation Pattern

For any change in a high-risk area:
- isolate scope,
- run targeted smoke validation,
- verify unrelated feature behavior was not touched,
- update corresponding reference docs.
- verify both `Command-Q` and main-window close during every newly protected operation.
