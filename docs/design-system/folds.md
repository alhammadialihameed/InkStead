# Folds: nothing on the hinge

A half-open foldable (book posture) has a hinge that splits the window. Material 3's foldable guidance:
don't put controls or text across it, because they are hard to see and to press there. The same applies to
HarmonyOS foldables and to the iPhone Duo's hinge.

## The pattern

1. **The app frame knows the folds.** These are the hinges that separate the window or hide part of it, in
   window coordinates. A flat screen has none.
   - Android: `currentWindowAdaptiveInfo().windowPosture.hingeList`, the ones with `isSeparating` or
     `isOccluding`, provided as `LocalFolds` (InkDesign `InkFold.kt`) by `AppFrame`.
   - HarmonyOS: while `display.getFoldStatus()` is half folded, `display.getCurrentFoldCreaseRegion()` in window
     vp; `EntryAbility` writes it to AppStorage (`AppKeys.FOLDS`, `FoldState` in `common/Folds.ets`) on window size,
     fold status and fold display mode changes.
   - iOS (iPhone Duo): UIKit gives the hinge's state and angle (`UIHinge`, iOS 27.1) but not its place. The hinge
     runs down the middle of the inner screen and an iPhone app fills it, so `FoldLayout` takes the fold as half
     the window's width when an iPhone window is 700 pt or wider (the open Duo is 951; the cover, 466). `RootView`
     gives it to the iPad shell as `\.foldOffset`, and the library hands it on to the open items.
2. **A bar that runs across the window takes its compact form while a fold splits it.** Each half then holds a
   phone-width bar, the way a compact window does: the markdown title bar puts its views in a menu, and the
   notebook's tool tray shows the phone tray. Android: `rememberFoldWatch()` on the screen,
   `compact = widthIsCompact || fold.split`. HarmonyOS: the editor's area (`onAreaChange`) against
   `FoldState.splits`; the notebook tray takes `compact`, the markdown title bar its menu form. iOS: the open items
   get the compact size class while there is a fold; a title bar's leading group (Back, the title) ends before the
   fold with `beforeFold()`, so its buttons start after it. The open Duo's library is the iPad shell with the
   sidebar as wide as the half before the fold.
3. **A floating bar moves clear of the fold** to the nearer side where it fits in the window. If it fits on
   neither side it stays put, so keep it compact (step 2) and it will fit. Android: `Modifier.clearOfFold()`.
   HarmonyOS: `FoldState.shift` as a `translate`; a centered bar's sides come from its row's center and its
   width, so the move doesn't feed back into the measuring (the floating and top-docked tray, the format bar).
   iOS: the fold is always the middle, so a bar goes into one half with `inFoldHalf()`, sized to it: the notebook
   tray the half away from the writing hand, the find bar, the formatting bar, the audio bar and the Markdown text
   the trailing half. Toasts and banners over the library take `clearOfFold()`.

A hinge can be a line. The emulated Pixel Fold's hinge is 0 px wide, so "on the fold" means an element reaches
over the line, not that it shares area with it: `crossesFold`.

## Proof

- `WindowLayoutTest` (app) checks every screen it visits for a pressable control on a separating fold. In a
  half-open run (`-e expectSeparatingHinge true`), `aHalfOpenRunSeesTheHinge` fails if the window reports no
  separating hinge, so a green half-open run means something.
- `FoldTest` (InkDesign JVM) covers the line hinge, the shortest move and a bar too wide for either half.
- HarmonyOS: `Fold.test.ets` (local) covers the same cases for `InkFold` (InkDesign) and `FoldState`;
  `WindowLayout.test.ets` (ohosTest) fails on a half-folded device when a control reaches over the crease, a line
  crease included.
- iOS: `FoldLayoutTests` (unit) covers the shell choice, the fold and the room before it; `FoldUITests` fails
  when a control or a text reaches over the fold in the library, the notebook editor or the Markdown editor. Run it
  with the Duo half open and open; closed it skips.
- Device script: `~/Documents/Inkstead/wt-android-devices.sh Inkstead_Foldable`, with
  `POSTURES="half-open"` for half open only. The emulator half-opens with `adb emu posture 2`.
