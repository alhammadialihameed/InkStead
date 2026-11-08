# Motion check

The release step "Animations finished everywhere, the same on iPad, iPhone, Android and HarmonyOS" (November 2026),
the motion half of the [platform check](platform-check.md): every animation in the three apps next to
[motion.md](motion.md), what each platform did, and what it does now. iPhone is the iPad app (one SwiftUI target).

How it was checked: the code of all three apps; the iPad app on the iPad Air 11-inch simulator and the Android app on
the Inkstead_Tablet emulator, with screen recordings of the main transitions (on the `m9/motion-pass-screens` branch,
not for merging): the sidebar, tool selection, the pages panel, the lasso menu and back to the library, once
with Reduce Motion on, on the iPad; the first run, a new notebook, tool selection and the pages panel, once with
"Remove animations" on, on Android); HarmonyOS by reading the ArkUI code next to the other two and with its hypium tests, since its
emulators run only in mainland China. The follow-ups (open notebook, full screens, theme switch, the rest of HarmonyOS)
were recorded the same way on the iPad Air 11-inch simulator and the Inkstead_Tablet emulator: opening a notebook
from its tile and closing it, also after a launch on restored tabs, Settings sliding up over the library, and the
theme switch.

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
| Navigation: open notebook | Was a full-screen cover sliding up, and closing at once; now the tile zooms into the open items and back on close (iOS's zoom transition from the tile, `matchedTransitionSource`). Tabs brought back at launch open and close without it. | Was at once; now `open-notebook`: the page grows out of the tile over a picture of the library, the toolbar follows, and the page shrinks back into the tile on close. | Was at once; now as on Android. |
| Navigation: Settings | Platform sheet; its pages push (platform). | Was a full screen at once; now it slides up like a sheet (`sheet`) over the library while the scrim fades in, its pages come in from the end edge, and Back reverses it. | As on Android (was at once). |
| Sheets | Platform sheet. | Platform sheet (`InkBottomSheet`). | Platform sheet (`inkSheet`). |
| Menus and dialogs | Platform. | Platform (`InkDropdownMenu`, `InkAlertDialog`). | Platform (`inkMenu`, `inkDialog`). |
| First run (#75) | At once between steps, on all three. | | |
| Empty states | At once, on all three. | | |
| Sidebar folders | Disclosure: was 200 ms ease-out, now `disclosure`. | Was at once, now `disclosure` (fade and grow). | Was at once, now `disclosure`: rows keyed by path, so the tapped row stays and the ones under it fade. |
| Tabs, split view | Tab strip scrolls to the new tab: was 200 ms ease-out, now `scroll`. | Platform `animateScrollToItem`. | Was at once; now the strip scrolls to the open tab (the platform's smooth scroll, as on Android) and the open tab's background fades in with `select`. |
| Recent shelf | Was a plain row; now it settles on a card after a fling (`viewAligned`), and a notebook opened again slides to the front with `recent-shelf` (spring-smooth). | Was a plain row; now it snaps to a card with `recent-shelf` (`snapFlingBehavior`) and cards slide to their new place (`animateItem`). | Was a plain row; now it settles on the nearest card with `recent-shelf` after a fling and cards slide to their new place. |
| Pen toolbar: tool select | Was 200 ms ease-out, now `select` (spring-snappy). | Was 200 ms ease-out, now `select`. | Was at once, now `select` (background fades in). |
| Tool tray (phone fan) | Was spring-snappy with buttons scaling from 0.4, now `select` with `scale-enter`. | Different design (pens in a tray), `select`. | Different design, `select`. |
| Squeeze palette, timer | Scaled from 0 (SwiftUI `.scale`), now `popover` from 0.94. | Timer: fade and scale from 0.9 with default springs, now `popover` from 0.94. | Was at once; the study timer now pops in and out (`popover` from 0.94) and "Leave focus" slides from the top (`bar`), as on the iPad (round 3). |
| Ink canvas: stroke end, eraser | Nothing animates on the canvas while the pen is down, on all three (layer actions off on the iPad, direct drawing on Android and HarmonyOS). No change. | | |
| Lasso menu | Slid up from the bottom, now pops in after the pen lifts (`popover`). | Was at once, now pops in (`popover`). | Was at once, now pops in (`popover`). |
| Page turns | Platform scroll to the page. | Platform scroll. | Platform scroll. |
| Editor side panels (pages, outline, audio) | Was 300 ms ease-out, now `panel` (spring-smooth). | Was at once, now `panel`. | Was at once, now `panel`. |
| PDF | Contents panel `panel`; bars and selection `bar`; toast `toast`, held 4 s (was 2.5 s). | Contents panel was at once, now `panel`; toast was a default fade held 2.2 s, now `toast`, 4 s. | Toasts 4 s; contents panel was at once, now `panel`. |
| Recording bar | Capsule slides into the title bar (`bar`); the dot pulses, still with Reduce Motion. | Capsule was at once, now pops in; the dot stops with "Remove animations". | Bar was at once, now slides from the top (`bar`). |
| Live transcript | Text changes at once, on all three. | | |
| Sync status | Icon: platform symbol replace; card `sync-status`; the arrows turn while data is moving (was still). | Icon was at once, now crossfades (`sync-status`); the arrows turn while data is moving (was still). | Icon was at once, now crossfades (`sync-status`); the arrows turn while data is moving (was still). |
| Handoff banner | Was 300 ms, now `bar` (from the top, where the iPad shows it). | Was default slide and fade, now `bar` (from the bottom, where Android shows it). | Was at once, now `bar` (from the bottom). |
| Toasts, undo | Editor toast held 3 s, now 4 s with `toast`; library undo stays 10 s (the undo window of ORG-03 and ORG-05). | Editor and PDF toasts held 2.2 s with default fades, now `toast`, 4 s. Library snackbar: platform. | Platform toasts held 1.5 to 3 s, now 4 s; undo bar was a 120 ms fade, now rises with `toast`. |
| Toasts and the pen (rule 4) | Editor: a toast waits while the pen writes and stays until it lifts; PDF: it stays until the pen lifts. | Editor and PDF: waits and stays. | Editor and PDF: a toast waits until the pen lifts (system toasts can't be held longer). |
| Flashcards | The answer faded in with a spring of its own, now `disclosure`; the card still had a 360° 3D turn that the disclosure animation played as a spin, removed in round 3. | The card turned 360° in 3D (not allowed by rule 2), now the answer fades in below the question (`disclosure`). | The card turned 90° in 3D, now the answer fades in (`disclosure`). |
| App lock | At once on all three, on purpose: the notes must be hidden on the first frame. | | |
| Link suggestions (Markdown) | `bar`. | Was default, now `bar`. | Was at once, now `bar`; the info panel `panel`. |
| Slides | Slide ink fades after its seconds (`crossfade`); chrome at once. | Chrome was default, now `bar`. | At once. |
| Canvas resize | Not affected (the page is a UIKit view). | The page is a `SurfaceView`, whose new buffers showed black for a moment at every resize, and while the pages panel slid in. The page as it was is now drawn over the surface's hole in the window until the first frame at the new size is on screen. | Not seen (no emulator). |
| Theme switch | The app crossfades from the old theme to the new one (`theme-switch`, a picture of each window fading out). | Same (a picture of the window, PixelCopy, kept for the window that the theme change starts again). | Same (a snapshot of the page). |
| Rolling count | Cards due on the deck tiles roll (`.numericText`, `rolling-count`); the exchange screen as before. | Cards due roll (`rolling-count`). | Cards due roll (`rolling-count`). |
| Reminder | The bell of a task swings twice when its reminder is set (`reminder`). | Same. | Same. |
| Study streak | The streak lands after the last card of a session (`streak`, spring-bouncy). | Same. | Same. |
| Swipe actions | Platform (`swipeActions`). | The trash icon grows once letting go would trash the row (`swipe-action`). | Platform (`swipeAction`). |
| Loader | Imports and exports: the mark drawn as one stroke, then the door filling (was a spinner). | Opening the library (after a second, was a spinner after 0.6 s), imports and exports. | Signing in to a cloud for sync (was a spinner). |

## Still open

- **Open notebook on the iPad** uses iOS's own zoom transition (shared element, follows the finger, keeps the
  pen's first touch); its timing is the system's, close to `open-notebook` (400 ms, `ease-emphasized`), not the
  token itself. Items opened from search, the quick switcher or a link have no tile and open without it (iPad: the
  system's fallback; Android and HarmonyOS: at once).
- **The iPad's zoom back takes no touches** for its 400 ms, like the system's slide down that item C5 had turned off;
  in e-ink mode and after a launch on restored tabs the open items still close at once. Tabs brought back at launch
  open without the zoom: zooming back to a library that was never on screen left it under the status bar.
- **On the Android emulator** (software rendering at 2560 by 1600) a frame of the open notebook or the theme switch
  takes up to 0.7 s, so both play as a jump there. Check them on a tablet.
- **How the open notebook works on Android and HarmonyOS**: the page (a `SurfaceView`, an XComponent) is never
  moved or scaled. A picture of the library is taken first (one or two frames), the editor then opens at once at
  its full size and takes input, and an overlay that takes no touches draws the picture with the page growing out
  of the tile; the first touch ends it. The overlay draws a plain page, not the notebook's first page.
- **Sticky notes**: there is no sticky note in the editor yet on any platform, so `sticky-note` is unused.
- **Theme switch scene**: there is no sample page in Settings or the first run; the whole app crossfades instead.
- **HarmonyOS**: the slides chrome still changes at once (the study timer pops in since round 3, the tab strip
  scrolls to the open tab since 8 November). Nothing of the HarmonyOS
  motion has been seen running (its emulators run only in mainland China); it is checked by `assembleHap`, its
  hypium tests and reading the code.
- **Onboarding drawn by a single stroke** ("Not used" in `motion.md`): the first run has no motion yet.
- **Seen on devices**: Reduce Motion, "Remove animations" and e-ink were checked in code and unit tests only.
  Check them, and the open notebook transition with a pen, on the reference tablets.
