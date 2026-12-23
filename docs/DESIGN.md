# macUSB Design Rules

## Purpose

This document defines visual and UX rules for macUSB pages ("Signal" design).
It describes how interfaces should look and behave, not what exact marketing copy they contain.
All values live as custom properties at the top of `assets/css/style.css`.

## Visual Direction

- Minimal landing-page style: one idea per section, short copy, large headings, generous whitespace.
- Color carries the structure: each landing section is a flat full-width color band. No gradients, glows, shadows, or decorative elements.
- Use real product screenshots as primary visual proof, cropped by the bottom edge of their band.
- Do not use Apple's macOS icons as page graphics. They may appear only inside app screenshots.

## Theme System

- Support both light and dark themes across all pages.
- Theme defaults from `prefers-color-scheme` on first load; the user's choice persists in `localStorage`.
- Theme switching is exposed in the navbar through the theme toggle.
- Signal blue and the green band are the same in both themes. Sky and amber bands and the neutral surfaces have dark variants.

## Typography

- One typeface: `Instrument Sans` (400, 500, 600), loaded from Google Fonts with `display=swap`, with system sans-serif fallbacks. Every page includes the font links before `style.css`.
- Headings use weight 600 with tight tracking and balanced wrapping.
- Body text is 18px; lead and feature text is 20px. Do not go below 14px.
- Code uses the system monospace stack.

## Color

- Signal blue `#0a5fe8`: hero, secondary page headers, and closing section, with white text. Darker blues (`#0049c2`, `#003a9d`) are for controls on blue.
- Bands: sky (`--band-sky`), green (`--band-green`), amber (`--band-amber`), each with its own heading (`-ink`) and body (`-text`) color. Text on a band always uses that band's colors.
- Links outside blue surfaces use `--color-link`.
- Keep WCAG AA contrast in both themes.

## Layout and Spacing

- Content width is 1240px (`.wrap`) with 32px gutters, 20px on mobile. Secondary pages use an 800px reading column.
- Sections use 96-112px vertical padding, 72-80px on small screens.
- Breakpoints: 1240px (window fan becomes full-bleed), 1080px (narrower feature media), 900px (features stack), 760px (mobile), 360px (brand shows the icon only).
- No horizontal overflow at any width from 320px.

## Buttons and Action Hierarchy

- `cta-button` is the primary conversion action: white on blue.
- `brew-toggle` and `support-button` are secondary actions: darker blue with white text.
- Buttons are 54px high with a 14px radius, a 20px icon, and a 10px gap. Above 900px the three buttons share one equal width, so the row is symmetrical around the page axis. From 761px to 900px they keep their natural width, and on mobile they stack at full width.
- `Support macUSB` always stays at the top of the landing page, next to the download buttons.
- Support buttons transition to Buy Me a Coffee yellow (`#FFDD00`) on hover and run a single two-second coffee-to-smile-to-coffee icon cycle; reduced-motion mode keeps the coffee icon static.

## Landing Section Types

- `hero`: centered heading, actions, requirements line, and `window-fan` with three app windows.
- `band` + `feature` (optionally `feature-flip`): copy next to one screenshot. Alternate the media side.
- `band` + `statement`: oversized heading with a short paragraph and no media.
- `pair`: two short text sections side by side on the neutral background.
- Do not add kicker labels to landing sections.

## Guide and Info Page Rules

- Secondary pages (`pages/guides/`, `pages/info/`) use `main.page` with a blue `page-header` (title and lead), followed by kicker + `h2` sections separated by a thin divider, with no card chrome.
- Kickers are short sentence-style labels in the link color, not uppercase.
- Shared components: `info-callout` (key statement with a shield icon on a sky panel), `info-toc` (two-column link list, single column on mobile), `info-steps` with `info-figure` (framed screenshot plus muted caption, centered, max width 600px), `info-table` (hairline-bordered, horizontally scrollable on narrow screens), `kbd`, and `code-block`.
- Privacy statements on info pages must be shown as an `info-callout`, not as body text.
- Do not use a `<nav>` element for in-page content: the global `nav` rule and `partials-nav-footer.js` target the shared navbar. Use `role="navigation"` on a `div` instead.

## Motion and Accessibility

- Motion is limited to the hero window entrance, `.reveal` on scroll, and hover or toggle feedback.
- Respect `prefers-reduced-motion: reduce` and disable non-essential animation.
- `.reveal` content must stay visible without JavaScript.
- Keep keyboard-accessible controls and a visible focus outline: blue on neutral surfaces, white on blue.
- Preserve semantic heading order and meaningful alt text.

## Shared Chrome Rules

- Navbar and footer are shared partials and must not be duplicated per page.
- The navbar is transparent with white text over the blue top of the page and becomes a solid neutral bar after scrolling 30px, so every page must start with a blue section.
- The closing section and footer are the same on every page.
- Any visual changes to shared chrome must be reflected in `docs/PARTIALS.md` and this file.
