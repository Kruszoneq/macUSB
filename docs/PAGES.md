# Secondary Pages

## Scope

This document lists the secondary pages of the website (everything except `index.html`), their folders, and structure.
Shared navbar and footer are described in `docs/PARTIALS.md`; visual rules are in `docs/DESIGN.md`.

## Folder Layout

- `pages/guides/`: step-by-step guides.
- `pages/info/`: informational documents that explain app behavior and requirements.
- `pages/partials.html`, `pages/footer.html`: shared navbar and footer partials (not standalone pages).
- Page-specific screenshots live in `assets/screenshots/<topic>/`.

## Guides

### `pages/guides/ppc_boot_instructions.html`

- Canonical URL: `https://www.macusb.app/pages/guides/ppc_boot_instructions.html`
- Open Firmware USB boot instructions for PowerPC Macs. Also reachable through the `ppcboot/` redirect.

## Info Pages

### `pages/info/full_disk_access.html`

- Canonical URL: `https://www.macusb.app/pages/info/full_disk_access.html`
- Title: `Why macUSB Requires Full Disk Access`
- Source: adapted from `docs/FULL_DISK_ACCESS.md` on the `development` branch of the app repository. Keep it in sync with that document.
- Body classes: `ppc-guide-page info-page`.
- Section order:
  1. Privacy callout (`info-callout`): macUSB never reads or stores any of the user's private data; lists what it works with.
  2. On this page (`info-toc`).
  3. `#what-it-is`: what Full Disk Access is.
  4. `#macos-27-3`: the macOS 27.3 warning prompt and why it does not describe macUSB's behavior.
  5. `#how-to-enable`: numbered steps to turn it on in macOS 27.3, with screenshots.
  6. Privacy reminder callout.
  7. `#how-it-checks`: how macUSB checks that the permission is on (yes-or-no access test only).
  8. `#network`: the only network connections macUSB makes; no analytics.
  9. `#how-it-works`: why the helper tool cannot ask for permission.
  10. `#necessary`: analysis of whether the requirement can be dropped, with a summary table.
  11. `#not-granted`: what still works without the permission.
  12. `#why-it-stays`: rationale, plus a link to Apple's guide.
- Screenshots (`assets/screenshots/full-disk-access/`), shown in step order:
  - `05-protection-warning.png` (macOS warning, shown in `#macos-27-3`)
  - `01-privacy-security.png`, `02-full-disk-access-empty.png`, `03-add-macusb.png`, `04-bypass-system-protections.png`, `06-turn-on-full-disk-access.png`, `07-macusb-enabled.png` (shown in `#how-to-enable`)
- Linked from the shared navbar (`About FDA`). Not linked from the landing page.
