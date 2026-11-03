# Motion check

The release step "Animations finished everywhere, the same on iPad, iPhone, Android and HarmonyOS" (November 2026),
the motion half of the [platform check](platform-check.md): every animation in the three apps next to
[motion.md](motion.md), what each platform did, and what it does now. iPhone is the iPad app (one SwiftUI target).

How it was checked: the code of all three apps; the iPad app on the iPad Air 11-inch simulator and the Android app on
the Inkstead_Tablet emulator, with screen recordings of the main transitions (on the `m9/motion-pass-screens` branch,
not for merging): the sidebar, tool selection, the pages panel, the lasso menu and back to the library, once
with Reduce Motion on, on the iPad; the first run, a new notebook, tool selection and the pages panel, once with
"Remove animations" on, on Android); HarmonyOS by reading the ArkUI code next to the other two and with its hypium tests, since its
emulators run only in mainland China.

## One set of motion tokens

Before, each app had the spec's durations, curves and springs as tokens, but only the iPad used them, and not
everywhere: Android used Compose's defaults (a spring for every `fadeIn()`, `fadeIn() + expandIn()` for
`AnimatedVisibility`) in all but one place, and HarmonyOS animated two things, one of them with numbers of its own.

Now:

- `design/tokens/motion.json` also holds the named animations of `motion.md` (`motion.animation`: select,
  ink-change, crossfade, popover, disclosure, bar, toast, sync-status, panel, sheet, page-turn, scroll,
  rolling-count, reminder, open-notebook, theme-switch, swipe-action, sticky-note, streak), the popover scale
  (`scale-enter`, 0.94) and the toast's 4 seconds (`duration-toast-hold`). The generator writes them into
  `Tokens.swift`, `Tokens.kt` and `Tokens.ets`, so a change to a named animation is one line of JSON for all three.
- One hand-written file per platform turns them into the platform's animations and applies reduced motion:
  `apple/Inkstead/Design/Motion.swift`, `android/.../design/InkMotion.kt`, `harmony/.../design/Motion.ets`.
- `MotionTests` (iPad) and `MotionTest` (Android) fail on an animation that bypasses them: a bare `withAnimation`,
  `.animation(`, `.transition(.move…)`, `UIView.animate`, or a Compose `tween(`, `spring(`, `fadeIn(`, an
  `AnimatedVisibility` without its enter and exit, an `animate*AsState` or `Crossfade` without a `Motion` spec.
  HarmonyOS tests the token values and the off switch (`Motion.test.ets`).

## Reduced motion and e-ink

| | Was | Now |
|---|---|---|
| iPad, iPhone | Reduce Motion stopped only the recording dot; slides and scales played in full. E-ink mode turned everything off. | Reduce Motion makes every named animation the crossfade (`duration-short`), every slide or scale a fade, and scrolls the app makes itself jump. E-ink unchanged. |
| Android | E-ink mode stopped every Compose animation. "Remove animations" did nothing: the app's own recomposer (for e-ink) replaced the one that applies the system's animator duration scale. | The recomposer applies the system scale again (read on every resume), so "Remove animations" makes every change happen at once, and other scales speed up or slow down as elsewhere in Android. The recording dot stops too. |
| HarmonyOS | Only the undo bar skipped its fade in e-ink mode. | Every animation goes through `InkMotion`, which does nothing in e-ink mode or when the system's animation scale is 0 (read on every foreground). |

Android and HarmonyOS have no "reduce motion" that keeps fades, so they show changes at once where the iPad
crossfades; both are what rule 6 allows.

## Animations

"At once" means the change shows without animation. Platform means the system's own motion (sheets, menus,
dialogs, navigation pushes): it follows the finger and can be interrupted, and the apps leave it alone.

| Area | iPad, iPhone | Android | HarmonyOS |
|---|---|---|---|
| Navigation: open notebook | Was and is: a full-screen cover sliding up (platform). | Was and is: at once. | Was and is: at once. |
| Navigation: Settings | Platform sheet; its pages push (platform). | A full screen, at once; its pages at once. | A full screen, at once. |
| Sheets | Platform sheet. | Platform sheet (`InkBottomSheet`). | Platform sheet (`inkSheet`). |
| Menus and dialogs | Platform. | Platform (`InkDropdownMenu`, `InkAlertDialog`). | Platform (`inkMenu`, `inkDialog`). |
| First run (#75) | At once between steps, on all three. | | |
| Empty states | At once, on all three. | | |
| Sidebar folders | Disclosure: was 200 ms ease-out, now `disclosure`. | Was at once, now `disclosure` (fade and grow). | At once (left, see below). |
| Tabs, split view | Tab strip scrolls to the new tab: was 200 ms ease-out, now `scroll`. | Platform `animateScrollToItem`. | At once. |
| Pen toolbar: tool select | Was 200 ms ease-out, now `select` (spring-snappy). | Was 200 ms ease-out, now `select`. | Was at once, now `select` (background fades in). |
| Tool tray (phone fan) | Was spring-snappy with buttons scaling from 0.4, now `select` with `scale-enter`. | Different design (pens in a tray), `select`. | Different design, `select`. |
| Squeeze palette, timer | Scaled from 0 (SwiftUI `.scale`), now `popover` from 0.94. | Timer: fade and scale from 0.9 with default springs, now `popover` from 0.94. | At once. |
| Ink canvas: stroke end, eraser | Nothing animates on the canvas while the pen is down, on all three (layer actions off on the iPad, direct drawing on Android and HarmonyOS). No change. | | |
| Lasso menu | Slid up from the bottom, now pops in after the pen lifts (`popover`). | Was at once, now pops in (`popover`). | Was at once, now pops in (`popover`). |
| Page turns | Platform scroll to the page. | Platform scroll. | Platform scroll. |
| Editor side panels (pages, outline, audio) | Was 300 ms ease-out, now `panel` (spring-smooth). | Was at once, now `panel`. | Was at once, now `panel`. |
| PDF | Contents panel `panel`; bars and selection `bar`; toast `toast`, held 4 s (was 2.5 s). | Contents panel was at once, now `panel`; toast was a default fade held 2.2 s, now `toast`, 4 s. | Toasts 4 s; panels at once. |
| Recording bar | Capsule slides into the title bar (`bar`); the dot pulses, still with Reduce Motion. | Capsule was at once, now pops in; the dot stops with "Remove animations". | Bar was at once, now slides from the top (`bar`). |
| Live transcript | Text changes at once, on all three. | | |
| Sync status | Icon: platform symbol replace; card `sync-status`. | Icon was at once, now crossfades (`sync-status`). | At once (left). |
| Handoff banner | Was 300 ms, now `bar` (from the top, where the iPad shows it). | Was default slide and fade, now `bar` (from the bottom, where Android shows it). | Was at once, now `bar` (from the bottom). |
| Toasts, undo | Editor toast held 3 s, now 4 s with `toast`; library undo stays 10 s (the undo window of ORG-03 and ORG-05). | Editor and PDF toasts held 2.2 s with default fades, now `toast`, 4 s. Library snackbar: platform. | Platform toasts held 1.5 to 3 s, now 4 s; undo bar was a 120 ms fade, now rises with `toast`. |
| Flashcards | The answer faded in with a spring of its own, now `disclosure`. | The card turned 360° in 3D (not allowed by rule 2), now the answer fades in below the question (`disclosure`). | The card turned 90° in 3D, now the answer fades in (`disclosure`). |
| App lock | At once on all three, on purpose: the notes must be hidden on the first frame. | | |
| Link suggestions (Markdown) | `bar`. | Was default, now `bar`. | At once. |
| Slides | Slide ink fades after its seconds (`crossfade`); chrome at once. | Chrome was default, now `bar`. | At once. |

## Still open

- **Open notebook** (the cover growing into the first page, reversing on close) is not built on any platform: the
  iPad slides a full-screen cover up, Android and HarmonyOS switch at once. On Android the page is a
  `SurfaceView`, which a Compose `graphicsLayer` cannot scale, so the transition needs a snapshot of the page. A
  piece of its own.
- **Theme switch scene, loader, rolling count, sticky note, study streak, reminder bell, swipe actions, recent
  shelf**: the tokens exist, but the features they belong to have no such animation yet on any platform (the iPad
  rolls the numbers on the exchange screen only).
- **HarmonyOS**: sidebar folders, the sync icon, the PDF and Markdown panels, link suggestions, tabs and the study
  timer still change at once. The folder list is one flat `ForEach` keyed by the open state, so a fade would flash
  the row that was tapped; it needs a list with stable keys first.
- **Settings and the other full screens on Android and HarmonyOS** (backup, encryption, the place of the library)
  replace the library at once, where the iPad shows a sheet. Both apps return early from the library's layout for
  them, so a crossfade needs the two screens composed together, like the open notebook.
- **Toasts wait while the pen is down** (rule 4) is not built on any platform.
- **Onboarding drawn by a single stroke** ("Not used" in `motion.md`): the first run has no motion yet.
- **Android canvas while a panel moves**: the page is a `SurfaceView`, which goes black for a moment each time it
  changes size. It did so before when the pages panel opened at once (seen on the emulator with "Remove
  animations" on too); now that the panel slides in, the black lasts as long as the slide. Keeping the page's
  size while the panel slides over it, or a snapshot of the page, would hide it.
- **Seen on devices**: the HarmonyOS motion has not been seen running, and Reduce Motion, "Remove animations" and
  e-ink were checked in code and unit tests only. Check them on the reference tablets.
