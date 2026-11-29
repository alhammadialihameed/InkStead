# Masking tape (covers and reveals)

Feature specs: PEN-22 (masking tape), PAG-20 (read mode), LRN (cards from tape, M7).
Designs: `e2-tape`, `tape`, `tape-peeled`, `tape-made` (tablets); on phones tape is in More tools.

## Behaviour

- **T1 Tape covers.** A strip dragged over writing hides it completely in the tape's color and pattern (8 mm by
  default, soft yellow, solid); nothing of the content shows through a closed tape.
- **T2 A tap reveals, a second tap covers.** Tapping a tape makes it see-through (`tape-peeled`); tapping again closes
  it. This works with the pen and with a finger, and in read mode.
- **T3 Show or hide all**, for the page or the whole notebook, from the tape menu; 300 tapes in under 100 ms.
- **T4 Open is personal and temporary.** Whether a tape is open is never saved or synced; on reopening the notebook
  every tape is closed again.
- **T5 Straight by default, freehand as an option.** A straight strip goes from start to end; freehand follows the
  pen.
- **T6 Remove** with the eraser, or select with the lasso and delete.
- **T7 Export** shows tape (default, covering the content) or leaves it out.

## Platform guidelines

- **Apple** (HIG *Gestures*): a tap is the standard way to act on an item; the reveal responds at once, within a frame
  (T2). HIG *Accessibility*: VoiceOver reads a closed tape as "Tape, covered" with a button action to reveal, and never
  reads the hidden text.
- **Android** (Material 3; Accessibility): the tape is a clickable element with a state description (covered /
  revealed) for TalkBack, with a 48 dp touch area even for a thin strip.
- **HarmonyOS** (HDS): same as Android: a state the screen reader announces, and a touch area that meets the minimum.

## Owner's feedback (#251)

- **#169 Tape covers nothing** (closed, fixed in #227). Phase 0 saw it fixed on the simulator. Evidence for Phase 2:
  the tests below green on iPad, iPhone and Android, plus screenshots of covered and peeled tape next to `e2-tape` and
  `tape-peeled`.

## Tests

| Behaviour | Core | Apple | Android | To write in Phase 2 |
|---|---|---|---|---|
| T1 covers | `edit::pen` `tape_covers_the_welcome_notebooks_text` (tape on top) | `AppOnlyScreensUITests.testQuickModeAndTape` (makes tape), `TapeToolTests.testAClosedTapeHidesTheInk` | `TapeCoversTest.aPixelUnderAClosedTapeHasTheTapesColor`, `anOpenTapeShowsTheInk` (instrumented) | |
| T2 tap toggles |  | `TapeUITests.testAFingerTapRevealsAndASecondTapCovers`, `testATapRevealsTapeInReadMode`, `PhoneGateUITests.testATapRevealsTapeAndASecondTapCoversItOnAPhone` | `CanvasControllerTest.tapeOpensWithATapAndNeverSavesThat` | Apple: the Pencil tap on a device (the simulator has no Pencil) |
| T3 show all | | `TapeToolTests.testThreeHundredTapesOpenAndCloseUnder100Ms` | `CanvasControllerTest.threeHundredTapesOpenAndCloseUnder100Ms` | |
| T4 not saved | | `TapeToolTests.testReopeningClosesEveryTape` | `CanvasControllerTest.tapeOpensWithATapAndNeverSavesThat` | |
| T5 straight / freehand | | `TapeToolTests.testAStraightStripHasTwoPoints` | `CanvasControllerTest.aStraightTapeStripHasTwoPoints` | |
| T6 remove | `edit::erase` `the_eraser_leaves_objects_and_locked_or_hidden_layers_alone` (tape goes) | `TapeToolTests.testTheEraserRemovesTape` | `CanvasControllerTest.theEraserRemovesTape` | |
| T7 export | `pdf::notebook` `one_layer_export_leaves_out_the_others_and_tape` (with and without tape) | | | |
| Accessibility | | `TapeToolTests.testVoiceOverReadsATapeAsCoveredAndRevealsIt` | `CanvasControllerTest.tapeIsAButtonThatSaysCoveredOrRevealed` | VoiceOver and TalkBack on a device |

HarmonyOS (local ArkTS tests; not part of the gate): T1 `CanvasInput.test` `tapeOverATextBoxCoversItAndATapIsForTheTape`; T2 and T5 `CanvasInput.test` `tapeOpensWithATap` (a tap toggles it; straight tape keeps the start and the end); T3 `CanvasInput.test` `showAllOpensThreeHundredTapesAtOnceAndATapStillToggles`; T4 `Canvas.test` `opensTapeInMemoryOnly`; T6 `CanvasInput.test` `theEraserRemovesTape`. The screen reader on tape needs a device.

Export without tape (T7) is the core's PDF export, the same on HarmonyOS.
