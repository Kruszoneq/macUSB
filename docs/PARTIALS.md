# Navbar and Footer Partials

## Purpose

This document is the source-of-truth reference for shared navbar/footer content and integration rules.
Runtime markup lives in:

- `pages/partials.html` (navbar)
- `pages/footer.html` (closing section and footer)

## Integration Contract

Primary content pages must include:

- `<div id="navbar"></div>`
- `<div id="footer"></div>`

and load shared injection runtime:

- `assets/js/core/partials-nav-footer.js`

Pages must also load `assets/js/common/homebrew-toggle.js` and `assets/js/common/release-fetch.js`, which run the Homebrew button and the version label in the closing section and footer.

The script injects:

- `${basePrefix}/pages/partials.html`
- `${basePrefix}/pages/footer.html`

A page can add its own footnotes by placing them inside `<div id="footer">`. The script moves them into the `[data-footer-note]` slot of the footer.

## Base Path Rules

- Keep `{{BASE}}` placeholders in partial markup where project-local links/assets are used.
- `partials-nav-footer.js` replaces `{{BASE}}` at runtime for:
  - local mode (`''`)
  - GitHub Pages mode (`/macUSB`)

## Current Navbar Content (must exist)

- Brand link to homepage (`{{BASE}}/index.html`)
  - icon: `{{BASE}}/assets/icon/macUSBicon-v2.png`, always visible
  - label: `macUSB`, hidden at 360px and below
- Right-side FDA information link (before the GitHub link):
  - target `{{BASE}}/pages/info/full_disk_access.html` (same tab)
  - shares the `github-link` styling
  - label `About FDA`
- Right-side GitHub link:
  - `https://github.com/Kruszoneq/macUSB`
- Theme toggle button:
  - role `switch`
  - dynamic `aria-checked`
  - label/title updated by theme runtime

## Current Closing Section and Footer Content (must exist)

- Closing section (`#open-source`, blue): heading `Fully open, always free` and three actions with the same look as in the hero:
  - `Download for macOS` -> `https://github.com/Kruszoneq/macUSB/releases`
  - `Download via Homebrew`, which reveals the `#brew-command-footer` panel
  - `Support macUSB` -> `https://www.buymeacoffee.com/kruszoneq`, with the yellow hover and coffee-to-smile icon cycle described in `docs/DESIGN.md`
- Footnote slot: `data-footer-note` (empty unless the page provides notes)
- Latest release placeholder element:
  - `data-latest-version`
  - default text `Latest release`
- Copyright line:
  - `Copyright © 2025-2026 Krystian Pierz`
  - only the name `Krystian Pierz` is an unobtrusive link to `https://github.com/Kruszoneq` (opens in a new tab); it inherits the surrounding color and has no underline, so it looks like plain text at rest, turns to the ink color on hover, and keeps the keyboard focus ring

## Editing Constraints

- Do not copy/paste navbar/footer into each page; keep partial injection architecture.
- Keep accessibility attributes intact for interactive elements.
- Keep icon + label structure for CTA and support links.
- When navbar/footer content changes, update this document in the same change set.
