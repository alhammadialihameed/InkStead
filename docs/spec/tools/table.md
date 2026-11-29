# Table (finger and pen)

Feature specs: PAG-16 (tables), PAG-15 (the cell editor), PEN-04 (touch rules).
Designs: `e2-table`, `e2-hold-table` (tablets); `e2-phone-table`, `e2-phone-hold-table` (phones).

## Behaviour

- **T1 Insert.** Insert › Table, pick a grid up to 20 × 10; the table appears at the last tap or in the middle.
- **T2 A finger alone edits a table.** A finger tap on a cell opens it for typing, with any tool selected and without
  a pen; the pen does the same. While a cell is open, the bar above the keyboard adds, moves and deletes rows and
  columns, and editing stays open in the new or neighbouring cell (#173, #230).
- **T3 A scroll that starts on a table scrolls the page.** A finger drag that starts on a table never opens a cell and
  never becomes a stroke.
- **T4 Keyboard.** Tab moves to the next cell, Shift+Tab back, Enter in the last cell adds a row.
- **T5 Structure.** Plus buttons at the edges add rows and columns; a long press on a row or column header inserts,
  deletes or moves it; dragging a grid line resizes, double tap fits.
- **T6 Ink in a cell moves with the table** and keeps its place in the cell when the column changes width. Deleting a
  row with ink warns first and is undoable.
- **T7 Right to left.** In a right-to-left table the first column is on the right.
- **T8 Copy as text** gives a markdown table plus TSV.
- **T9 Smooth.** A 20 × 10 table edits and moves without late frames.

## Platform guidelines

- **Apple** (HIG *Accessibility*): cell targets and the row/column buttons are at least 44 × 44 pt; on iPhone a
  cell row taller than the text if needed. HIG *Virtual keyboards*: the row and column actions sit in the bar above
  the keyboard (T2). HIG *Gestures*: a tap edits, a drag scrolls, a long press shows actions, as everywhere in iOS.
- **Android** (Material 3, Android accessibility): 48 dp targets; the long-press actions in a menu (48 dp rows).
- **HarmonyOS** (HDS *通用应用 UX 体验标准*): 48 vp recommended, 40 vp minimum; the long-press menu follows HDS
  *菜单* (most-used actions first).

## Owner's feedback (#251)

- **#173 Table tool: only the pen works** (closed, fixed in #208 and #230). Phase 0: the core recording
  `tap-on-a-table` (a finger tap edits a cell) passes, and the builder checked it on the simulator. Evidence for
  Phase 2: the tests below green on iPad, iPhone and Android, plus a recording of a table built with a finger alone
  next to `e2-table` (tablet) and `e2-phone-table` (phone).

## Tests

| Behaviour | Core | Apple | Android | To write in Phase 2 |
|---|---|---|---|---|
| T1 insert | | | `CanvasControllerTest.tablesAndCheckboxes` | Apple: the grid picker for Insert › Table (a new control, waits for the owner) and its UI test Insert › Table 3 × 2 |
| T2 finger edits | recording `tap-on-a-table`, `a_finger_tap_on_an_object_is_an_object_tap` | `TouchInputUITests.testATableIsEditedWithAFingerAlone`, `TableToolTests.testAPenTapOpensTheCellUnderIt` | `CanvasControllerTest.aRowOrColumnActionKeepsTypingInTheCellItLeavesYouIn`, `CanvasTapTest.aPenTapOnATableOpensTheCellUnderIt`, `TableToolTest.aFingerTapOpensACellAndAddRowKeepsTypingInTheNewRow` (tablet and phone) | a Pencil tap on a cell on the iPad (device) |
| T3 scroll from a table | recording `scroll-starting-on-a-table`, `a_finger_drag_on_an_object_still_scrolls` | `TableUITests.testADragThatStartsOnATableScrollsAndOpensNoCell`, `PhoneGateUITests.testADragThatStartsOnATableScrollsAndOpensNoCellOnAPhone` | `TableToolTest.aDragThatStartsOnATableScrollsAndOpensNoCell` |  |
| T4 keyboard | `objects::table` (`row_order_survives_moves`) | `TableToolTests.testTabMovesToTheNextCellAndAddsARowAtTheEnd` | `CanvasControllerTest.tabMovesToTheNextCellAndAddsARowAtTheEnd`, `TableToolTest.tabMovesToTheNextCell` | |
| T5 structure | `objects::edits_markdown_and_tsv` | | | Apple and Android UI: plus buttons add a row and a column (new controls, wait for the owner) |
| T6 ink in a cell | `objects::local_to_page_maps_corners`, `table_ink_follows_cells`, `ink_in_a_cell_keeps_its_place_when_a_column_changes_width` | | | |
| T7 right to left | | `TableToolTests.testInARightToLeftTableTheFirstColumnIsOnTheRight` | `CanvasHelpersTest.tableCellsRunRightToLeft` | |
| T8 copy | `objects::edits_markdown_and_tsv` | | | |
| T9 smooth | | | | frame counter while editing a 20 × 10 table (Release) |

HarmonyOS (local ArkTS tests; not part of the gate): T1 `Canvas.test` `insertsAreValidJson` (a 3 × 4 table from Insert with its header row); T2 `CanvasInput.test` `aFingerTapOnATableOpensTheCellTapped`, `theTableBarKeepsEditingInTheNewRowOrColumn`; T3 `PageTouch.test` `fingerAndPenTapsOnObjects` (a drag on an object scrolls, no tap); T5 `Canvas.test` `editsTextPerCharacterAndTables` (a row added); T7 `Canvas.test` `laysOutATableRightToLeft`; T8 `Canvas.test` `editsTextPerCharacterAndTables` (copied as Markdown and as TSV).

The keyboard (T4) is the editor's text field, on a device; the size picker (T1) is a screen, on a device; ink in a cell (T6) is the core's; smooth editing (T9) is the Release frame counter, on a device.
