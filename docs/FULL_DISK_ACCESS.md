# Why macUSB Requires Full Disk Access

> [!IMPORTANT]
> **macUSB NEVER READS OR STORES any of your private data.** It works only with:
>
> - the source files you select (an installer app, a disk image, or an ISO),
> - the USB drive you select as the target,
> - files in its own temporary location (`macUSB_temp`), which it creates and cleans up itself.
>
> The macOS downloader additionally saves the installer it builds to `/Applications` or to a folder you choose, and an IPSW file to the location you choose. The only other thing it does with protected locations is a brief access check that confirms Full Disk Access is turned on; see [How macUSB checks that Full Disk Access is on](#how-macusb-checks-that-full-disk-access-is-on).

## What Full Disk Access is

Full Disk Access is a macOS privacy setting in **System Settings → Privacy & Security → Full Disk Access**. When it is turned on for an app, macOS no longer stops that app from opening protected locations, such as the Desktop, Documents, and Downloads folders, other apps' data, and removable drives.

When the setting is turned on, macOS shows a strong warning about what such an app *could* reach; see [The Full Disk Access prompt in macOS 27.3](#the-full-disk-access-prompt-in-macos-273).

## How macUSB checks that Full Disk Access is on

Apple does not let apps read the privacy database (TCC) that records which apps have Full Disk Access, so the only way to confirm the setting is to try to access a protected location. macUSB first tries to read a single byte of a system Time Machine preferences file. If that result is inconclusive, for example because the file does not exist, it checks whether it can open the Mail, Messages, Safari, and HomeKit folders in your Library folder and read the first directory entry.

**This is only a yes-or-no test of access. macUSB does not open or read any messages, email, browsing history, or other private content, does not keep or display anything it touches, and does not send anything anywhere.** The byte and the directory entry are discarded at once; the only outcome macUSB uses is whether macOS allowed the attempt.

## What macUSB connects to

**macUSB does not collect or send any analytics data.** It sends no information about you or your Mac. Its only network connections are:

- **At launch:** one request to `raw.githubusercontent.com` for a small file with the latest macUSB version number, used to tell you when an update is available. You can repeat it from the menu.
- **In the macOS downloader, when you open it:** requests to `swscan.apple.com` for Apple's software catalogs, and then to Apple's servers to check the size of and download the installer you choose. If you switch the downloader to IPSW files, it instead contacts `mesu.apple.com` for the current IPSW list and `updates.cdn-apple.com` to check and download the files.

Links to the website, GitHub, and support pages open in your browser only when you click them.

## How macUSB creates a drive

Creating a bootable drive requires administrator privileges: erasing and formatting the drive, writing an image directly to it, or running Apple's `createinstallmedia`. macUSB does this through its own helper tool, which macOS registers as a background system service (approved under **Allow in the Background** in **Login Items & Extensions**).

macOS treats the helper as part of macUSB, so it uses macUSB's privacy settings. However, a background service **cannot ask for permission**: macOS never shows a consent prompt for it. Whenever the helper reaches a protected location that macUSB has no permission for, macOS denies access immediately, without a prompt.

## Is Full Disk Access really necessary?

Whether macUSB could drop this requirement was examined in detail on macOS 27.3. The analysis covered system privacy logs for every creation path, test runs with the permission revoked, and a reworked version of the app built specifically to avoid it.

### macOS installers work without it

Apple's `createinstallmedia` and the `asr` restore tool used for older OS X versions write to a **mounted volume** on the USB drive. For that kind of access, macOS accepts the narrower **Removable Volumes** permission, which it requests when the app first accesses a USB drive. With that permission granted, macOS installers are created successfully without Full Disk Access, as long as the source is not stored in a protected folder that the helper has to read itself.

### Raw writing is denied without it

Linux images, other raw disk images, and the macUSBoot loader for Windows in BIOS mode are written block by block **to the drive device itself**, not to a volume on it. Verification of a raw image also reads the drive device back.

For a background service, macOS accepts only Full Disk Access for direct device access. The Removable Volumes permission belongs to the user account and does not apply here, regardless of administrator privileges. Without Full Disk Access, every attempt to write to the drive device is denied.

### Protected folders cannot be read by the helper

When a source file is stored on the Desktop or in Documents or Downloads and the helper has to open it itself, macOS denies access. This affects raw images, installer apps and images that the helper copies before writing, and Windows ISO images that the helper mounts.

### The workaround that was attempted

A reworked version of macUSB was built in which the helper never opens a source file on its own:

- the app opened the selected source and passed it to the helper as an already open file,
- the app mounted Windows ISO images itself,
- installer apps stored in protected folders were blocked during analysis, with a request to move them to Applications,
- the Full Disk Access requirement was removed.

Reading sources from protected folders then worked as intended. Writing raw images to the drive was still denied, because direct device access requires Full Disk Access regardless of how the source is provided. Fixing that would need yet another mechanism just to open the drive, and some cases would remain unreliable: on a blank drive with no mounted volume, macOS does not request Removable Volumes access, so the helper may be denied without any prompt.

### Summary

| Operation | Without Full Disk Access |
|---|---|
| Creating a macOS installer with `createinstallmedia` or `asr` | Works with Removable Volumes access |
| Writing a Linux image or another raw image to the drive | Denied |
| Verifying a raw image after writing | Denied |
| Installing the macUSBoot loader for Windows in BIOS mode | Denied |
| Reading a source that the helper opens from the Desktop, Documents, or Downloads | Denied |
| Writing to a blank drive with no mounted volume | Unreliable |

## What happens if Full Disk Access is not granted

Some workflows can still work without it. Creating a macOS installer with `createinstallmedia` can complete correctly. Workflows that write to the drive device directly through `rdisk`, such as creating Linux media or installing macUSBoot, are denied by macOS and end with an error.

## Why the requirement stays

Supporting all of these cases without Full Disk Access would require a separate workaround for nearly every creation path, plus a dedicated mechanism just to open the USB drive for writing. That adds complexity and risk to the most sensitive, data-erasing part of the app, and some cases would still fail without a clear explanation. Users would also have to move installers out of their Desktop, Documents, and Downloads folders.

Full Disk Access covers every creation path with a single setting, so macUSB keeps requiring it and uses it only for the files and drive involved in creating bootable media.

## The Full Disk Access prompt in macOS 27.3

Starting with macOS 27.3, Apple changed how Full Disk Access is granted. Apps are no longer added to the Full Disk Access list automatically, and before turning it on, macOS first suggests limiting the app to specific folders or apps. If full access is chosen, macOS then shows a detailed summary of everything an app with this permission *could* reach: messages, email, photos, browsing history, and data from other user accounts, often with real counts and previews.

The prompt is the same for every app that asks for Full Disk Access, and it is intentionally worded strongly. It lists what the permission makes *possible* in general. It is not a list of what macUSB actually accesses.

Limiting access to specific folders is not enough for macUSB. That option can cover source files in the chosen folders, but not direct writing to the USB drive, which the helper needs for raw images, their verification, and macUSBoot.

To grant full access in macOS 27.3:

1. Open **System Settings → Privacy & Security → Full Disk Access**. The button in macUSB may take you only to **Privacy & Security**; if so, open **Full Disk Access** from the list there.
2. If macUSB is not on the list, click **+** below it, select macUSB in your Applications folder, and click **Add**. Dragging the app into the list no longer works.
3. When macOS suggests choosing specific folders or apps instead, click **Bypass System Protections**.
4. Review the summary of what the permission allows and click **OK** on each warning, then click **Turn On Full Disk Access**.
5. Enter the administrator password and click **Modify Settings**.
6. Quit and reopen macUSB.

On earlier versions of macOS, macUSB appears in the list by itself, so step 2 is not needed.

> [!IMPORTANT]
> **macUSB does not read or store any of your private data.** Despite what the macOS summary lists, macUSB does not read your messages, email, photos, browsing history, documents, or any other personal files. Full Disk Access is used only to read the source you select, write to the USB drive you select, and manage macUSB's own temporary files.

For more details, see [Apple's guide to Full Disk Access](https://support.apple.com/149699).
