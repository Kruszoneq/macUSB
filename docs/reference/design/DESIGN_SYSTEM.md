# Design System Contract

This file is the source of truth for UI language consistency across current and future features.

## Styling Direction

The app uses an Apple-like, liquid-glass-compatible style with shared surfaces, spacing tokens, and action zones.

Core contract:
- consistent panel/docked surface semantics,
- consistent hierarchy of status cards,
- consistent CTA behavior and bottom action bars,
- neutral in-app toast surfaces for transient status changes,
- consistent inactive/active visual behavior across windows and states.

## Required UI Primitives

Use wrappers from `LiquidGlassCompatibility.swift`:
- `macUSBPanelSurface`
- `macUSBDockedBarSurface`
- `macUSBPrimaryButtonStyle`
- `macUSBSecondaryButtonStyle`
- `macUSBButtonStyle(isPrimary:)`

Use spacing/radius tokens from `MacUSBDesignTokens`.
Use `BottomActionBar` with `safeAreaInset(edge: .bottom)` for bottom action zones.
Use global in-app toasts only for transient, non-blocking state changes; they should use a neutral native SwiftUI glass surface on systems that support Liquid Glass and a neutral fallback surface on older macOS versions.

## Button Emphasis

- `macUSBPrimaryButtonStyle` marks the most likely next step on a screen. Buttons that leave a screen, quit the app, or cancel a running operation use `macUSBSecondaryButtonStyle` when they appear beside a next step or while work is in progress.
- A screen without a clear next step has no primary button. A sheet's final `Close` or `Done` button can stay primary.
- Use `macUSBButtonStyle(isPrimary:)` when the same button changes emphasis with the screen state.
- A disabled control keeps only the system disabled appearance from `.disabled`; do not add opacity to it. An icon with an explicit color inside a button is the exception, because the system does not dim it: lower the opacity of that icon only.
- Cards with instructions or a waiting state are shown at full opacity, also before the section they describe becomes available.
- Finish screen: `Eject Drive` is primary after success, and `Start Over` is primary after failure, cancellation, or drive loss during creation. `Quit macUSB` is always secondary.
- Downloader: `Download` is primary in the list, and `Create a USB drive with this installer` is primary in the summary. The bottom `Close`/`Cancel` button is always secondary.
- Checksum sheet: `Cancel` is secondary while the checksum is calculated, and `Close` is primary afterwards.

## Status Text Colors

- Colored text on a tinted `StatusCard`, on a tinted badge, or in an inline validation message uses `.foregroundStyle(.macUSBStatusText(tone))` with the tone that matches its status. Do not use plain `.orange`, `.green`, `.red`, or `.accentColor` for such text, and do not lower its opacity to create hierarchy; use font size and weight instead.
- The style keeps the status hue in a darker shade in light mode and a lighter shade in dark mode, with a stronger variant of each for the system Increase Contrast setting. Target contrast is at least `4.5:1` for regular text and `3:1` for bold text.
- The `.active` tone derives its shade from the accent color selected in System Settings, so the text matches the card tint.
- On a tinted surface, warning and error descriptions use the same `macUSBStatusText(tone)` as their title. Other supporting text, such as captions, stage details, sizes, and metric labels, uses `.foregroundStyle(.macUSBStatusSecondaryText)`, a gray stronger than the system secondary color.
- Neutral and subtle surfaces keep the system `.secondary` color. A view whose surface changes tone must switch its secondary text accordingly.
- Icons, progress indicators, card tints, and badge fills and strokes keep the plain system colors. Interactive accent-colored text, such as links, is not status text and keeps `.accentColor`.

## Window/Layout Contract

- Main flow window assumptions: `550 x 750`.
- Main flow startup position must not be force-centered; window placement should follow system/default restoration behavior.
- Downloader and helper UI should remain visually coherent with the same design language.
- DEBUG-only UI must never appear in Release builds.

Directional navigation icons use SF Symbols' `forward` and `backward` variants so they follow the effective LTR/RTL layout direction. This includes the analysis proceed action, summary start/back actions, downloader handoff to analysis, and the PPC guidance link on the finish screen (`arrow.up.forward.square`). The Welcome start action also uses `arrow.forward`. Icons depicting code syntax or non-navigation operations retain their semantic symbols.

## Motion and Dynamic Content Contract

Visibility changes initiated by the user must be animated consistently when they affect expandable or filtered lists, contextual banners/status cards, or conditional actions. Appearance and disappearance are equally important: never animate only one direction.

### Expandable lists and contextual banners

- Apply the visibility state change inside `withAnimation(.easeInOut(duration: 0.24))`.
- Use the same animation transaction for the affected list rows and any banner or `StatusCard` whose visibility follows that list, selection, or filter state. They must not appear or disappear in separate, visually disconnected steps.
- Keep row identity stable so SwiftUI animates insertion, removal, and layout movement instead of replacing the whole list.
- For a vertically inserted or removed banner, expandable section, or list-adjacent status block, prefer a symmetric `.move(edge: .top).combined(with: .opacity)` transition. A filtered list can rely on the shared animated layout update when its rows already have stable identity.
- Changing presentation options must update the current in-memory results. Do not rerun discovery, clear unrelated state, or introduce artificial delays solely to produce an animation.

The downloader options for Public Beta visibility and showing all available versions are the reference implementation for animated filter changes.

### Conditional buttons and header actions

- A button that is conditionally inserted into or removed from a header or action group uses a symmetric `.scale(scale: 0.85).combined(with: .opacity)` transition.
- Animate the containing layout with `.easeInOut(duration: 0.22)` and key it to the Boolean visibility condition, so neighboring controls move smoothly while the button appears or disappears.
- Remove a hidden action from the view hierarchy instead of leaving an invisible interactive control. Use opacity only for a deliberate disabled-state treatment, not as a substitute for conditional visibility.
- Preserve the existing shared button style, tint, disabled behavior, help text, and accessibility semantics throughout the transition.

The downloader prerequisite warning action is the reference implementation for conditional button visibility.

### Sequential process stages

- When a running process advances, the completed stage and the newly active stage must update in one shared `easeInOut` animation lasting `0.24` seconds.
- Keep stage-row identity stable and key the animation to the complete set of visual stage states, so progress and speed updates do not retrigger the list transition.
- Pending and completed stage cards remain at `0.98` scale, while the active stage uses `1.0` scale.
- Replace the visual contents of a stage card with a symmetric opacity transition. The active card additionally scales between `0.98` and `1.0` during entry and exit, and the containing stage list animates the corresponding height changes so the active card collapses as the next card expands.
- Animation remains presentation-only. Do not delay, reorder, or merge workflow events to accommodate it.

The downloader and USB creation process screens share this stage-transition behavior.

## Copy and Tone

User-facing copy follows the Copy Style Contract and terminology rules in `docs/reference/platform/LOCALIZATION_CONTRACT.md`.

## Future Feature Rule

Every new feature must follow this design language by default.
Any intentional design deviation should be documented before implementation.

## Update Trigger

Update when primitives, token policy, motion behavior, or core interaction language changes.
