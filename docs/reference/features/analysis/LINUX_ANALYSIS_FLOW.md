# Linux Analysis Flow and Rules

This document defines Linux-source detection behavior in `SystemAnalysisView` analysis stage.

## Scope

Linux detection is a fallback path in analysis, with install handoff enabled.

- Primary path remains macOS installer detection.
- Linux path runs when macOS installer metadata is not detected from `.iso` source.
- Manual raw-image path is available only from `Tools → Write Raw Image to USB Drive…` and accepts `.iso` or `.img`; standard file selection, drag-and-drop, and Linux fallback detection retain their existing behavior.
- Positive Linux detection unlocks USB selection and installer creation flow.

## Trigger and Entry

Linux fallback is entered when all conditions are met:

- selected source is `.iso`,
- source is not blocked by pre-mounted image guard,
- macOS installer `.app` metadata was not resolved.

Runtime sequence:

- app first attempts standard image attach/read path (same as macOS analysis),
- for `.iso`, mount-and-read step has a Linux soft-timeout of `10 s`; after timeout, flow skips mount result and continues Linux fallback,
- when macOS installer is not found, Linux detection first tries mounted-image metadata if mount path exists,
- if mounted-image Linux detection does not produce a result (or mount path is unavailable), app falls back to archive reading via `bsdtar` (without mounting).
- the whole `.iso` image-analysis session is additionally guarded by a global 20-second timeout; on timeout, analysis is force-finished as unrecognized installer.
- on timeout, any mounted source image for this analysis session must be force-detached before finalizing state.

If `.iso` is already mounted manually in macOS, Linux fallback entry is blocked and user must unmount first (guard shared with macOS image-analysis path).

Manual raw-image entry:
- is enabled only from Welcome or from `SystemAnalysisView` when no source file is selected and no analysis is running,
- warns that the selected `.iso` or `.img` will be written directly without content analysis, compatibility checking, or a bootability guarantee,
- uses a dedicated `.iso`/`.img` open panel with case-insensitive extension validation,
- navigates to analysis when needed, immediately sets the existing Linux workflow state with `isRawImageSelection`, and disables `Analizuj`,
- does not run image attach, archive reading, distro classification, Windows fallback, or macOS fallback.

## Detection Inputs (Performance Policy)

Detection uses a bounded whitelist of files only.
No recursive unpacking of live rootfs/squashfs is allowed.

- `.disk/info`
- `.treeinfo`
- `install/.treeinfo`
- `dists/*/Release` (first matching release file)
- `arch/version`
- `version.txt` (for NixOS short version extraction)
- `README.txt` (bounded hint scan for additional distro confidence, including Gentoo)
- boot/menu config snippets:
  - `boot/grub/grub.cfg`
  - `boot/grub/loopback.cfg`
  - `boot/grub2/grub.cfg`
  - `EFI/BOOT/grub.cfg`
  - `boot/grub/kernels.cfg`
  - `boot/syslinux/syslinux.cfg`
  - `boot/x86_64/loader/isolinux.cfg`
  - comment lines (first non-whitespace character `#`) are ignored and never count as evidence,
  - a kernel load line starts with `linux`, `linuxefi`, `linux16`, or a GRUB variable containing `linux` (for example `$linux_cmd`), followed by any whitespace and an absolute path,
  - the boot-config kernel signal requires a `menuentry` and at least one kernel load line,
- top-level directory names from mounted root
- Debian live-boot layout: `live/filesystem.squashfs` together with a `vmlinuz*` kernel in `live/` or at the image root; this layout and the `boot=live` boot parameter count as Linux gate signals
- a non-empty `.treeinfo` `[general] family` or `[release] name` counts as the `treeinfo:family` Linux gate signal (install-tree metadata used by Fedora/RHEL-style and XCP-ng installers)
- Linux mount-session snapshot from `hdiutil info -plist` (image-path scoped, all entities)

For `bsdtar` fallback:

- archive index is read with `bsdtar -tf`,
- selected text files are read with `bsdtar -xOf`,
- both operations are time-bounded (10 seconds timeout),
- file reads are size-bounded (max bytes cap) to avoid UI stalls.

## Classification Rules

Detection result must produce:

- distro name (if recognized),
- version (if recognized),
- edition/flavor (if available),
- architecture and ARM flag,
- evidence list for logs.

Classification uses two layers:

- dedicated high-confidence rules for popular distros (for example Ubuntu/Xubuntu, Debian, Kali, Arch, Manjaro, openSUSE, Fedora),
- catalog-based signal matching for additional distros available in icon resources (based on bounded metadata fields, without recursive filesystem scans).

Dedicated Linux rules include:

- `NixOS` with short version from `version.txt` (for example `25.11`),
- `Garuda` via `garuda` / `misobasedir=garuda` / `.miso` signals,
- `Gentoo` with additional confidence from `grub.cfg` / `README.txt` hints.
- Proxmox installer images, evaluated after Gentoo and before volume-name based rules:
  - product name from `PRODUCTLONG` in shell-style `.disk/info` (`Proxmox VE`, `Proxmox Backup Server`, `Proxmox Datacenter Manager`), with root markers `.pve-cd-id.txt`, `.pbs-cd-id.txt`, `.pdm-cd-id.txt` as fallback,
  - version from the `.disk/info` `RELEASE` field only (`ISORELEASE` is ignored); the marker-only fallback has no version.
- `TrueNAS`, evaluated right after Proxmox, via root `TrueNAS.update` or `truenas` in boot-config hints; the image carries no readable version metadata (the version lives only inside the `TrueNAS.update` squashfs, which is not unpacked), so the version comes from the volume name or file name when present.
- `XCP-ng`, evaluated right after TrueNAS, via `.treeinfo` (`[general] family` or `[branding] name`) or the root `RPM-GPG-KEY-xcpng` marker; version from `[branding] version`, then `[general] version`, then the volume or file name.
- `openmediavault`, evaluated right after XCP-ng and before the Debian rule, via any package in the Debian pool directory `pool-udeb/main/o/openmediavault/` (or `pool/main/o/openmediavault/`); `bsdtar` reuses the existing archive listing and a mounted image lists only these directories:
  - version is the highest `openmediavault-installer` upstream version (Debian revision dropped), compared numerically,
  - the version stays unresolved when no installer package is present or any installer version is not purely numeric,
  - the installer package version stands in for the release version, because the release package itself is only inside `live/filesystem.squashfs`, which is not unpacked; a release whose ISO keeps an older installer package shows the installer version.
- Proxmox, TrueNAS, XCP-ng, and openmediavault have no dedicated icon and use the generic `linux.png`.

If Linux signals are present but distro cannot be matched, result is still Linux and displayed as unknown distro.

## UI Output and Gating

Display format:

- recognized distro: `Linux - <Distro> <Version>`
- unknown distro: `Linux - nierozpoznana dystrybucja`
- if ARM detected: append ` (ARM)`

Linux recognition is shown as successful detection in analysis UI and enables install handoff:

- `linuxSourceURL` is assigned,
- target selection uses physical external USB or positively identified removable SD whole disks (`diskX`) from the shared discovery snapshot,
- Linux picker includes physical USB/SD media regardless of mountable volume presence,
- Linux picker labels use `diskX - <size> - <USB standard>` for USB and `diskX - <size> - SD CARD` for identified SD cards (no volume-name suffix),
- non-removable external USB disks stay gated by existing `AllowExternalDrives` preference,
- identified SD cards always require confirmed removable status and may qualify in built-in readers reporting `Internal=true`, independently of `AllowExternalDrives`,
- proceed is available after Linux capacity validation (APFS does not block Linux flow),
- target discovery does not require a readable or mounted macOS volume, so otherwise unmountable USB/SD media can still appear as physical `diskX` targets,
- installation workflow starts from shared summary/progress/finish UI,
- Linux helper branch uses raw copy (`dd`) stages.

Manual raw-image selection uses the same physical USB/SD target catalog and admission checks; neither Linux nor manual raw images enable the macOS Option-volume override. Media identification, current registry verification before handoff, and SD-reader limitations are defined in [USB Validation and Capacity](../usb/USB_VALIDATION_AND_CAPACITY.md#sd-identification-and-built-in-readers). Successful writing and verification do not establish boot compatibility with the destination card slot or reader.

Manual raw-image selection sets Linux workflow state without distro recognition:

- display name: selected source filename,
- distro metadata: unresolved (no distro/version/edition),
- icon: neutral SF Symbol `opticaldisc.fill`,
- source handoff: selected `.iso` or `.img` path is used as `linuxSourceURL`,
- `LinuxInstallationFlowContext.isRawImageSelection` controls app presentation and is not sent to the helper,
- source file contents are not inspected before install handoff, and the source is not registered for unmount cleanup.

Required USB/SD capacity is the selected source file's logical size plus 5%, rounded up to a byte. The UI presents the smallest fitting 2/4/8/16/32/64 GB (or larger doubling) class, while physical USB/SD validation uses the exact byte requirement. If the source size cannot be resolved, analysis alerts the user and applies the `16 GB` class with a `15_000_000_000`-byte threshold. This rule also applies to manual raw `.iso` and `.img` selection.

Linux detected state uses icon fallback chain:

- first: distro-specific icon from `macUSB/Resources/Icons/Linux/Distros/*.png` when distro is recognized and mapped,
  runtime lookup supports `Icons/Linux/Distros`, bundled `Distros`, and bundle-root variants,
- second: generic Linux icon `macUSB/Resources/Icons/Linux/Distros/linux.png`, resolved through the same lookup variants,
- third: SF Symbol fallback in UI when no file icon could be loaded.

## Logging Contract

When Linux fallback runs, logs must include:

- transition entry from macOS detection to Linux fallback,
- transition entry from mounted Linux detection to archive (`bsdtar`) fallback when needed,
- image-analysis timeout session diagnostics (`runID`, timeout start, timeout finish when triggered),
- timeout-triggered source-image detach diagnostics (mount path + success/failure),
- final Linux result string,
- Linux gate signal list (`gate_signals`),
- classification summary (`rule`, `matched_signal`, `version_source`),
- parsed details: `distro`, `version`, `edition`, `arch`, `isARM`,
- source file size in bytes (when available),
- selected USB threshold in GB only,
- evidence summary (files/rules that produced the result),
- mount-session snapshot (`entities_count`, `dev_entries`, `mount_points`) when available,
- cleanup result per entity (`detach_ok`/`detach_fail`),
- cleanup summary (`all_detached`, `residual_entities_count`),
- archive-reader diagnostics for timeout/error cases,
- ignored stale callback entry when an expired session returns after timeout.

When manual raw-image selection runs, logs must include:

- raw `.iso`/`.img` selection transition entry,
- selected source path,
- resolved source file size in bytes (when available),
- selected USB threshold in GB only,
- explicit fallback log when source size is unavailable.

## Reset and Lifecycle Rules

Linux analysis state must be reset on:

- new file selection/drop,
- full analysis reset,
- explicit transitions that force another workflow family (for example Tiger manual selection).

Mount lifecycle behavior remains aligned with existing analysis behavior:

- previous attached image is detached before analyzing another source,
- attached image path is stored for deterministic cleanup.
- Linux fallback additionally captures full image session entities (`dev-entry` + `mount-point`) for `.iso`.
- Linux cleanup runs on success/failure/timeout/cancel/reset.
- Linux cleanup order:
  - first: `hdiutil detach -force` for all captured `dev-entry`,
  - second: fallback `hdiutil detach -force` for all captured `mount-point`,
  - then residual check for the same `image-path`.
- Manual raw-image selection is excluded from this source lifecycle because it does not attach the source and does not register it in `InstallerSourceImageUnmountRegistry`.

## Non-goals

- No Linux distro-specific installer customization.
- No persistent storage configuration for Linux media.
- No distro icon extraction from ISO.

## Update Trigger

Update this file when Linux detection heuristics, fallback routing, display format, or install-gating rules change.
