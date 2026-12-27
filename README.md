# <img src="docs/readme-assets/images/macUSBicon.png" alt="macUSB" width="64" height="64" style="vertical-align: middle;">&nbsp;&nbsp;macUSB

*The all-in-one bootable USB creator for Mac*

![Platform](https://img.shields.io/badge/Platform-macOS-black) ![Architecture](https://img.shields.io/badge/Architecture-Apple_silicon/Intel-black) ![License](https://img.shields.io/badge/License-MIT-blue) ![Security](https://img.shields.io/badge/Security-Notarized-success) [![Website](https://img.shields.io/badge/Website-macusb.app-blueviolet)](https://macusb.app/)

**macUSB** is a guided macOS app for creating bootable USB media on Apple silicon and Intel Macs using local files or the built-in macOS downloader.

---

<p align="center">
  <img src="docs/readme-assets/images/macusb-readme-hero.gif" alt="macUSB UI preview" width="980">
</p>

---

## ☕ Support the Project

**macUSB is and will always remain completely free.** Every update and feature is available to everyone.  
If the project helps you, you can support ongoing development:

<a href="https://www.buymeacoffee.com/kruszoneq" target="_blank"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" style="height: 60px !important;width: 217px !important;" ></a>

---

## 📥 How to Download macUSB

Download or install macUSB from one of these sources:

- **GitHub:** [latest release](https://github.com/Kruszoneq/macUSB/releases/latest) from the `Kruszoneq/macUSB` repository
- **Website:** [macusb.app](https://macusb.app/)
- **Homebrew:**

  ```bash
  brew install --cask macusb
  ```

> [!IMPORTANT]
> These are the only official sources of macUSB.

---

## 🔍 Why macUSB Exists

Creating bootable USB installers for **macOS Catalina and older** on modern Macs, especially Apple silicon models, can be challenging because legacy installer workflows often conflict with newer system requirements. macUSB was created to make this process guided and reliable through solutions developed and verified during practical troubleshooting.

Thanks to user feedback, macUSB has grown beyond legacy macOS installer creation to include an integrated macOS downloader and support for creating bootable Linux and Windows media, evolving into an all-in-one tool for bootable USB workflows on Mac.

---

## ✅ Key Features

- **Built-in downloader:** discover and download macOS installers, including available Public Beta releases, from Apple servers.
- **Local source support:** create bootable USB media from local installers and disk images.
- **Checksum calculation:** calculate SHA-256 checksums for supported `.dmg`, `.cdr`, and `.iso` sources, as well as manually selected raw `.img` images.
- **Apple silicon legacy support:** automatic compatibility handling for older macOS installers during USB creation.
- **Automatic media preparation:** validate target capacity and prepare the selected drive for the chosen workflow.
- **Linux and Windows support:** create bootable USB media from supported Linux and Windows `.iso` images, with optional Windows setup automation.

---

## ⚡ Quick Start

> [!WARNING]
> Creating bootable media erases all data on the selected drive, SD card, or volume.

1. Install macUSB using one of the methods listed in **How to Download macUSB**. The app must be in the `/Applications` folder, because its helper does not work from any other location.
2. Open macUSB and either:
   - choose a local source, or
   - use the built-in Downloader to fetch a macOS installer from Apple.
3. Select the target USB drive or SD card and review the operation details.
4. Start the process and monitor bootable media creation stage by stage.
5. Review the final result and safely eject the media directly from the final screen.

> [!IMPORTANT]
> Enable **Full Disk Access** and **App Background Activity** for macUSB in System Settings. Creating bootable media requires both, while the macOS downloader requires only **App Background Activity**.

- **Full Disk Access:** macUSB requires this permission to read the selected source and write to the selected USB drive. Without it, some workflows may fail. For details, see [Why macUSB Requires Full Disk Access](docs/FULL_DISK_ACCESS.md).
- **App Background Activity:** macUSB uses a helper registered through Apple’s `SMAppService`. This setting is required for the helper to run and perform privileged operations, such as preparing installers, formatting media, and writing data.

<table align="center">
  <tr>
    <td align="center" valign="top">
      <strong>App Background Activity</strong><br>
      <a href="docs/readme-assets/permissions/allow-in-the-background.png">
        <img src="docs/readme-assets/permissions/allow-in-the-background.png" alt="macOS Login Items settings with macUSB enabled under App Background Activity" width="360">
      </a><br>
      <sub>General → Login Items &amp; Extensions</sub>
    </td>
    <td align="center" valign="top">
      <strong>Full Disk Access</strong><br>
      <a href="docs/readme-assets/permissions/full-disk-access.png">
        <img src="docs/readme-assets/permissions/full-disk-access.png" alt="macOS Privacy settings with macUSB enabled in Full Disk Access" width="360">
      </a><br>
      <sub>Privacy &amp; Security → Full Disk Access</sub>
    </td>
  </tr>
</table>

---

## 🧭 Workflow Details

<p align="center">
  Click a screenshot to view it at full size.
</p>

<table align="center">
  <tr>
    <td align="center" valign="top">
      <strong>macOS Installer</strong><br>
      <a href="docs/readme-assets/app-screens/ConfirmationMacOSBigSur.png">
        <img src="docs/readme-assets/app-screens/ConfirmationMacOSBigSur.png" alt="macOS installer workflow details" width="190">
      </a><br>
      <sub>Review the selected macOS version, target USB drive, and creation steps before starting.</sub>
    </td>
    <td align="center" valign="top">
      <strong>Linux Image</strong><br>
      <a href="docs/readme-assets/app-screens/ConfirmationUbuntu.png">
        <img src="docs/readme-assets/app-screens/ConfirmationUbuntu.png" alt="Linux workflow details" width="190">
      </a><br>
      <sub>The Linux workflow includes guidance for handling the expected unreadable-disk prompt shown by macOS during creation.</sub>
    </td>
    <td align="center" valign="top">
      <strong>Windows Installer</strong><br>
      <a href="docs/readme-assets/app-screens/ConfigurationWindowsEleven.png">
        <img src="docs/readme-assets/app-screens/ConfigurationWindowsEleven.png" alt="Windows setup configuration options" width="190">
      </a><br>
      <sub>The Windows workflow offers optional configuration for selected Windows restrictions and first-run setup choices.</sub>
    </td>
  </tr>
</table>

---

## 🌐 macOS Downloader

The built-in downloader lets you browse and download macOS and older OS X installers directly from Apple servers. macUSB downloads the required files, verifies their integrity, and prepares a ready-to-use installer.

- **Version selection:** by default, the list shows the latest available stable release in each system family. Downloader options can show all available versions and Public Beta releases, which are hidden by default.
- **Downloaded installer detection:** recognized installers in `/Applications` are marked as downloaded in the list.
- **Disk space checks:** before downloading, macUSB checks the free space needed to prepare the installer, including optional DMG output.

<p align="center">
  Click a screenshot to view it at full size.
</p>

<table align="center">
  <tr>
    <td align="center" valign="top">
      <strong>1. Installer List</strong><br>
      <a href="docs/readme-assets/app-screens/DownloaderCatalogOverview.png">
        <img src="docs/readme-assets/app-screens/DownloaderCatalogOverview.png" alt="Downloader installer list" width="190">
      </a><br>
      <sub>Browse available system versions and select an installer to download.</sub>
    </td>
    <td align="center" valign="top">
      <strong>2. Download Progress</strong><br>
      <a href="docs/readme-assets/app-screens/DownloaderProgress.png">
        <img src="docs/readme-assets/app-screens/DownloaderProgress.png" alt="Downloader progress view" width="190">
      </a><br>
      <sub>Track progress, download speed, and each stage of installer verification and preparation.</sub>
    </td>
    <td align="center" valign="top">
      <strong>3. Download Summary</strong><br>
      <a href="docs/readme-assets/app-screens/DownloaderCompleted.png">
        <img src="docs/readme-assets/app-screens/DownloaderCompleted.png" alt="Downloader summary view" width="190">
      </a><br>
      <sub>Review the result, reveal the completed installer in Finder, or send it directly to the USB creation workflow.</sub>
    </td>
  </tr>
</table>

By default, the completed installer is saved as an `.app` in `/Applications`. To save it as a disk image, enable **Save the installer as a disk image (.dmg)** in **Download Options**. After you click **Download**, choose the file name and location. macUSB creates a read-only DMG containing the installer and removes the source `.app` after the image is successfully created. You can keep the image for later use or use it immediately to create bootable USB media.

The downloader can also save macOS IPSW files, which are used to restore Mac computers with Apple silicon and to create virtual machines. To switch to them, enable **Download IPSW files instead of installers** in **Download Options**. Each file is verified against the SHA-256 checksum provided by Apple. IPSW files cannot be used to create bootable USB media.

---

## ⚙️ Requirements

### Host Computer

- **Architecture:** Apple silicon or Intel.
- **System:** **macOS Sonoma 14.6** or later.
- **Free disk space:**
  - **Downloader stage:** required free space depends on the selected installer and optional DMG output; macUSB checks the exact requirement before downloading.
  - **USB creation stage:** additional temporary disk space may be required depending on the selected source and workflow.

### Target Media

- **Supported media:** USB drives and SD cards in built-in Apple readers or external readers.
- **Capacity:** macUSB calculates the minimum required capacity from the installer or source image size, with a 5% allowance, and checks the selected drive or volume before proceeding.
- **Performance:** USB 3.0+ is recommended for USB drives and external readers.

> [!NOTE]
> External HDD/SSD support is disabled by default each time the app launches to improve safety and reduce the risk of accidental target selection. It can be enabled from **Options → Support External Hard Drives**.

### Source Inputs

Accepted local source formats:

- **For macOS:** `.dmg`, `.cdr`, `.iso`, and `.app`
- **For Windows/Linux:** `.iso`

---

## 🍎 macOS Support

macUSB supports creating bootable USB installers across the **macOS**, **OS X**, and **Mac OS X** system families, from **macOS Golden Gate 27** through **Mac OS X Tiger 10.4**. Some systems have additional requirements or limitations.[^1]

On Macs with **Apple silicon**, **Rosetta** is required for installers from **OS X Yosemite through macOS Catalina** that include an Intel-only `createinstallmedia` tool. macUSB checks for Rosetta automatically and, when needed, offers to install it.

> [!NOTE]
> For **Mac OS X Lion 10.7 and later**, hold **Option (⌥)** while selecting the target to reveal existing **HFS+** volumes on **GPT**-partitioned USB drives or SD cards. Choosing a volume erases only that volume, without repartitioning the entire drive or affecting its other volumes.

[^1]: **System-specific requirements and limitations:**

    - **macOS Golden Gate 27:** Creating its bootable USB installer is supported only on Macs with **Apple silicon**. The Mac used to create the installer does not need to be running macOS Golden Gate.
    - **macOS Sierra 10.12:** Only **10.12.6** is supported.
    - **OS X Mavericks 10.9:** Fully verified with the image from [Mavericks Forever](https://mavericksforever.com/). Other sources may fail.
    - **Mac OS X Tiger 10.4:** **Single-DVD** images are auto-detected. For **Multi-DVD** images, only the first disc is recognized correctly. Other discs may appear as unrecognized or be identified incorrectly. To use them, force detection manually from **Options** → **Skip File Analysis** → **Mac OS X Tiger 10.4 (Multi DVD)**.

---

## 🪟 Windows Support

macUSB recognizes original Microsoft Windows `.iso` images from **Windows XP through Windows 11** and **Windows Server 2003 through Windows Server 2025**, and automatically detects their Windows family, optional Service Pack, and architecture.

Bootable USB creation is supported for **Windows Vista through Windows 11** and **Windows Server 2008 R2 through Windows Server 2025**. Windows XP and Windows Server 2003 are recognized but are not supported for media creation.

Available boot modes depend on the Windows version:

- **Legacy BIOS only:** Windows Vista, Windows 7, and Windows Server 2008 R2.
- **Legacy BIOS or UEFI:** Windows 8, Windows 8.1, Windows 10, and Windows Server 2012 through 2022.
- **UEFI only:** Windows 11 and Windows Server 2025.

For legacy BIOS support, macUSB installs the [macUSBoot](https://github.com/Kruszoneq/macUSBoot) bootloader on the prepared media.

For 64-bit Windows 10 and Windows 11 images, macUSB can optionally prepare an `Autounattend.xml` file. It can automate selected first-run options, including local-account creation, language and region transfer, skipping selected network and privacy steps, bypassing the Microsoft account requirement, and preventing automatic BitLocker device encryption. For Windows 11, it can also bypass supported hardware checks.

Regardless of the selected boot mode, macUSB formats the target as **MBR** with **FAT32**. Because FAT32 has a **4 GB limit per file**, some modern Windows images may require extra preparation. If `install.wim` exceeds that limit, macUSB automatically splits it into smaller `.swm` parts using `wimlib`.

> [!NOTE]
> [`wimlib`](https://wimlib.net/) is included with macUSB under its own license; see [Third Party Notices](#-third-party-notices).

---

## 🐧 Linux Support

macUSB also supports creating bootable USB media from Linux `.iso` images.

When a Linux image is recognized, macUSB attempts to detect its distribution, version, and architecture automatically. Images with Linux signals but without a recognized distribution can still use the Linux creation workflow. The detected name explicitly identifies ARM builds, for example `Linux - Ubuntu 26.04 (ARM)`.

> [!NOTE]
> Linux support has been tested with 19 distributions.[^2]

[^2]: **Validated distributions:** *Ubuntu*, *Kali Linux*, *NixOS*, *Garuda Linux*, *openSUSE Leap*, *Gentoo*, *Rocky Linux*, *Linux Mint*, *Fedora Workstation*, *Manjaro*, *Zorin OS*, *CachyOS*, *AlmaLinux*, *Debian*, *Arch Linux*, *MX Linux*, *Pop!_OS*, *EndeavourOS*, and *elementary OS*. Testing covered the latest versions available as of April 30, 2026. Boot behavior was verified on a 2017 MacBook Air, a Dell OptiPlex 5040 with UEFI, and an ASUS F52Q with legacy BIOS.

---

## 💾 Raw Image Writing

macUSB can write `.iso` and `.img` files directly to USB drives and SD cards using **Tools → Write Raw Image to USB Drive…**.

This method can also be used when a Linux image is not recognized during analysis.

After writing a Linux or raw image, macUSB verifies the written data against the source using SHA-256.

> [!NOTE]
> The resulting media is not guaranteed to be bootable. Bootability depends on the structure and compatibility of the source image.

---

## 🧩 PowerPC Notes

For instructions on booting a USB installer created with macUSB on a PowerPC Mac, see the [Open Firmware USB boot guide](https://macusb.app/pages/guides/ppc_boot_instructions.html).

> [!NOTE]
> USB boot compatibility depends on the Mac model and its Open Firmware version. Not every PowerPC Mac can boot from USB.

---

## 🌍 Available Languages

By default, the interface follows the system language automatically. A supported language can also be selected manually from **Options → Language**:

- 🇵🇱 Polish (pl)
- 🇺🇸 English (en)
- 🇩🇪 German (de)
- 🇯🇵 Japanese (ja)
- 🇫🇷 French (fr)
- 🇪🇸 Spanish (es)
- 🇧🇷 Portuguese (pt-BR)
- 🇨🇳 Simplified Chinese (zh-Hans)
- 🇷🇺 Russian (ru)
- 🇮🇹 Italian (it)
- 🇺🇦 Ukrainian (uk)
- 🇻🇳 Vietnamese (vi)
- 🇹🇷 Turkish (tr)
- 🇳🇱 Dutch (nl)
- 🇮🇷 Persian (fa)

---

## 🛠️ Troubleshooting

If you encounter a problem or have a question, please [open an issue](https://github.com/Kruszoneq/macUSB/issues).

---

## ⚖️ License

Licensed under the **MIT License**.

Copyright © 2025-2027 Krystian Pierz

---

## 📄 Third Party Notices

macUSB includes `wimlib-imagex` 1.14.5 from [wimlib](https://wimlib.net/), Copyright © 2012-2023 Eric Biggers, as a separate, unmodified program. It is licensed under the [GNU General Public License v3.0 or later](ThirdParty/wimlib/COPYING.GPLv3), not under the MIT License. Its license files, source code, and build scripts are in [`ThirdParty/wimlib`](ThirdParty/wimlib).
