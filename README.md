# <img src="docs/readme-assets/images/macUSBicon.png" alt="macUSB" width="64" height="64" style="vertical-align: middle;">&nbsp;&nbsp;macUSB

*The all-in-one bootable USB creator for Mac*

[![Latest release](https://img.shields.io/github/v/release/Kruszoneq/macUSB?label=Latest%20release&color=blue)](https://github.com/Kruszoneq/macUSB/releases/latest) ![macOS 14.6 or later](https://img.shields.io/badge/macOS-14.6%2B-black) ![Notarized by Apple](https://img.shields.io/badge/Notarized-by%20Apple-success)

**macUSB** helps you create bootable macOS, Linux, and Windows USB drives on your Mac. You can use a file you already have or download a macOS installer directly in the app.

[Download](#-download-macusb) · [Quick Start](#-quick-start) · [macOS Downloader](#-macos-downloader) · [macOS](#-macos-support) · [Windows](#-windows-support) · [Linux](#-linux-support) · [Raw Images](#-raw-image-writing)

---

<p align="center">
  <img src="docs/readme-assets/images/macusb-readme-hero.gif" alt="macUSB UI preview" width="980">
</p>

---

## ☕ Support the Project

**macUSB is, and always will be, completely free.** Every update and feature is available to everyone.  
If the project helps you, you can support ongoing development:

<a href="https://www.buymeacoffee.com/kruszoneq" target="_blank"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" style="height: 60px !important;width: 217px !important;" ></a>

---

## 📥 Download macUSB

You can get macUSB from these sources:

- **GitHub:** [latest release](https://github.com/Kruszoneq/macUSB/releases/latest)
- **Website:** [macusb.app](https://macusb.app/)
- **Homebrew:**

  ```bash
  brew install --cask macusb
  ```

> [!IMPORTANT]
> These are the only official sources. Do not download macUSB from anywhere else.

---

## ✅ Key Features

- **Built-in downloader:** Download macOS installers, including Public Betas, directly from Apple.
- **Local files:** Create a bootable drive from an installer or disk image you already have.
- **Linux and Windows support:** Create bootable drives from supported `.iso` images and automate parts of Windows Setup.
- **Older macOS on Apple silicon:** Create older macOS installers while macUSB handles compatibility for you.
- **Automatic drive preparation:** Let macUSB check the capacity of your drive and prepare it for the selected system.
- **Checksum calculation:** Calculate the SHA-256 checksum of a `.dmg`, `.cdr`, `.iso`, or raw `.img` file.

---

## ⚡ Quick Start

> [!WARNING]
> Creating a bootable drive erases all data on the selected drive, SD card, or volume.

1. [Install macUSB](#-download-macusb) in the `/Applications` folder. Its helper does not work from any other location.
2. Open macUSB and turn on the two permissions described below.
3. Click **Choose…** to select a file, then click **Analyze**. If you need a macOS installer, click **Download…** instead.
4. Choose the target USB drive or SD card, then click **Continue**.
5. Review the details and click **Start**. Check the drive or volume name before you click **Erase**.
6. When the drive is ready, click **Eject Drive** before you disconnect it.

> [!IMPORTANT]
> Turn on **Full Disk Access** and **App Background Activity** for macUSB in System Settings. You need both to create a bootable drive, but the macOS downloader needs only **App Background Activity**.

**Full Disk Access** lets macUSB read the selected file and write to the USB drive. Without it, macOS blocks some operations, such as writing Linux images. For details, see [Why macUSB Requires Full Disk Access](docs/FULL_DISK_ACCESS.md).

**App Background Activity** lets macUSB run its helper, which prepares installers, formats drives, and writes data.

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

## 🧭 Workflow Previews

<table align="center">
  <tr>
    <td align="center" valign="top">
      <strong>macOS Installer</strong><br>
      <a href="docs/readme-assets/app-screens/ConfirmationMacOSBigSur.png">
        <img src="docs/readme-assets/app-screens/ConfirmationMacOSBigSur.png" alt="macOS installer workflow details" width="190">
      </a><br>
      <sub>Check the macOS version, target drive, and creation steps before you start.</sub>
    </td>
    <td align="center" valign="top">
      <strong>Linux Image</strong><br>
      <a href="docs/readme-assets/app-screens/ConfirmationUbuntu.png">
        <img src="docs/readme-assets/app-screens/ConfirmationUbuntu.png" alt="Linux workflow details" width="190">
      </a><br>
      <sub>If macOS says the disk is unreadable while macUSB writes the Linux image, click <strong>Ignore</strong>. This message is expected.</sub>
    </td>
    <td align="center" valign="top">
      <strong>Windows Installer</strong><br>
      <a href="docs/readme-assets/app-screens/ConfigurationWindowsEleven.png">
        <img src="docs/readme-assets/app-screens/ConfigurationWindowsEleven.png" alt="Windows setup configuration options" width="190">
      </a><br>
      <sub>Choose which Windows restrictions to bypass and which setup steps to automate.</sub>
    </td>
  </tr>
</table>

---

## 🌐 macOS Downloader

You can download macOS and older OS X installers directly from Apple by choosing **Tools → Download macOS Installer…**. macUSB checks the available disk space, downloads and verifies the files, and prepares a ready-to-use installer.

By default, the list shows the latest stable version of each system, but you can click **Options** to show all versions or Public Betas. Installers that macUSB recognizes in `/Applications` are marked as downloaded.

<table align="center">
  <tr>
    <td align="center" valign="top">
      <strong>1. Installer List</strong><br>
      <a href="docs/readme-assets/app-screens/DownloaderCatalogOverview.png">
        <img src="docs/readme-assets/app-screens/DownloaderCatalogOverview.png" alt="Downloader installer list" width="190">
      </a><br>
      <sub>Choose the macOS version you want to download.</sub>
    </td>
    <td align="center" valign="top">
      <strong>2. Download Progress</strong><br>
      <a href="docs/readme-assets/app-screens/DownloaderProgress.png">
        <img src="docs/readme-assets/app-screens/DownloaderProgress.png" alt="Downloader progress view" width="190">
      </a><br>
      <sub>Follow the download, verification, and installer preparation.</sub>
    </td>
    <td align="center" valign="top">
      <strong>3. Download Summary</strong><br>
      <a href="docs/readme-assets/app-screens/DownloaderCompleted.png">
        <img src="docs/readme-assets/app-screens/DownloaderCompleted.png" alt="Downloader summary view" width="190">
      </a><br>
      <sub>Show the installer in Finder or use it right away to create a USB drive.</sub>
    </td>
  </tr>
</table>

By default, macUSB saves the installer as an `.app` in `/Applications`. To save it as a disk image instead, click **Options** and turn on **Save the installer as a disk image (.dmg)**. When you click **Download**, macUSB asks for a file name and location, and then creates a read-only disk image.

You can also download macOS IPSW files to restore a Mac with Apple silicon or create a virtual machine. To do this, click **Options** and turn on **Download IPSW files instead of installers**. macUSB verifies each file against the SHA-256 checksum provided by Apple. IPSW files cannot be used to create a bootable USB drive.

---

## ⚙️ Requirements

### Your Mac

macUSB requires **macOS Sonoma 14.6** or later and works on Macs with Apple silicon or an Intel processor. You also need free disk space for downloads and, depending on the selected file and system, for temporary files created while preparing the drive.

### USB Drive or SD Card

You can use a USB drive or an SD card in a built-in Apple reader or an external reader. Its capacity must be at least 5% larger than the source file, which macUSB checks before you continue. For better performance, use USB 3.0 or faster.

> [!NOTE]
> Support for external hard drives and SSDs is off each time you open macUSB to help prevent you from erasing the wrong drive. To turn it on, choose **Options → Support External Hard Drives**.

### Supported Files

For macOS, you can use `.dmg`, `.cdr`, `.iso`, and `.app` files. For Windows and Linux, use an `.iso` image. [Raw image writing](#-raw-image-writing) supports `.iso` and `.img` files.

---

## 🍎 macOS Support

macUSB creates bootable USB installers for systems from **Mac OS X Tiger 10.4** through **macOS Golden Gate 27**. Some systems have additional requirements.[^1]

On a Mac with **Apple silicon**, some installers from **OS X Yosemite through macOS Catalina** require **Rosetta**. macUSB checks for it automatically and offers to install it if needed.

> [!NOTE]
> For **Mac OS X Lion 10.7 and later**, you can erase a single volume without changing the others on the drive. Hold **Option (⌥)** while choosing the target to show existing **HFS+** volumes on **GPT**-partitioned USB drives and SD cards.

[^1]: **Additional requirements:**

    - **macOS Golden Gate 27:** You need a Mac with **Apple silicon** to create the installer, but it does not need to be running macOS Golden Gate.
    - **macOS Sierra 10.12:** Only version **10.12.6** is supported.
    - **OS X Mavericks 10.9:** Use the image from [Mavericks Forever](https://mavericksforever.com/), which has been fully tested. Other sources may fail.
    - **Mac OS X Tiger 10.4:** macUSB automatically recognizes **single-DVD** images and the first disc of **multi-DVD** sets, but other discs may not be recognized correctly. To use them, choose **Options → Skip File Analysis → Mac OS X Tiger 10.4 (Multi DVD)**.

---

## 🪟 Windows Support

macUSB creates bootable USB drives from original Microsoft `.iso` images of **Windows Vista through Windows 11** and **Windows Server 2008 R2 through Windows Server 2025**. It automatically detects the Windows version, Service Pack, and architecture. Windows XP and Windows Server 2003 are recognized, but you cannot create bootable drives for them.

The available boot modes depend on the Windows version:

| Windows version | Legacy BIOS | UEFI |
|---|:---:|:---:|
| Windows Vista, Windows 7, Windows Server 2008 R2 | ✓ | — |
| Windows 8, Windows 8.1, Windows 10, Windows Server 2012 through 2022 | ✓ | ✓ |
| Windows 11, Windows Server 2025 | — | ✓ |

ARM images support UEFI only. When you choose legacy BIOS, macUSB also installs the [macUSBoot](https://github.com/Kruszoneq/macUSBoot) bootloader on the drive.

For 64-bit Windows 10 and Windows 11, macUSB can automate parts of Windows Setup. You can create a local account, use the language and region settings from your Mac, and skip Wi-Fi setup and privacy questions. You can also bypass the Microsoft account requirement and prevent automatic BitLocker encryption. For Windows 11, you can bypass the TPM 2.0, Secure Boot, and RAM requirements as well.

macUSB formats Windows drives as **MBR** with **FAT32**, which has a **4 GB limit per file**. If `install.wim` is larger, macUSB automatically splits it into smaller files using the bundled [`wimlib`](#-third-party-notices).

---

## 🐧 Linux Support

macUSB creates bootable USB drives from Linux `.iso` images and tries to detect the distribution, version, and architecture automatically. ARM images are labeled in the app, for example `Linux - Ubuntu 26.04 (ARM)`. If macUSB recognizes a Linux image but not its distribution, you can still use it to create a bootable drive.

> [!NOTE]
> Linux support has been tested with 19 distributions.[^2]

[^2]: **Tested distributions:** *Ubuntu*, *Kali Linux*, *NixOS*, *Garuda Linux*, *openSUSE Leap*, *Gentoo*, *Rocky Linux*, *Linux Mint*, *Fedora Workstation*, *Manjaro*, *Zorin OS*, *CachyOS*, *AlmaLinux*, *Debian*, *Arch Linux*, *MX Linux*, *Pop!_OS*, *EndeavourOS*, and *elementary OS*. All tests used the latest versions available on April 30, 2026. Booting was tested on a 2017 MacBook Air, a Dell OptiPlex 5040 with UEFI, and an ASUS F52Q with legacy BIOS.

---

## 💾 Raw Image Writing

To write an `.iso` or `.img` file directly to a USB drive or SD card, choose **Tools → Write Raw Image to USB Drive…**. You can also use this option if macUSB does not recognize a Linux image.

After writing a Linux or raw image, macUSB uses SHA-256 to verify that the data on the drive matches the source file.

> [!NOTE]
> The drive may not be bootable, depending on the structure and compatibility of the source image.

---

## 🧩 PowerPC Notes

To start a PowerPC Mac from a USB installer created with macUSB, follow the [Open Firmware USB boot guide](https://macusb.app/pages/guides/ppc_boot_instructions.html).

> [!NOTE]
> Not every PowerPC Mac can boot from USB, because compatibility depends on the Mac model and its Open Firmware version.

---

## 🌍 Available Languages

macUSB uses your system language by default, but you can change it in **Options → Language**. The app is available in Polish, English, German, Japanese, French, Spanish, Brazilian Portuguese, Simplified Chinese, Russian, Italian, Ukrainian, Vietnamese, Turkish, Dutch, and Persian.

---

## 🔍 Why macUSB Exists

Creating a bootable installer for **macOS Catalina or older** can be difficult on a modern Mac, especially one with Apple silicon, because older installers often conflict with newer system requirements. macUSB was created to guide you through this process with solutions tested in practice.

Thanks to user feedback, it has since grown to include a macOS downloader and support for Linux and Windows.

---

## 🛠️ Troubleshooting

If you have a problem or question, [open an issue](https://github.com/Kruszoneq/macUSB/issues) on GitHub.

---

## ⚖️ License

macUSB is available under the [MIT License](LICENSE.txt).

Copyright © 2025-2027 Krystian Pierz

---

## 📄 Third-Party Notices

macUSB includes `wimlib-imagex` 1.14.5 from [wimlib](https://wimlib.net/), Copyright © 2012-2023 Eric Biggers, as a separate, unmodified program. It is licensed under the [GNU General Public License v3.0 or later](ThirdParty/wimlib/COPYING.GPLv3), not under the MIT License. Its license files, source code, and build scripts are in [`ThirdParty/wimlib`](ThirdParty/wimlib).
