# macUSB Release Changelog
---

## v2.7

macUSB v2.7 focuses on safer installation media creation, with continuous monitoring of the selected drive, Apple signature verification of macOS installers, and stronger protection against erasing the wrong drive. This update also adds macOS IPSW downloads, resumes interrupted downloads, recognizes more Linux-based systems, includes the tool required to split large Windows images, and refines the interface and translations throughout the app.

### ADDED

- Added downloading of macOS IPSW files for Mac computers with Apple silicon and virtual machines, available in the downloader options.
- Added recognition of TrueNAS, Proxmox VE, Proxmox Backup Server, Proxmox Datacenter Manager, XCP-ng, and openmediavault images, and improved detection of other Linux images, including Debian Live (#150).
- Added identification of macOS builds intended only for specific Mac models. The downloader labels them, lists the supported models, and asks for confirmation before downloading.
- Added an approximate remaining time to macOS downloads.

### SAFETY AND SECURITY

- Added continuous monitoring of the selected drive from the moment its selection is confirmed until it is ejected. Disconnecting or replacing the drive stops the operation and displays a message about the possible state of its data.
- Added Apple signature verification of `createinstallmedia` and its bundled frameworks and libraries for OS X Yosemite and newer installers, performed during analysis and again during media creation.
- Installer copies containing symbolic links that point outside the app are now rejected before the drive is formatted.
- Downloaded macOS installers that require administrator privileges to prepare are now verified again on a protected copy that other apps cannot access.
- The disk macOS is running from no longer appears in the target list, and the USB drive containing the selected installer or image cannot be chosen as the target.
- Strengthened helper safeguards during installation media creation.

### CHANGES

- The `wimlib` tool required for Windows images with a large `install.wim` file is now included in macUSB and no longer needs to be installed separately. License information is available in [Third-Party Notices](https://github.com/Kruszoneq/macUSB#-third-party-notices).
- The save location for an installer saved as a `.dmg` disk image is now chosen after clicking the download button.
- Missing Full Disk Access no longer prevents macOS installers from being downloaded.
- Simplified the Full Disk Access alert and added a **Learn More** button.
- External hard drive support can now be turned off without quitting the app, and a checkmark next to **Options → Support External Hard Drives** shows whether it is on.
- Notifications are now turned on and off with a single command, **Options → Show Notifications**.
- Exported diagnostic logs now contain only file and folder names instead of full paths.
- Updated the Windows icons, added a separate icon for Windows 7 and earlier, and introduced a shared Tux icon for all recognized Linux distributions.

### FIXED

- Fixed an issue that could erase the wrong drive if the selected one was replaced while the start confirmation or force unmount prompt was open (#147, #153).
- Fixed an issue that could eject a different device after media creation.
- Fixed macOS downloads starting over after a lost connection or network change. They now continue from where they stopped (#151).
- Fixed unfinished temporary files remaining after a download was canceled or failed.
- Fixed model-specific macOS builds replacing the version for all Mac computers in the downloader.
- Fixed saving `.dmg` disk images to ExFAT and HFS+ drives.
- Fixed the analysis screen becoming stuck after choosing a different file during analysis.
- Fixed **Check for Updates…** reporting that the app was up to date after a failed connection.
- Fixed the language menu marking more than the current choice and showing the relaunch prompt when the app’s language did not change.

### IMPROVEMENTS

- Improved target identification by showing the drive name instead of the USB standard and naming the drive or volume in the erase confirmation.
- Clarified erase warnings for volumes selected with **Option (⌥)** to state that only the selected volume will be erased.
- Creating media for Mac OS X Lion, OS X Mountain Lion, and OS X Mavericks no longer rewrites the entire installer image during preparation.
- Standardized the wording and translations across the app to follow the Apple Human Interface Guidelines and current macOS terminology.
- Standardized the format of sizes, download speeds, and times to match the app’s language and the region set in macOS. The amount of downloaded data now covers the entire download.
- Improved the readability of colored cards, badges, analysis hints, and inactive controls.
- Improved the file selection area, which now responds only when a single supported file is dragged onto it.
- A missing USB drive is no longer shown as an error.
- Minor UI polish across the app.

---

## v2.6

macUSB v2.6 adds SD card support, previous-session log export, and an option to automatically skip the welcome screen. This update extends volume selection to older Mac OS X and OS X installers, bases media capacity requirements on source size, and improves media detection, diagnostics, and Windows installer creation.

### ADDED

- Added the ability to create installation media on SD cards in built-in and external readers.
- Added the ability to export retained logs from the previous session after restarting the app through **Help → Export logs from previous session...**.
- Added **Options → Automatically skip the welcome screen**, which automatically opens the analysis screen after startup checks complete successfully. The welcome screen remains visible if a helper update or automatic repair is required during startup.
- Added Dutch and Persian language support (#131, #142).

### CHANGES

- The minimum required capacity of the target media or selected volume is now calculated from the installer or source image size, with a 5% allowance. Smaller sources no longer require 16 GB media by default.
- Extended support for creating installers on selected GPT/HFS+ volumes to Mac OS X Lion, OS X Mountain Lion, and OS X Mavericks. Holding **Option (⌥)** while selecting a target reveals eligible volumes, allowing installation media creation without repartitioning the entire drive.
- Exported diagnostic logs are now saved as `.log` files instead of `.txt` files.

### FIXED

- Corrected the unsupported Windows and Windows Server installer messages on the analysis screen to identify the earliest supported versions: Windows Vista and Windows Server 2008 R2.
- Fixed selected helper error messages not appearing in the app’s language.
- Fixed the details window disappearing after a failed helper repair.
- Fixed an error when splitting solid-compressed `install.wim` files that could prevent Windows installation media from being created (#141).

### IMPROVEMENTS

- Standardized the language and format of app and helper diagnostic messages. Messages are recorded in English regardless of the interface language.
- Improved USB drive and SD card detection and verification, clarified availability and capacity messages, and reduced unnecessary target-list refreshes.
- Added a hint to hold **Option (⌥)** to reveal available volumes. The hint appears after a supported macOS, OS X, or Mac OS X installer is recognized and a compatible volume is available.
- Adapted the interface layout and navigation arrow direction for right-to-left Persian.

---

## v2.5

macUSB v2.5 expands installer media creation with support for writing raw disk images and exporting downloaded macOS installers as DMG files. This update also improves USB target selection, downloader behavior, protection of active operations, the background helper lifecycle, and the app’s overall visual consistency.

### ADDED

- Added the ability to write raw `.iso` and `.img` images to external drives using **Tools → Write a Raw Image to a Drive…**.
- Added the ability to save downloaded macOS installers as `.dmg` disk images.
- Added the **Option (⌥) + L** keyboard shortcut for exporting diagnostic logs.

### CHANGES

- Replaced manual recognition of unrecognized `.iso` files as Linux images with the raw image writing feature.
- The app language can now be changed only before file analysis begins or before the downloader is opened.
- Updated the generic Linux icon to make it visually consistent with the individual distribution icons.
- After recognizing a macOS or Mac OS X installer, the target list now displays entire physical USB drives.
- For OS X Yosemite and newer installers, holding **Option (⌥)** while selecting a target reveals compatible GPT/HFS+ volumes that can be used without reformatting the entire drive.

### FIXED

- Fixed Windows installer media creation when another connected volume had the same name as the selected target.
- Fixed the detection of available macOS public beta releases in the downloader.
- Fixed the background helper remaining active after macUSB was closed.

### IMPROVEMENTS

- Prevented the app from being closed accidentally while an operation is in progress. The operation must finish or be cancelled manually before the app can be closed.
- Improved animations throughout the downloader and USB creation process, including version list presentation and transitions between installer selection, downloading, and the summary.
- Improved validation of required permissions and helper availability before a macOS installer download begins.
- The Rosetta installation button now uses the Liquid Glass style and displays a confirmation after a successful installation.
- Refreshed the app icon.

---

## v2.4

macUSB v2.4 introduces support for macOS 27 Golden Gate and adds the ability to create Windows installation media that can boot on computers using legacy BIOS.

### ADDED: WINDOWS
- Added support for creating USB installation media for Windows Vista, Windows 7, and Windows Server 2008 R2.
- Added BIOS and UEFI boot mode selection for Windows 8 through Windows 10 and Windows Server 2012 R2 through Windows Server 2022.
- Added validation to ensure that the selected Windows image supports the chosen boot mode.
- Added the [macUSBoot](https://github.com/Kruszoneq/macUSBoot) bootloader to media prepared for BIOS mode, allowing the Windows installer to start on computers using legacy BIOS.

### ADDED: DOWNLOADER
- Added automatic detection of macOS installers in the Applications folder, with locally available versions marked as downloaded.
- Added discovery and download support for Public Beta releases available from Apple, including macOS 27 Golden Gate.
- Added a warning shown on Intel-based Macs before downloading macOS 27 Golden Gate, explaining that creating USB media with this installer requires a Mac with Apple silicon.

### ADDED: macOS
- Added beta-version recognition and labeling during installer analysis.
- Added support for creating USB installation media for macOS 27 Golden Gate.
- Added installer architecture validation against the Mac’s hardware architecture before USB creation begins.
- Added a Rosetta 2 availability check on Apple silicon Macs running macOS 27 when using older Intel-only macOS installers.

### CHANGES
- Updated Full Disk Access detection for compatibility with macOS 27 Golden Gate.
- Applied the Liquid Glass effect to the active download stage.

### IMPROVEMENTS
- Added an option to force-eject USB media from the summary screen when standard ejection fails, including when the drive is being indexed by Spotlight.
- Improved the messages and screen layout shown when tools required for Windows media creation are unavailable.
- Adjusted minimum USB capacity requirements to match Linux and Windows image sizes.

### FIXED
- Fixed a Windows media creation error that could occur while copying files from an ISO image when an external version of `rsync` was installed.

---

## v2.3

macUSB v2.3 expands the Windows 10 and Windows 11 installer creation process with new autounattend-based configuration options, allowing prepared USB media to automate selected setup steps and bypass specific installation requirements. This release also adds SHA-256 checksum calculation for recognized disk images.

### ADDED: WINDOWS
Added automated Windows 10 and Windows 11 installer configuration options (#72) to:
- Bypass hardware requirement checks, including TPM 2.0, Secure Boot, and a minimum of 4 GB RAM (Windows 11 only).
- Automatically synchronize language and region settings with the host macOS system.
- Bypass the mandatory Microsoft Account sign-in requirement.
- Bypass the Wi-Fi network connection requirement during initial setup.
- Disable automatic BitLocker partition encryption on the target volume.
- Provision a predefined local user account automatically.
- Automatically decline diagnostic telemetry and privacy-tracking prompts.

### ADDED: OTHER
- Added SHA-256 checksum calculation for successfully recognized `.iso`, `.cdr`, and `.dmg` source images.
- Added the capability to write Linux-based `.img` images via **Tools → Write Raw Linux Image (.img)…** (#69).

### FIXED
- Fixed a localization issue across certain language packs that caused "Linux" branding to erroneously appear during Windows installer creation stages.

---

## v2.2

macUSB v2.2 adds support for recognizing Windows and Linux `.iso` files and for creating bootable USB media for both systems.

### ADDED: LINUX
- Added Linux `.iso` recognition with detected distribution name, version, architecture, and distro icon preview in analysis.
- Added ARM architecture labeling for recognized Linux sources.
- Added a dedicated process for creating bootable Linux USB media, using a `dd` write path with post-write SHA-256 verification.

### ADDED: WINDOWS
- Added Windows installer `.iso` recognition for sources from Windows XP and Windows Server 2003 onward, including version and architecture detection.
- Added ARM architecture labeling for recognized Windows sources.
- Added a dedicated process for creating bootable Windows USB media (supported for Windows 8 and newer, and Windows Server 2012 and newer), including MBR + FAT32 target formatting, automatic `.wim` splitting into `.swm` parts via `wimlib`, and write verification.
- Added conditional checks for `wimlib` when the selected Windows installer requires splitting the `.wim` file.

### ADDED: OTHER
- Added USB eject action on the summary screen.
- Added basic Touch Bar support showing app branding elements.

### IMPROVEMENTS
- Improved handling of USB devices that macOS cannot mount; when a macOS source is recognized, analysis now clearly informs the user and guides them to use Disk Utility.
- Added an automatic 20-second analysis timeout with a clear unrecognized-system status when detection cannot identify the selected source.
- The app window no longer recenters automatically on launch.
- Analysis now shows the selected source file name instead of the full file path.
- Minor UI polish across the flow.

---

## v2.1.1

This update improves installer reliability for legacy macOS installers and refreshes selected interface copy.

### FIXED
- Improved the installer `.app` build path for macOS Yosemite, El Capitan, and Sierra to prevent package-signature issues that could appear during installation.

### IMPROVEMENTS
- Improved Italian translation quality (#48).
- Updated the app tagline shown on the start screen.

---

## v2.1

macUSB v2.1 brings a new built-in macOS Downloader, improved helper reliability with automatic post-update repair, and a polished USB creation experience.

### NEW: DOWNLOADER
- Added a downloader module available from **Tools → Download macOS installer...** and from the analysis screen via **Download**.
- Added Apple-catalog installer discovery with grouped system families and an option to show all available versions.
- Added a complete staged workflow: connection, file download, verification, installer build, and final cleanup.
- Added installer verification based on package signature checks and data-integrity validation, applied according to system version and available verification methods.
- Added support for preparing installers across modern and legacy Apple distribution paths, including Sierra and older official Apple Support downloads.
- Added a completion summary with transfer metrics, destination details, and direct **Show in Finder** action.
- Added one-click handoff from downloader summary to analysis, allowing immediate use of the downloaded installer in USB creation.

### IMPROVEMENTS
- Helper repair is now more reliable and repeatable, especially in cases where macOS temporarily blocks or delays background activation, with more stable recovery after reconnection attempts.
- Helper repair is now presented as a system alert, improving UI consistency and making recovery status easier to follow.
- After updating to a new app version, helper auto-repair now runs automatically to ensure compatibility with newly introduced functionality.
- Added sleep prevention while downloading macOS and while creating a USB installer.
- Minor UI polish during the USB creation stage.

---

## v2.0.2

This patch release improves installer workflow reliability by tightening USB target validation rules and strengthening recovery behavior in helper and source-analysis edge cases.

### CHANGES
- USB minimum-capacity validation is now dynamic and tied to detected installer generation: Sonoma and older require 16 GB, Sequoia and newer require 32 GB.
- Selecting an APFS USB target now blocks proceeding to the next step and clearly guides the user to manually reformat the drive in Disk Utility before continuing.

### IMPROVEMENTS
- Improved helper repair with clearer diagnostics and more reliable recovery when macOS blocks background helper activation.
- When a selected `.cdr` or `.iso` source image is already mounted in macOS, analysis now shows a clear system alert and instructs the user to unmount the image before retrying.

---

## v2.0.1

This patch release focuses on resolving installer creation failures by enforcing the required **Full Disk Access** permission for macUSB before critical workflows continue.

### FIXED
- Improved startup permission flow to clearly require **Full Disk Access** when it is missing, reducing cases where installer creation could fail due to insufficient system permissions.
- Added a direct shortcut in **Tools → Grant Full Disk Access...** to quickly open System Settings and grant the required permission.
- Added a warning on the operation summary screen when required permissions are missing (Full Disk Access and/or helper background permission), so the risk is visible before starting the process.

---

## v2.0

macUSB v2.0 introduces a refreshed interface with full support for the **Liquid Glass** effect, tailored to the modern macOS Tahoe aesthetic, and a new architecture powered by native system services that improves reliability and streamlines the installer media preparation process.

### ADDED
- Native privileged helper tool (**SMAppService**) to handle the installer creation process, ensuring higher stability and removing the need for external terminal sessions.
- Automatic USB media verification and preparation — the app now checks partition schemes and disk formats, converting them to GPT and Mac OS Extended (Journaled) if necessary.
- Interactive progress dashboard — a new screen displaying the status of all steps (pending, in progress, and completed).
- USB standard identification mechanism with low-bandwidth warnings for USB 2.0 devices.
- Real-time USB write speed indicator displayed during the creation process.
- Dynamic system icons extracted directly from the source files of the selected macOS version.
- System notifications for process completion (optional via **Options → Notifications**; delivered when system permission is granted and app-level notifications are enabled).
- Audio feedback signal played upon successful completion of the installer.
- Total operation time summary shown on the final success screen.
- Enhanced logging system covering file analysis and media preparation stages, including data export via **Help → Export diagnostic logs…**.
- Disk Utility shortcut located in the **Tools → Open Disk Utility** menu.
- Expanded language support: Italian, Ukrainian, Vietnamese, and Turkish.

### CHANGES
- The language selection menu has been moved to the menu bar under **Options → Language**.

### IMPROVEMENTS
- Refined visual interface with the Liquid Glass effect, tailored to the macOS Tahoe aesthetic.
- Language switching now updates in-app UI immediately; full menu/system-localized UI refresh may require app restart.
- Added the ability to revert to automatic language detection after a manual override.
- Optimized the recognition engine for Mac OS X 10.4 Tiger to improve source image detection.
- General UI text refinements and localization fixes.

---

## v1.1.2

**macUSB is now officially notarized by Apple!** This milestone confirms the application is safe to use and ensures a seamless installation experience on macOS, eliminating the need to bypass Gatekeeper warnings.

### DISTRIBUTION
- The application is now officially notarized by Apple, ensuring a secure installation without system warnings.
- Distribution format changed to `.dmg` disk image. To update, simply drag macUSB to your Applications folder.

### ADDED
- Added links in the system menu (Help) directing to the official website and bug reporting page (GitHub Issues).

### IMPROVED
- Added a warning message when selecting the OS X Mavericks installer, advising on potential issues when using images from sources other than "Mavericks Forever".
- Updated the PowerPC booting instruction link (shown after creating Tiger or Leopard USBs) — it now redirects directly to the guide on the application's website.

---

## v1.1.1

This release expands installer compatibility with OS X Mavericks and introduces optional support for external HDD/SSD targets.

### ADDED
- Support for OS X Mavericks installer.
- Support for external drives (HDD/SSD).

---

## v1.1

In this release, macUSB expands support for additional legacy macOS installers and improves the overall USB creation flow, so you no longer need to restart the app after completion (or an error).

### ADDED
- Support for installer images in `.iso` and `.cdr` formats.
- New supported installers:
  - Mac OS X 10.4 Tiger (Single DVD and Multi DVD editions).
  - Mac OS X 10.5 Leopard.
  - Mac OS X 10.6 Snow Leopard.
- PowerPC booting instructions link added to the summary screen (shown for Tiger and Leopard installers).

### IMPROVED
- The app now automatically transitions to the summary screen when the USB creation process finishes.
- You can return to the start screen after an error or a successful run (from the summary screen), eliminating the need to restart the application.

### FIXED
- The app now correctly detects terminal error status, preventing the "Success" message from appearing when the process fails.

---

## v1.0.3

This release adds support for macOS Sierra 10.12.6 installers and includes minor visual refinements.

### ADDED
- Support for macOS Sierra installer (version 10.12.6 only).

### IMPROVED
- Minor visual interface adjustments.

---

## v1.0.2

This release extends source support with `.app` installers and fixes localization output in terminal workflow paths.

### ADDED
- Support for installers in `.app` format.

### FIXED
- Corrected terminal output localization for OS X Lion and Mountain Lion.

---

## v1.0.1

This release introduces Intel (`x86_64`) compatibility and fixes Tahoe installer support.

### ADDED
- `x86_64` support.

### FIXED
- Fixed support for macOS 26 Tahoe installer.

---

## v1.0

Initial public release of macUSB.

### INITIAL RELEASE
