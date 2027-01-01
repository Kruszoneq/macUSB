# macUSB Downloader Reference

This document describes the runtime behavior, UI contract, and technical pipeline of the macUSB downloader module.

Scope note:
- This file is focused on downloader behavior only.
- Process/commit rules are in `docs/AGENTS.md`.
- Global runtime documentation map is in `docs/reference/README.md`.

## Table of Contents
1. [Purpose and Scope](#1-purpose-and-scope)
2. [Top Rules and Invariants](#2-top-rules-and-invariants)
3. [Architecture Overview](#3-architecture-overview)
4. [Data Model and State](#4-data-model-and-state)
5. [Discovery Flow (Apple Catalog)](#5-discovery-flow-apple-catalog)
6. [Production Download Flow (Catalina to Golden Gate)](#6-production-download-flow-catalina-to-golden-gate)
7. [Verification Strategy](#7-verification-strategy)
8. [Helper Integration](#8-helper-integration)
9. [UI Contract](#9-ui-contract)
10. [Error Handling and Partial Success](#10-error-handling-and-partial-success)
11. [DEBUG Behavior](#11-debug-behavior)
12. [Logging and Diagnostics](#12-logging-and-diagnostics)
13. [File Structure](#13-file-structure)
14. [Cross-Feature Safety Checklist](#14-cross-feature-safety-checklist)
15. [How to Extend Beyond Current Scope](#15-how-to-extend-beyond-current-scope)
16. [IPSW Mode](#16-ipsw-mode)

---

## 1. Purpose and Scope

Downloader provides:
- official macOS/OS X installer discovery from Apple sources,
- staged download/verify/build flow,
- final installer `.app` creation and target placement, with optional conversion to a user-selected `.dmg` destination,
- an IPSW mode that downloads, verifies, and saves Apple restore files instead of installers, described in [IPSW Mode](#16-ipsw-mode),
- deterministic temp cleanup and end-state summary.

Current production scope:
- full download pipeline is enabled for selected Catalina, Big Sur, Monterey, Ventura, Sonoma, Sequoia, Tahoe, and Golden Gate entries,
- full download pipeline is enabled for Sierra and older official Apple Support installers distributed as `.dmg`,
- discovery includes broad Apple-official stable entries across families,
- discovery always includes Apple Public Beta catalogs for the current macOS families supported by discovery, while beta entries remain hidden by default.

---

## 2. Top Rules and Invariants

- Do not modify USB creation logic while working on downloader.
- Do not modify analysis logic while working on downloader.
- Downloader network sources must stay Apple-official allowlisted endpoints.
- Discovery runs on entering downloader window, not at app startup.
- Downloader UI must remain stylistically aligned with app design system.
- Final cleanup stage must be explicit and ordered as the last stage before summary.
- The downloader window is a protected operation from presentation until full close, regardless of discovery, download, failure, cancellation, or summary state.
- Opening the downloader locks language changes for the current main flow.

---

## 3. Architecture Overview

Downloader split:
- Coordinator:
  - `MacOSDownloaderWindowManager` manages sheet presentation and lifecycle.
- UI:
  - window shell, list view, process view, summary view.
- Logic:
  - discovery, download, verification, assembly, cleanup.
- Helper bridge:
  - `Modern` assembly and final privileged cleanup over XPC.

Runtime orchestration:
- `MacOSDownloaderWindowShellView` owns:
  - `MacOSDownloaderLogic` for discovery,
  - `MontereyDownloadFlowModel` for staged download pipeline (Catalina through Golden Gate scope).

---

## 4. Data Model and State

Core models:
- `MacOSInstallerEntry`
  - identity, family, catalog name, version, build, source URL, optional product ID, release channel, source catalog URL, compatible Mac model identifiers, the model-specific flag, and the `isDownloaded` discovery snapshot; `isRestoreImage` identifies an entry whose source URL is an `.ipsw` file.
- `MacOSDownloadKind`
  - `installer` or `restoreImage`; the active kind of the downloader window.
- `MacOSInstallerReleaseChannel`
  - `stable` or `publicBeta`.
- `MacOSInstallerFamilyGroup`
  - grouped installer entries by system family.
- `DownloaderDiscoveryState`
  - `idle`, `loading`, `loaded`, `failed`, `cancelled`.
- `DownloadManifest`
  - product ID, system identity, package list, total expected bytes.
- `DownloadManifestItem`
  - package name, URL, expected size, digest metadata, optional `integrityDataURL`.

Process runtime state:
- `DownloadSessionState`
  - `idle`, `running`, `completed`, `failed`, `cancelled`.
- Stages:
  - `connection`, `downloading`, `verifying`, `buildingInstaller`, optional `creatingDiskImage`, `savingRestoreImage` (IPSW only), `cleanup`.
- Disk image output configuration:
  - session-only enablement,
  - a `MacOSDownloadDestination` with the output URL chosen in the save panel and whether replacing an existing file was confirmed there; IPSW output uses the same type,
  - final DMG and retained-source URLs for success and partial-success summaries.

---

## 5. Discovery Flow (Apple Catalog)

Discovery pipeline (`MacOSCatalogService`, orchestrated by `MacOSDownloaderLogic`):
1. On opening the downloader, inspect direct installer `.app` bundles in `/Applications` once and retain the resulting identities for the lifetime of that downloader window:
  - accept names beginning with `Install macOS`, `Install OS X`, or `Install Mac OS X`,
  - require a valid bundle plist and installer payload,
  - inspect each candidate sequentially outside the main thread,
  - mount only its own `SharedSupport.dmg` or `InstallESD.dmg` using read-only, no-browse, no-verify options,
  - read version/build metadata in order from MobileAsset, direct `SystemVersion.plist`, `OSInstall.mpkg/Distribution`, and a nested Finder-hidden `BaseSystem.dmg`,
  - check canonical metadata paths first and enumerate each mounted image at most once when fallbacks are needed,
  - treat failure of one metadata source as non-fatal and continue to the next independent source, while still propagating cancellation immediately,
  - detach nested images before parent images using a standard retry followed by forced detach,
  - report detach exhaustion as a discovery failure for that candidate and retain the temporary directory rather than removing an active mount point,
  - remove unique temporary mount and metadata-extraction directories only after all owned images are confirmed detached.
2. Download the merged stable Apple catalog for macOS 27, 26, and 15 and the corresponding Public Beta catalogs from `swscan.apple.com` on every discovery.
3. Parse InstallAssistant candidates from products metadata.
4. Parse `.dist` metadata from Apple distribution hosts, including the hardware identifiers accepted by the distribution install check: `supportedDeviceIDs` (Apple silicon `hw.target`) and `supportedBoardIDs` in modern distributions, or `boardIds` in older ones.
5. Treat the source catalog as the release-channel authority: entries from the stable catalog are stable, while entries unique to Public Beta catalogs are Public Beta regardless of prerelease wording in distribution metadata; when the same product ID is present in both channels, the stable catalog takes precedence.
6. Deduplicate by normalized identity within each release channel and across overlapping Public Beta catalogs.
7. Mark an entry as model-specific when it lists compatible model identifiers and their count is less than half of the broadest identifier list in the same family; entries without readable identifiers are treated as general.
8. Enrich legacy official entries from Apple Support list.
9. Probe installer sizes (catalog-prefill + network probe fallback).
10. Match the retained local installer identities to catalog entries by normalized exact version and build; when the catalog build is `N/A`, use exact version as the fallback.
11. Remove prerelease suffixes from family names so beta entries share the stable family section and icon; canonicalize Golden Gate entries under the `macOS Golden Gate` family.
12. Group by family and sort newest-first; for equal versions, general entries precede model-specific entries, and stable precedes Public Beta for equal builds.

Discovery UX contract:
- starts automatically on entering downloader window,
- always discovers stable and Public Beta entries together,
- starts with Public Beta visibility disabled whenever the downloader window is opened,
- changes to the beta visibility option immediately and smoothly refilter the retained discovery results while the options sheet remains open, without rerunning Apple catalog or local-installer discovery,
- manual refresh checks all stable and Public Beta catalogs while reusing the retained local-installer snapshot,
- inline progress panel is shown in list area,
- cancel is available during scanning,
- after completion panel transitions out and list appears,
- failure of any requested catalog uses the standard discovery failure screen without silently falling back to fewer channels.
- failure to enumerate `/Applications` is non-blocking and leaves the Apple list available without local badges,
- valid local installers absent from the active catalog are logged but do not affect the list,
- installer payloads whose version or build cannot be read are summarized in one app-icon alert, presented at most once per app runtime.

---

## 6. Production Download Flow (Sierra and Older + Catalina to Golden Gate)

Production pipeline (`MontereyDownloadFlowModel`) uses three compatible distribution modes:
- `Modern`: Big Sur, Monterey, Ventura, Sonoma, Sequoia, Tahoe, Golden Gate (`InstallAssistant.pkg -> .app`).
- `Legacy`: High Sierra, Mojave, Catalina (`InstallAssistantAuto.pkg` + `RecoveryHDMetaDmg.pkg` + `InstallESDDmg.pkg`).
- `Oldest`: Sierra and older Apple Support downloads (`.dmg -> .pkg -> .app`), with Yosemite/El Capitan/Sierra routed through helper-based `installer`.

Both modes share the same staged UI and runtime skeleton:
1. Connection / preflight
  - fetch the real manifest for the selected supported entry from the catalog URL retained during discovery,
  - without disk image output, validate temporary disk capacity against 250% of total expected installer bytes,
  - with disk image output, additionally require 105% on the selected destination volume; combine both requirements when the destination and temporary directory share a volume,
  - validate the selected destination directory before creating session directories or downloading payloads.
2. Sequential file download
  - one file at a time,
  - progress %, speed sampling, transferred bytes text; the percentage and the transferred and total sizes all cover every file of the manifest, not the current file,
  - remaining time: every speed sample (at least 2 seconds apart) adds its interval and transferred bytes to running totals for the whole download stage; once the sampled time reaches 5 seconds, each new sample sets the remaining time to the remaining bytes of all files divided by the average speed of these totals; the estimate is cleared while waiting for a reconnect and returns with the next sample, and reconnect waits and resumed offsets stay outside the totals,
  - staged under `macUSB_temp/downloads/<session_id>/payload`,
  - a transfer that fails with a `URLError` carrying `downloadTaskResumeData` continues on the next attempt (after a reconnect wait or a backoff retry) through `downloadTask(withResumeData:)` from the transferred offset,
  - errors without resume data (such as an HTTP status or file write failure) restart the file from the beginning; speed sampling restarts after a reconnect or resume; verification is unchanged.
  - each file allows three failed attempts without progress: a failed attempt counts only when the file did not get past the furthest byte received in earlier attempts, so interruptions after which the transfer moved forward (for example repeated network changes during one large file) do not end the download; reaching the limit ends the download with the last attempt's error, and a reconnect wait longer than 60 seconds still fails immediately.
  - URLSession keeps the transferred part of a file stopped with resume data as `CFNetworkDownload_*.tmp` directly in the user's temporary directory, outside the session folder; the file name is read from the `NSURLSessionResumeInfoTempFileName` entry of the resume data (a keyed archive stored under the literal `NSKeyedArchiveRootObjectKey` key, or a plain property list on older systems),
  - stopping the workflow cancels the transfer with `cancel(byProducingResumeData:)`, so the cancellation error also names its partial file,
  - the retry loop (`MacOSDownloadPartialFileCleanup.swift`) removes the partial file on every exit other than a completed transfer (cancellation, including during a reconnect wait or backoff, reconnect timeout, the failure limit) and removes an earlier partial file when the next attempt does not continue it; only a regular file whose name starts with `CFNetworkDownload_` and which lies directly in the temporary directory is removed, because that directory is shared with the user's other apps; a transfer stopped without resume data (for example cancelled before the server responds, or from a server without range support) leaves a partial file that cannot be identified,
  - URLSession does not remove the received file after `didFinishDownloadingTo` returns, so the transfer delegate removes it when the response status is outside 2xx or moving it to the session payload folder fails.
3. File verification
  - size validation for each file,
  - IntegrityData/chunklist verification when available,
  - package signature verification (`pkgutil`) for downloaded `.pkg` files.
4. Installer build and move
  - `Legacy`: in-app assembly (without root) using `pkgutil --expand-full` + `hdiutil attach` and SharedSupport composition,
  - `Modern`: helper-based `InstallAssistant.pkg -> .app` from the helper's private copy of the package after a helper-side Apple signature check (see [Helper-side package verification](#helper-side-package-verification)), plus final reassignment of installer `.app` ownership to the requesting user before cleanup,
  - `Oldest` (`10.10 Yosemite`, `10.11 El Capitan`, `10.12 Sierra`): helper mounts its private copy of the source `.dmg`, resolves the embedded installer `.pkg`, checks its Apple signature, installs it with Apple `installer` on a temporary writable HFS+ target using `CM_BUILD=CM_BUILD`, and copies final `.app` to `/Applications`,
  - `Oldest` (`10.7` to `10.9`): in-app path mounts `.dmg`, extracts installer `.pkg`, expands package (`pkgutil --expand`), extracts `Payload` (`cpio` with compression fallback), and moves final `.app` to `/Applications`,
  - final installer is placed in `/Applications`.
5. Optional disk image creation
  - move the completed `.app` into a session staging directory without copying it,
  - create an uncompressed read-only `UDRO` image through app-side `/usr/bin/hdiutil`,
  - suggested names use `<family> <version>.dmg`, Public Beta names append ` Beta`, and the mounted volume always uses this name without the extension,
  - build the image under a hidden temporary name in the destination folder, then move it into place; an existing file is replaced only when the save panel confirmed it, otherwise the name gets a numeric suffix such as ` (2)`,
  - remove the source `.app` only after a valid DMG is finalized,
  - restore the `.app` and remove partial image output after cancellation or image-creation failure,
  - report partial success when the DMG is ready but source-app removal cannot be completed.
6. Final cleanup
  - dedicated helper-side cleanup of session temp directory,
  - executed as last stage before summary.

Power management contract during production download flow:
- idle sleep is blocked for the full runtime of one download session,
- activation starts when download workflow starts (`running` state),
- release is guaranteed on every terminal path: success, failure, or cancellation.
- activation and release diagnostics use the selected `DOWNLOADER_MODERN`, `DOWNLOADER_LEGACY`, `DOWNLOADER_OLDEST`, or `DOWNLOADER_IPSW` label and an English reason.

Summary:
- shows transfer, average speed, duration, and output file name,
- exposes Finder shortcut that reveals and selects the created `.app` or `.dmg` output when available (fallback: open destination folder),
- exposes an adjacent icon action that hands the final `.app` or `.dmg` path into analysis flow, triggers analysis automatically, and closes downloader window,
- includes destination path and temporary-files cleanup status in dedicated summary rows.

---

## 7. Verification Strategy

Per-file verification order:
1. local presence and exact size check,
2. for `Oldest` (`10.7` to `10.12`) `.dmg` payloads: verify reference SHA-256 from `DownloadChecksums.json`,
3. for `Oldest` (`10.7` to `10.12`) `.dmg` payloads: mount image and verify embedded `.pkg` signature (`pkgutil --check-signature`),
4. for non-`Oldest` payloads: package signature check (`pkgutil`) for `.pkg` files,
5. for non-`Oldest` payloads: IntegrityData chunklist validation (`SHA-256` per chunk) when available.
6. High Sierra (`10.13`) fallback: when `IntegrityDataURL` is missing for legacy payloads (`InstallAssistantAuto.pkg`, `RecoveryHDMetaDmg.pkg`, `InstallESDDmg.pkg`), verify per-file SHA-256 against references from `DownloadChecksums.json`.

`Oldest` specific rule:
- for `.dmg` installers in `10.7` to `10.12`, the verification flow intentionally stops after reference SHA-256 and embedded package-signature validation (no IntegrityData checks).
- this `Oldest` flow is separate and not affected by `Modern/Legacy` verification rules.

Legacy exception:
- for OS X Lion (10.7) and OS X Mountain Lion (10.8), expired-but-Apple-signed package certificates are accepted for `.dmg` embedded installer packages.

Design intent:
- strict integrity for downloaded payload via file size + IntegrityData where available,
- package-signature confirmation for package payloads,
- no final `.app` build validation step.

IPSW files use the separate verification described in [IPSW Mode](#16-ipsw-mode).

### Helper-side package verification

The checks above run in the app, without privileges, on files in the user-writable session folder. Before the helper installs anything as root, it works only with its own copy, which processes of the logged-in user cannot change, and checks that copy again. This applies to the two helper assembly paths: `Modern` and `Oldest` 10.10 to 10.12. The in-app paths (`Legacy`, `Oldest` 10.7 to 10.9) run without root and are unchanged.

1. Request check: the request must come from the session owner and name only files of that session (see [Request and path rules](#request-and-path-rules)).
2. Private work directory: the helper prepares `macUSB_downloader_work/<attempt UUID>` inside its own temporary directory (for the root daemon a `root:wheel` 0700 folder under `/private/var/folders`) through `HelperPrivateWorkDirectory`, with the same location checks as the standard USB workflow. Entries left by an interrupted earlier assembly are removed at that point; disk images still mounted there are detached with `hdiutil detach -force` first.
3. Private copy: the downloaded `InstallAssistant.pkg` or `.dmg` is opened without following symbolic links and must be a regular file. On APFS the helper clones it (`fclonefileat`): the clone is created instantly, shares data blocks with the original and uses no extra space, and later writes to the original through its path, an open descriptor or a hard link do not reach it. Where cloning is not supported (`ENOTSUP` or `EXDEV`), the helper copies the data from the same open descriptor into a new file instead, which uses extra space equal to the file size. The copy keeps the file name, belongs to the helper's user with mode 0600, has a single link, and must have the size of the source.
4. Signature check: the helper runs `pkgutil --check-signature` and accepts only exit status 0 with `Status: signed Apple Software`. Developer ID packages of other vendors and unsigned packages are refused. `Modern` checks the copied `InstallAssistant.pkg`; `Oldest` checks the installer package inside the mounted copy of the image. The expired Apple certificate exception (10.7 and 10.8) belongs to the in-app path only.
5. Use of the copy: `installer -pkg` receives only the private copy (`Modern`) or the package on the mounted private copy (`Oldest`). The `Oldest` source mount point, working image, and its mount point also live in the private work directory.
6. Removal: the private work directory is removed after every assembly result (success, failure, cancellation). A failed removal is logged, and the next assembly removes what is left.

The checks run within the existing first assembly status (`Przygotowywanie aplikacji instalatora...`); progress statuses and the stage sequence are unchanged.

A refused file or request ends assembly with `success=false`, an English technical `errorMessage`, and `errorKey` set to `downloader.assembly.error.security_check_failed`. Ordinary I/O failures, such as missing free space for a copy, keep the regular assembly failure description and no `errorKey`.

---

## 8. Helper Integration

Downloader uses dedicated helper operations:
- Assembly:
  - request type: `DownloaderAssemblyRequestPayload`,
  - progress: `DownloaderAssemblyProgressPayload`,
  - result: `DownloaderAssemblyResultPayload`.
- Final cleanup:
  - request type: `DownloaderCleanupRequestPayload`,
  - result: `DownloaderCleanupResultPayload`.

Helper responsibilities in downloader flow:
- check the request origin and paths before any work,
- build installer `.app` from its private, signature-checked copy of `InstallAssistant.pkg` for `Modern` workflow,
- build installer `.app` from its private copy of the Yosemite/El Capitan/Sierra `.dmg` by running Apple `installer` with `CM_BUILD=CM_BUILD` on a helper-owned staging volume,
- perform final privileged cleanup of the session temp directory, limited to the connection user's own session folder.

The helper's `.dist` assembly branch, which the app does not request, exists only in Debug helper builds and has no private copy or helper-side signature check. A Release helper refuses a `.dist` request as a rejected request (`Request rejected: .dist assembly is available only in Debug builds.`).

### Request and path rules

- `requesterUID` must equal the effective user of the XPC connection (`NSXPCConnection.effectiveUserIdentifier`).
- The output folder must be `<session>/output`. The session folder must have a lowercase UUID name inside `macUSB_temp/downloads`, be a real directory (not a symbolic link) owned by the connection user, and resolve under `/private/var/folders/`. An existing output folder must be a real directory.
- The package's folder must resolve to `<session>/payload` or a folder inside it.
- Final cleanup applies the same session-folder rule before removing an existing folder. A refused cleanup returns `success=false` with `Downloader cleanup rejected: <reason>`; a missing folder is still reported as cleaned.
- Removal (final cleanup and the optional assembly-time `cleanupSessionFiles` path, which applies the same rule) walks the checked canonical path from `/` with `O_NOFOLLOW` on every component and deletes the tree only through directory descriptors (`DownloaderSessionRemoval`). Symbolic links inside the session are removed as links. A parent folder replaced by a link after the check, a session folder of another owner, or a mount point inside the session stops the removal with `Downloader cleanup stopped: <reason>` and `success=false`; nothing outside the session is touched. A completed removal is logged as `Downloader session removed without following links: <path>.`

`DownloaderAssemblyResultPayload.errorKey` is optional. Results without it, including those of older helpers, keep the previous presentation.

App-side operation tracking:
- accepted assembly workflow IDs own a long-helper token through final result or XPC invalidation,
- helper progress and results that arrive before the start reply is handled are kept and delivered in order after registration, so the first helper log lines (request check, private work directory, clone) and an immediate refusal are not lost,
- final and fallback cleanup own cleanup tokens,
- privileged final cleanup also owns a nested long-helper token.

---

## 9. UI Contract

Localization:
- the coordinator explicitly injects the effective app locale and language-derived layout direction into the downloader's separate SwiftUI host, as defined in [Localization Contract](../../platform/LOCALIZATION_CONTRACT.md#language-set-consistency),
- localized downloader-owned strings reside in `macUSB/Resources/Downloader.xcstrings`, with Polish as the source language and the same 15-language set as the app,
- UI, localized error wrappers, discovery/download/assembly/cleanup statuses, alerts, completion notifications, and the Tools-menu entry select the `Downloader` table explicitly,
- source-text keys have semantic `downloader.*` identifiers; source wording and existing translations remain catalog values,
- prerequisite alert title/message keys are rendered dynamically from the same table and are manually managed for extraction,
- shared labels and formatting strings have downloader-owned entries; their original entries remain available when other app/helper consumers use them,
- DEBUG-only text uses untranslated English literals from code, without catalog entries or automatic extraction; this includes the developer section, retain-files toggle, retention statuses/result, and the retention-specific cancellation message,
- raw helper status text and technical diagnostic details retain their existing transport contract; this catalog migration does not introduce new translations for previously untranslated helper or command output.

Window:
- fixed-width sheet from coordinator,
- app-like liquid/glass-compatible surfaces and tokens.
- can be opened from `Tools → Download macOS Installer…` and from the analysis screen button `Download…`.
- opening is blocked while USB creation flow is in operation screens (`UniversalInstallationView`, `CreationProgressView`, `FinishUSBView`), and the Tools menu item is disabled in those stages.
- the window-level active-operation token remains held across list, process, failure, cancellation, and summary UI until the window is fully closed.

List screen:
- on presentation, app activation, warning selection, and every download attempt, downloader passively refreshes Full Disk Access and helper readiness without registering, repairing, or reloading the helper,
- discovery remains available when prerequisites are missing; starting a download requires an enabled helper service and a successful XPC health check, while missing Full Disk Access does not block it and is only logged when a download starts,
- a missing prerequisite shows an orange warning action immediately to the left of refresh; it remains disabled during discovery or a prerequisite check and opens an app-icon alert after discovery completes,
- the warning action shows one alert at a time and gives helper readiness priority: missing App Background Activity approval opens its System Settings alert, and an unavailable helper without an approval requirement directs the user to `Tools → Repair Helper Tool` in an alert with only `OK`; when the helper is ready and only Full Disk Access is missing, it presents the app's startup Full Disk Access alert, with the same `App` catalog text and `Open System Settings`, `Not Now`, and `Learn More` actions,
- the downloader has no Full Disk Access alert or Full Disk Access localization keys of its own,
- returning from System Settings refreshes prerequisite state without rerunning discovery or clearing the selected installer,
- grouped families,
- default mode hides Public Beta entries and shows the newest general stable entry per family and, for each model set, the newest model-specific stable entry unless that general entry supports those models and supersedes it with a newer version or, for the same version, a numerically newer build, plus every older stable entry detected in `/Applications`,
- enabling Public Beta visibility immediately adds, with an animated list transition, the newest general beta entry per family and model-specific beta entries selected by the same rule, or every beta entry when `Show all versions` is also enabled, without rerunning discovery,
- overlapping Public Beta catalogs are deduplicated by system identity, version, and build,
- `Show all versions` shows every available stable version and, when beta visibility is enabled, every available Public Beta version; enabling or disabling it uses the same animated list transition as Public Beta visibility without rerunning discovery,
- locally detected entries use a localized, accent-colored `Downloaded` badge in the selection list only,
- model-specific entries use a localized, orange `Select Models` badge after the other badges in the selection list; selecting such an entry expands the row with an extra line below size and build listing its supported model identifiers, using the symmetric top-edge move and opacity transition,
- beta entries use a neutral `BETA` badge by default; the badge becomes accent-colored only in a selected list row and stays neutral in the active download view,
- starting a download for a model-specific entry requires confirmation in an app-icon alert that lists its supported model identifiers; cancelling keeps the list and selection unchanged, while `Download` continues with the remaining confirmations and the unchanged download workflow; this confirmation is presented before the Intel compatibility warning and the redownload confirmation,
- on a physical Intel Mac, starting a download for Golden Gate or any newer system (major version `>= 27`) requires confirmation in an app-icon alert explaining that the installer can be downloaded and built, but cannot be used on that Mac to create bootable USB media,
- when the selected Golden Gate-or-newer entry is also marked as downloaded, the Intel compatibility warning is presented first; after confirmation, the existing redownload confirmation remains required,
- starting a download for an entry marked as downloaded requires confirmation in an app-icon alert; `Download Again` is the default button and starts the unchanged download workflow, while `Cancel` (also Escape) keeps the selection unchanged,
- options sheet includes:
  - show all versions,
  - show macOS Public Beta versions (session-only and off by default),
  - save as disk image (session-only and off by default); it only turns the output on, without asking for a location,
  - download IPSW files instead of installers (kept for the app session and off by default); see [IPSW Mode](#16-ipsw-mode),
  - DEBUG retain-files toggle (Debug only).
- with disk image output or in IPSW mode, a save panel asks for the file name and location after all confirmations and before the workflow starts; cancelling keeps the list and selection unchanged,
- after a confirmed download action, the list screen and process screen transition in one shared `easeInOut` animation lasting `0.24` seconds, using symmetric opacity and subtle `0.98` scale transitions consistent with process-stage motion; the animation is presentation-only and does not delay workflow startup.

Process screen:
- stage cards with three visual states:
  - pending,
  - active (accent-highlighted through the shared Liquid Glass-compatible active surface),
  - completed (green check state).
- pending and completed cards remain at `0.98` scale, while the active card uses `1.0`; advancing to the next stage animates the completed and newly active cards together with the shared stage-transition motion, and frequent progress and speed updates do not retrigger this transition.
- when the workflow reaches a terminal state, the stage list and download summary transition in one shared `easeInOut` animation lasting `0.24` seconds, using the same symmetric opacity and subtle `0.98` scale motion as the list-to-process transition.
- active download stage shows:
  - percent above progress bar,
  - speed label and transferred size of all files (`3.7 GB of 12.4 GB`), both with one fraction digit,
  - remaining time label below the speed label, always visible: the Finder estimating status (`Estimating time remaining…`) until an estimate exists (and again during a reconnect wait), then a Finder-style approximate phrase (`About 5 minutes remaining`) in the largest whole unit (days from 24 hours, hours from 60 minutes, minutes from 60 seconds, otherwise seconds; each rounded, at least 1) from plural-aware `downloader.transfer.remaining_time.*` keys, formatted with the plural rules of the resolved app localization rather than the system region and with Latin digits in every language; the switch between status and estimate uses an opacity content transition,
  - inline manifest file list with status icons,
  - verification stage text in progress form (`Verifying %@…`).
- the optional disk-image stage uses an outlined pending and filled active external-drive symbol, a generic status without the output file name, and an indeterminate progress bar.
- close confirmation alert is shown only during active running download; `Keep Downloading` is the default button and `Stop Download` uses the destructive style; summary close action is immediate.

Summary screen:
- success / partial / failure card tones,
- metrics rows and detailed status section for failures or partial outcomes,
- `Show in Finder` reveals and selects the final `.app`, `.dmg`, or `.ipsw` when available; otherwise opens `/Applications`.
- when summary has a ready final `.app` or `.dmg`, the icon action next to Finder sends it to analysis and auto-runs analysis; if app is on Welcome screen, flow auto-navigates to analysis first.
- a DMG/source-removal partial success identifies the DMG as the primary output and reports the retained `.app` path.
- when an expired-but-trusted Apple package signature is accepted (currently Lion/Mountain Lion path), summary shows an additional neutral informational card with `info` icon explaining that signature trust is valid for this legacy case.

---

## 10. Error Handling and Partial Success

Rules:
- hard technical failures map to stage-specific downloader errors.
- if installer `.app` is created and moved but final cleanup fails:
  - session ends as partial success,
  - warning summary is shown instead of full hard-failure semantics.

User-facing messaging:
- missing App Background Activity approval or helper XPC readiness blocks the download before compatibility/redownload confirmations and before any session or temporary directory is created; missing Full Disk Access does not block it,
- permission/move failures are rewritten to clearer, action-oriented text,
- insufficient disk space during preflight is shown as a system `NSAlert` with required minimum and available space values,
- DMG and IPSW preflight alerts show required and available values in decimal GB, with the unit in the app language, without exposing internal percentage multipliers,
- dismissing a DMG preflight failure returns to the installer list without creating a download session,
- an unreadable local installer identity is reported in a non-blocking aggregate `NSAlert` after discovery,
- all local-installer alerts include the macUSB icon, localized title, localized description, and task-specific buttons,
- a file or request refused by the helper's security checks is shown as `downloader.assembly.error.security_check_failed` inside the existing assembly failure message (`downloader.assembly.error.failed`),
- technical detail remains in logs.

---

## 11. DEBUG Behavior

Debug-only option:
- `Save downloaded files (Debug)` under the `Developer` heading; both labels are untranslated English literals.

When enabled:
- session files are retained after success/failure/cancel inside current app runtime.
- retention-specific cleanup statuses, the temporary-files summary value, and the close-confirmation message use untranslated English literals.

When disabled:
- normal final cleanup stage executes.

Release:
- no DEBUG controls in downloader options UI.
- `shouldRetainSessionFilesForDebugMode()` always returns `false`, so retention-specific text cannot be displayed.

---

## 12. Logging and Diagnostics

Downloader logs should include:
- discovery phase transitions and counts,
- local installer candidates, ignored name-only matches, identities, catalog matches, and cleanup failures,
- active release channels and per-channel candidate/accepted counts,
- source channel and catalog URL used for manifest lookup,
- manifest contents summary per item,
- verification step outputs (expected vs actual),
- helper assembly progress and movement logs,
- disk-space preflight results for every checked volume, including required and available capacity as exact bytes and decimal GB,
- transfer reconnects and retries, stating whether resume data was used (with its byte size) or the file restarted from the beginning, the next attempt number with the count of failures without progress (`failures without progress N/3`), the resumed offset reported by the session (`resumed at offset N of M bytes`), and the stop after the limit (`stopped after 3 failed attempts without progress`),
- partial download file removal (`Partial download file of <name> removed: CFNetworkDownload_<id>.tmp (N bytes).`), and as errors a skipped or failed removal and resume data that names no partial file,
- disk-image creation start and terminal result, including technical error details when creation fails,
- cleanup result and final destination status.

Logging contract:
- app-side downloader event diagnostics are written through `AppLogging` with the `DOWNLOADER` stage and English messages. Exported lines use `[HH:MM:SS] [DOWNLOADER] Message` for window and prerequisite events without an identified workflow.
- discovery uses `DOWNLOADER_DISCOVERY`; a selected download uses `DOWNLOADER_MODERN`, `DOWNLOADER_LEGACY`, `DOWNLOADER_OLDEST`, or `DOWNLOADER_IPSW` across manifest lookup, transfer, verification, assembly, disk-image work, saving, and cleanup. Event and error logs keep the selected workflow label, except helper assembly progress and result decode failures, which use the base `[DOWNLOADER]` label. Protected-operation token logs for the downloader window, helper assembly, and cleanup currently use the registry's default `[APP]` label.
- helper assembly progress and tool output forwarded into the app use the same selected downloader workflow label followed by the separate `[HELPER]` source tag. The app's legacy assembly process combines stdout and stderr with a newline and trims surrounding whitespace before logging; other forwarded output and system error descriptions retain their source text except for paths, which follow the file-location rule in `../../platform/LOGGING_CONTRACT.md#file-locations`.
- helper-side package verification forwards English lines with the selected workflow label and `[HELPER]`: `Request check passed: …` or `Request rejected: …`, `Private work directory ready: …`, removed leftovers and detached images, `Package clone created: <source> -> <copy> (mode clone, inode …, … bytes).` or, without clone support, `Package clone not supported (<reason>); data copied instead.` followed by `Package copy created: … (mode copy, …)`, `Package signature check started: …`, `Package signature check passed: <name> (signed Apple Software; chain: …).` or `Package signature check failed: <name> (status: …, exit …, chain: …); required status: signed Apple Software.`, `Installer input: <copy>.` (`Modern`), and `Private work directory removed: …`. These lines repeat the latest status text, so the displayed status does not change. Refusals and private-copy failures are also written to the daemon system log as `[DOWNLOADER] [HELPER]`, as are refused cleanups.
- an unconfirmed helper cleanup writes an English app error with the selected downloader workflow label. If the helper supplied an error description, a separate line carries that raw description with the same workflow label and `[HELPER]` source tag.
- capacity diagnostics retain exact bytes and decimal GB, and verification logs retain expected and actual sizes or hashes. Localized status text and alerts remain presentation data.

---

## 13. File Structure

Downloader module:
- `macUSB/Features/Downloader/MacOSDownloaderCoordinator.swift`
- `macUSB/Features/Downloader/UI/MacOSDownloaderWindowShellView.swift`
- `macUSB/Features/Downloader/UI/MacOSDownloaderListView.swift`
- `macUSB/Features/Downloader/UI/MacOSDownloaderProcessView.swift`
- `macUSB/Features/Downloader/UI/MacOSDownloaderSummaryView.swift`
- `macUSB/Features/Downloader/Logic/Discovery/*`
  - `MacOSDiscoveryRestoreImages.swift` owns IPSW discovery: the bundled list, Apple's current IPSW index, the per-file checksum check, and the IPSW manifest.
  - `MacOSDiscoveryModelCompatibility.swift` reads compatible model identifiers from `.dist` install checks, classifies model-specific entries, and owns the default list visibility policy.
  - `MacOSDiscoveryLocalInstallers.swift` orchestrates `/Applications` scanning, candidate validation, sequential identity reads, and catalog matching.
  - `MacOSLocalInstallerModels.swift` owns local identity normalization, exact version/build matching, and domain results/errors.
  - `MacOSLocalInstallerMetadataReader.swift` owns ordered metadata fallbacks and the single-pass mounted-image inventory.
  - `MacOSLocalInstallerLegacyParser.swift` extracts and parses legacy `OSInstall.mpkg/Distribution` metadata.
  - `MacOSLocalInstallerDiskImageManager.swift` owns unique mount points, reverse-order detach retries, and cleanup safety.
  - `MacOSLocalInstallerProcessRunner.swift` owns cancellable off-main process execution and concurrent diagnostic stream draining.
- `macUSB/Features/Downloader/Logic/RestoreImages.json` — bundled list of IPSW versions, builds, channels, compatible models, and Apple URLs.
- `macUSB/Features/Downloader/Logic/Download/*`
  - `MacOSDownloadDestination.swift` holds the save panel result for DMG and IPSW output and moves the finished file into place with confirmed replacement or a numeric suffix.
  - `MacOSDownloadRestoreImage.swift` owns the IPSW destination check, SHA-256 verification, and move to the selected location.
- `macUSB/Features/Downloader/Logic/DiskImage/*`
  - `MacOSDiskImageNamingPolicy.swift` owns suggested stable/Beta output names.
  - `MacOSDiskImagePreflight.swift` validates destination access, volume identity, and free space; available space is the larger of the important-usage and plain volume capacities, because ExFAT, FAT, and HFS+ volumes report zero for important usage.
  - `MacOSDiskImageProcessRunner.swift` runs cancellable `hdiutil` work while continuously draining diagnostics.
  - `MacOSDiskImageCreator.swift` owns staging, UDRO creation, finalization, source removal, and rollback.
- `macUSB/Features/Downloader/Logic/MacOSVerificationLogic.swift`
- `macUSB/Features/Downloader/Logic/Assembly/*`
- `macUSB/Features/Downloader/Logic/MacOSCleanupLogic.swift`
- `macUSB/Features/Downloader/UI/MacOSDownloaderDestinationPanel.swift`
- `macUSB/Features/Downloader/UI/MacOSDownloaderDiskImageOptionsView.swift`
- `macUSB/Features/Downloader/UI/MacOSDownloaderDiskImageAlerts.swift`
- `macUSB/Features/Downloader/UI/MacOSDownloaderRestoreImagePresentation.swift`

Helper touchpoints:
- `macUSB/Shared/Services/Helper/HelperIPC.swift`
- `macUSB/Shared/Services/Helper/PrivilegedOperationClient.swift`
- `macUSBHelper/IPC/HelperIPC.swift`
- `macUSBHelper/Service/PrivilegedHelperService.swift`
- `macUSBHelper/DownloaderAssembly/DownloaderAssemblyExecutor.swift`
- `macUSBHelper/DownloaderAssembly/DownloaderAssemblyProcess.swift`
- `macUSBHelper/DownloaderAssembly/DownloaderAssemblyPrivateStaging.swift` — private work directory, clone or copy of downloaded files, and leftover-mount detach.
- `macUSBHelper/DownloaderAssembly/DownloaderAssemblyPackageVerification.swift` — Apple installer signature rule and `pkgutil` check.
- `macUSBHelper/DownloaderAssembly/DownloaderSessionPathPolicy.swift` — request user and session path rules for assembly and cleanup.
- `macUSBHelper/DownloaderAssembly/DownloaderSessionRemoval.swift` — session removal through descriptors that do not follow symbolic links.
- `macUSB/Shared/Localization/HelperWorkflowLocalizationKeys.swift` — `HelperDownloaderErrorLocalizationKey`, shared by app and helper.

---

## 14. Cross-Feature Safety Checklist

Before changing downloader:
- [ ] Confirm no USB workflow files are in scope.
- [ ] Confirm no analysis detection files are in scope.
- [ ] Confirm helper IPC changes are downloader-specific.

After changing downloader:
- [ ] Debug build succeeds.
- [ ] Downloader discovery + process + summary work as expected.
- [ ] USB creation flow still works unchanged.
- [ ] Analysis flow still works unchanged.

---

## 15. How to Extend Beyond Current Scope

Extension strategy for additional families:
1. Keep common pipeline structure:
   connection -> download -> verify -> assembly -> cleanup -> summary.
2. Add per-family manifest/build compatibility rules as isolated policy.
3. Reuse helper assembly/cleanup transport and result mapping.
4. Keep stage keys and UI stage order stable unless explicitly redesigned.
5. Preserve cross-feature isolation and verify USB/analysis parity after each extension.

---

## 16. IPSW Mode

IPSW mode replaces installers with Apple restore files (`.ipsw`) for Mac computers with Apple silicon and for macOS virtual machines. These files cannot be used to create USB media.

Activation:
- `Download IPSW files instead of installers` in the options sheet selects the mode; the change is applied when the sheet closes, and discovery reruns only when the selection changed,
- `MacOSDownloaderWindowManager.downloadKind` keeps the selection until the app quits, so reopening the downloader keeps the mode and every app launch starts with installers,
- the disk-image option is disabled and shown as off in IPSW mode; its previous state returns with installer mode,
- `Show all versions` and beta visibility keep their meaning and use the same list policy, badges, and model-specific confirmation as installers.

Discovery:
1. Load `RestoreImages.json`. Its versions, builds, and model identifiers come from the `BuildManifest.plist` of each file; `isBeta` marks betas and release candidates whose build was not released.
2. Download Apple's IPSW index from `mesu.apple.com`. It lists only the current release, whose entries are stable and replace bundled entries with the same build.
3. Send a `HEAD` request for every file. An entry is offered only when the server returns its size and a valid SHA-256 checksum in `x-amz-meta-digest-sha256`; other entries are logged and skipped.
4. Classify model-specific entries, group by family, and sort like installers.

A failed index request fails discovery. Local installers in `/Applications` are not scanned and `Downloaded` badges are not shown. Apple publishes no index of earlier releases or betas, so those entries appear only after `RestoreImages.json` is updated. Third-party services are never contacted at runtime.

Download flow:
1. After the helper readiness check and the optional model-specific confirmation, a save panel asks for the file location. Cancelling keeps the list and selection unchanged. The Intel bootable-media and redownload confirmations do not apply.
2. `connection`: read the current size and SHA-256 checksum from the server, then check that the destination folder is writable, that its volume supports files of this size, and that free space covers 105% of the file size on the temporary volume and, when different, on the destination volume.
3. `downloading`: the shared transfer with reconnect and resume into the session directory.
4. `verifying`: SHA-256 of the whole file, calculated off the main actor by `AnalysisChecksumService` with determinate progress, compared with the checksum from step 2.
5. `savingRestoreImage`: move the file to the selected location. On the same volume this is a rename. On another volume the file is first copied to the system item-replacement directory of that volume with determinate progress, then moved into place, so an interrupted copy never appears under the final name.
6. `cleanup`: the shared helper-based session cleanup.

An existing file is replaced only if it existed when the save panel confirmed its replacement. A file that appears at that path later is kept, and the download is saved with a numeric suffix.

Results:
- a failed destination or space check shows an alert and returns to the list before a session is created,
- a checksum mismatch fails the workflow and the file is removed during cleanup,
- a cleanup failure after the file was saved ends as partial success,
- the summary shows an information card about the file's purpose and offers only `Show in Finder`; handoff to analysis is not available.
