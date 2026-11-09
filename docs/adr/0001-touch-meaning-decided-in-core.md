# What a touch means is decided in the core

The beta showed the same gesture behaving differently per app: on iPad any single finger became a held finger,
showed "Straight line" and blocked scrolling, while Android and HarmonyOS only did that while the pen was writing.
Each app had its own copy of the rules for pen, finger, palm, scroll, zoom, taps and hold to shape. We decided
that the core owns these rules: the apps report touches (kind, position, size, time) and the core answers what
they are (drawing stroke, scroll, pinch zoom, undo tap, object tap, palm, held finger), with the rules tested once
against recorded touch sequences.

## Considered Options

- **Rules per platform, matched by review.** Fastest to build and closest to each platform's recognisers, but it
  is how the apps drifted apart; rejected.
- **Rules in the core (chosen).** One place to fix and test; the apps keep only what the platform must do itself
  (system recognisers for momentum scrolling, the pen's own events and prediction, rendering).

## Consequences

- The apps feed every touch through the core before acting, so the call must be cheap and synchronous.
- Settings that change the rules (finger drawing, hold to shape, palm size, tap gestures) are read by the core.
