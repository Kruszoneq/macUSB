# Site Map and Integration

This document explains what each page is for and how the shared parts fit together. Exact wording and markup live in the HTML files.

## Tone

Write for someone who wants a working USB drive, not a lesson in how it is made. Use plain language, explain a technical term when it cannot be avoided, and promise only what the app really does.

The wording follows Apple's style, like the app itself, and every page uses the same terms:

- Headings use sentence case and name a benefit where they can. Descriptions are two or three short sentences, addressed to the reader.
- Write *Apple silicon*, *Mac computers*, *USB drive*, *turn on*, *choose*, and *14.6 or later*. Avoid *flash*, *media*, and *ISO* on its own: it is an *.iso image*.
- Name settings and buttons exactly as macOS and the app do, for example *App Background Activity*.
- Use contractions and curly apostrophes in the page text.

## Languages

English is the original. Its pages keep addresses without a language, and every other language has a copy of them in its own folder, such as `pl/pages/info/privacy.html`. The folder is the language code in lowercase, and the pages use the same code in `lang`.

- **Suggestion:** On an English page, `core/language.js` compares the browser's languages with the available ones. If another one fits better, a full-width banner slides up from the bottom of the screen and offers the same page in that language. Closing it keeps English and is remembered. The browser's language never redirects on its own: Google advises against it, and people should get the page they clicked.
- **Manual choice:** The language links in the footer lead to the same page in another language and save the choice in the browser. A small note below them says so. From then on, an address without a language opens the chosen one. An address with a language never redirects, so a shared link always opens the same page.
- **Search engines:** The `hreflang` links in `<head>` list every version of a page, with the English one as `x-default`. `language.js` reads them too, so it must come after them. A page without them stays in English.
- **Text in scripts:** Texts that scripts show on translated pages come from `data-` attributes in the HTML, so a translation needs no change in the scripts. The suggestion's text is in the `data-suggestion` attributes on the language links in the footer, which are the same in every language.
- **Wording:** Use the terms and the form of address in [GLOSSARY.md](GLOSSARY.md), which follows the app's localization and macOS.

When the English text changes, change the translations too. `python3 tools/check_translations.py` cannot judge the wording, but it reports:

- structure or links that differ from the English page,
- numbers that differ, such as the minimum macOS version, the download count, or the copyright years,
- text left in English,
- search descriptions longer than 160 characters,
- release notes that are not translated or do not match GitHub.

Text that is right to keep in English goes into `NAMES` (names, the same in every language) or `SAME_AS_ENGLISH` (words of one language) in the script. Commands to type belong in `<code>` or `<span class="kbd">`, which the script leaves alone.

To add a language, copy the pages from an existing one and translate them, and add its own landing page screenshots and [link preview](#search-and-sharing). Then add its `hreflang` link to every page, its link to every footer, its block to `404.html`, its addresses to `sitemap.xml`, and its [release notes](#release-notes). The check reports what is missing. Also add its column to [GLOSSARY.md](GLOSSARY.md) and its words to `SAME_AS_ENGLISH`. Instrument Sans has only Latin letters here, so a language in another script, such as Russian, uses the system font for the whole page. Add it to the `:root:lang()` rule at the top of the stylesheet, and leave out the font preload.

## Landing page (`index.html`)

The page should answer three questions quickly: what macUSB does, why it is worth using, and how to get it.

| Section | Purpose |
|---|---|
| Hero | Says what the app is, offers the download with the latest version, its changes, and a short demo, and shows the app at work |
| `#downloader` | Official macOS installers, directly from Apple |
| `#platform-support` | Windows and Linux images are recognized before writing, and other images can be written as they are |
| `#compatibility` | The range of supported systems, with a link to the page that lists them all |
| `#why` | Older macOS installers work on newer Mac computers, including those with Apple silicon |
| `#windows-setup` | Optional simplifications of Windows installation |
| `#native-performance` | A native, lightweight Mac app |
| `#getting-started` | The whole process in four steps, including the permissions, the external hard drive safeguard, and the warning about erasing the drive |
| Closing section | Open source and free, with a second chance to download, notarization, and the number of downloads |

The screenshots follow the language of the page and the theme, including the visitor's own choice of theme:

- Each language has its own files with the same names: `assets/screenshots/home/` for English, `pl/assets/screenshots/home/` for Polish, and so on.
- Each screenshot is a pair of images, `light-only` and `dark-only`, and the stylesheet shows one of them. Keep `loading="lazy"` on both, even in the hero, because it stops the browser from downloading the hidden one. When the theme changes, `theme.js` first loads the new images that are on screen, so that they can fade in with the rest of the page.
- When a screenshot changes, replace it in both themes and in every language.

The order and the set of sections can change as the app develops. The section `id`s may be linked from outside, so keep them where practical.

The demo is a link to YouTube, not an embedded player, so the page loads nothing from YouTube and the privacy notice stays true. When a new demo replaces it, change the address in every language.

The supported systems must agree with the app's README. SHA-256 verification after writing applies only to Linux and raw images, so do not promise it for macOS or Windows.

The wimlib footnote tells visitors about a separate program under its own license. Keep it as long as the app includes wimlib.

### Search and sharing

The page title, description, canonical URL, preview image, and JSON-LD data describe the same product in several places. When one changes, check the others, including the minimum macOS version. Preview images need an absolute production URL:

- `macusb-home-preview.png` (wide) appears when a link to the landing page is shared. It shows the main heading, so each language has its own file, such as `pl/assets/social/macusb-home-preview.png`. When the heading changes, replace the image and its `og:image:alt` text.
- `macusb-preview.png` (wide) appears when a link to any other page is shared. It has only the app icon and name, so all languages use the same file.
- `macusb-search-preview.png` (square) is the image for search engines, set in the landing page's JSON-LD.

`sitemap.xml` lists the pages meant for search engines, and `robots.txt` points to it. Add each new page to the sitemap, but leave out redirects, partials, and the 404 page.

## Secondary pages

- `pages/guides/`: step-by-step instructions.
- `pages/info/`: explanations of how the app behaves and what it needs.
- `assets/screenshots/<topic>/`: screenshots, grouped by topic and saved as lossless WebP. Those of the landing page also have a copy in each language's folder.

**`pages/guides/ppc_boot_instructions.html`** explains how to start a PowerPC Mac from USB through Open Firmware. The short address `ppcboot/` redirects to it.

**`pages/info/full_disk_access.html`** explains why macUSB needs Full Disk Access. Its main job is trust: the reader should learn early that private data is not read or stored, then find the steps and the detailed reasons. It is based on `docs/FULL_DISK_ACCESS.md` on the `development` branch, and the facts in both should agree. The landing page and the footer link to it.

**`pages/info/compatibility.html`** is a short overview of the systems macUSB can create drives for. It opens with the macOS version the app itself needs, because people confuse the two, and then lists what the user needs. The macOS table lists every version, and an exception goes under the version it concerns. Keep longer instructions for using the app out of it. The facts must agree with the app's README, and the text below the macOS table says which installers the app cannot download, so check it when Apple's offer or the downloader changes. The landing page and the footer link to it.

**`pages/info/whats_new.html`** shows the release notes of every version, with the latest one open and the earlier ones collapsed. The list of versions comes from GitHub releases when the page opens, so a new release appears without any change here. Pre-releases are left out. If GitHub does not answer within 10 seconds, or the visitor reaches its limit of 60 requests an hour, the page links to the releases on GitHub instead, and shows the versions it has in translation below. The landing page and the footer link to it. In other languages, the notes are translated, as described in [Release notes](#release-notes).

**`pages/info/privacy.html`** is a short privacy notice, kept to what the GDPR expects plus a warning about sharing logs. Keep the person responsible, the contact address, the purposes and legal basis, the recipients, transfers outside the EU, how long data is kept, and the rights. It promises that the author keeps no copy of Buy Me a Coffee data and deletes emails that are no longer needed, so ask the author before changing that. Every statement must match the code: check it when a page starts loading something from another domain or storing something in the browser, and when the app gains a connection or changes its logs. The exact server addresses are on the Full Disk Access page, and the two must agree. Change the date at the bottom with each change in meaning. The footer links to it.

## Release notes

The English notes come from the releases on GitHub. Their translations are in `assets/release-notes/`, in one file for each language, such as `pl.html`. A version without a translation appears in English, so a release never waits for its translations, and each language can be added at its own time.

To translate a version, add its `<article>` at the top of the file for each language:

```html
<article data-version="v2.7" data-date="2027-01-31">
  <p>…</p>
  <h3>…</h3>
  <ul>
    <li>…</li>
  </ul>
</article>
```

- `data-version` is the tag of the release, and `data-date` is the day it was published. The page takes the date from GitHub, and needs this one only when GitHub does not answer.
- The translation can be added before the release. Leave out `data-date` until then. It stays hidden until the version is on GitHub.
- Keep the paragraphs, headings, lists, links, `<code>`, and `<strong>` of the original. GitHub turns `#131` into a link by itself, but here it has to be written as one.
- Write the names of menus and buttons as the app shows them in that language. They are in the `.xcstrings` files on `main`.
- After correcting a release on GitHub, correct its translations too. The page cannot tell that they are out of date.

`python3 tools/check_translations.py` compares the files with GitHub. It reports versions that are not translated and any difference in structure, links, code, or numbers, but not a change in the wording alone.

## Page not found (`404.html`)

GitHub Pages shows this page at every address that does not exist. It says so plainly and offers one way back, to the homepage.

- The missing address can be at any depth, so every path in the file starts with `/`.
- The file holds a block of text for each language, because GitHub Pages allows only one such page. A script shows the language from the address, or else the visitor's own.
- It uses the shared navbar and footer, but hides the closing section, because the page itself is one blue screen with its own button.
- A simple local server such as `python3 -m http.server` does not serve it for missing addresses. Open `/404.html` directly to see it.

## Shared navbar, closing section, and footer

They are written once for each language and added to every page at runtime, so that a change appears everywhere:

- `pages/partials.html`: navbar.
- `pages/footer.html`: closing section and footer.
- `assets/js/core/partials-nav-footer.js`: loads both, in the language of the page.

How it works:

- A page provides `<div id="navbar"></div>` and `<div id="footer"></div>`.
- Local links and images in the partials start with `{{BASE}}`. The script replaces it, so they work both at the domain root and under `/macUSB`.
- The download count in the closing section is a rounded number written by hand. It adds up all GitHub releases, including updates, so describe it as downloads, not users.
- The footer links lead only to pages that exist. Links to a homepage end with its folder, such as `{{BASE}}/pl/`, not with `index.html`, to match the canonical address.
- `404.html` reserves the footer's height in the stylesheet (`.not-found-page #footer`), so check it when the footer changes.
- Content placed inside `<div id="footer">` moves to the footer's note area. The landing page uses this for its footnote.
- The navbar is transparent with white text until the page is scrolled, so a page with a navbar needs a blue section at the top.
- The global `nav` styles and the script expect a single `<nav>` element. For navigation inside a page, use a `div` with `role="navigation"`.

## Scripts

| File | Role | Where |
|---|---|---|
| `core/language.js` | Suggests the visitor's language, remembers the choice, and opens it next time | In `<head>`, after the `hreflang` links |
| `core/theme.js` | Sets the theme before the first paint, and fades the whole view when the theme changes | In `<head>`, before the stylesheet |
| `core/partials-nav-footer.js` | Shared parts, navbar state, theme toggle | Every page with shared parts |
| `common/homebrew-toggle.js` | Opens the Homebrew panel and copies the command | Every page with shared parts |
| `common/release-fetch.js` | Shows the latest version and, on desktop, links download buttons directly to the `.dmg` | Every page with shared parts |
| `common/release-notes.js` | Loads the release notes from GitHub, replaces them with their translations, and fits them to the page's headings and lists | `whats_new.html` |
| `core/scroll-top-reload.js` | Returns to the top after a reload | Content pages |

Paths are relative to `assets/js/`. The easiest start for a new page is an existing one of the same kind, because it already includes the fonts, styles, and scripts.
