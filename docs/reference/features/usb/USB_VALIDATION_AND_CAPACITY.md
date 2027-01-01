# USB Validation and Capacity Contract

## Capacity Rules

Before installer recognition completes, required size in UI is unresolved (`-- GB`).

For every supported macOS, Linux, Windows, and manually selected raw-image workflow:

- the selected `.dmg`, `.iso`, `.cdr`, or `.img` file contributes its logical file size; a selected `.app` contributes the sum of regular-file sizes inside the bundle, without following symbolic links,
- the exact minimum is `ceil(source bytes × 105 / 100)`, using checked integer arithmetic,
- the UI shows the smallest decimal-GB class from `2`, `4`, `8`, `16`, `32`, `64`, and further doublings that is at least the exact minimum,
- target admission compares actual target bytes with the exact minimum, not the displayed class; an unreadable target capacity fails validation.

Source-size resolution runs off the main thread for `.app` bundles. Zero, unreadable, or unrepresentable source sizes use a documented fallback and trigger a user-facing alert. For macOS major version `>= 15`, the fallback is the `32 GB` class with a `28_000_000_000`-byte validation threshold. Older macOS, Linux, Windows, and manual raw-image workflows use the `16 GB` class with a `15_000_000_000`-byte threshold.

The hardware-requirement card continues to show the drive class. If an Option-selected volume is too small, its error card instead shows the exact required capacity in decimal GB rounded upward to one fractional digit; the byte threshold remains authoritative. Displayed drive capacities and this value use `LocalizedValueFormatter`.

Proceed must remain blocked until selected target passes validation.

### Windows WIM Capacity Limits

Windows target admission uses the selected ISO size, not the eventual file-copy and SWM output size. Solid-to-non-solid LZX conversion can expand `install.wim`, and the current threshold does not add a conversion-specific allowance or recalculate target capacity from the exported WIM. Passing ISO-size-plus-5% validation therefore does not guarantee that the converted payload fits the formatted target.

Temporary export space is a separate requirement on the app's temporary volume. The helper's estimated preflight, including its behavior when free capacity cannot be read, is defined in [Windows WIM Splitting](../windows/WINDOWS_WIM_SPLITTING.md#temporary-space-preflight). Neither target admission nor that estimate reserves disk space.

## macOS Target Selection and Formatting

Recognized macOS workflows use physical whole-disk (`diskX`) targets by default:
- target labels use `<drive name> - <size> - diskX` for USB and SD targets,
- APFS and other existing formats remain selectable,
- every non-PPC whole-disk target is passed to automatic GPT/HFS+ preparation with the `mac_USB` label,
- PPC remains a specialized whole-disk path and keeps its existing APM/HFS+ formatting.

Physical whole-disk targets are the shared base snapshot for every supported workflow, and their preparation starts independently when the analysis screen appears. The picker never uses mounted volumes as its default target source or exposes a target list before the initial snapshot is ready. A second macOS Option snapshot is prepared from the same physical-disk enumeration and adds only eligible mounted GPT/HFS+ volumes. Pressing or releasing Option switches between these prepared in-memory presentations immediately. Workflow eligibility changes and the periodic analysis-screen refresh may still trigger a new enumeration.

For standard `createinstallmedia`, restore-legacy (Lion/Mountain Lion), and Mavericks workflows, holding Option on the analysis screen enables a mixed target list:
- every physical `diskX` target remains in the list,
- eligible mounted HFS+ volumes from a GPT disk are inserted directly after their matching physical `diskX` target,
- APFS and other volumes from that disk are omitted,
- disks without an eligible GPT/HFS+ volume remain unchanged in the list,
- the physical-disk and mixed lists are prepared together, so pressing or releasing Option switches the presented list immediately without another disk enumeration,
- releasing Option always restores the physical-disk list; the mixed list is never latched,
- changing the presented list does not clear, replace, or hide the name of an already selected disk or volume,
- a selected eligible volume still skips automatic preformat when the user proceeds, even after Option is released.

The Option volume override applies to these three macOS workflow families. Restore-legacy and Mavericks do not require a `createinstallmedia` executable to qualify for it. An eligible selected volume is retained through handoff and skips whole-disk preparation; the existing restore pipeline erases that volume. Selecting a physical disk still uses GPT/HFS+ whole-disk preparation. PPC exposes and passes only physical `diskX` targets. If analysis changes to PPC while a volume was selected earlier, selection is normalized to its parent physical disk and PPC uses its dedicated APM/HFS+ formatting.

Linux, Windows, and manual raw-image workflows keep their existing physical whole-disk selection behavior.

## Physical Target Discovery and Refresh

The shared physical target snapshot is built as follows:

- use `diskutil list -plist physical` to obtain physical whole-disk identifiers, including cards in built-in SD readers,
- exclude every whole disk that the running system depends on (`USBSystemDiskProbe`: whole IOMedia above the devices mounted at `/` and `/System/Volumes/Data`, including an external disk macOS was started from); if that disk cannot be identified, the scan logs it and continues, and the helper still rejects such a target at start,
- read `diskutil info -plist /dev/diskX` for each candidate,
- bind info metadata to the requested `DeviceIdentifier` and require `WholeDisk=true` (the diskutil plist key, distinct from IOMedia's `Whole` registry property),
- include only external physical USB devices or confirmed removable SD cards, using the `USBTargetQualification` rules shared with the helper; both native SD and USB-connected built-in readers may report `Internal=true`,
- when `AllowExternalDrives` is disabled, exclude non-removable external USB disks,
- retain per-target identity and capacity evidence from the same scan for admission,
- sort targets by their `diskX` identifier.

This physical enumeration does not depend on a readable or mounted macOS volume. A connected USB or SD medium that macOS cannot mount can therefore still appear directly as a selectable whole-disk target.

### SD Identification and Built-in Readers

macUSB supports removable SD cards in built-in and external readers across macOS, Windows, Linux, and manual raw-image creation workflows. Identified removable SD cards are available independently of the external HDD/SSD support option.

Built-in readers are supported with native `Secure Digital` transport and with USB transport reported as `Internal=true`. Internal reader location and card removability are evaluated separately: admission requires positive SD identification and confirmed removable status.

SD identification uses the following system metadata:

| Identification method | Source and conditions |
| --- | --- |
| `Secure Digital` transport | Bound whole-disk `diskutil info` metadata or the nearest IOKit block-storage device's `Physical Interconnect`; matching ignores case and surrounding whitespace |
| System `SD.icns` icon | Current IOMedia or nearest block-storage device's `IOMediaIcon.IOBundleResourceFile`, together with USB transport in that registry probe |
| Apple SD-reader hardware identity | Nearest block-storage device's `Device Characteristics` with `Vendor Name=APPLE` and `Product Name=SD Card Reader`, together with USB transport; matching ignores case and surrounding whitespace |

The registry probe stops at the nearest block-storage device. Device display names, volume labels, and generic reader names do not establish SD identity. External readers exposing generic USB storage follow USB target qualification and retain the USB label. Internal USB readers require positive SD identification.

Scan qualification reads removable status from `RemovableMedia`, then `Removable`, then the current same-identity registry media property when the preceding field is absent. Cards qualify only with confirmed removable status, including when external HDD/SSD support is enabled. Internal fixed disks, virtual devices, and unsupported registry transports remain excluded.

Identified SD cards use the same target label as USB drives and do not display the USB 2.0 warning. SD classification is retained through whole-disk selection, Option-volume selection, selection normalization, and PPC handoff.

SD targets use the existing source-specific creation workflows. macOS workflows support whole-disk preparation and eligible GPT/HFS+ volumes selected through Option. Linux, Windows, and manual raw-image workflows use physical whole disks. Boot compatibility is determined by the source image and the destination computer's firmware and reader support.

Before Continue passes an SD target to the installation summary, the current physical-parent registry probe must confirm `mediaKind=sdCard`, `removable=true`, and the expected device identity. Capacity validation also applies. Classification from `diskutil` alone does not replace this final registry check.

Mounted SD volumes qualify for the macOS Option override when their verified SD parent and mounted-volume GPT/HFS+/removable checks pass. These volumes are accepted with internal status when attached through a qualified built-in SD reader.

### Refresh and Admission Evidence

The analysis screen starts discovery when it appears or the app becomes active. Its `0.5 s` UI tick still updates Option state, but physical discovery is throttled to at most once every `2.5 s` while the screen is visible and the app is active. Refreshes are serialized per analysis owner; duplicate requests are skipped instead of queued. Hiding the screen, navigating to installation, or deactivating the app cancels its current discovery. Workflow-state changes may request a refresh through the same throttle.

Read-only discovery commands share a single active subprocess slot. stdout and stderr are drained together with nonblocking reads while the child runs, retaining at most `4 MiB` per stream. Queries have a `5 s` deadline, then a `0.5 s` termination grace before SIGKILL and another bounded cleanup period. If exit cannot be observed, the child keeps the slot and further commands are rejected until Foundation observes/reaps exit. These bounds cover the child execution and stream-draining path; a kernel operation blocking process launch or mounted-volume metadata cannot be forcibly completed by this userspace policy.

The analysis-only `USBTargetDiscoveryService` returns a structured result: complete (including a valid empty list), partial with device-specific issues, failed enumeration with a process/parsing/data category, runner busy, or normal cancellation. Per-query failures distinguish timeout, output limit, launch/read failure and exit status. Existing `USBDriveLogic` entry points used outside analysis retain their prior behavior.

`AnalysisUSBDiscoveryState` separates activity (idle, checking, waiting, suspended) from the outcome and the last presentation snapshot. Each target has separate identity/capacity evidence; `USBTargetReadiness` distinguishes no selection, unresolved requirement, unverified, insufficient known capacity and ready. The compatibility capacity Boolean properties are derived from this state. Unknown capacity is never zero or a confirmed insufficient-space result.

A routine refresh retains current evidence and never clears selection or replaces the list with a spinner. Each successful target-specific identity/capacity read records monotonic uptime in its verification evidence; scan starts, other targets and final identity-only publication checks cannot renew that timestamp. Evidence is fresh for less than `20 s`. The existing `0.5 s` UI tick checks its age before the running-worker and occupied-runner guards, so a prolonged scan or blocked subprocess slot revokes readiness without another command loop. Twenty seconds allows several sequential queries with a `5 s` individual deadline plus scheduling/cleanup headroom; it is an admission freshness limit, not a deadline for the full scan. A larger or stalled scan can exceed it and safely block Continue until fresh evidence arrives. The handoff property independently checks the same age, and Continue retains its exact read-only identity/capacity verification.

Uncertain same-identity reads retain the last successful confirmation time without restoring failed capacity evidence; failures still block admission immediately, and prolonged uncertainty uses the availability card once that last confirmation expires. A failed whole enumeration likewise retains the presentation and its confirmation age. Expired confirmation retains the selected row and presentation but blocks Continue with `confirmationExpired`, never a claimed disconnection. The compact availability card appears above the destructive warning and uses the same warning surface, orange icon, title, and description, icon size and centered row alignment; both use symmetric contextual-card motion. The destructive warning remains visible whenever a target is selected, including application inactivity, rechecking and unavailable or expired evidence, except when readiness confirms insufficient capacity. A selected whole disk or Option volume with insufficient capacity shows only the capacity error instead of the destructive warning. For an Option-selected volume, the destructive warning names the volume as the erased target and states that other volumes on its drive are not changed; whole-disk selections keep the drive-wide warning. Activity and readiness govern Continue availability independently of this warning; clearing the selection removes it. The generic discovery notice is suppressed for this selected-target condition. A successful scan of the same identity restores readiness automatically when capacity still fits; a changed identity remains blocked until deliberate reselection. Partial reads that cannot establish absence retain the selected row with failed admission evidence; a confirmed absence removes it. A failure to read one device does not discard independently verified targets: a selected target with known sufficient capacity can proceed despite another device's failure. A failed or malformed whole enumeration retains the previous presentation but invalidates its admission evidence. Returning to the screen or activating the application obtains new evidence; lifecycle cancellation is neutral, not a drive failure. Preference changes invalidate old-policy evidence and discard in-flight results captured with a different `AllowExternalDrives` value. Turning external drive support off blocks Continue at once; the first snapshot captured under the new policy removes excluded drives and clears a selection it no longer contains to `noSelection`, without the missing-target notice, because the drive was not disconnected.

New unreadable entries are shown only when current same-identity registry evidence independently confirms an external physical USB storage device or a removable SD card at that BSD name. SD registry evidence may use native transport, a USB SD icon, or the USB Apple hardware-pair match described above; a cached name or `diskX` identifier is insufficient to discover a new row. The previously selected row may be retained during an uncertain read, with failed admission evidence as described above. Non-removable USB devices still follow `AllowExternalDrives`; SD cards always require confirmed removable media. If an uncertain query cannot establish a supported type independently, the candidate is omitted and logged as a partial issue. Ordinary exclusions such as an unclassified internal USB device or a virtual device do not create a discovery error. Confirmed USB/SD media with unreadable required data remains visible as unavailable. Registry entry identities are sampled before/after info reads and again before snapshot publication; volumes also carry their own current registry identity bound to that physical parent. Reuse of a BSD name with a different identity cannot automatically reauthorize a selection.

Whole-disk and Option-volume capacity come from current scan metadata; missing, invalid or nonpositive bytes block admission with a read/data reason. Eligible GPT/HFS+ mounted volumes are prepared without another diskutil query. Mounted-volume metadata failures remain explicit, and physical targets remain independently usable. Workflow changes normalize a volume only to its own physical parent. A missing target is removed from the list and is never recreated from cache or replaced by another disk.

Errors add a contextual warning card in the existing USB section, styled like the destructive warning with matching typography, colors and icon sizing. Inline discovery and availability cards contain no retry button; periodic discovery handles recovery automatically. A verified-alternative hint appears only when a current target actually has known sufficient capacity. A deliberate attempt to select an unavailable target opens an app-icon NSAlert with a specific localized explanation, Check Again and Close. Automatic loss of selected-target readiness only blocks Continue and updates the card/log; it never opens that alert. Successful checking clears the error presentation and restores readiness with the same selection when its identity remains valid. Selecting a replacement identity requires deliberate reselection. The handoff property rechecks admission against the current snapshot, preference and exact byte requirement. Continue additionally performs an asynchronous read-only registry identity/capacity check (and fresh GPT/HFS+ volume checks for Option targets), without a subprocess or normal-flow prompt. Failure to establish media continuity during Continue raises an interruption alert. Repeated Continue actions share one owned request; stale selection/source/lifecycle callbacks are discarded. Thus a retained presentation alone cannot hand off a disconnected, replaced or unreadable target even if another child is holding the runner slot. The selector is an AppKit pop-up button (`AnalysisUSBTargetPopUpButton`), which sends its action for every choice. While the selection is unavailable, choosing the same failed row again therefore reaches the alert path; otherwise choosing the current row changes nothing.

The final handoff check updates the selected target's evidence as well as its readiness. A failed check therefore remains blocked on deliberate reselection until a successful new read replaces that evidence; a known capacity change is retained as a byte value rather than a generic error.

Application inactivity and screen hiding retain a separate presentation of the last discovery outcome and selected-target readiness. Capacity errors (for whole disks and Option volumes), destructive warnings, discovery errors, unavailable picker labels, verified-alternative hints and the empty-catalog card therefore do not switch solely because lifecycle cancellation revokes admission. Continue is still blocked immediately, cancelled callbacks remain invalid, and evidence timestamps are not renewed. On activation, this presentation stays visible until the first complete, partial or failed scan result; an unchanged successful result produces no message change. If checking cannot finish, the existing active UI tick ends the presentation grace after `20 s` from resumption and surfaces the current uncertainty. Time spent inactive does not consume this presentation grace or extend admission freshness. Deliberate selection, a changed target identity/capacity requirement or external-drive preference ends the retained presentation immediately. A confirmed removal, replacement, capacity change or read failure updates messages through the normal scan-result rules.

Repeated requests are skipped rather than queued. While an owned child remains in the shared runner slot, the UI shows a waiting state; normal periodic ticks resume checking after the slot is released. Cancelled generations cannot overwrite current state. IOKit parent traversal owns a separate retained starting reference and releases every acquired ancestor on all return paths.

The Option presentation additionally reads mounted, non-network volumes and keeps only volumes that:

- belong to a physical USB or SD whole disk from the shared snapshot,
- use a GPT partition scheme,
- use HFS+,
- satisfy the same removable/external-drive preference policy; a verified SD volume requires `volumeIsRemovable=true` even when external hard drives are enabled, and may report `volumeIsInternal=true`.

Missing required mounted-volume metadata leaves an otherwise eligible row unavailable rather than authorizing it. Internal mounted volumes from a non-SD parent are excluded.

UI rules:
- after supported macOS recognition completes, the hardware-requirement card adds an Option (⌥) hint when the workflow supports volume selection and the current presentation snapshot contains at least one eligible GPT/HFS+ volume with valid identity/capacity metadata; physical disks and unavailable volume rows do not trigger it,
- the hint uses the same bullet styling as the other hardware requirements and symmetric contextual motion; it follows the retained lifecycle presentation and remains independent of whether Option is currently held,
- while the initial target snapshot is being prepared, analysis UI shows the neutral waiting state,
- when at least one physical USB or SD target is present but source recognition is still pending, the neutral waiting card remains visible instead of target-selection controls,
- when the current presentation is empty and the snapshot has no issues, the UI shows `Nie wykryto nośnika USB` as a neutral card styled like the waiting card, because a missing drive is an expected state; discovery failures use the warning card and insufficient capacity uses the error card. This existing localized wording also covers an empty USB/SD catalog and the loss of the only selected target,
- physical USB and SD targets use `<drive name> - <size> - diskX`; without a reported name the label is `<size> - diskX`,
- the drive name joins the vendor and product strings of the storage device in the current registry entry, without repeating a vendor the product already starts with; when the product is missing, it uses the diskutil `MediaName`, then the vendor,
- Option-selected HFS+ volumes use `<volume name> (<drive name>) - <size> - diskXsY`,
- unavailable targets show the localized unavailable label in place of the size,
- target labels never show the USB standard or an SD marker; the detected USB standard appears only as the USB 2.0 warning card in the installation summary, and diagnostic logs keep both values,
- the installation summary shows the same target label as the picker,
- releasing Option restores the physical presentation; if an eligible volume remains selected, the picker keeps that one selected-volume entry visible until the selection changes,
- when workflow routing changes to PPC, any selected volume is normalized to its parent physical `diskX` target; restore-legacy and Mavericks retain eligible volume selections.

In PPC flow, specialized target formatting behavior must not be forced through standard assumptions.

## Source Drive Exclusion

The disk that stores the selected source file can't be a target, because creating media erases it. `USBSourceMediaProbe` resolves the selected file (`.dmg`, `.iso`, `.cdr`, `.img`, or `.app`) with `statfs` and walks the I/O Registry ancestors of its device, as `USBSystemDiskProbe` does for the running system, collecting every whole IOMedia registry ID and BSD name. An APFS volume therefore resolves to both its synthesized container and the physical store disk. When the path is inside a mounted disk image, the probe follows the image's backing file, published by the DiskImages drivers as `DiskImageURL`, `image-path`, or the virtual interface location path, and resolves that file in turn (at most 8 paths). It starts no subprocess. A path whose device can't be read contributes nothing and is logged as unresolved.

The probe runs off the main thread when the selected source changes and again with every target scan, so a reconnected disk is matched with its current registry identity. Only targets in the discovery list can match, so the exclusion applies when the source is on an external USB or SD medium that discovery offers. A target is blocked when its whole-disk BSD name, or the parent registry identity of its verification evidence, belongs to the source result; Option volumes of that disk are blocked with it.

Presentation and selection:
- the blocked row stays in the list in the disabled text color, with the suffix `analysis.usb.source_drive.label` after its usual label,
- choosing it keeps the current selection and opens an app-icon warning NSAlert with `analysis.usb.source_drive.title`, `analysis.usb.source_drive.message`, and the OK button `analysis.action.ok`,
- if a probe result blocks the current selection, the selection is cleared and logged without an alert,
- `selectedDriveForInstallation` returns no target for a blocked drive, and the Continue handoff check re-resolves the source drive and stops when the selected target stores the source.

The helper repeats this check at admission; see Helper Target Eligibility.

## Helper Target Eligibility

The privileged helper repeats the target qualification in `HelperTargetEligibility.swift` before USB admission creates the target monitor; a rejected request reaches no formatting or write step. It uses the same shared code as discovery (`USBSystemDiskProbe`, `USBDiscoveryRegistryProbe`, `USBTargetQualification`), so it accepts exactly the disk types discovery can offer. The helper:

- binds the request to the whole-disk IOMedia with the request's registry entry ID and BSD name,
- rejects any whole disk that the running system depends on, and fails closed when that disk cannot be identified,
- accepts the disk when current registry evidence confirms external USB or removable SD media; otherwise it reads `diskutil info` for the same whole disk (bounded to 10 s), re-reads the registry identity, and applies the same `diskutil` confirmation and SD removable policy as discovery,
- rejects internal fixed disks, synthesized APFS containers, disk images and other virtual media.

The `AllowExternalDrives` preference remains an app policy. A rejection is logged by the helper with its evidence and answered with `macUSB.target` code `406`; the app reports its existing incompatible-request error.

After eligibility, `HelperTargetSourceSeparation.swift` resolves every source path in the request (`sourceAppPath`, `originalImagePath`, `windowsMountedSourcePath`) with the shared `USBSourceMediaProbe`, following mounted disk images to the files that back them. When any path resolves to the target's registry identity or whole-disk BSD name, the helper logs the source path and answers with `macUSB.target` code `423` before the target monitor starts; the app stops the start and shows `creator.error.source_on_target`. A path the helper cannot resolve is logged as unresolved and does not reject the request.

## Logging and Diagnostics

Analysis-screen target discovery, selection, and capacity-validation diagnostics use English `AppLogging` lines with the `USB` stage and the recognized workflow suffix (`MACOS`, `PPC`, `WINDOWS`, `LINUX`, or `RAW`). Before a workflow is known, the base `USB` stage is used.

Validation logs should include:
- computed required threshold,
- selected target capacity,
- final validation decision and block reason.

Source-drive resolution logs the source file name, whole disks, registry identities, names of unresolved sources and blocked targets whenever the result changes; a deliberate attempt to choose the blocked target, an automatic clearing and a blocked handoff are logged separately. Selecting a different whole disk or volume logs one capacity-validation result with target kind and identifier, required and actual bytes, and whether the target meets the requirement. An unreadable capacity is logged as unverified, with the read failure as the reason. Periodic refreshes only log readiness transitions rather than repeating unchanged selection validation.

Discovery logs the first snapshot and meaningful changes to ordered physical and Option lists, including target labels/URLs, identity, exact capacity, partition/format, qualification and per-device issues. Comparison excludes evidence timestamps, scan generation, PID and duration. Connect/disconnect, identity/capacity changes, readiness loss/recovery, preference changes, cancellation/resumption, manual retry and Continue verification remain observable. Unchanged successful scans, routine scan starts, individual query successes and ordinary subprocess-slot cleanup are silent. The 60-second periodic replay is removed.

Internal/virtual-media rejection and target qualification diagnostics include the resolved media kind, removable status and current registry type evidence (transport, location, SD icon, hardware vendor/product and Apple SD-reader match). These fields distinguish an internal USB SD-reader classification failure from fixed internal storage without logging a hardware serial number.

Failures retain command/arguments, device, generation, duration, category, exit status and bounded output; termination escalation and retained-slot recovery remain diagnostic events. PID is excluded from process-event signatures. Identical persistent errors are suppressed until change/recovery, with the suppressed count attached to that transition. A successful query logs only recovery from its own error; manual retry explicitly emits bounded query diagnostics and a result even when unchanged. Tool snippets retain at most 2 KiB per stream within the existing 4 MiB capture limit. Per-analysis history remains bounded to 256 keys plus one semantic snapshot comparison. Readiness loss and recovery include required bytes and prior/new decisions.

Issue #128's observed watchdog panic motivated investigation; neither PR #129 nor these admission/diagnostic changes establish its cause or a confirmed system-panic fix.

## Update Trigger

Update when thresholds, generation split, target-selection policy, source-drive exclusion, or preformat eligibility changes.

## Physical continuity

USBTargetMonitor binds an attempt UUID to a whole IOMedia registry ID. It arms a termination notification and checks again after draining the iterator. A scoped Option target also requires its exact mount root, BSD child, registry ID and physical ancestor. No label, reader, path or reconnected device can supply replacement evidence. Whole-media entry replacement during repartitioning fails closed and needs hardware validation.
