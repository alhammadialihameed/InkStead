# Motion pass: recordings

Screen recordings for the motion pass (branch `m9/motion-pass`). Not for merging.

- `ipad/ipad-motion.mp4`: iPad Air 11-inch simulator. Sidebar folder opening, tool selection (spring-snappy), the
  pages panel sliding in and out (spring-smooth), a stroke, the lasso menu popping in after the loop, back to the
  library. `ipad-motion-frames.png` is a frame strip of it.
- `ipad/ipad-reduce-motion.mp4`: the same with Reduce Motion on: fades instead of slides and scales.
- `android/android-motion.mp4`: Inkstead_Tablet emulator. The first run, a new notebook, tool selection, the pages
  panel sliding in and out, back to the library. `android-motion-frames.png` is a frame strip of the editor part.
- `android/android-remove-animations.mp4`: the pages panel with "Remove animations" on: it appears at once. The
  page goes black for a moment while it changes size in both recordings (the `SurfaceView`, see
  `design/motion-check.md`).

HarmonyOS has no emulator here (mainland China only); it was checked by reading the code and with hypium.
