# Design

This document describes the idea behind the website's look ("Signal"), so that new work can fit in without copying existing sections. Exact values live in `assets/css/style.css`, with shared ones as custom properties at the top of the file.

## The idea

macUSB makes a technical task simple, and the website should feel the same: calm, direct, and quick to read.

- **One thought per section.** A large heading says it, a short text supports it, and whitespace gives it room.
- **Color carries the structure.** Flat, full-width color bands separate the landing page's sections, so gradients, glows, shadows, and decoration are rarely needed.
- **The app is the illustration.** Real screenshots show the product better than drawn graphics.

When unsure, choose the simpler option.

## Color and themes

- Signal blue is the brand color. It opens every page, returns in the closing section, and stays the same in both themes.
- The other bands give the landing page rhythm. Each has its own heading and text colors, chosen to work on that background.
- Light and dark themes are equally important. The first visit follows the system setting, and the visitor's own choice is remembered.
- Reuse existing color properties where they fit. Add a new one when it has a clear role in both themes.

## Typography

- One typeface, Instrument Sans, keeps the pages consistent. It has no Cyrillic letters, so Russian pages use the system font throughout instead of mixing the two. Hierarchy comes from size and weight.
- Headings are large and tightly set. Body text is comfortable to read on any screen, and small sizes are for short supporting labels.
- Secondary pages use a narrower column, because people read them rather than scan them.

## Actions

- Downloading is the main action, so its button stands out the most. Homebrew and support are visible but quieter.
- `Support macUSB` stays at the top of the landing page, next to the download buttons.
- On hover, each action's icon acts out what the button does: the download arrow drops into its tray, the Homebrew prompt's cursor blinks, and the support cup turns into a heart. Together with the support button's change to yellow, these are small, deliberate moments of personality. Elsewhere, feedback stays subtle.

## Landing page

- Vary the composition: a feature with a screenshot, a large statement, a pair of short texts, or a row of short facts or steps. Alternating the screenshot side helps the rhythm.
- A heading usually carries a section on its own. Add a label above it only if it helps the reader understand the section.

## Guides and info pages

- These pages explain, so clarity comes before effect. They share a blue header followed by simple sections divided by thin lines.
- A kicker is a short label that helps people find their place in a long page.
- Reuse the existing components where they suit the content: callouts, contents lists, steps with figures, tables, and code blocks.
- Use a callout for what the reader must not miss, such as the main privacy statement. Details can stay in the body text.
- Show status messages in the same callout, for example when content can’t load or the page needs JavaScript. Use the exclamation mark icon, a short title that says what happened, and one sentence that says what to do next, with a link if there is another way to the content.
- Write keys and buttons in bold, not in the code style. Add the symbol from the keyboard in parentheses when a key has one: **Option (⌥)**. The code style is for text the reader types or copies.

## Motion

Motion draws attention to a change or adds a light entrance. It should never delay reading or be needed to understand the page.

- Text stays still and is readable at once, on every page.
- The windows in the opening section rise once when the page loads. The screenshots further down stay still.
- A change of theme fades the whole view at once: text, backgrounds, and screenshots at the same pace.
- The language suggestion slides up once from the bottom of the screen, because it appears after the page and concerns the whole of it.

## Quality baseline

These hold for every design, because without them some visitors cannot use the page:

- WCAG AA contrast in both themes.
- Full keyboard access with a visible focus outline on every background.
- Respect for `prefers-reduced-motion`.
- No horizontal page scrolling, from 320px up. Wide tables and code may scroll inside their own container.
- Content that stays visible without any entrance animation.
- Logical heading order and meaningful alternative text.

Apple's macOS icons belong to Apple, so they appear only inside app screenshots, never as page graphics.
