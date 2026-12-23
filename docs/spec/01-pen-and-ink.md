# 01 Pen and ink

Everything to do with the pen: how ink gets on screen, which pens and tools exist, how erasing, selection and undo work, and how a stroke is stored and synced. This is the core of Inkstead. If the pen doesn't feel right, nothing else matters.

## Conventions

- **Wet ink** is a stroke still being drawn (pen on the glass). **Dry ink** is a committed stroke (after pen-up).
- **Latency** is the time from the pen tip touching or moving on the glass to the matching pixel lighting up. Measured with a high-speed camera (240 fps or better) and with in-app timestamps.
- **Units:** millimeters in the UI (inches for the en-US locale), points in files (pt, 1/72 inch). 1 mm = 2.8346 pt.
- **Synced settings** live in the library's CRDT settings and are mirrored to the synced `settings` document (SYN-10), so they follow you to every device. **Device settings** (palm size, for example) live in the app's own storage (UserDefaults, DataStore, Preferences) and stay on the device.
- **Shared logic in the core.** Anything that decides how a stroke looks or changes (smoothing, stroke geometry, erasing, shape recognition, scribble detection) lives in the Rust core, so the result is identical on iPad, Android and HarmonyOS. The platform only handles input and pixels.
- Cross-references: `PAG-xx` (pages and canvas), `AUD-xx` (audio and recognition), `SYN-xx` (sync), `UI-xx` (interface), `LRN-xx` (study), `PLT-xx` (platforms).

## Contents

| ID | Feature | Milestone |
|---|---|---|
| [PEN-01](#pen-01-low-latency-ink) | Low-latency ink | M1 |
| [PEN-02](#pen-02-stroke-prediction) | Stroke prediction | M1 |
| [PEN-03](#pen-03-pressure-tilt-and-speed) | Pressure, tilt and speed | M1 |
| [PEN-04](#pen-04-pen-only-drawing-and-palm-rejection) | Pen-only drawing and palm rejection | M1 |
| [PEN-05](#pen-05-touch-gestures-while-writing) | Touch gestures while writing | M1 |
| [PEN-06](#pen-06-pen-gestures-double-tap-squeeze-hover-buttons-and-eraser-end) | Pen gestures: double tap, squeeze, hover, buttons and eraser end | M1 / M4 |
| [PEN-07](#pen-07-pens-ballpoint-fountain-pencil-and-highlighter) | Pens: ballpoint, fountain, pencil and highlighter | M1 |
| [PEN-08](#pen-08-width-line-style-and-color-picker) | Width, line style and color picker | M1 |
| [PEN-09](#pen-09-pen-box-presets-and-favorites) | Pen box: presets and favorites | M1 / M2b |
| [PEN-10](#pen-10-eraser-precise-and-whole-stroke) | Eraser: precise and whole stroke | M1 |
| [PEN-11](#pen-11-selective-eraser) | Selective eraser | M4 |
| [PEN-12](#pen-12-scribble-to-erase) | Scribble to erase | M4 |
| [PEN-13](#pen-13-lasso-select-and-edit) | Lasso: select and edit | M1 |
| [PEN-14](#pen-14-undo-and-redo) | Undo and redo | M1 |
| [PEN-15](#pen-15-ink-rendering-and-zoom-levels) | Ink rendering and zoom levels | M1 |
| [PEN-16](#pen-16-ink-format-inkj) | Ink format `.inkj` | M0 / M1 |
| [PEN-17](#pen-17-strokes-as-crdt-operations-and-live-sync) | Strokes as CRDT operations and live sync | M0 / M2b |
| [PEN-18](#pen-18-shape-recognition) | Shape recognition | M4 |
| [PEN-19](#pen-19-shape-tools) | Shape tools | M4 |
| [PEN-20](#pen-20-layers) | Layers | M4 |
| [PEN-21](#pen-21-ruler-set-square-and-protractor) | Ruler, set square and protractor | M4 |
| [PEN-22](#pen-22-masking-tape) | Masking tape | M4 |
| [PEN-23](#pen-23-laser-pointer) | Laser pointer | M4 |
| [PEN-24](#pen-24-smart-alignment) | Smart alignment | M4 |
| [PEN-25](#pen-25-smart-ink-straighten-widen-or-narrow-insert-space) | Smart Ink: straighten, widen or narrow, insert space | M4 |
| [PEN-26](#pen-26-zoom-window) | Zoom window | M4 |
| [PEN-27](#pen-27-restyle-neater-handwriting) | Restyle: neater handwriting | M4 / M5 |
| [PEN-28](#pen-28-calligraphy-pen-and-extra-brushes) | Calligraphy pen and extra brushes | M4 |
| [PEN-29](#pen-29-mirrored-ink) | Mirrored ink | M4 |
| [PEN-30](#pen-30-stroke-replay) | Stroke replay | M5 |
| [PEN-31](#pen-31-held-finger-while-writing) | Held finger while writing | M10 |
| [PEN-32](#pen-32-fill-within-lines) | Fill within lines | M10 |
| [PEN-33](#pen-33-more-shapes) | More shapes | M12 |
| [PEN-34](#pen-34-watercolor-brush) | Watercolor brush | M12 |
| [PEN-35](#pen-35-circle-to-lasso) | Circle to lasso | M12 |

---

### PEN-01 Low-latency ink

**Goal:** writing feels like paper. The stroke follows the tip with no visible lag, even on a full page. StarNote and Noteful are the speed benchmarks.
**Milestone:** M1 (build and tune), M9 (re-measure on all reference and high-end devices).

**Behavior**
1. The user puts the pen down. The first point is drawn in the next frame.
2. While writing, wet ink goes into a separate layer above the page: the front buffer on Android, a dedicated Metal layer on iPad, a dedicated surface on HarmonyOS. The rest of the page is not redrawn.
3. Every pen sample is used, including the intermediate samples the system batches (coalesced or historical events). A 240 Hz pen gives four points per 60 Hz frame, not one.
4. Predicted points (PEN-02) sit at the end of the wet stroke and are replaced every frame.
5. On pen-up the platform hands the raw points to the core, which builds the final geometry (smoothing and pen shape, PEN-07). The platform moves that stroke into the dry layer. Wet and dry differ by at most 0.5 px, so nothing jumps.
6. The core commits the stroke as a CRDT operation (PEN-17) and writes the `.inkj` file after 500 ms without new strokes.
7. Saving, sync, thumbnails, SVG preview and the search index never run on the input or render thread, and drop to lower priority while the pen is down.

**Latency targets**

| Measurement | iPad (120 Hz, Pencil 2 or Pro) | Android (120 Hz, front buffer) | HarmonyOS NEXT (90 or 120 Hz) |
|---|---|---|---|
| Tip to pixel, with prediction, median | ≤ 12 ms | ≤ 20 ms | ≤ 25 ms |
| Same, 95th percentile | ≤ 20 ms | ≤ 30 ms | ≤ 35 ms |
| Without prediction, median | ≤ 25 ms | ≤ 35 ms | ≤ 40 ms |
| Dropped frames while writing | < 1 % | < 1 % | < 2 % |
| Pen-up to dry stroke visible | ≤ 1 frame | ≤ 1 frame | ≤ 1 frame |
| Pen-up to stroke committed in core | ≤ 50 ms | ≤ 50 ms | ≤ 50 ms |

On a 60 Hz display each latency target may be 8 ms higher.

**Devices:** targets are measured on the reference and high-end tablets in [00-overview.md](00-overview.md#reference-tablets) (Q-PEN-14). The 120 Hz columns apply to the high-end devices; on reference devices with a slower display the 60 Hz allowance applies.

**Settings:**
- Developer overlay "Show latency and fps", off by default. Shows the measured time from event timestamp to presentation for each stroke.
- Nothing else. Speed is not an option.

**Edge cases:**
- Heavy page (50,000 strokes, many images): latency stays the same, since only the wet layer updates.
- Hot device or power saving: the system lowers the frame rate. The app pauses thumbnails, SVG and indexing until the pen has been idle for 2 s.
- External display or screen sharing: the front buffer only works on the built-in display. On the external one the stroke arrives through the normal path, one or two frames later. That's acceptable.
- Stage Manager, Split View or floating window: the ink layer tracks the window size. Resizing mid-stroke doesn't interrupt the stroke.
- App goes to the background mid-stroke (notification, system gesture): the stroke so far is kept as a normal stroke. Nothing is lost.
- Very long stroke (over 50,000 points, say someone coloring in for minutes): the core splits it into consecutive strokes sharing a `group` field. Selection and erasing still treat it as one stroke.
- Pens without system support (a Bluetooth pen with its own SDK, for example) are not supported in 1.0 and act as a finger.

**Data:** nothing stored. Latency results go in the repo under `docs/perf/`, per device and per release. The app collects no telemetry.

**Platform notes**
- iPad: `UITouch` with type `.pencil`. `coalescedTouches(for:)` for all intermediate samples, `predictedTouches(for:)` for prediction. Pressure sometimes arrives late over Bluetooth: handle `estimatedPropertiesExpectingUpdates` and update points in `touchesEstimatedPropertiesUpdated(_:)`. Custom Metal renderer on a `CAMetalLayer` (separate wet layer, `framebufferOnly`, three drawables, ProMotion at 120 Hz via `CADisplayLink.preferredFrameRateRange`). PencilKit is only a measurement baseline: we compare our latency against a `PKCanvasView`.
- Android: `MotionEvent` with `getHistoricalX/Y/Pressure` for intermediate samples. Call `View.requestUnbufferedDispatch(event)` on `ACTION_DOWN` so events aren't batched per frame. Wet ink via `androidx.graphics:graphics-core` (`GLFrontBufferedRenderer` or `CanvasFrontBufferedRenderer`, API 29+); below that, plain double buffering. Request the highest refresh rate with `Surface.setFrameRate`. `androidx.ink` (`InProgressStrokesView`) could serve as the wet layer, but only if its geometry matches the core's (see Q-PEN-1).
- HarmonyOS: native rendering on an `XComponent` (surface type) with OpenGL ES or Vulkan via `NativeWindow`. Touch events come natively from `OH_NativeXComponent_GetTouchEvent`, historical points from `OH_NativeXComponent_GetHistoricalPoints`. The renderer is the same Rust or C code running through the NDK; ArkUI only draws the toolbar and panels.

**Done when:**
- All latency targets are met on the reference and high-end devices, measured with a 240 fps camera over at least 50 strokes per device.
- Ten minutes of continuous writing loses no strokes and has no hitches over 2 frames.
- Points stored per stroke equal the raw points the system delivered (nothing dropped except exact duplicates).
- Wet and dry strokes differ by ≤ 0.5 px in an automated image comparison.

---

### PEN-02 Stroke prediction

**Goal:** close the last millimeters between tip and ink by drawing a short prediction of where the pen is going.
**Milestone:** M1

**Behavior**
1. Each frame the app gets predicted points from the system (iPad, Android) or computes them (HarmonyOS, if the system provides none) and draws them after the real points in the same style.
2. Next frame they are replaced by real points plus a fresh prediction. They are never stored or synced.
3. On pen-up the prediction disappears immediately, so an overshooting tail never stays on the page.

**Settings:**
- "Stroke prediction": on (default) or off. Device setting. Some people notice an overshooting tail and would rather not have it.
- No length setting. Prediction is capped at 20 ms ahead or 3 mm, whichever comes first.

**Edge cases:**
- Sharp direction change (the point of a "v"): the prediction briefly overshoots, visible for one frame at most. If the angle between the last two segments exceeds 90°, the predicted length is halved.
- Highlighter (translucent): the prediction must not darken where it overlaps the real stroke. Draw it as part of the same translucent path.

**Data:** none. Predicted points are display only.

**Platform notes**
- iPad: `UIEvent.predictedTouches(for:)`.
- Android: `androidx.input:input-motionprediction`: `MotionEventPredictor.newInstance(view)`, `record(event)` on each event, `predict()` per frame. On Android 14+ the library uses the system predictor.
- HarmonyOS: Pen Kit has a point predictor (`PointPredictor` from `@kit.Penkit`). Use it when available, otherwise a predictor in the core (linear extrapolation with a Kalman filter over the last 4 to 6 points).

**Done when:**
- With prediction on, median latency is at least 8 ms lower than without, on all three platforms.
- No predicted points ever end up in `.inkj` or the CRDT (automated test).
- In a zigzag test an overshooting tail is never visible for more than one frame.

---

### PEN-03 Pressure, tilt and speed

**Goal:** harder pressure gives a thicker or darker line; tilting the pencil gives broad shading.
**Milestone:** M1

**Behavior**
1. Each point holds position, pressure, altitude, azimuth, time and, where available, roll (Apple Pencil Pro).
2. The platform normalizes pressure to 0..1 (0 = barely touching, 1 = the pen's maximum) and angles to degrees.
3. The core applies the pressure curve and computes width and opacity per point according to the pen (PEN-07).
4. Pens without pressure (Apple Pencil USB-C, some cheap active pens): the core simulates pressure from speed. Slow is slightly thicker, fast slightly thinner. The point gets pressure `-1` (unknown) in the file, so other devices know it was simulated.
5. No tilt support: angles are stored as unknown and the pencil doesn't shade.

**Settings:**
- "Pressure sensitivity" per pen: on (default) or off. Synced as part of the preset (PEN-09).
- "Pressure curve": light, default (default), firm, or a custom two-handle bezier. Device setting, because every pen feels different. Settings › Pen and handwriting › Pressure shows the first three as cards with the curve drawn, as in the prototype (flow 8): light is `√p`, default the pen as it measures, firm `p²`. The core owns the curve (`ink::pressure`) and its stored form under the device key `pen.pressureCurve`: `light`, `default`, `firm` or `custom:x1,y1,x2,y2` (a cubic bezier from (0, 0) to (1, 1)); the older names soft and normal read as light and default. A custom curve can be stored and is applied; the settings screen has no editor for it in 1.0 and then shows no card as chosen. The test page under "Check your pen" draws with the curve too.
- "Use tilt for shading" (pencil): on (default).

**Edge cases:**
- On iPad the first pressure value sometimes arrives late. Use the estimate until then and update the geometry when the real value comes in. All values must be final by pen-up.
- Noise spikes (a jump over 0.5 within 4 ms) are damped by a short median filter in the core.
- A stroke written with pressure on an iPad looks exactly the same on a device without pressure, because the stored pressure defines the shape, not the viewing device.
- Left-handed writers need no special handling. Calligraphy uses the nib angle (PEN-28).

**Data:** per point in `.inkj` and the CRDT: `x`, `y`, `p` (pressure 0 to 1000, or -1), `alt` (altitude in hundredths of a degree, or -1), `azi` (azimuth in hundredths of a degree, or -1), `t` (ms since stroke start), optional `roll`. See PEN-16. The device's pressure curve is applied at input time and the result is stored, so appearance never depends on a device setting.

**Platform notes**
- iPad: `UITouch.force` divided by `maximumPossibleForce`, `altitudeAngle`, `azimuthAngle(in:)`, and `rollAngle` for Pencil Pro from iPadOS 17.5.
- Android: `MotionEvent.getPressure()`, `getAxisValue(AXIS_TILT)` and `getOrientation()` (converted to azimuth), for `TOOL_TYPE_STYLUS` and `TOOL_TYPE_ERASER`. Check `InputDevice.getMotionRange(AXIS_PRESSURE)` to see whether pressure really exists; some pens only report 0 or 1.
- HarmonyOS: `pressure`, `tiltX` and `tiltY` of the touch point (ArkUI `TouchObject`, natively `OH_NativeXComponent_GetTouchPointTiltX/Y`) with `sourceTool` set to pen. The core converts tiltX/tiltY to altitude and azimuth.

**Done when:**
- The same raw input (a recorded test file) produces the same stroke geometry on all three platforms, within 0.01 pt (core test).
- On a pen without pressure the simulated width looks natural (judged by three testers) and `p` is -1 in the file.
- Changing the pressure curve affects new strokes only, never existing ones.

---

### PEN-04 Pen-only drawing and palm rejection

**Goal:** rest your hand on the screen like on paper. Only the pen writes; fingers scroll and zoom.
**Milestone:** M1

The core decides what each touch is (ADR 0001); words as in `GLOSSARY.md` (Touch input).

**Behavior**
1. Finger drawing is "Automatic" by default: until a pen has been seen on this device, one finger draws. The moment the app sees a pen, finger drawing turns off and the app says so once, with a short explanation.
2. Finger drawing off: one finger scrolls, two fingers scroll and pinch zoom, and the pen always applies the current tool and never scrolls or zooms. A finger never draws. Finger drawing on: one finger draws and scrolling takes two fingers.
3. Palm: a touch whose contact radius is at least the palm size (Medium: 40 pt), or that the system marks as a palm, is ignored entirely; it doesn't scroll, zoom or tap. A finger that grows to palm size (a hand coming down) is a palm from then on.
4. While the pen writes, and for 300 ms after it lifts, a finger that lands is a palm, except the held finger (PEN-31): one still finger resting on the page while the pen writes, or resting there when the pen lands. A finger on its own is never a held finger; it scrolls.
5. When the pen lands while a finger rests still, that finger becomes the held finger. A finger that has already scrolled, or is on its way (it moved more than 2 pt in the last 150 ms, a scroll that starts slowly), keeps scrolling, and the pen writes.
6. A palm landing before the pen (the normal posture) doesn't block the pen.
7. Fingers always work on the toolbar; these rules only apply on the canvas.
8. A change to any of these settings applies at once, also to a notebook that is open.

**Settings:**
- "Draw with finger": automatic (default), always, never. Device setting. The editor's toolbar has a "Draw with finger" switch for it (not on a narrow toolbar, where it stays in Settings).
- "Writing hand": right (default) or left. Decides which side palm touches are expected on and where popups appear so your hand doesn't cover them. Synced, since it belongs to the person.
- "Palm size": Small (34 pt), Medium (40 pt, default) or Large (52 pt), the contact radius from which a touch is a palm. Small already catches smaller contacts. Device setting.

**Edge cases:**
- No pen paired and mode "never": a short message explains how to write ("Pair a pen or turn on finger drawing").
- Pen battery dies mid-session: the app only sees fingers from then on. Automatic mode does not switch back to finger drawing unless the user chooses to.
- Two pens at once (two people presenting): both write, each with its own wet ink.
- RTL languages: menu placement follows the writing hand, not the language.

**Data:** in app storage, per device: `pen.fingerDrawing` (`automatic`, `always`, `never`) and `pen.palmSensitivity` (`small`, `medium`, `large`; the key keeps its first name, and the old values `high`, `normal` and `low` read as small, medium and large). `pen.handedness` in the synced `settings` document (SYN-10).

**Platform notes**
- All platforms: the app reports each touch on the page (pen, finger or mouse; position; contact radius; time; phase; whether an object is under it) and the core answers what it is: drawing stroke, scroll, palm, held finger, object tap or long press (ADR 0001).
- iPad: distinguish via `UITouch.type` (`.pencil` vs `.direct`; `.indirectPointer`, a mouse or trackpad, draws like on the Mac). The contact radius is `majorRadius`. Respect the system setting "Only Draw with Apple Pencil" via `UIPencilInteraction.prefersPencilOnlyDrawing`; it seeds Automatic.
- Android: `MotionEvent.getToolType()` (`TOOL_TYPE_STYLUS`, `TOOL_TYPE_ERASER`, `TOOL_TYPE_FINGER`). Palm via `FLAG_CANCELED` (Android 13+) and `ACTION_CANCEL`, plus `getTouchMajor()` above the threshold. Track hover with `ACTION_HOVER_ENTER` and `ACTION_HOVER_EXIT`.
- HarmonyOS: `sourceTool` of the touch point (finger or pen). Touch size where the API provides it; otherwise only the "no finger during pen or hover" rule.

**Done when:**
- 20 minutes of writing with a hand resting on the screen produces no unwanted strokes or scrolling (three testers, right- and left-handed).
- Finger scrolling works within 300 ms of putting the pen down.
- Automatic mode switches on the first pen touch and shows the explanation exactly once.

---

### PEN-05 Touch gestures while writing

**Goal:** undo, zoom and navigate without reaching for the toolbar.
**Milestone:** M1

**Behavior**

| Gesture | Action (default) |
|---|---|
| One-finger drag | Scroll (or draw, if finger drawing is on) |
| Two-finger pinch | Pinch zoom around the point between the fingers (PEN-15) |
| Two-finger drag | Scroll, including horizontally |
| Two-finger tap (undo tap) | Undo (PEN-14) |
| Three-finger tap | Redo |
| Double tap: one finger, two while finger drawing is on | Page width, or back to the previous zoom; fit everything on a whiteboard |
| One-finger tap on an object | Act on it: edit a text box or table cell, follow a link, toggle a checkbox or tape, select an image (also while one finger scrolls) |
| One-finger long press on an empty spot | Menu: Paste (when there is something to paste), Text box, Image, Table; each inserts at that spot |
| One-finger long press on an object or selection | That object's or selection's menu |
| One still finger resting while the pen writes | Held finger: the pen's second behavior (PEN-31) |
| Finger held down while dragging a selection | Temporarily disable smart alignment (PEN-24) |

1. A two- or three-finger tap only counts if all fingers land and lift within the tap timeout (250 ms by default, UI-19) and move less than 10 pt.
2. Taps (undo, redo, double tap) do nothing while the pen writes and for 300 ms after it lifts, and a tap that a palm or the held finger took part in doesn't count, so a resting hand never undoes.
3. A long press is a finger resting still for 500 ms: within 10 pt of where it landed, and not on its way (it hasn't moved more than 2 pt in the last 150 ms). So a scroll that starts slowly, or after a slight hold, stays a scroll (#247). A long press never scrolls, draws or taps afterwards.
4. After an undo, a short toast appears at the bottom ("Undone: stroke") with a "Redo" button.

**Settings:** the undo tap and the three-finger tap can each be turned on or off (UI-19). On by default. Synced.

**Edge cases:**
- System gestures: on iPad four and five fingers belong to the system and Inkstead doesn't use them. The iPadOS three-finger swipe undo is routed to our own undo.
- Android gesture navigation: an edge swipe means back. The canvas requests exclusion for the edges where you write, within the system limit.
- A palm never counts as a finger for gestures (PEN-04).
- In read mode (PAG-20) only scroll and zoom work; the pen scrolls too, and a tap on a link or tape still acts on it.
- A mouse or trackpad (iPad with a keyboard, the Mac): click and drag draws, a two-finger scroll scrolls, a pinch zooms; a secondary click never draws.

**Data:** `gestures.twoFingerTap` and `gestures.threeFingerTap` in the synced `settings` document (SYN-10).

**Platform notes**
- All platforms: the core says whether a tap undoes, redoes, switches the zoom or does nothing (PEN-04, ADR 0001).
- iPad: `UITapGestureRecognizer` with `numberOfTouchesRequired`, `allowedTouchTypes` set to `.direct` only. System undo goes through the responder's `undoManager`, so Cmd+Z and Cmd+Shift+Z work too.
- Android: a custom Compose gesture detector (`pointerInput`) that only counts `PointerType.Touch`. `View.setSystemGestureExclusionRects` for the canvas edges. Keyboard: Ctrl+Z, Ctrl+Shift+Z and Ctrl+Y.
- HarmonyOS: ArkUI `TapGesture({ fingers: 2 })` and `PinchGesture`, filtered on finger `sourceTool`.

**Done when:**
- Two- and three-finger taps work in 98 of 100 attempts and never cause a stroke or scroll.
- No gesture conflicts with a system gesture on the reference devices.

---

### PEN-06 Pen gestures: double tap, squeeze, hover, buttons and eraser end

**Goal:** switch tools without putting the pen down.
**Milestone:** M1 (double tap, side button, eraser end), M4 (squeeze, hover preview, roll, haptics).

**Behavior**

| Gesture | Pens | Action (default) |
|---|---|---|
| Double tap | Apple Pencil 2 and Pro, Huawei M-Pencil (where the system passes it on) | Follows the system preference; otherwise toggles between current tool and eraser |
| Squeeze | Apple Pencil Pro | Context palette at the pen tip |
| Roll | Apple Pencil Pro | Rotates the calligraphy nib, the highlighter tip and the preview of shapes and stickers |
| Hover | Pencil 2, Pro and USB-C on iPads with hover; Android and HarmonyOS pens with hover events | Tip preview: a circle showing width and color, or the eraser circle |
| Hold side button while writing | S Pen, USI pens, M-Pencil | Eraser while the button is held |
| Click side button (not writing) | same | Toggle lasso |
| Eraser end (back of the pen) | Pens with an eraser end | Always erases, with current eraser settings |

1. Squeeze opens a round palette around the tip with the last six pen box presets, eraser, lasso, color picker and undo. Tap an item with the pen. It closes after a choice or a tap outside.
2. The hover preview appears from whatever distance the system reports (about 12 mm on iPad) and shows exactly how wide the line will be at the current zoom. Hovering over the toolbar shows a tooltip.
3. Haptics (Apple Pencil Pro): a short tap when a shape snaps (PEN-18), on alignment (PEN-24) and on ruler angle steps (PEN-21).

**Settings:**
- "Double tap": follow system preference (default), switch to eraser, switch to previous tool, show color palette, undo, nothing.
- "Squeeze": context palette (default), switch to eraser, switch to previous tool, laser pointer, nothing.
- "Hold side button": eraser (default), lasso, highlighter, nothing.
- "Click side button": lasso (default), previous tool, nothing.
- "Hover preview": on (default).
- All pen gestures are device settings, since pens differ per device.

**Edge cases:**
- Accidental double tap while writing is ignored when the pen is touching the screen.
- Options for controls a pen lacks are hidden.
- Squeeze with an active selection: the palette shows selection actions (color, width, copy, delete).
- RTL interface: the palette is round and doesn't mirror; labels do.

**Data:** `pen.gestures.*` in app storage.

**Platform notes**
- iPad: `UIPencilInteraction` with delegate methods `pencilInteraction(_:didReceiveTap:)` and `pencilInteraction(_:didReceiveSqueeze:)` (iPadOS 17.5+); system preference via `UIPencilInteraction.preferredTapAction` and `preferredSqueezeAction`. Hover via `UIHoverGestureRecognizer` with `zOffset`, `altitudeAngle`, `azimuthAngle`, and `UIPencilHoverPose` for the palette. Roll via `UITouch.rollAngle`. Haptics via `UICanvasFeedbackGenerator`.
- Android: side button via `MotionEvent.getButtonState()` with `BUTTON_STYLUS_PRIMARY` (and `BUTTON_STYLUS_SECONDARY`). Eraser end via `TOOL_TYPE_ERASER`. Hover via `ACTION_HOVER_MOVE` and `AXIS_DISTANCE`. Android has no standard double tap; S Pen Air Actions are out of scope for 1.0.
- HarmonyOS: M-Pencil buttons and double tap through the pen events of Multimodal Input and Pen Kit, as far as the target API level supports them (verify in M1). Hover via `onHover` and stylus hover events.

**Done when:**
- Double tap switches tools within 50 ms on Pencil 2 and Pro.
- Holding the side button gives a temporary eraser and releasing returns to the previous tool, on S Pen and a USI pen.
- The hover preview shows the correct width at 50 %, 100 % and 400 % zoom (checked in a screenshot, within 1 px).
- Squeeze opens the palette within 100 ms with a haptic tap.

---

### PEN-07 Pens: ballpoint, fountain, pencil and highlighter

**Goal:** the four basic pens every pen app has, each with its own character.
**Milestone:** M1

**Behavior**

| Pen | Width | Opacity | Notes |
|---|---|---|---|
| Ballpoint | Nearly constant: pressure gives 85 to 115 % of base width | Full | Round tip. Neat and even. |
| Fountain | Pressure gives 40 to 160 %; fast writing thins the line by up to 15 % | Full | Tapered start and end. Looks like real ink. |
| Pencil | Pressure gives 70 to 110 %; tilting (altitude under 30°) widens the line up to 4× | Pressure gives 30 to 100 % | Grain texture. The grain is seeded with the stroke ID, so it's identical on every device. |
| Highlighter | Constant | 35 % | Chisel tip (fixed 30° angle). Sits under the ink. Doesn't darken where it overlaps itself. |

1. Picking a pen restores its last width and color.
2. The core smooths each stroke with adjustable strength. More smoothing gives calmer lines but feels slightly laggier.
3. Highlights are always drawn under pen and pencil, even if added later.
4. Straight highlighter (optional): each highlight becomes a straight line from start to end. Useful in PDFs.

**Settings** (per pen, part of the preset, synced):
- Smoothing 0 to 100. Defaults: ballpoint 25, fountain 30, pencil 15, highlighter 40.
- Pressure sensitivity on or off (PEN-03).
- Tapered ends (fountain): on (default).
- Highlighter under ink: on (default). Straight highlighter: off (default).

**Edge cases:**
- Highlighter on a dark page (PAG-23) uses "screen" blending instead of "multiply" so it stays visible.
- Pencil exported to PDF: the grain becomes a vector pattern of the same shape (not a raster image), so it stays sharp.
- Unknown pen type in a file (written by a newer Inkstead): draw it as a ballpoint with the stored color and width, and leave the field untouched.

**Data:** per stroke `tool` (`ballpoint`, `fountain`, `pencil`, `highlighter`, later `calligraphy`, `softpaint`, `brush`), `width` (base width in pt), `color`, `opacity`, `brush` (parameters: smoothing, taper, straight, pen formula version). The formula version is stored so a later improvement never changes old strokes.

**Platform notes**
- iPad: geometry from the core, drawn with Metal (triangle meshes with per-pixel anti-aliasing; pencil grain as a shader with a fixed noise function).
- Android: geometry from the core, drawn with OpenGL ES in the front-buffer renderer and with `Canvas` or OpenGL for the dry layer. If `androidx.ink` handles wet ink, it uses a custom `BrushFamily` that follows the core formula (Q-PEN-1).
- HarmonyOS: geometry from the core, drawn with OpenGL ES or Vulkan on the XComponent.

**Done when:**
- Each pen is pixel-identical across the three platforms for the same input (automated image diff, at most 1 % differing pixels, edges only).
- Highlights always sit under ink, also after moving with the lasso.
- A self-intersecting highlight has the same color everywhere.

---

### PEN-08 Width, line style and color picker

**Goal:** pick exactly the width and color you want and switch quickly between a few favorites.
**Milestone:** M1

**Behavior**
1. Width: three quick buttons per pen in the toolbar (for example 0.3 / 0.5 / 0.8 mm for the ballpoint). Long press opens a slider with a preview line. Range for pens 0.1 to 20 mm in 0.05 mm steps; highlighter 1 to 30 mm.
2. Line style: solid (default), dotted, dashed. Pattern length scales with width.
3. Each pen has a row of five colors in the toolbar. Long press a slot to open the color picker, which has four tabs:
   - *Palette:* a default 16-color palette plus the user's own palettes.
   - *Spectrum:* a saturation/brightness field with a hue bar.
   - *Sliders:* HSB or RGB, plus a hex field (`#1F5FBF`).
   - *Eyedropper:* tap anything on the page (stroke, image, template) to take its color.
   Below every tab: opacity (0 to 100 %) and the last ten colors used.
4. Users can create palettes (name, up to 30 colors), reorder them and share them as `.json` files. Palettes sync.
5. Every color has a name the screen reader announces ("dark blue"). Colors in the default palette also differ in lightness, so they stay distinguishable for color-blind users.

**Default palette:** black `#1A1A1A`, gray `#6B6B6B`, blue `#1F5FBF`, light blue `#3FA7E0`, red `#D62828`, pink `#E0559B`, green `#2A9D4B`, olive `#7A8B2E`, orange `#F07F1A`, brown `#8A5A2B`, purple `#7B3FB8`, white `#FFFFFF`; highlighters yellow `#FFE14D`, green `#9BE67A`, pink `#FF9CCB`, blue `#8CCBFF`.

**Settings:**
- Width quick buttons per pen (three values). Synced.
- Color row per pen (five colors). Synced.
- "Color space": sRGB (default) or Display P3 on screens that support it (Q-PEN-11).

**Edge cases:**
- White on a white page is allowed (correction effect).
- Eyedropper on a transparent image takes the blended color as you see it.
- P3 color on an sRGB screen: displayed as the nearest sRGB color; the file keeps the P3 value.
- RTL: color rows start on the right.

**Data:** `color` per stroke as `#RRGGBBAA` in sRGB; optional `colorP3` as `[r,g,b,a]` floats. Palettes in the synced `settings` document (SYN-10) under `palettes`. Recent colors per device in app storage.

**Platform notes**
- iPad: custom SwiftUI color picker (not `UIColorPickerViewController`, because the eyedropper and palettes live in the core). `UIColor` with `displayP3`.
- Android: custom Compose color picker. Wide color via `ColorSpace.Named.DISPLAY_P3` where the screen supports it.
- HarmonyOS: custom ArkUI color picker. Pen Kit offers a global eyedropper (pick a color from anywhere on screen); add it as an extra option.

**Done when:**
- 0.1 mm and 20 mm draw correctly, and the stroke is exactly the set width at paper scale (measured in a PDF export, within 2 %).
- A palette created on iPad shows up on Android within 2 s.
- The eyedropper returns the right color (ΔE < 2) on strokes, templates and images.

---

### PEN-09 Pen box: presets and favorites

**Goal:** pick a favorite pen (type, width, color, style) with one tap, on any device.
**Milestone:** M1 (pen box), M2b (sync).

**Behavior**
1. The pen box is a row of presets in the toolbar, each drawn as a small pen in its color and width. Tapping one sets tool, width, color, line style and pen settings at once.
2. The plus button at the end saves the current pen as a preset. Long press to edit, rename, duplicate or delete; drag to reorder.
3. Up to 24 presets (Q-PEN-7). If they don't fit, the row scrolls horizontally.
4. The last six presets used also appear in the squeeze palette (PEN-06).

**Default presets (six):** ballpoint black 0.5 mm, ballpoint blue 0.5 mm, ballpoint red 0.5 mm, fountain black 0.7 mm, pencil gray 0.6 mm, highlighter yellow 5 mm.

**Settings:**
- "Show pen box in toolbar": on (default).
- "Pen box per notebook": off (default). When on, a notebook can have its own pen box (say, a subject with fixed colors).

**Edge cases:**
- Preset with a pen type this device doesn't know yet (set on a newer version elsewhere): shown grayed out with "Update the app". The data is kept.
- Two devices edit the same preset at once: last write wins per field (CRDT map).
- All presets deleted: the row shows only the plus button and "Save your favorite pen".

**Data:** the synced `settings` document (SYN-10) under `penbox`: a list of `{id, name, tool, width, color, opacity, lineStyle, brush, order}`. Optionally per notebook in `book.json` under `penbox`. Syncs through the settings CRDT document.

**Platform notes**
- iPad: SwiftUI toolbar, reordering with `onDrag`/`onDrop` or `draggable`.
- Android: Compose `LazyRow` with drag to reorder.
- HarmonyOS: ArkUI `List` with `editMode` and drag.

**Done when:**
- Picking a preset applies all six properties in under 50 ms.
- A new preset created on Android appears on iPad and HarmonyOS within 2 s, in the same order.
- 24 presets are usable on an 11-inch tablet in portrait.

---

### PEN-10 Eraser: precise and whole stroke

**Goal:** erase just the piece under the eraser, like on paper, or a whole stroke at once.
**Milestone:** M1

**Behavior**
1. Precise (default): cuts away only what passes under the eraser circle. A stroke erased through the middle becomes two strokes.
2. Whole stroke: any stroke the eraser touches disappears entirely, after an 80 ms highlight. It is one tap away: tapping the active eraser button toggles between the two modes, and the eraser menu shows both.
3. One eraser motion (down to up) is one undo step.
4. The eraser removes ink, highlights, shapes and tape. It doesn't remove images, text boxes, stickers or tables; those are deleted via selection (PAG-19).
5. Nothing is erased on locked or hidden layers or on locked objects.
6. "Clear page" (eraser menu) erases all ink on the current page in unlocked layers, after confirmation. Undoable.

**Settings** (synced):
- Mode: precise (default) or whole stroke (Q-PEN-8).
- Size: three quick buttons (2, 5 and 12 mm), slider 1 to 50 mm. Size is at paper scale, so the eraser grows on screen when you zoom in.
- "Return to previous tool after erasing": off (default).
- "Active layer only": off (default).

**Edge cases:**
- Precise erasing on a stroke linked to audio (AUD): both pieces keep the original's audio time.
- Precise erasing on a shape (PEN-19) converts it to a plain line first, then cuts. In whole-stroke mode the shape disappears entirely.
- Precise erasing on a heavily scaled stroke: computed in page coordinates, so the cut has the same width everywhere.
- Erasing while another device moves the same stroke: delete wins (PEN-17).

**Data:** whole stroke removes the stroke from the CRDT map. Precise removes the old stroke and adds the remaining pieces as new strokes in one transaction, with the same properties and timestamps plus a `from` field holding the old ID. The cut is computed in the core so every platform gets the same result.

**Platform notes**
- iPad: Apple Pencil has no eraser end; switch via double tap (PEN-06).
- Android: `TOOL_TYPE_ERASER` switches to the eraser automatically.
- HarmonyOS: same as Android, if the pen reports an eraser end.

**Done when:**
- Whole-stroke erasing on a page with 10,000 strokes responds within one frame (spatial index in the core).
- Precise erasing through the middle of a stroke produces two strokes that together match the original exactly outside the eraser circle (core test).
- One undo fully restores an eraser motion.

---

### PEN-11 Selective eraser

**Goal:** erase only one kind of content, such as just the highlights, without touching the writing underneath.
**Milestone:** M4

**Behavior**
1. The eraser menu has "Erase only", where the user picks one or more filters.
2. Filters: pen ink, highlights, shapes, tape, a specific color (picked with the eyedropper), the active layer.
3. An active filter shows as a badge on the eraser icon, also after switching tools and back.
4. The eraser otherwise works as in PEN-10 (whole stroke or precise) but only hits what passes the filter.
5. "Erase all of this kind on this page", below the filters, erases every matching stroke at once after confirmation.

**Settings:** filters are remembered per device until turned off. No filter by default.

**Edge cases:**
- Color filter with a slightly different stroke color: colors within ΔE 5 count as the same.
- Nothing matches: the eraser does nothing and "Erase all" is grayed out with "Nothing found".

**Data:** filter state in app storage (`eraser.filter`). Erasing itself is the same as PEN-10.

**Platform notes:** same menu on all three, built natively. Filter logic lives in the core.

**Done when:**
- With the "highlights" filter, all pen ink under a highlight stays intact (automated test on a test page).
- "Erase all of this kind" on a page with 5,000 strokes takes under 200 ms.

---

### PEN-12 Scribble to erase

**Goal:** scratch something out to remove it, without switching to the eraser.
**Milestone:** M4

**Behavior**
1. The user scribbles quickly back and forth over existing ink.
2. The core treats it as a scribble when there are at least four direction changes within 800 ms in a narrow zigzag, and it covers existing strokes.
3. Strokes with at least 30 % of their length under the scribble fade out over 150 ms, along with the scribble, with a haptic tap where supported.
4. Undo brings the strokes back, without the scribble.

**Settings:** "Scribble to erase": on (default). Synced.

**Edge cases:**
- Writing a "w", "m" or Arabic letters with lots of up and down is not a scribble: there's no ink underneath, or the zigzag isn't narrow enough. Thresholds are tested on Dutch, English and Arabic handwriting.
- Scribbling over a highlight alone removes the highlight too.
- Scribbling with the highlighter does nothing (highlighting fills, it doesn't cross out).
- Scribbling on a locked layer does nothing; the scribble stays as a normal stroke.

**Data:** same as whole-stroke erasing (PEN-10). The scribble itself is never stored.

**Platform notes:** detection in the core, identical on all three. Haptics via `UIImpactFeedbackGenerator` (iPad), `View.performHapticFeedback` (Android), `vibrator` (HarmonyOS).

**Done when:**
- A test with 200 handwritten words (Dutch, English, Arabic) produces zero false-positive scribbles.
- 95 % of deliberate scribbles are recognized.

---

### PEN-13 Lasso: select and edit

**Goal:** circle some handwriting and move, scale, rotate, copy or recolor it.
**Milestone:** M1 (select, move, scale, copy, delete, color), M4 (rotate with snapping, filters, extra actions).

**Behavior**
1. Draw a loop around content with the lasso. On release, a bounding box with handles appears around the selection, with an action menu above it (below if there's no room).
2. Move: drag inside the box. Dragging past the page edge moves the selection to the previous or next page (in continuous scroll).
3. Scale: corner handles keep proportions, side handles are free. Line width scales along (configurable).
4. Rotate: a rotation handle above the box, snapping every 15° with haptics. A second finger on the screen allows free rotation.
5. Action menu: cut, copy, duplicate, delete, color, width, move to layer (PEN-20), bring forward or send back, align (PEN-24), straighten and widen or narrow (PEN-25), convert to shape (PEN-18), Restyle (PEN-27), add link (PAG-12), make sticker (PAG-18), share as image. Later: convert to text (AUD), make flashcard (LRN).
6. Rectangle select is a second lasso mode, handy for tables and text boxes.
7. Tapping a stroke or object with the lasso selects just that item.
8. Paste with a long press on an empty spot or Cmd/Ctrl+V. Content lands at the finger, or in the center of the screen.

**Settings** (synced):
- Selection rule: "fully inside the loop" or "mostly inside" (default: at least 60 % of points).
- What the lasso picks up: ink, highlights, shapes, tape, images, text boxes, stickers. All by default.
- "Scale line width": on (default).
- Lasso mode: freeform (default) or rectangle.

**Edge cases:**
- Very large selection (a whole page, 20,000 strokes): moving stays smooth because the selection is temporarily drawn as a single texture, with vector rendering again on release.
- Selection containing locked objects: those are left out, with a message like "2 locked objects not selected".
- Pasting into another notebook or a markdown note: as an `.inkj` fragment inside Inkstead, otherwise as PNG and SVG.
- Another device edits a selected stroke: the selection follows the new state. If the stroke is deleted it drops out of the selection.
- RTL interface: the action menu starts on the right; handles stay the same.

**Data:**
- Move, scale and rotate write one `transform` field per stroke (affine matrix `[a, b, c, d, tx, ty]`). Points don't change. That keeps sync small: moving 500 strokes is 500 small field updates.
- Color and width change the `color` and `width` fields.
- Moving to another page is a delete on one page and an insert on the other in a single transaction, keeping the same ID.
- Clipboard: custom type `org.inkstead.inkj` (fragment with strokes and objects), plus `image/png` and `image/svg+xml`.

**Platform notes**
- iPad: `UIPasteboard` with a custom UTI and PNG; drag to other apps with `UIDragInteraction` (PNG and SVG). Menu via `UIEditMenuInteraction`.
- Android: `ClipboardManager` with a custom MIME type and a `content://` URI for PNG; drag to other apps with `View.startDragAndDrop`.
- HarmonyOS: `pasteboard` with a custom MIME type and PNG; drag via the ArkUI drag API.

**Done when:**
- Moving a 1,000-stroke selection runs at 120 fps (iPad Pro) and at least 60 fps (Android and HarmonyOS reference).
- Copy and paste between two notebooks keeps all properties (pen, pressure, time, layer).
- Moving to the next page works, and one undo puts everything back on the old page.

---

### PEN-14 Undo and redo

**Goal:** unlimited undo that never touches work from another device or a co-author.
**Milestone:** M1

**Behavior**
1. Undo and redo via toolbar buttons, the PEN-05 gestures and keyboard shortcuts.
2. Each action is one step: one stroke, one eraser motion, one lasso move, one paste, one color change, one added page.
3. By default there is one history per notebook. Undo goes back in time across pages; if the step belongs to another page, the app scrolls there first and highlights the change for 300 ms.
4. Optionally, history is per page, and undo only affects the page in view.
5. Holding the undo button repeats undo every 150 ms until release.
6. Only your own changes are undone. Changes arriving via sync (another device, a co-author) never are.
7. Closing the notebook clears the history. Older states come back through version history (ORG).

**Settings:**
- "Undo scope": per notebook (default) or per page (Q-PEN-3). Synced.
- "Show toast after undo": on (default).

**Edge cases:**
- The step was already changed by another device (you undo a stroke that was erased on Android): the CRDT does nothing for that part. The app skips such an empty step and shows "Already changed on another device".
- Memory: no fixed step limit. Above 64 MB of history per notebook the oldest steps are dropped.
- Undoing a page deletion restores the page with all content in its old position.
- Undo during a lasso selection clears the selection first, then undoes the last step.
- Two windows on the same notebook (Split View) share one history; undo in either affects both.

**Data:** nothing in files. History lives in core memory, via Yrs `UndoManager` tracking only local origins. Each page (subdocument) has its own `UndoManager`. For notebook scope the core keeps a time-ordered list of `(pageId, step)`.

**Platform notes**
- iPad: hook into `UIResponder.undoManager` so the system (three-finger swipe, keyboard, menu) uses the same history.
- Android: Ctrl+Z and Ctrl+Shift+Z via `onKeyShortcut` or `Modifier.onKeyEvent`.
- HarmonyOS: shortcuts via `onKeyEvent`; there is no system history.

**Done when:**
- Writing 1,000 strokes and undoing 1,000 times gives an empty page; redoing 1,000 times gives back the exact same page (core test).
- With iPad and Android on the same page, undo on the iPad never undoes an Android stroke.
- In notebook scope the app jumps to the right page before undoing.

---

### PEN-15 Ink rendering and zoom levels

**Goal:** ink stays sharp at any zoom, and scrolling stays smooth even in a 1,000-page notebook.
**Milestone:** M1

**Behavior**
1. All ink is vector. The core provides a triangle mesh (or outline) per stroke in page coordinates; the platform draws it on the GPU.
2. Tiles: dry ink is rendered per page in 512 × 512 pixel tiles at the current zoom level. Levels double each step (25 %, 50 %, 100 %, 200 %, 400 %, 800 %).
3. While pinching, existing tiles are scaled (briefly a bit blurry). Sharp tiles at the new level appear within 100 ms of release.
4. Only visible pages plus one above and one below are rendered. Beyond that, thumbnails only.
5. Level of detail: below 50 % zoom, strokes thinner than 0.5 px are merged into a simplified line with fewer points. At 25 % and below, a precomputed image per page is used.
6. Zoom range: numbered pages 50 % to 400 % of page width, whiteboard (PAG-13) 10 % to 800 % (#179). Pinch zoom follows the fingers continuously, around the point between them; the dry page is not redrawn during a pinch, and ink is redrawn sharp when it ends. "100 %" means real paper size (an A4 page is 210 mm wide on screen if the screen is big enough). Pages open at page width by default.
7. A double tap (one finger, two while finger drawing is on) toggles between page width and the previous zoom; on a whiteboard it fits everything. The zoom menu offers page width, whole page, 100 %, 200 %.
8. Draw order per page: paper color, template (PAG-03), PDF content (DOC), layers bottom to top (PEN-20). Within a layer: highlights first, then ink and shapes, then objects by z-order. Tape on top. Selection and guides as an overlay.

**Settings:**
- "Default zoom on open": page width (default), whole page, last zoom.
- "Line width when zooming": scales with paper (default). No fixed screen-width option in 1.0.

**Edge cases:**
- Low memory: the tile cache is capped at 256 MB (8 GB device) or 128 MB (4 GB device), and halves on a memory warning.
- Very large page or whiteboard with 200,000 strokes: the spatial index (R-tree in the core) fetches only strokes in view.
- Extreme zoom far from the origin on a whiteboard: coordinates are `f64` in the core; the renderer gets `f32` coordinates relative to the camera, so there's no jitter or rounding.
- sRGB strokes look the same on a P3 screen (proper color management).
- Dark page: see PAG-23.

**Data:** nothing new in files. The tile cache lives in the app's cache directory (not in the library) and can always be discarded. Last zoom and position per notebook sync as "continue where you left off" (SYN).

**Platform notes**
- iPad: Metal; tiles as `MTLTexture` in an LRU cache; ProMotion scrolling at 120 Hz. Scroll and zoom with `UIScrollView` or a custom gesture layer driving the Metal camera.
- Android: OpenGL ES (or Vulkan where stable) on a `SurfaceView`; scroll and zoom via a custom Compose gesture layer. The `androidx.ink` renderer (`CanvasStrokeRenderer`) may be used for thumbnails if its geometry matches.
- HarmonyOS: OpenGL ES on `XComponent`; gestures in ArkUI, camera in the native layer.

**Done when:**
- Scrolling a 1,000-page notebook averaging 1,500 strokes per page runs at 60 fps or better on all reference devices and 120 fps on iPad Pro.
- After a pinch ends, all visible tiles are sharp within 100 ms (iPad) or 150 ms (Android, HarmonyOS).
- A 0.3 mm stroke at 800 % zoom shows no jaggies or visible segments.

---

### PEN-16 Ink format `.inkj`

**Goal:** every handwritten page is an open, documented JSON file that you can read without Inkstead and other apps can support. Goodnotes and Notability use closed formats; that lock-in is what we avoid. See ARCHITECTURE.md.
**Milestone:** M0 (spec in `docs/ink-format.md`), M1 (read and write).

**Behavior**
1. Each notebook page has one `.inkj` file in the notebook folder (`Biology.ink/`), with an `.svg` preview next to it that any browser can show.
2. The core rewrites the `.inkj` after each change, once things have been quiet for 500 ms (local edits) or 2 s (incoming sync). Writes are atomic: temp file, then rename.
3. The `.svg` is rewritten after 5 s of quiet or when the notebook closes.
4. If an `.inkj` was changed outside Inkstead (another app, by hand), the core notices via the hash, diffs per stroke ID and turns the differences into CRDT operations (PEN-17). Nothing is lost.
5. Readers must ignore and keep unknown fields. Writers preserve them.

**Example**

```json
{
  "format": "inkj",
  "version": 1,
  "generator": "Inkstead 1.0 (iPadOS)",
  "page": {
    "id": "p-7f3k9q2m",
    "width": 595.28,
    "height": 841.89,
    "unit": "pt"
  },
  "strokes": [
    {
      "id": "s-01JBX4Q8RW3K",
      "layer": "l-main",
      "z": "a0",
      "tool": "fountain",
      "brush": { "formula": 1, "smoothing": 30, "taper": true },
      "color": "#1A1A1AFF",
      "width": 1.98,
      "lineStyle": "solid",
      "created": 1761390000123,
      "author": "d-ipad-ali",
      "layout": ["x", "y", "p", "alt", "azi", "t"],
      "encoding": "delta",
      "pts": [12050, 30400, 412, 5200, 13500, 0,
              35, 12, 20, 0, -10, 4,
              41, 15, 18, -5, -8, 4],
      "bbox": [120.5, 304.0, 188.2, 330.7]
    }
  ],
  "objects": []
}
```

**Fields** (summary; the full spec is in `docs/ink-format.md`)

| Field | Meaning |
|---|---|
| `format`, `version` | Always `"inkj"` and an integer. New fields don't bump the version; a breaking change does. |
| `page.width`, `page.height` | Paper size in pt. For infinite pages (PAG-02), `null` in the infinite direction. |
| `strokes[].id` | Unique ID across devices (time plus randomness, 12 characters). |
| `layer` | Layer ID (defined in `book.json`, PEN-20). |
| `z` | Fractional index (string). Orders strokes within a layer without renumbering others. |
| `tool`, `brush` | Pen type and parameters, including pen formula version. |
| `color`, `colorP3`, `opacity`, `width`, `lineStyle` | Appearance. Width in pt. |
| `layout`, `encoding`, `pts` | Points as a flat list of integers. `x`, `y` in 1/100 pt; `p` 0 to 1000 or -1; `alt`, `azi` in 1/100 degree or -1; `t` in ms. With `delta`, the first point is absolute and each following point is the difference from the previous one. |
| `transform` | Optional. Affine matrix after lasso edits. Readers apply it to the points. |
| `shape` | Optional. Parametric shape (PEN-18, PEN-19). The points then hold an approximation for readers that don't know shapes. |
| `group`, `from`, `mirrorOf` | Optional. Links between strokes (split long stroke, cut stroke, mirrored ink). |
| `audio` | Optional. `{ "rec": "audio/r-01.m4a", "t": 81234 }`: link to a recording (AUD). |
| `created`, `author` | Time (Unix ms) and the device or person that made the stroke. |
| `bbox` | Bounding box in pt, for fast lookup. May be recomputed. |
| `objects` | Text boxes, images, stickers, tables, connectors (PAG-15 to PAG-21). |

**Settings:** none.

**Edge cases:**
- Corrupt file (half written, invalid JSON): the core uses the CRDT state from `.inkstead/` and rewrites the file. If the CRDT is missing too, it recovers as many strokes as it can and reports which page is damaged.
- File size: a full A4 page with 1,500 strokes is about 1.5 MB with delta encoding (roughly a third of absolute values). A whiteboard can be bigger; that's acceptable.
- Newer version (`version` higher than the app knows): open read-only with "Created with a newer version of Inkstead".
- An external app writes points without `t` or `p`: allowed, missing values are -1.
- RTL: the format has no direction; text in objects uses Unicode bidi (PAG-15).

**Data:** this is the data format. The `.svg` holds one `<path>` per stroke with the outline from the core, the template as background and images as references to `assets/`. Each SVG element gets `data-id` with the stroke ID.

**Platform notes:** reading and writing happen only in the core (Rust, `serde_json`). Platforms never touch the file directly.

**Done when:**
- `docs/ink-format.md` documents every field with type, unit and example, plus a JSON Schema in `docs/ink-format.schema.json`.
- Reading and rewriting 100 test pages gives byte-identical files (field order is fixed).
- An `.inkj` edited in a text editor (stroke removed, color changed) shows up correctly in Inkstead and syncs to other devices.
- Every `.svg` opens correctly in Safari, Chrome and Firefox and matches the page in the app (image diff, at most 2 % differing pixels).

---

### PEN-17 Strokes as CRDT operations and live sync

**Goal:** what you write on the iPad shows up on your Android or Huawei tablet within a second, even when writing on two devices at once or after working offline. See ARCHITECTURE.md.
**Milestone:** M0 (CRDT data model from day one), M2b (live sync).

**Behavior**
1. Each notebook is one Yrs document (structure in PAG-24). Each page is a subdocument, loaded only when needed.
2. On pen-up the core makes one transaction that adds the stroke to the page's `strokes` map.
3. The sync layer sends the update right away (batched within 50 ms), encrypted, to the server or over the local network to other devices (SYN).
4. On the other device the stroke fades in over 100 ms, so it's clear it came from elsewhere.
5. Live co-writing: if another device has the same page open, the writing device also streams the wet stroke as ephemeral awareness data (up to 30 times per second). The receiver shows it with a small label (device or person name). This data is never stored. On pen-up the real stroke arrives via the normal update.
6. Offline: updates are stored locally in `.inkstead/` and sent once connected. The CRDT merges everything without conflict prompts.

**Operations**

| Action | CRDT operation on the page |
|---|---|
| Write a stroke | `strokes.set(id, Y.Map{attributes, pts: binary})` |
| Erase whole stroke | `strokes.delete(id)` |
| Precise erase | One transaction: `delete(old)` and `set` for each remaining piece |
| Move, scale, rotate | `strokes[id].set("transform", ...)` per stroke |
| Color, width, layer, order | `set` on that field |
| Restyle, straighten | `set("pts", new)` and `set("ptsOriginal", old)` until the notebook closes (PEN-27) |
| Show or hide a layer | Change in the notebook document (`layers`, PEN-20) |

**Conflicts** (resolved automatically and deterministically)

| Situation | Result |
|---|---|
| A and B write at the same time | Both strokes stay. Order by fractional index; ties broken by client ID. |
| A moves, B erases the same stroke | Erase wins: the stroke is gone. |
| A and B move the same stroke | Last writer wins per field by CRDT clock. Same on every device. |
| A erases precisely, B changes the color | The color change on the original is lost; the pieces keep the old color. Accepted. |
| A deletes the page, B writes on it | The page goes to the page trash with B's stroke in it (PAG-08). |

**Settings:**
- "Show live co-writing": on (default). Synced.
- Sync on/off, server and devices: see SYN.

**Edge cases:**
- Slow connection: strokes arrive in order, possibly late. Live co-writing drops out above 1 s of delay; only the committed stroke arrives.
- Weeks offline with many changes on two devices: merging takes a few seconds per notebook at most, and the notebook shows "Updating...".
- History growth: the core snapshots a page once its update log exceeds 1 MB, and garbage-collects deleted content per Yrs rules.
- Another device on an older app version: unknown fields are kept in the CRDT and not written out.
- `.inkj` changed externally: see PEN-16 step 4.

**Data:**
- Page subdocument: `meta` (Y.Map: dimensions, template), `strokes` (Y.Map holding a Y.Map per stroke), `objects` (Y.Map, PAG-19).
- Points as a binary buffer (same delta encoding as `.inkj`, but as varints): about 0.5 to 1.5 kB per stroke.
- CRDT history in `.inkstead/crdt/<notebook-id>/`. The `.inkj` is the readable mirror; the CRDT is the source for sync.

**Platform notes:** everything lives in the core. Platforms get a "page X changed" callback with the IDs of changed strokes and only redraw those tiles.

**Done when:**
- Pen-up on device A to visible on device B: ≤ 1 s (95th percentile) through the server at up to 150 ms round trip; ≤ 300 ms on the same Wi-Fi network.
- Concurrent writing test: iPad and Android write on the same page for 5 minutes, 2 of them offline. Afterwards both pages are identical (same strokes, same order, same `.inkj` hash).
- Live co-writing shows up with under 150 ms delay on the same network.
- No predicted points or awareness data ever end up in the stored CRDT.

---

### PEN-18 Shape recognition

**Goal:** a hand-drawn circle, line or arrow snaps clean when you hold the pen still for a moment.
**Milestone:** M4

**Behavior**
1. Hold to shape: the user draws a shape and keeps the drawing stroke still at its end for the hold to shape time (Short: 0.5 s, the default; Long: 1 s), moving less than 3 pt. Only drawing strokes can do this: with the pen, or with one finger while finger drawing is on. A scroll, also one that pauses, never becomes a shape or a stroke. The core times the hold, the same on every platform.
2. The core recognizes the shape and replaces the stroke with a clean version, with a haptic tap where supported.
3. While the pen stays down, moving it adjusts the shape: size (circle, rectangle) or end point (line, arrow).
4. Every platform recognizes at least these five reliably: straight line, circle, rectangle, triangle and arrow (#179). All recognized shapes: straight line, arrow (single and double), circle, ellipse, arc, rectangle, square, diamond, triangle, polygon up to eight corners, star, and a smooth curve (if nothing else fits, the line just gets smoother).
5. Snapping: lines snap to 0°, 45° and 90° within 5°. An ellipse becomes a circle when its axes differ by less than 10 %. Rectangles are squared up when less than 5° off.
6. "Convert to shape" in the lasso menu does the same for existing strokes.
7. "Always shapes" mode: in the shape tool (PEN-19) every stroke is recognized right away, without holding.

**Settings:**
- "Hold to shape": Off, Short (0.5 s, default), Long (1 s). `canvas.holdToShape` (`off`, `short`, `long`); the earlier on/off `canvas.holdForShape` reads as Short or Off.
- "Snap to angles": on (default).

**Edge cases:**
- Not recognized: the stroke stays as drawn, no message.
- An accidental pause in handwriting (an "o", say) is ignored: recognition only applies to strokes larger than 8 mm.
- Highlighter: only straight lines are recognized (handy for neat highlighting).

**Data:** the stroke gets a `shape` field, for example `{ "type": "ellipse", "cx": ..., "cy": ..., "rx": ..., "ry": ..., "rot": 0 }` or `{ "type": "arrow", "points": [[x1,y1],[x2,y2]], "heads": "end" }`. `pts` holds an approximation of the shape so readers without shape support still show something sensible. Pen, color and width stay as in the original stroke.

**Platform notes:** recognition in the core (geometric fitting with a $P-style recognizer plus least squares for circles and lines), identical on all platforms. HarmonyOS Pen Kit has its own "instant shape" recognition, which we don't use because results would then differ per platform.

**Done when:**
- 90 % of 200 test shapes (drawn by five people) are recognized correctly, and none of 300 handwritten test words turns into a shape by accident.
- The same stroke gives the same shape on every platform (core test).
- Adjusting while holding responds within 1 frame.

---

### PEN-19 Shape tools

**Goal:** clean shapes with fill and line style for diagrams, math and biology.
**Milestone:** M4

**Behavior**
1. The user picks the shape tool and a shape from the panel, or draws freely in "Always shapes" mode (PEN-18).
2. With a shape picked, dragging draws it corner to corner. A second finger on the screen locks proportions (square, circle).
3. After drawing, the shape is selected with handles for size, rotation and shape-specific controls (corner radius, polygon corner count, star points, arrowhead).
4. Shape panel (24 shapes): line, arrow, double arrow, curved arrow, rectangle, rounded rectangle, square, circle, ellipse, triangle, right triangle, diamond, parallelogram, trapezoid, pentagon, hexagon, octagon, star, heart, cloud, speech bubble, cylinder, cube, coordinate axes.
5. Styling: stroke color, width, line style (PEN-08), fill color and fill opacity (no fill by default), arrowheads (none, open, closed, circle).
6. Tapping inside a shape with the text tool creates a text box attached to the shape that scales with it (the basis for diagrams, PAG-21).

**Settings:** last used styling per shape is remembered. Default: black, 0.5 mm, no fill. Synced.

**Edge cases:**
- Precise erasing on a filled shape removes the fill and turns the shape into an open line (visible immediately, undoable).
- Coordinate axes: tick marks adapt to the size; labels are text in the user's language. In Arabic the axes stay the same (math is left to right).
- Drawing on a locked layer isn't possible. The app doesn't switch layers on its own; it says "Layer is locked".

**Data:** shapes are strokes with `shape` (as in PEN-18), plus `fill` (`#RRGGBBAA` or absent) and `heads`. An attached text box is an object with `attachedTo` (PAG-15).

**Platform notes:** same everywhere; the panel is native per platform, geometry in the core.

**Done when:**
- All 24 shapes can be drawn, edited with their handles and look the same on all three platforms.
- A filled shape exports as a real vector shape in PDF and SVG.

---

### PEN-20 Layers

**Goal:** organize content in layers to hide answers, put a sketch under a drawing or export per layer.
**Milestone:** M4

**Behavior**
1. Every notebook has at least one layer ("Layer 1"). Layers apply to the whole notebook: an "Answers" layer exists on every page (Q-PEN-6).
2. The layers panel (sidebar) lists layers top to bottom, each with name, eye (show/hide), lock, opacity and a thumbnail of the layer on the current page.
3. The active layer is highlighted. New strokes and objects go into it.
4. Actions: add, rename, duplicate, delete, drag to reorder, merge down, move selection to layer.
5. Deleted layers go to "Deleted layers" and can be restored for 30 days.
6. Export (PDF, PNG) lets you choose which layers to include. Visible layers only by default.
7. The template and an imported PDF are not layers; they're always at the bottom.
8. Long press on the eye to show only this layer.
9. Visibility can also be set per page: "Hide on this page" in a layer's menu hides it on the current page only, and the eye on that page shows a half-open state.

**Settings:**
- At most 64 layers per notebook.
- "New layer above active layer": on (default).

**Edge cases:**
- Eraser and lasso don't act on hidden or locked layers (PEN-10, PEN-13).
- Hiding the active layer: on the first stroke the app asks "This layer is hidden. Write here anyway?" or switches to the top visible layer (choice remembered).
- Two devices delete and rename the same layer: delete wins, and the content goes with the layer to "Deleted layers".
- Two windows side by side with different visible layers: visibility is a document property, so it's the same in both. For per-window layers (as StarNote does) there's a temporary per-window view option that isn't saved.
- Old notebook without layers (or an `.inkj` from another app without `layer`): everything goes into the default layer.

**Data:** `book.json` → `layers`: a list of `{ id, name, order, visible, locked, opacity, deletedAt, hiddenOn }`, where `hiddenOn` lists the page IDs the layer is hidden on. Every stroke and object has `layer`. In the CRDT, `layers` lives in the notebook document (PAG-24), so visibility syncs.

**Platform notes:** layers panel native per platform (SwiftUI, Compose, ArkUI). The renderer draws a layer into its own texture when its opacity is below 100 %.

**Done when:**
- 64 layers on a page with 5,000 strokes: showing or hiding a layer takes under 100 ms.
- Exporting only the "Questions" layer gives a PDF without the answers (test).
- A deleted layer can still be restored after 29 days but not after 31.

---

### PEN-21 Ruler, set square and protractor

**Goal:** draw straight lines and angles, and measure lengths, angles and areas. The set square (geodriehoek) is included because Dutch students use one every day.
**Milestone:** M4

**Behavior**
1. Ruler, set square and protractor appear semi-transparent in the middle of the screen. One finger moves the tool, two fingers rotate it. The current angle is shown in the middle (to 0.1°).
2. The angle snaps to 0°, 15°, 30°, 45°, 60° and 90° (haptic tap). Tap the angle to enter an exact value.
3. If the pen writes along an edge (within 4 mm), the stroke becomes a perfectly straight line along that edge. The length is shown next to the pen while drawing.
4. Scale: the ruler shows cm and mm (or inches), 1:1 at paper scale by default. The user can set a scale (1:100 means 1 cm on paper measures 1 m).
5. Measuring: tap a line with the measure tool for its length, two lines for the angle between them, or a closed shape for perimeter and area. The measurement appears as a label you can keep (it becomes a text box) or dismiss.
6. The set square combines ruler (edge), protractor (semicircle with degrees) and perpendicular. Drawing along any edge works.
7. Protractor: half or full circle; set an angle with two arms and draw the arc.
8. Close it with × on the tool or the toolbar button.

**Settings** (synced):
- Unit: cm/mm (default for Dutch and Arabic) or inches (default for en-US).
- Scale: 1:1 (default).
- "Snap to angles": on (default).
- Digits: Western (default) or Eastern Arabic (optional when the language is Arabic).

**Edge cases:**
- Zoom: the ruler always measures at paper scale. At 200 % a centimeter on the ruler is twice as large on screen too.
- Whiteboard without a paper size: scale is 1 pt = 1/72 inch, as on paper.
- Dragged past the screen edge: at least 2 cm stays visible.
- A palm on the ruler doesn't move it; only deliberate fingertip drags count.
- RTL: labels and digits follow the language; the scale runs left to right.

**Data:** the tool itself isn't stored in the page. Position and angle per notebook are kept in app storage and restored on reopen. Drawn lines are normal strokes (with `shape: line`); kept measurements are text boxes.

**Platform notes:** tools are drawn in the renderer overlay, gestures are native, geometry (snapping, measuring, area) lives in the core.

**Done when:**
- A 10.0 cm line along the ruler measures 10.0 cm in a PDF export (within 0.2 mm).
- A 37.5° angle can be entered and drawn.
- A drawn 5 × 4 cm rectangle measures 20.0 cm² (± 1 %).

---

### PEN-22 Masking tape

**Goal:** cover part of your notes with tape to quiz yourself, and tap to reveal.
**Milestone:** M4

**Behavior**
1. The user picks the tape tool and drags a strip over content. By default the strip is straight, start point to end point.
2. Tap a tape to make it transparent (content visible). Tap again to close it.
3. "Show or hide all tape" in the tape menu, for the page or the whole notebook.
4. Remove tape with the eraser (PEN-10), or select it with the lasso and delete.
5. Freehand option: the tape follows the pen (useful for covering a curved line).

**Settings** (synced):
- Color: 12 colors plus custom. Soft yellow by default.
- Pattern: solid (default), stripes, dots, checks, washi motif.
- Width: 12 preset widths from 3 to 30 mm (default 8 mm).
- Shape: straight (default) or freehand.
- "Tape closed on open": on (default).

**Edge cases:**
- Whether a tape is open or closed is personal and temporary. It doesn't sync and resets to closed on reopen (otherwise your tablet would give away the answers on your phone).
- PDF export: "show tape" (default, covers content) or "omit tape".
- Tape on a hidden layer is invisible and can't be tapped.
- Tapping tape works in read mode (PAG-20); that's the point.

**Data:** tape is a stroke with `tool: "tape"`, `width`, `color`, `pattern`, and `shape: line` (straight) or freehand points. Open state lives in memory only.

**Platform notes:** same everywhere. Patterns are small vector patterns from the core so they match on every platform.

**Done when:**
- Tapping a tape toggles it within one frame.
- "Show all tape" works for a notebook with 300 tapes in under 100 ms.
- After reopening the notebook all tape is closed again.

---

### PEN-23 Laser pointer

**Goal:** point at things during a presentation, lesson or screen share without marking the page.
**Milestone:** M4

**Behavior**
1. With the laser pointer selected, a glowing dot appears where the pen touches.
2. Two modes: dot (just a dot following the pen) and trail (a line that fades after 1.5 s, so you can circle something).
3. With hover (PEN-06) the dot follows the pen without touching.
4. Anyone else with the same page open (presentation mode, collaboration) sees the pointer live via awareness (PEN-17).

**Settings:** mode trail (default) or dot; color red (default), green, blue, yellow, white; fade time 1, 1.5 (default) or 3 s. Synced.

**Edge cases:**
- External display or screen share: the pointer shows there too.
- On a dark page the default color uses a lighter tint for contrast.

**Data:** none, only ephemeral awareness data. Undo has no effect.

**Platform notes:** overlay in the renderer. Hover via `UIHoverGestureRecognizer` (iPad), `ACTION_HOVER_MOVE` (Android), hover events (HarmonyOS).

**Done when:**
- The dot follows the pen with the same latency as wet ink (PEN-01).
- After use there is nothing in `.inkj` or the CRDT.

---

### PEN-24 Smart alignment

**Goal:** line up objects and selections with the paper grid and with each other without fiddling.
**Milestone:** M4

**Behavior**
1. While dragging a selection or object, guides appear when an edge or center gets close to:
   - a template line or grid cell,
   - the edge or center of another object or selection,
   - the center or margin of the page.
2. Within 2 mm (paper scale) the selection snaps, with a haptic tap.
3. When three or more objects end up equally spaced, a distance label appears.
4. Hold a finger on the screen while dragging to disable snapping temporarily.
5. The lasso menu has align left, center, right, top, bottom, and distribute horizontally or vertically (two or more objects).

**Settings** (synced):
- "Smart alignment": on (default).
- "Snap to template grid": on (default).
- "Snap to objects": on (default).

**Edge cases:**
- Blank template: only objects and page snap.
- Rotated object: snaps by its bounding box.
- Huge numbers of objects (whiteboard with 2,000): only objects in view are considered.

**Data:** nothing of its own; snapping just results in a normal `transform` or position change.

**Platform notes:** computation in the core, guides in the overlay, native haptics (Pencil Pro via `UICanvasFeedbackGenerator`).

**Done when:**
- A text box dragged on a lined page snaps to the line (0 pt off).
- Guides appear without noticeable delay while dragging (≤ 1 frame with 200 objects in view).

---

### PEN-25 Smart Ink: straighten, widen or narrow, insert space

**Goal:** tidy handwriting without rewriting it: straighten crooked lines, reflow a paragraph, make room to insert something. Named after the Goodnotes feature.
**Milestone:** M4

**Behavior**
1. Straighten: select handwriting with the lasso and pick "Straighten". The core finds each line's baseline and rotates and shifts it onto the nearest template line (or horizontal on a blank page).
2. Widen or narrow: select a handwritten paragraph. Side handles labeled "Reflow" appear. Dragging changes the width and the core redistributes words over the lines, like text in a text box. Words themselves aren't distorted.
3. Insert space: pick the "Space" tool and draw a horizontal line where space is needed. Drag down and everything below moves down. Drag up to remove space (empty space only).
4. Words are found from the gaps between strokes; no handwriting recognition needed. Arabic reads right to left and reflows that way.

**Settings:**
- "Overflow when inserting space": push to next page (default for numbered pages) or extend the page (continuous pages).
- Reflow direction: automatic from the app language (default), left to right, right to left.

**Edge cases:**
- Content pushed past the bottom of the page: with "push to next page" it lands at the top of a new or the next page. The app asks the first time.
- Drawings or shapes in the selection aren't reflowed; they're treated as one block.
- Mixed Arabic and Dutch in one paragraph: direction is decided per line by majority of words, or by the setting.
- Objects (images) below the space line move along; locked objects don't.

**Data:** all three operations change `transform` per stroke (no new points). Each operation is one undo step.

**Platform notes:** word segmentation and reflow in the core; handles and tool native.

**Done when:**
- Narrowing a 50-word paragraph by 30 % gives lines without overlap in the correct reading order (Dutch and Arabic).
- Straightening five lines that are 3 to 8° off puts them within 0.5° of the template line.
- Inserting 5 cm of space on a full page moves the overflow correctly to the next page.

---

### PEN-26 Zoom window

**Goal:** write small and neat in a magnified box, for example in a PDF margin or a narrow table cell.
**Milestone:** M4

**Behavior**
1. When the zoom window is on, a writing area appears at the bottom of the screen, and a small frame on the page marks where you're writing.
2. What you write in the writing area appears scaled down inside the frame.
3. When the pen reaches the right edge of the area (left edge in RTL), the frame advances automatically.
4. A "new line" button moves the frame to the start of the next line (following template lines).
5. The frame can be moved with a finger and resized with corner handles.

**Settings:** magnification 2× to 6× (default 3×); auto-advance on (default); writing direction follows the language (default). Synced.

**Edge cases:**
- On a small phone the writing area takes the bottom half of the screen.
- Frame reaches the page edge: it stops there. On the last line the app offers to add a new page.

**Data:** normal page strokes, stored scaled; no separate object. Frame position per page in app storage.

**Platform notes:** the writing area is a second ink surface using the same low-latency path (PEN-01).

**Done when:**
- Writing in the zoom window has the same latency as on the page.
- Auto-advance runs smoothly across a full line without breaking strokes.

---

### PEN-27 Restyle: neater handwriting

**Goal:** make messy handwriting neater, in your own style, with one tap. Goodnotes ships this, Dutch included, so it's expected.
**Milestone:** M4 (geometric version), M5 (version with on-device handwriting recognition).

**Behavior**
1. The user selects handwriting and picks "Restyle".
2. A preview appears with a "How much neater" slider (0 to 100 %, default 60 %).
3. Geometric version (M4): per word, the core straightens the baseline, evens out letter size and slant, filters out jitter and equalizes word spacing. No model needed; works for any script.
4. Recognition version (M5): with on-device handwriting recognition (AUD) the core knows which letters are there. It replaces sloppy letters with neater versions of the same letter taken from the user's own handwriting (collected from earlier pages, local only). Falls back to the geometric version when there aren't enough samples.
5. "Apply" commits it. "Restore original" in the lasso menu works while the notebook is open; after that, use version history.

**Settings:** "Collect Restyle samples from my handwriting" (M5 only): off (default). Local only, never synced or uploaded.

**Edge cases:**
- Arabic (connected script): geometric version only in 1.0, until recognition is good enough (Q-PEN-9).
- Drawings in the selection are left alone.
- Large selection (a whole page): processed in the background with a progress bar; the page stays usable.
- Model missing (M5): the app offers to download it (over Wi-Fi) or uses the geometric version.

**Data:** the stroke gets new `pts`; the old points sit in `ptsOriginal` (CRDT only, not in `.inkj`) and are dropped when the notebook closes. The local handwriting profile (M5) lives in app storage, never in the library.

**Platform notes:** algorithm in the core. The M5 model runs through the same on-device AI layer as AUD (Core ML on iPad, LiteRT/NNAPI on Android, MindSpore Lite or NNRt on HarmonyOS, or a shared ONNX runtime in the core).

**Done when:**
- In a blind test with 20 handwriting samples, geometric Restyle produces a version testers rate "neater and still mine" in 80 % of cases.
- After "Restore original" the points match the original exactly.

---

### PEN-28 Calligraphy pen and extra brushes

**Goal:** lettering with an angled nib, and softer brushes for people who draw.
**Milestone:** M4

**Behavior**
1. Calligraphy pen: a flat nib at a fixed angle. Width depends on stroke direction relative to the nib: thick when perpendicular, thin when parallel. Pressure widens the line slightly.
2. On Apple Pencil Pro, rolling rotates the nib (PEN-06). Without roll the angle is fixed.
3. Presets: "Broad (Western)" with a 30° nib, "Qalam (Arabic)" with a steeper nib angle suited to naskh and ruq'a (adjustable), and "Brush lettering" with strong pressure response.
4. SoftPaint: a soft marker with feathered edges; opacity builds up where it overlaps within the same stroke. For coloring and shading.
5. Brush: width responds strongly to pressure and speed, with a dry edge when moving fast (fixed texture seeded by stroke ID, like the pencil).
6. All three can be saved as pen box presets (PEN-09).

**Settings:** per pen: nib angle (0 to 90°, default 30°), thick/thin ratio (default 6:1), pressure sensitivity. Synced via the preset.

**Edge cases:**
- Older app versions without these pens draw them as ballpoint (PEN-07 edge case). After an update the real shape appears.
- Precise erasing works as with other pens.
- PDF export: a vector path of the same shape.

**Data:** `tool: "calligraphy" | "softpaint" | "brush"`, with parameters in `brush` (nib angle, ratio, formula version).

**Platform notes:** geometry in the core; SoftPaint edges as a shader with a fixed formula.

**Done when:**
- A calligraphic letter is pixel-identical on all three platforms (image diff).
- Rolling the Pencil Pro rotates the nib visibly and continuously.

---

### PEN-29 Mirrored ink

**Goal:** symmetric drawing for biology (leaves, organs), patterns and mandalas: what you draw on one side appears mirrored on the other.
**Milestone:** M4

**Behavior**
1. The user turns on "Mirror" in the pen menu and picks an axis: vertical (default, through the page center), horizontal, or both (four quadrants).
2. The axis shows as a dotted line. Drag it to move it, use two fingers to rotate it.
3. Every stroke is mirrored live, with the same latency.
4. Turning mirroring off leaves the drawn strokes in place.

**Settings:** axis (vertical, horizontal, both); axis position remembered per page. Not synced (temporary working state).

**Edge cases:**
- Mirrored half falls off the page: clipped like any off-page stroke. The data stays, so enlarging the page reveals it.
- Erasing the original doesn't erase the mirror image (they're separate strokes). The lasso can grab both via "select mirror group".
- Calligraphy pen: the nib angle is mirrored too.

**Data:** the mirror image is a normal stroke with `mirrorOf` (ID of the original) and the same `group`.

**Platform notes:** mirroring in the core; wet ink draws both strokes at once.

**Done when:**
- Mirrored strokes are exact mirror images (core test, 0 pt off after transform).
- The mirrored stroke has the same latency as the original.

---

### PEN-30 Stroke replay

**Goal:** step back through an explanation or calculation in the order it was written, optionally with audio.
**Milestone:** M5

**Behavior**
1. Page menu → "Replay". The page clears and strokes reappear in the order and at the speed they were written.
2. A bar at the bottom with play/pause, a scrubbable timeline, and speed (1×, 2×, 4×, 8×).
3. Pauses longer than 3 s are shortened to 1 s (configurable).
4. If an audio recording is linked (AUD), the audio plays along and replay follows the recording.
5. Tap a stroke during replay to jump to that moment.

**Settings:** shorten long pauses: on (default); default speed 2×.

**Edge cases:**
- Strokes without timing (imported or from another app) appear in file order at a fixed speed.
- Erased or moved strokes: replay shows each stroke's current state, ordered by `created`. Erased strokes don't come back.
- Multiple writers (collaboration): each writer gets their own color label during replay.

**Data:** uses `created` per stroke and `t` per point. Stores nothing new.

**Platform notes:** replay in the renderer via the wet-ink path; timeline native.

**Done when:**
- A page with 500 strokes replays smoothly at 8× without hitches.
- With audio, replay stays in sync (within 100 ms).

---

### PEN-31 Held finger while writing

**Goal:** change what the pen does without reaching for the toolbar. A held finger works like Shift or Alt on a keyboard: hold it and the pen switches to a second behavior, lift it and the pen goes back.
**Milestone:** M10

**Behavior**
1. While the pen writes, or just before it lands, the user rests one finger still anywhere on the page (not on a toolbar or panel). That finger is the held finger. A held finger exists only with the pen: a finger on its own scrolls and never shows the chip, and a finger resting before the pen lands only becomes the held finger when the pen lands (PEN-04).
2. A small chip appears just above the finger: a pill on the raised surface with the behavior's icon in the accent color and its name ("Fill", "Straight line", "Whole stroke"), so it is clear what will happen. It fades out when the finger lifts. Near the screen edge it shifts inward so it stays whole.
3. The default second behavior per tool:

| Tool | Finger held |
|---|---|
| Highlighter | Fill within lines (PEN-32) |
| Pen, pencil, calligraphy | Straight line, snapping to 15° steps |
| Eraser | Whole stroke instead of precise (or the other way round, following PEN-10) |
| Lasso | Add to the current selection |
| Shape tools | Keep proportions (circle, square) |

4. The finger may land just before the pen or while the pen is already drawing. Landing mid-stroke switches the behavior from that point (for Fill, the whole stroke becomes a fill).
5. The finger must stay still: if it moves more than 10 pt it lets go, and the pen goes back to its normal behavior. Until it lifts, that finger counts as a palm: a held finger never scrolls or zooms.

**Settings:** held finger: **on**. Per tool, the second behavior can be changed or turned off in Settings → Pen and handwriting → Finger held: one switch for the feature, then one row per tool showing its second behavior; tapping a row lists what that tool can do, with Nothing last. Synced: `gestures.fingerModifier` (the switch) and `gestures.fingerModifier.<tool>` for `highlighter` (fill, straight line), `pen` (straight line), `eraser` (the other eraser mode), `lasso` (add to, or take away from, the selection) and `shapes` (keep proportions, or grow from the center), each with Nothing as the last choice.

**Edge cases:**
- Palm: a palm never counts (PEN-04). A touch with a contact radius of at least the palm size is ignored, also as a held finger.
- Palm area: a resting finger within 250 pt of the pen on the writing hand's side (UI-06), at most 120 pt above the pen and 35 pt across it, is that hand's palm, however small its contact. With no writing hand set, the area is on both sides, starts 20 pt below the pen and reaches 180 pt.
- Picking another tool, or tapping the chip (iPad and iPhone), lets the held finger go; until it lifts it counts as a palm.
- Finger drawing on (Q-PEN-12): a held finger has no second behavior, because a finger can't be both the pen and the held finger.
- Two fingers held: reserved; in 1.0 only one finger counts, and any other finger landing while the pen writes is a palm.
- PEN-05 already uses a held finger to switch off smart alignment while dragging a selection; that stays, it is the same idea.
- Read mode (PAG-20): no held finger; the pen scrolls.

**Data:** nothing new on the page; the result is whatever the second behavior writes. Settings in the synced `settings` document (SYN-10).

**Platform notes**
- iPad: `UITouch.type` (`.pencil` vs `.direct`) on the same canvas view; the held finger is tracked next to the pencil touch.
- Android: multi-pointer `MotionEvent` with `getToolType(i)` (`TOOL_TYPE_STYLUS` vs `TOOL_TYPE_FINGER`).
- HarmonyOS: `TouchEvent.touches` with `sourceTool` (`Pen` vs `Finger`).
- Whether a finger is the held finger, and the rule "which behavior for which tool", live in the core, so all apps agree (ADR 0001).

**Done when:**
- With a pen and one held finger, the second behavior starts in 98 of 100 attempts and never causes a scroll or zoom.
- A resting palm never becomes a held finger on the reference tablets.

---

### PEN-32 Fill within lines

**Goal:** color in a shape like in a coloring book. The highlighter paints a wide band, and the paint stays inside the lines on the side where you started.
**Milestone:** M10

**Behavior**
1. The user picks the highlighter and holds one finger (PEN-31), or switches the highlighter's panel (the panel above the tool tray) from "Stroke" to "Fill within lines". The same panel holds the fill width and gap closing.
2. The user puts the pen down inside an area bounded by ink (a cloud, a box, a hand-drawn circle) and moves it. The paint follows the pen as a wide brush, but stops at every line it meets: it fills the part of the brush that is on the starting side of the lines. While filling, a dashed ring at the pen tip shows the brush width, so you can see what the lines hold back.
3. Gaps in a line up to 2 mm count as closed, so a sketchy shape still holds the paint.
4. If the pen starts outside any shape, the fill is bounded by the lines it meets and by nothing else (it paints around shapes, as in "outside the cloud").
5. After pen-up the fill becomes one object under the ink. It can be selected with the lasso, recolored, moved with its shape and erased like a stroke.

**Settings:** brush width for fill: **12 mm** (follows the highlighter width). Gap closing: **2 mm**, 0 to 5 mm, synced as `pen.fillGapMm`.

**Edge cases:**
- Lines on another layer (PEN-20): only visible layers count as borders.
- PDF pages: lines of the PDF itself count as borders too (rendered PDF content), so forms and diagrams can be colored.
- Text boxes, images and stickers count as borders by their outline.
- Moving or erasing the lines later doesn't reshape an existing fill in 1.0; the fill stays as drawn.
- Very large pages and infinite canvas (PAG): only the area around the pen (the visible view plus a margin) is looked at.

**Data:**
- Fill object in the `objects` list of `p-<ULID>.inkj`: `{ "type": "fill", "id": "o-01J…", "color": "#F2B8A8", "opacity": 0.6, "layer": "…", "paths": [[…]], "bbox": [...] }` plus the base fields every object has (`z`, `x`, `y`, `w`, `h`, `rot`), so it is selected, moved and recolored like other objects. `paths` are closed outlines in points (with holes), drawn under the strokes and highlights of the same layer. See [ink-format.md](../formats/ink-format.md#objects).
- `p-<ULID>.svg` contains the fill as a path, so the page stays readable without Inkstead.
- Sync: part of the page CRDT, like a stroke.

**Platform notes**
- All three: the core does the work. It draws the nearby borders into a mask, closes gaps with thin bridges from line ends to the nearest other ink, floods from the pen's starting point, intersects that with the brush sweep, and traces the result back to outlines. Same input, same fill on every platform.
- The apps only pass pen samples and draw the outlines the core returns (wet fill on the wet-ink layer, PEN-01).

**Done when:**
- Filling inside a hand-drawn shape with gaps of up to 2 mm never leaks out (visual test set of 50 shapes).
- The wet fill keeps up with the pen at 60 fps on a page with 2,000 strokes on the typical reference tablets.
- The same strokes give the same fill on iPad, Android and HarmonyOS (outline comparison in the core).

---

### PEN-33 More shapes

**Goal:** draw diagrams, maths and engineering sketches without fighting the shape panel. Notewise, Goodnotes and Noteful users ask for connected lines, arcs and brackets.
**Milestone:** M12

**Behavior**
1. The shape panel (PEN-19) gets nine more shapes, in a group "Lines and curves" and a group "Marks":
   - **Polyline:** tap or draw point after point; each point adds a straight segment. A double tap, a tap on the last point or "Done" ends it. A tap on the first point closes it (a freeform polygon).
   - **Freeform polygon:** the same, closed, with fill like other shapes.
   - **Curve:** points become a smooth curve through them (Catmull-Rom, stored as Bézier segments). Each point keeps a handle to drag afterwards.
   - **Arc:** start, end and a point on the arc; handles for radius and sweep.
   - **Pie:** a circle sector with an angle handle (percent shown while dragging, snaps to 5 %).
   - **Curly brace:** a `{` or `}` sized to what it spans, rotated to any side.
   - **Callout:** a rounded box with a tail; the tail's tip is a handle. The speech bubble stays as it is.
   - **Sine wave:** amplitude, wavelength and number of periods as handles, drawn on the coordinate axes when it starts on them.
   - **Rounded corners per corner:** rectangle, triangle, polygon and star get a radius handle on each corner; holding the finger (PEN-31) while dragging one changes all corners together.
2. Shape recognition (PEN-18) also learns the arc, the polyline (three or more straight segments drawn in one stroke), the heart and the trapezoid.
3. Every new shape has the usual styling (PEN-19 step 5): stroke, fill, line style, arrowheads where a line ends.

**Settings:** none new. The panel order follows the device's own toolbar order (UI-05).

**Edge cases:**
- A polyline left unfinished (the user switches tools): it ends at the last point, never discarded.
- A polyline of one point: nothing is made.
- Arabic notebooks: braces and callout tails mirror only when the user flips them; shapes are drawings, not text.
- Very many points (over 500): the core thins them to keep the shape light, and says so once.

**Data:** shape objects in `p-<ULID>.inkj` with new `kind` values `polyline`, `polygon-free`, `curve`, `arc`, `pie`, `brace`, `callout`, `sine`, their points or parameters, and `radii: [tl, tr, br, bl]` for per-corner radius. Older app versions draw them from the stored `path` fallback every shape carries. See [ink-format.md](../formats/ink-format.md#objects).

**Platform notes**
- All three: geometry, handles and recognition live in the core (`shapes/`); the apps draw the outlines and handles the core returns.

**Done when:**
- All nine shapes can be made, edited by their handles and recolored on iPad, Android and HarmonyOS, with one shared golden test per shape in the core.
- Recognition picks the right shape for 90 % of the 300 drawings in the shape test set (now with arcs, polylines, hearts and trapezoids).

---

### PEN-34 Watercolor brush

**Goal:** soft, layered color for sketches, planners and lettering, next to the calligraphy pen (PEN-28).
**Milestone:** M12

**Behavior**
1. The pen box gets "Watercolor" with the other brushes (`softpaint`, `brush`, PEN-28).
2. Paint is see-through and builds up where strokes cross, with a darker, soft edge like water drying on paper. Within one stroke the paint doesn't build up on itself.
3. Pressure changes how wet the paint is (width and how much it spreads); tilt widens it like the side of a brush.
4. Settings in the pen's panel: width, color, wetness (dry to very wet) and texture (paper grain on or off).

**Settings:** wetness **medium**, texture **on**. Part of the preset (PEN-09), synced.

**Edge cases:**
- E-ink mode: drawn as a flat tint without texture.
- Dark paper: the paint is lightened so it stays visible, like ink (PAG-23).
- Export to SVG and PDF: the texture is a pattern; programs that can't show patterns get a flat color.

**Data:** stroke `tool: "watercolor"` with `brush: { wetness, texture }`. The texture is a small tile shipped with the app (CC0), so pages look the same everywhere.

**Platform notes**
- All three: the core makes the stroke's outline and the stamp list; the apps draw it with the shared texture tile (Metal on iPad, the Android and HarmonyOS GPU path from PEN-01).

**Done when:**
- A watercolor stroke looks the same on all three platforms (image diff under 2 % against the core's reference render).
- Writing with it keeps the latency budget of PEN-01.

---

### PEN-35 Circle to lasso

**Goal:** select without switching tools: draw a loop around something and hold, and it is selected.
**Milestone:** M12

**Behavior**
1. With a pen, pencil or highlighter, the user draws a loop around ink or objects and keeps the pen still at the end for 0.5 seconds (the same hold as hold-to-shape, PEN-18).
2. If the loop closes (ends within 8 mm of where it started) and holds ink or objects, the loop's ink disappears and what it held is selected, with the lasso menu (PEN-13).
3. If the loop holds nothing, hold-to-shape applies as before (it becomes a circle or an ellipse).
4. A short tip shows the first three times; it can be turned off.

**Settings:** "Circle to select": **on**. Device setting, under Pen and handwriting.

**Edge cases:**
- A loop around part of a word: the same rule as the lasso, more than half of a stroke inside selects it.
- The highlighter in "Fill within lines" mode (PEN-32): circle to lasso is off there, since filling moves in loops.
- Undo after a circle to lasso puts nothing back, because nothing was drawn.

**Data:** nothing stored.

**Platform notes**
- All three: the core decides (loop closed, hold, anything inside) from the touch stream it already gets (ADR 0001); the apps only show the selection.

**Done when:**
- In the recorded touch tests, 95 % of loops around ink become selections and 0 % of empty loops do.

---

## Decisions

**Q-PEN-1 One stroke geometry for all platforms, Android included?**
To keep pages identical across platforms, the core computes every stroke's shape. `androidx.ink` has its own brushes that compute slightly differently.
Decision: the core is the only source of geometry, wet ink included. On Android we use the `androidx.graphics` front buffer with our own renderer. We only use `androidx.ink` if we can show that a custom `BrushFamily` stays within 0.5 px of the core.

**Q-PEN-2 How are points stored in `.inkj`?**
Options: absolute integers (most readable, about three times larger), delta integers (readable enough, compact), or base64 binary (smallest, unreadable).
Decision: delta integers in a flat list, as in PEN-16. The file stays open and readable and any JSON parser handles it.

**Q-PEN-3 Default undo scope: per notebook or per page?**
Decision: per notebook, jumping to the step's page automatically. Per page as a setting. That's closest to Goodnotes and avoids users wondering why undo "does nothing".

**Q-PEN-4 Keep undo history after closing a notebook?**
Decision: no. Closing clears it; older states are in version history (ORG-12). Keeping it makes files bigger and gets confusing with sync.

**Q-PEN-5 Live co-writing: show another device's wet ink while it's being written?**
Decision: yes, as ephemeral awareness data (up to 30 times per second), only when the other device has the same page open. It's cheap and needed for collaboration and presenting (M8).

**Q-PEN-6 Layers per notebook or per page?**
Per notebook: one "Answers" layer across the book, easy to hide and export. Per page: more freedom per page, more hassle for studying.
Decision: per notebook (as in ARCHITECTURE.md, with layers in `book.json`), up to 64, with per-page visibility.

**Q-PEN-7 How many presets can the pen box hold?**
Decision: 24. More than StarNote (16), and it fits in two rows on an 11-inch tablet.

**Q-PEN-8 Default eraser mode: whole stroke or precise?**
Decision: precise (partial), with whole stroke one tap away in the eraser button and menu (PEN-10). That is what people expect coming from paper and from Notability.

**Q-PEN-9 Restyle for Arabic handwriting in 1.0?**
Connected script is hard for the recognition version.
Decision: geometric version only for Arabic in 1.0. The recognition version for Arabic comes after 1.0, once on-device handwriting recognition (AUD) is good enough.

**Q-PEN-10 Use Pen Kit's ready-made `HandwriteComponent` on HarmonyOS?**
Decision: no. We build the same engine on an `XComponent` so strokes match iPad and Android. From Pen Kit we only use the point predictor and the global eyedropper.

**Q-PEN-11 Store colors in sRGB or Display P3?**
Decision: always sRGB as the main value (`color`), plus an optional P3 value (`colorP3`) when the user picks a P3 color. Every file stays readable in any viewer.

**Q-PEN-12 Should fingers draw by default?**
Decision: "Automatic" mode: fingers draw until a pen is seen, then only the pen. A one-time message explains this.

**Q-PEN-13 What does squeeze on Apple Pencil Pro do by default?**
Decision: show the context palette at the tip (Apple's convention), with the last six presets, eraser, lasso and color picker.

**Q-PEN-14 Which tablets become the official latency reference devices?**
Decision: the reference and high-end tablets from [00-overview.md](00-overview.md#reference-tablets), one per platform in each class (PEN-01). Two well-chosen devices per platform cover the cheap and the fast end, and keep hardware costs down.

**Q-PEN-15 Keep the set square and Eastern Arabic digits on the ruler in 1.0?**
Decision: yes. Both are small to build and matter a lot to Dutch students and Arabic users.

**Q-PEN-16 Which second behavior does a held finger give each tool?**
Options: one fixed modifier for all tools (always "straight line"), or one per tool.
Decision: one per tool, as in PEN-31, and each one can be changed or turned off in Settings. The highlighter's "Fill within lines" is the main reason to have modifiers at all. Settled in the design round for M10 (flow 12, November 2026).

**Q-PEN-17 Does a fill follow its lines when they move later?**
Decision: not in 1.0 (settled in flow 12, November 2026). A fill is a plain object once drawn; to move it with its shape, lasso both. Keeping it tied to its borders means storing which strokes made the border and refilling on every edit, which is slow on big pages and hard to merge in sync.

**Q-PEN-18 Which shapes join the panel in M12?**
Decision: polyline, freeform polygon, curve, arc, pie, curly brace, callout, sine wave and a radius per corner (PEN-33). 3D solids beyond the cube and cylinder stay out: they are rarely used and hard to edit on a tablet.

**Q-PEN-19 Circle to lasso or hold-to-shape when a loop is held?**
Decision: a held loop around ink or objects selects them; a held loop around nothing becomes a shape (PEN-35). People circle things they want to move; nobody draws a circle around existing ink to keep it as a circle.
