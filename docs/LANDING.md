# Landing Page Specification

## Scope

This document describes the actual structure, content, and behavior of `index.html`.

## Search and Social Preview Metadata

- Browser title: `macUSB - The all-in-one bootable USB creator for Mac`
- Canonical URL: `https://www.macusb.app/`
- Preferred preview image: `assets/social/macusb-search-preview.png` (`1280 × 1280` PNG)
- `index.html` declares the absolute production image URL through `og:image`.
- JSON-LD uses an `@graph` containing a `WebPage` entity and its `SoftwareApplication` main entity.
- The `WebPage` entity declares the canonical page identity, browser-title-aligned name, meta-description-aligned description, and the preview image as a `1280 × 1280` `ImageObject`.
- The `SoftwareApplication` entity identifies macUSB as a free macOS utility requiring macOS 14.6 or later, with GitHub Releases as the offer and download destination and the GitHub repository as its matching external identity.

## Section Order and Content

1. Hero (`.hero`, blue)
- Heading: `The all-in-one bootable USB creator for Mac`
- Actions (`#download`):
  - `Download for macOS` (GitHub releases; replaced at runtime with the latest `.dmg` on desktop)
  - `Download via Homebrew` (reveals the command panel)
  - `Support macUSB` (Buy Me a Coffee; must stay at the top of the page next to the other buttons)
- Requirements line: `Free and open source. macOS 14.6 or newer.`
- Window fan (`#screenshots`):
  - left: `assets/screenshots/app-v2/02-source-target-analysis.png`
  - center: `assets/screenshots/app-v2/04-creation-progress.png`
  - right: `assets/screenshots/app-v2/05-operation-result.png`

2. macOS Downloader (`#downloader`, sky band)
- Heading: `Pull official macOS installers straight from Apple`
- Copy: `Skip third-party mirrors. Select a release and download verified, official macOS installers directly within the app.`
- Screenshot: `assets/screenshots/downloader/01-installer-list.png`

3. Windows + Linux (`#platform-support`, green band)
- Heading: `Smart Windows and Linux image validation`
- Copy: `Drop a Windows or Linux ISO to instantly verify the exact OS release, edition, and architecture before flashing. Oversized .wim files are split automatically.¹`
- Screenshot: `assets/screenshots/windows-linux/06-ubuntu.png`

4. Legacy macOS (`#why`, amber band)
- Heading: `Bypass Apple Silicon restrictions`
- Copy: `Creating older macOS installers on Apple Silicon frequently fails due to expired certificates. macUSB handles the validation errors automatically.`

5. Pair (neutral background)
- `#windows-setup`: `Simplify Windows installation`
  - `Skip strict Windows 11 hardware checks, remove the mandatory Microsoft account requirement, and disable automatic BitLocker encryption.`
- `#native-performance`: `Built natively with Swift`
  - `No Electron, no web wrappers. A lightweight, natively compiled app designed exclusively for macOS.`

6. Closing section and footer (shared partial, see `docs/PARTIALS.md`)
- Footnote `1` (`#footnote-wimlib`) is written in `index.html` inside `#footer` and moved into the footer at runtime:
  `1. Splitting Windows .wim files requires the free wimlib package. It isn’t included with macUSB and must be installed separately, for example with Homebrew.`

## Homebrew Panel Behavior

Defined by `assets/js/common/homebrew-toggle.js`, for the hero and the closing section.

- A `.brew-toggle` opens and closes the panel named in its `aria-controls` and updates `aria-expanded`.
- `.brew-copy-button` copies the command of its own panel and shows a check mark for `2000ms`.

## Runtime Dependencies

`index.html` must include:

- `assets/js/core/partials-nav-footer.js`
- `assets/js/core/scroll-top-reload.js`
- `assets/js/common/homebrew-toggle.js`
- `assets/js/common/reveal.js`
- `assets/js/common/release-fetch.js`

## Change Management Rule

If landing copy, section order, or behavior changes, update this document in the same change set.
