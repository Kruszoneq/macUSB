# Windows Analysis Flow and Rules

This document defines Windows-source detection behavior in `SystemAnalysisView` analysis stage.

## Scope

Windows detection is a fallback path in analysis between macOS and Linux.

- Primary path remains macOS installer detection.
- Windows path runs for `.iso` only when macOS installer metadata is not detected from mounted image.
- If Windows is not recognized, flow continues to Linux fallback.
- Supported Windows detection unlocks dedicated Windows USB-creation workflow.

## Source Image Trust Boundary

The supported and tested input contract covers original Microsoft Windows ISO images. Modified, repacked, or otherwise customized images are not tested and are outside the compatibility guarantee.

The app detects bounded metadata, required payload markers, and eligible boot modes; these checks do not certify image provenance or establish that an arbitrary ISO is trustworthy. Selecting the correct, independently verified source image remains the user's responsibility. The optional manual SHA-256 action reports the selected file's digest but does not compare it with an authoritative Microsoft checksum automatically.

## Trigger and Entry

Windows fallback is entered when all conditions are met:

- selected source is `.iso`,
- source is not blocked by pre-mounted image guard,
- macOS installer `.app` metadata was not resolved from mounted image.

Runtime sequence:

- app attempts standard image attach/read path used by macOS analysis,
- if mounted source path is available and macOS was not recognized, Windows fallback runs on mounted content,
- if Windows fallback returns no recognized family, Linux fallback continues (mounted first, then `bsdtar` path as implemented),
- if mount step timed out and mounted path is unavailable, Windows fallback is skipped and Linux fallback continues.

## Detection Inputs

Detection uses bounded metadata reads from mounted image only.

- `sources/idwbinfo.txt` (branch and architecture hints),
- `sources/cversion.ini` (additional branch/version hint),
- image payload markers:
  - `sources/install.wim`,
  - `sources/install.esd`,
  - `sources/install.swm`,
- XP markers:
  - top-level `WIN51*`,
  - top-level `I386`.
- boot capability markers from a bounded, case-insensitive index of only the required mounted-image directories.

No recursive unpacking and no weak volume-label-only recognition path.

## Boot Capability Detection

Boot marker presence and product eligibility are separate results.

BIOS is detected when all required markers are present:

- `bootmgr`,
- `boot/BCD`,
- `sources/boot.wim`.

Additional BIOS diagnostic evidence is recorded when present but is not required:

- `boot/boot.sdi`,
- `boot/bootfix.bin`,
- `boot/etfsboot.com`.

UEFI detection preserves the existing rule:

- `efi` directory,
- and at least one EFI boot marker:
  - `bootmgr.efi`,
  - `efi/microsoft/boot/cdboot.efi`,
  - `efi/boot/bootx64.efi`,
  - `efi/boot/bootaa64.efi`.

Detected modes are filtered into eligible modes by family and architecture:

- `XP` and `Server 2003`: no eligible modes,
- `Vista`, `7`, and `Server 2008 R2`: BIOS when detected,
- `8`, `8.1`, `10`, and `Server 2012` through `Server 2022`: every detected mode,
- `11` and `Server 2025`: UEFI when detected, even when BIOS markers are present,
- ARM images retain UEFI eligibility and never receive BIOS eligibility,
- unknown architecture does not block BIOS eligibility.

The resolved boot capabilities, including detected modes, eligible modes, and marker evidence, are retained in analysis state and handed to the installation summary together with the detected family. The summary uses this data to render the applicable BIOS/UEFI presentation and initialize the selected boot mode.

## Current Workflow Support Gate

For this app iteration, a detected Windows image can proceed to the installation summary when its family is supported and qualification produces at least one eligible boot mode.

Supported summary families and requirements:

- `Vista`, `7`, and `Server 2008 R2`: detected BIOS,
- `8`, `8.1`, `10`, and `Server 2012` through `Server 2022`: detected BIOS or UEFI,
- `11` and `Server 2025`: detected UEFI.

Unsupported policy:

- `XP` and `Server 2003` are always unsupported.
- a supported family with no eligible boot mode is unsupported,
- `Vista`, `7`, and `Server 2008 R2` remain unsupported when BIOS is not detected,
- `11` and `Server 2025` remain unsupported when UEFI is not detected,
- ARM images follow the same family support gate and remain UEFI-only.

## Classification Rules

Detection result produces:

- family (`XP`, `Vista`, `7`, `8`, `8.1`, `10`, `11`, `Server 2003`, `Server 2008 R2`, `Server 2012`, `Server 2012 R2`, `Server 2016`, `Server 2019`, `Server 2022`, `Server 2025`),
- optional Service Pack string (`SP1`, `SP2`, `SP3`) when deterministic,
- normalized architecture (`32-bit` / `64-bit` / `ARM` / `unknown`),
- detected and eligible BIOS/UEFI modes with marker evidence,
- support decision and reason.

Family mapping (current implementation contract):

- XP: `WIN51*` + `I386` markers,
- Vista: `lh_sp*` / `vista` branch hints,
- 7: `win7*` branch hints,
- 8.1: `winblue*` branch hints,
- 8: `win8*` branch hints,
- 10: `vb_release` branch hint,
- 11: `ge_release` branch hint.
- Server 2003: `WIN51*` + `I386` with server signal.
- Server 2008 R2: `win7sp1_*` with server signal.
- Server 2012: `win8*` with server signal.
- Server 2012 R2: `winblue*` with server signal.
- Server 2016: `rs1_release` with server signal.
- Server 2019: `rs5_release` with server signal.
- Server 2022: `fe_release` with server signal.
- Server 2025: `ge_release` with server signal.

Service Pack extraction:

- XP: from `WIN51*.SPx`,
- Vista/7: from branch SP hint (`sp1` / `sp2` / `sp3`),
- Server 2003: from `WIN51*.SPx`,
- Server 2008 R2: from branch SP hint (`sp1`),
- for unresolved or conflicting legacy signals: no Service Pack suffix.

Architecture normalization:

- `amd64`, `x86_64`, `efi/boot/bootx64.efi` marker -> `64-bit`,
- `x86`, `i386`, top-level `I386` marker -> `32-bit`,
- `arm64`, `aarch64`, `bootaa64` marker -> `ARM`.

## UI Output and Gating

Display format:

- desktop: `Windows <Family>`
- server: `Windows Server <Version>`
- append ` - Service Pack <nr>` only when Service Pack is deterministic,
- append `(32-bit)` only for 32-bit result,
- keep 64-bit result display unchanged,
- append ` (ARM)` only for ARM result.
- keep unknown architecture display unchanged.

System icon:

- `XP`, `Vista`, `7`, `Server 2003`, and `Server 2008 R2` use `Win7.svg`,
- `8`, `8.1`, `10`, and `Server 2012` through `Server 2022` use `Win10.svg`,
- `11` and `Server 2025` use `Win11.svg`,
- the icons are stored in `macUSB/Resources/Icons/Windows/` and loaded as template images, so each screen can apply its own color.

Fallback icon behavior:

- when no dedicated Windows file icon is available, use SF Symbol fallback chain:
  - `pc`,
  - fallback `desktopcomputer`.

Current workflow gating:

- supported Windows detection is shown as successful detection state in analysis card,
- proceed to installation is enabled for supported Windows images,
- unsupported Windows detection follows unsupported presentation path,
- the unsupported warning names Windows Vista or later, or Windows Server 2008 R2 or later,
- supported ARM detection follows the existing UEFI workflow,
- boot capabilities and detected family are passed to the summary as rendered handoff data,
- `8` through `10` and `Server 2012` through `Server 2022` show a segmented BIOS/UEFI control; dual-mode defaults to UEFI and single-mode locks the control to its only eligible mode,
- `Vista`, `7`, and `Server 2008 R2` show a BIOS-only informational card,
- `11` and `Server 2025` retain the UEFI-only informational card,
- the selected boot mode is session-only and logged in the installation summary,
- the resolved boot mode is sent to the helper as required `windowsBootMode`; BIOS selection triggers a `windows.macusboot.v1` capability preflight before destructive confirmation, including at most one controlled helper reload, while UEFI keeps the existing media-creation path,
- the helper advertises the BIOS capability only when its bundled macUSBoot resource set validates against artifact identity and SHA-256 pins compiled into the helper; persistent preflight failure blocks start with helper-repair guidance.

The split expectation is based only on the size of the resolved `install.wim`; analysis does not classify solid resources, probe for wimlib, or preflight temporary export space. The split uses the `wimlib-imagex` bundled with the app, so a required split does not block start in the summary. Helper preparation makes the execution decision and performs its conversion-space check before target formatting. Input cases and limitations are defined in [Windows WIM Splitting](../windows/WINDOWS_WIM_SPLITTING.md#split-decision-and-input-scope).

Windows target selection uses physical external USB or positively identified removable SD whole disks (`diskX`) from the shared discovery snapshot. USB and SD targets use `<drive name> - <size> - diskX` in selection and summary. Built-in readers may report `Internal=true`; identified removable SD cards do not require enabling `AllowExternalDrives`. Windows does not enable the macOS Option-volume override. Media identification and current registry verification before handoff are defined in [USB Validation and Capacity](../usb/USB_VALIDATION_AND_CAPACITY.md#sd-identification-and-built-in-readers). The selected BIOS/UEFI mode controls the existing Windows workflow for either target kind; it does not guarantee that the destination firmware can boot from the selected card slot or reader.

Required USB/SD capacity is the selected source ISO's logical size plus 5%, rounded up to a byte. The UI presents the smallest fitting 2/4/8/16/32/64 GB (or larger doubling) class, while physical USB/SD validation uses the exact byte requirement. If the source size cannot be resolved, analysis alerts the user and applies the `16 GB` class with a `15_000_000_000`-byte threshold.

This source-based threshold does not account for solid-to-non-solid WIM expansion; [Windows WIM Capacity Limits](../usb/USB_VALIDATION_AND_CAPACITY.md#windows-wim-capacity-limits) distinguishes USB admission from temporary conversion space.

## Logging Contract

When Windows fallback runs, logs include:

- transition entry from macOS detection to Windows detection,
- parsed details (`family`, `service_pack`, `arch`, `isARM`),
- support gate summary (`is_supported`, `support_reason`, eligible-mode presence, `has_efi`),
- final boot capability summary (`detected`, `eligible`, family, architecture, workflow support),
- present and missing required BIOS/UEFI marker evidence,
- evidence list used for classification.
- source file size in bytes with resolution source when available,
- selected USB threshold in GB,
- explicit fallback log when source size is unavailable.

## Non-goals

- No release-channel marketing version extraction (`22H2`, `25H2`).
- No fallback based only on volume label when mounted metadata is unavailable.

## Update Trigger

Update this file when Windows detection heuristics, boot capability policy, current workflow support gate, display format, or handoff behavior changes.
