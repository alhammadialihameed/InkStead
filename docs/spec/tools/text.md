# Text box

Feature specs: PAG-15 (text boxes), PAG-19 (objects), UI-08 (right to left), UI-21 (dynamic text size).
Designs: `e2-textbox`, `e2-hold-textbox` (tablets); the phone's text editor in `e2-phone-write`.

## Behaviour

- **T1 Two ways to make one.** Tap with the text tool for a box that grows with its text, or drag a rectangle for a
  fixed width that wraps. A long press on an empty spot (finger) offers a text box there.
- **T2 Editing a box is one tap away.** A finger tap or pen tap on an existing text box opens it for editing, with
  any tool selected (#208); in read mode it does not open.
- **T3 The format bar sits above the keyboard** with font, size, bold, italic, underline, strikethrough, color,
  highlight, headings, lists, checklist, alignment, link and inline code. Done is always in view, also on a narrow
  phone where the format buttons scroll (#272).
- **T4 Handwriting into the box.** Writing with the pen in a text box turns it into text: Scribble on iPad, stylus
  handwriting on Android 14+, HarmonyOS where the system offers it.
- **T5 Markdown shortcuts.** `# `, `- `, `1. `, `[ ] ` and `**text**` format as you type (setting, on by default);
  Cmd/Ctrl+B, I, U, K and Tab / Shift+Tab work with a keyboard.
- **T6 Right to left.** Each paragraph takes its direction from its first strong character; mixed Arabic and Dutch on
  one line render correctly; bullets sit on the right side.
- **T7 Looks the same everywhere.** A box with headings, lists, tasks, Arabic and Dutch renders the same on the three
  platforms (the core's markdown parser).
- **T8 Large text.** The editor's own UI (format bar, Done) follows the system text size; the box's text keeps the
  size the person set, since it is part of the page.

## Platform guidelines

- **Apple** (HIG *Virtual keyboards*): a bar of custom controls above the keyboard is fine when it serves the task,
  placed with the keyboard layout guide (T3). HIG *Apple Pencil and Scribble*: Scribble works in every standard text
  field without tapping first; keep the field still while people write and hide placeholder text (T4). HIG
  *Accessibility*: buttons in the bar are at least 44 × 44 pt.
- **Android** (developer.android.com *Stylus input in text fields*): from Android 14 stylus handwriting works in every
  text field by default (T4); the handwriting area reaches 40 dp above and below and 10 dp beside the field. Material 3
  and Android accessibility: 48 dp targets in the format bar.
- **HarmonyOS** (HDS *通用应用 UX 体验标准*): 48 vp targets recommended, 40 vp the minimum, for the format bar;
  input through the system IME (IME Kit).

## Owner's feedback (#251)

No text-box row of its own. Related: the table feedback #173 (cells use the same editor, see [table.md](table.md)),
and the phone failure fixed in #272 (Done off screen on a narrow phone, T3).

## Tests

| Behaviour | Core | Apple | Android | To write in Phase 2 |
|---|---|---|---|---|
| T1 make a box |  | `TouchInputUITests.testALongPressOnAnEmptySpotInsertsThere`, `TextBoxUITests.testADragWithTheTextToolMakesAFixedWidthBox`, `PhoneGateUITests.testALongPressOnEmptyPaperInsertsThereOnAPhone`, `testADragWithTheTextToolMakesAFixedWidthBoxOnAPhone` | `TouchRulesTest.aLongPressOnAnEmptySpotOffersATextBoxThereAndAFingerTapEditsIt`, `CanvasControllerTest.aDragWithTheTextToolMakesAFixedWidthBox`, `aTapWithTheTextToolMakesABoxThatGrows`, `TextBoxToolTest.aPenDragWithTheTextToolMakesAFixedWidthBox` |  |
| T2 tap to edit | `a_finger_tap_on_an_object_is_an_object_tap`, `in_read_mode_the_pen_scrolls_and_taps_objects` | `TouchInputUITests.testAFingerTapOnATextBoxEditsIt`, `TextBoxToolTests.testAPenTapOnATextBoxOpensIt`, `testInReadModeAPenTapDoesNotOpenIt` | same Android test as T1, `CanvasTapTest.aPenTapOnATextBoxOpensItLikeAFingerTap`, `inReadModeATapOpensNothing`, `TextBoxToolTest.aPenTapOnATextBoxOpensItWithThePen` | a Pencil tap on the iPad (device) |
| T3 format bar, Done | | `TextBoxUITests.testOnAnIPhoneDoneIsHittableWithTheFormatBar` | `TouchRulesTest` (Done on the phone, #272) | |
| T4 handwriting | | `TextBoxToolTests.testTheEditorTakesScribble` | `TextBoxToolTest.theEditorFieldTakesStylusHandwriting` (API 34) | Scribble on the iPad and stylus handwriting on an Android 14 tablet turn writing into text (device) |
| T5 shortcuts | `markdown` tests | `TextBoxToolTests.testAHashAndASpaceMakeAHeading` | `CanvasHelpersTest.textEditsSpliceAndContinueLists`, `CanvasControllerTest.aTextBoxTakesTypingAsSplices` | |
| T6 right to left | `edit::objects` `each_paragraph_of_a_text_box_takes_its_own_direction` (page SVG, like the PDF) | `TextBoxRenderTests.testAutoDirectionFollowsTheText` | `TextBoxToolTest.anArabicParagraphIsLaidOutRightToLeft` | |
| T7 same render | `objects::rich_text_keeps_bold_and_italic` | `TextBoxRenderTests.testTextBoxDrawsInPlace`, `testTextBoxDrawsInPlaceWithCoreSpans` | | screenshot comparison of one box on iPad and Android tablet (Phase 3 gallery) |
| T8 large text | | `TextBoxUITests.testAtTheLargestTextSizeDoneStaysInView` | `TextBoxToolTest.atTheLargestFontSizeDoneStaysInView` | |

HarmonyOS (local ArkTS tests; not part of the gate): T1 `CanvasInput.test` `textToolMakesAndOpensBoxes`; T2 `CanvasInput.test` `aFingerTapActsOnObjectsWhateverTheTool`, `inReadModeAFingerTapNeitherEditsNorSelects`; T5 `Canvas.test` `editsTextPerCharacterAndTables`; T6 (core) `each_paragraph_of_a_text_box_takes_its_own_direction`. The format bar and Done (T3), handwriting (T4) and large text (T8) are screens, on a device.

The same render (T7) is the Phase 3 gallery's screenshot comparison.
