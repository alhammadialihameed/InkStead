# Laser pointer

Feature specs: PEN-23 (laser pointer), PEN-06 (hover), PEN-17 (awareness).
Designs: `e2-laser` (tablets, per platform); on phones the laser is in More tools.

## Behaviour

- **T1 It marks nothing.** Nothing the laser does is stored on the page, in the file or in sync; undo has no effect on
  it.
- **T2 Trail mode (default) draws a thin line that fades.** The trail is a line, not a filled shape: a loop drawn
  around something stays open inside, and the line fades after the fade time (1, 1.5 default, or 3 s).
- **T3 Dot mode** shows only a glowing dot under the pen.
- **T4 It keeps up with the pen**, with the same latency as wet ink.
- **T5 Hover.** Where the pen hovers, the dot follows without touching.
- **T6 Others see it.** With the page shared (presenting, collaborating, an external display or screen share), the
  pointer shows there live.
- **T7 Dark pages** use a lighter tint of the color for contrast.

## Platform guidelines

- **Apple** (HIG *Apple Pencil and Scribble*): hover is a preview, never an action (T5); the laser is chosen like any
  other tool, so the person can always see which tool is active.
- **Android** (developer.android.com *Stylus input*): hover through `ACTION_HOVER_MOVE`; the trail draws in the
  front-buffered layer like wet ink (T4).
- **HarmonyOS** (HDS): the laser is a tool in the tray, not a gesture; external display through the system's
  projection.
- **All**: Reduce Motion (Apple), Remove animations (Android) and HarmonyOS's animation setting do not remove the
  trail (it is the content the person draws), but the fade then ends without the glow animation.

## Owner's feedback (#251)

- **#170 Laser doesn't behave as expected** (closed, fixed in #242: the trail is a thin line that fades). Phase 0 saw
  it fixed on the iPad simulator. Evidence for Phase 2: `LaserTests` and the Android test below green, plus a
  recording of a loop drawn with the laser next to `e2-laser` on iPad, iPhone and Android.

## Tests

| Behaviour | Core | Apple | Android | To write in Phase 2 |
|---|---|---|---|---|
| T1 marks nothing |  | `LaserUITests.testALaserLoopLeavesNothingOnThePage`, `PhoneGateUITests.testALaserLoopLeavesNothingOnThePageOnAPhone` | `CanvasControllerTest.theLaserLeavesNothingOnThePage` |  |
| T2 thin trail that fades | | `LaserTests.testTheTrailIsALineNotAFilledShape`, `testALoopStaysOpenInside` | `CanvasHelpersTest.laserFades`, `CanvasControllerTest.aLaserLoopStaysOpenInside` | |
| T3 dot | | `LaserTests.testOnlyTheDotIsFilled` | `CanvasControllerTest.theLaserDotModeDrawsOnlyTheDot` | |
| T4 latency | | | | with pen.md T1 |
| T5 hover | | `LaserTests.testAHoverMovesTheDot` | `CanvasControllerTest.aHoverMovesTheLaserDot` | a hovering Pencil and stylus on a device (the simulators have no hover) |
| T6 others see it | `collab` awareness tests | | | two simulators on one page: the second shows the pointer (Phase 4, flow 7) |
| T7 dark page | | `LaserTests.testADarkPageUsesALighterTint` | `CanvasControllerTest.aDarkPageUsesALighterLaserTint` | |

HarmonyOS (local ArkTS tests; not part of the gate): T1 `CanvasInput.test` `aLaserLoopStaysOpenAndLeavesNothing`, `twoLaserTouchesAreNotJoined`; T2 `Canvas.test` `fadesTheLaserTrail`; T3 `CanvasInput.test` `laserDotModeShowsOnlyTheDot`; T7 `CanvasInput.test` `aDarkPageUsesALighterLaserTint`.

Hover (T5) needs a pen that hovers, on a device; latency (T4) is measured with pen.md T1, on a device; others seeing the pointer (T6) is the core's `collab` awareness and two devices on one page (Phase 4, flow 7).
