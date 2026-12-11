# Motion

Motion in Inkstead shows where something came from and where it went. It is never there for decoration, and it never makes the pen wait. Anything the pen touches responds on the next frame.

Token values are in [tokens/motion.json](tokens/motion.json), and so are the named animations below
(`motion.animation`). `tools/tokens/generate.py` turns them into `Tokens.Motion`, `InkTokens.Motion` and `Motion` on
the three platforms, and every animation in the apps goes through one file per platform that knows about reduced
motion: `Design/Motion.swift` (iPad and iPhone), `design/InkMotion.kt` (Android) and `design/Motion.ets`
(HarmonyOS). Unit tests on the iPad and Android fail on an animation that bypasses it. In short:

| Token | Value | Use |
|---|---|---|
| `duration-short` | 120ms | Selection, toggles, hover and press states |
| `duration-medium` | 180ms | Popovers, menus, tabs |
| `duration-long` | 260ms | Toolbars collapsing, the pen tray docking, page turns |
| `duration-extra-long` | 560ms | Opening a notebook, loader |
| `duration-stagger` | 40ms | Between items entering together, at most six |
| `duration-toast-hold` | 4000ms | How long a toast stays (not an animation) |
| `duration-toast-rise` | 320ms | A toast rising in, a replaced toast stepping back |
| `duration-reduced-crossfade` | 160ms | The fade Reduce Motion uses for every move (`reduced-fade`) |
| `duration-theme-crossfade` | 350ms | The appearance switch |
| `duration-breathe-period` | 3800ms | One breath of the breathe loop |
| `scale-enter` | 0.94 | What popovers and menus grow from |
| `ease-out` | 0.2, 0.8, 0.2, 1 | Things arriving or settling |
| `ease-in` | 0.4, 0, 1, 1 | Things leaving for good |
| `ease-in-out` | 0.45, 0, 0.2, 1 | Moves across the screen, the breathe loop |
| `ease-emphasized` | 0.3, 0, 0, 1 | Shared element transitions |
| `ease-linear` | 0, 0, 1, 1 | Fades with no movement |
| `spring-snappy` | response 0.3, damping 0.78 | Tools, swatches, toggles, dragging |
| `spring-smooth` | response 0.45, damping 1 | Sheets, sidebar, opening a notebook |
| `spring-bouncy` | response 0.4, damping 0.7 | Sticky notes and streaks only |

## Lumen motion tokens

The Lumen design names five motions (`motion.token`). They are the same names on every platform; Android uses the
Material 3 `MotionScheme.standard()` springs, Apple the SwiftUI springs of the Lumen kit. Each one says what Reduce
Motion uses instead and that it is off in e-ink mode (`Tokens.Motion.Token`, `InkTokens.Motion.Token`,
`MotionToken`).

| Token | Apple | Android | Reduce Motion | E-ink | Use |
|---|---|---|---|---|---|
| `quick` | `spring-quick` (response 0.18, damping 0.85) | `spring-spatial-fast` (0.9, 1400) | reduced-fade | off | Press states, chips, toggles: controls only |
| `standard` | `spring-standard` (0.42, 1) | `spring-spatial-default` (0.9, 700) | reduced-fade | off | Sheets, the selection pill, list inserts, toasts |
| `emphasized` | `spring-emphasized` (0.56, 1) | `spring-spatial-slow` (0.9, 300) | reduced-fade | off | Opening a notebook or document |
| `fade` | `duration-medium`, `ease-out` | `spring-effects-default` (1, 1600) | reduced-fade | off | Color, opacity and blur |
| `breathe` | `duration-breathe-period`, `ease-in-out`, forward and back | the same | holds still | off | The one glow while something is live |

Content never uses a spring that overshoots; `spring-snappy` and `spring-bouncy` stay on controls the finger holds.

## Rules

1. Elements travel from where they are to where they end up. Nothing appears from the middle of the screen if it has a source.
2. Animate opacity and position. Scale only between 0.94 and 1, except for shared element transitions. No blur, parallax, rotation (sticky notes excepted) or 3D.
3. Anything driven by a finger or the pen follows it directly and settles on a spring when released, keeping the release velocity.
4. Nothing on the canvas animates while the pen is down. Popovers close, toasts wait.
5. Waits shorter than a second show nothing. Longer waits show the loader. No spinners over the canvas.
6. Reduced motion: nothing slides or scales. Changes fade with `reduced-fade` (`duration-reduced-crossfade`, 160ms, linear) or happen at once; the breathe loop holds still. Rolling numbers just change. On the iPad and
   iPhone, Reduce Motion turns every named animation into `reduced-fade` and every slide or scale into a fade;
   scrolls the app does by itself jump. Android and HarmonyOS have no such setting: "Remove animations" (an
   animator duration scale of 0) makes every change happen at once, and the apps read it each time they come to
   the foreground.
7. E-ink: all durations are 0. The final state shows at once, and full-screen changes trigger one panel refresh.

## Named animations

| Name | Where | What moves | Tokens |
|---|---|---|---|
| Tool select | Toolbar | Selected background fades in, icon lifts 2px | `duration-short`, `spring-snappy` |
| Ink change | Toolbar | The color bar under the pen icon slides to the new color | `duration-short`, `ease-out` |
| Popover | Pen settings, menus | Fades in and scales from 0.94 at the anchor | `duration-medium`, `ease-out` |
| Width slider | Pen settings | Ruler-style track with ticks; the preview stroke thickens as you drag | `spring-snappy` on release |
| Sheet | Import, share, settings | Slides up, scrim fades in; follows the finger when dragged down | `spring-smooth` |
| Open notebook | Library to editor | The cover grows into the first page; toolbar and template follow after it lands. Reverses on close | `duration-extra-long`, `ease-emphasized` |
| Recent shelf | Library | Recent notebooks in a row that scrolls with momentum and snaps to a cover | `spring-smooth` |
| Page turn | Editor | Pages slide horizontally or scroll vertically, depending on the setting | `duration-long`, `ease-out` |
| Lasso | Editor | Selection outline draws along the pen path; the menu fades in after the pen lifts | `duration-medium` |
| Theme switch | Settings, onboarding | A sample page crossfades between light, dark and paper | `duration-theme-crossfade`, `ease-linear` |
| Loader | First sync, large imports | The outline of the mark is drawn as one stroke, then the door fills with yellow | 1200ms draw, `duration-long` fill |
| Rolling count | Cards due, page count, storage | Digits roll to the new value | `duration-long`, `spring-snappy` |
| Sticky note | Editor | Lands with a slight tilt; peels off when dragged away | `spring-bouncy` |
| Study streak | Flashcards | The day's mark fills after the last card of a session | `spring-bouncy` |
| Reminder | Notifications, tasks | The bell icon swings twice when a reminder is set | `duration-long` |
| Swipe action | List rows | Row follows the finger; the action icon grows as it passes the threshold | `spring-snappy` |
| Toast | Everywhere | Rises from the bottom edge, leaves with `ease-in` after 4 seconds | `duration-toast-rise` |
| Crossfade | Everywhere | One state fades into the next in place (the Lumen fade) | `duration-medium`, `ease-out` |
| Reduced fade | Everywhere | What every move becomes with Reduce Motion: a fade, no movement or scale | `duration-reduced-crossfade`, `ease-linear` |
| Disclosure | Lists, flashcards | A folder or section opens in place; a card's answer fades in below the question (cards do not turn over) | `duration-medium`, `ease-out` |
| Bar | Editor, readers | Bars and banners (selection, recording, handoff, read only, link suggestions) slide in from their edge and leave with `ease-in` | `duration-medium` |
| Panel | Editor, readers, sidebar | Side panels (pages, outline, PDF contents, audio) slide in from their edge | `spring-smooth` |
| Scroll | Everywhere | Scrolls the app makes itself: to a heading, a tab, the newest message | `duration-long`, `ease-in-out` |
| Sync status | Toolbar | Icon crossfades between states; the syncing arrows turn only while data is moving | `duration-medium` |

## Not used

Some common patterns were considered and left out on purpose: glass and blur effects (they hurt contrast on a page full of ink), illustrated 3D scenes, mascots, confetti, and onboarding that plays like a video. The onboarding uses the same dot-grid motif as the empty states, with each step drawn by a single stroke.
