# Folds: nothing on the hinge

A half-open foldable (book posture) has a hinge that splits the window. Material 3's foldable guidance:
don't put controls or text across it, because they are hard to see and to press there. The same applies to
HarmonyOS foldables and to the iPhone Duo's hinge.

## The pattern

1. **The app frame knows the folds.** These are the hinges that separate the window or hide part of it, in
   window coordinates. A flat screen has none.
   - Android: `currentWindowAdaptiveInfo().windowPosture.hingeList`, the ones with `isSeparating` or
     `isOccluding`, provided as `LocalFolds` (InkDesign `InkFold.kt`) by `AppFrame`.
2. **A bar that runs across the window takes its compact form while a fold splits it.** Each half then holds a
   phone-width bar, the way a compact window does: the markdown title bar puts its views in a menu, and the
   notebook's tool tray shows the phone tray. Android: `rememberFoldWatch()` on the screen,
   `compact = widthIsCompact || fold.split`.
3. **A floating bar moves clear of the fold** to the nearer side where it fits in the window. If it fits on
   neither side it stays put, so keep it compact (step 2) and it will fit. Android: `Modifier.clearOfFold()`.

A hinge can be a line. The emulated Pixel Fold's hinge is 0 px wide, so "on the fold" means an element reaches
over the line, not that it shares area with it: `crossesFold`.

## Proof

- `WindowLayoutTest` (app) checks every screen it visits for a pressable control on a separating fold. In a
  half-open run (`-e expectSeparatingHinge true`), `aHalfOpenRunSeesTheHinge` fails if the window reports no
  separating hinge, so a green half-open run means something.
- `FoldTest` (InkDesign JVM) covers the line hinge, the shortest move and a bar too wide for either half.
- Device script: `~/Documents/Inkstead/wt-android-devices.sh Inkstead_Foldable`, with
  `POSTURES="half-open"` for half open only. The emulator half-opens with `adb emu posture 2`.
