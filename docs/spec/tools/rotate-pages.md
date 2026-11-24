# Rotating pages (turn a page a quarter at a time)

Feature specs: PAG-28 (rotate pages), PAG-08 (page overview), PEN-14 (undo). Issue: #287 (Rotate in the page overview).
Designs: flow 2 "M12 additions": `Pages: rotate` (the overview with two pages selected, Rotate left and Rotate right
first in the bar) and `Pages: rotated` (the toast "Page 3 turned"); the same under each platform switch, tablets and
phones.

## Behaviour

- **T1 Rotate left and Rotate right.** The page overview's selection bar has Rotate left and Rotate right before
  Duplicate (`Pages: rotate`). Each press turns the page a quarter, clockwise for right. Several selected pages turn
  together, each from its own rotation. PAG-28 also puts both in the page's own menu (hold a page); the drawings
  don't show that menu, and its new items wait for the owner (see "Questions for the owner").
- **T2 Everything turns with the page.** Paper, template lines, ink, objects and, on PDF pages, the PDF page itself.
  Nothing moves on the page: ink keeps its own coordinates and the page is drawn turned (`rotation` 0, 90, 180 or
  270 in `book.json`). A turned A4 portrait page shows as landscape.
- **T3 Writing on a turned page** lands where the pen is: every touch goes through the page's turn before the core
  sees it, so the pen, eraser, lasso and every hit test work on the turned page as on any other.
- **T4 Undo.** One step per press: the toast ("Page 3 turned", "2 pages turned") has Undo, which turns the pages back
  the way they came (iPad, iPhone: the editor's toast; Android: the snackbar). HDS toasts carry no button, so on
  HarmonyOS the toast only says what turned and the other Rotate button undoes it.
- **T5 It stays.** A turned page looks the same after a reopen, on another device (one change that syncs like moving
  a page), in the overview's thumbnail and in the exported PDF (`/Rotate` on the page, the page box unchanged). A PDF
  page that already has `/Rotate` adds the two.
- **T6 Whiteboards don't turn**: they have no up or down; Rotate is left out for them.

## Platform guidelines

- **Apple** (HIG *Toolbars* and *Menus*): actions on a selection sit in the bottom bar with symbol and label
  (`rotate.left`, `rotate.right`), the same symbols as Photos and Files; unavailable actions are dimmed, not removed.
  HIG *Undo and redo*: say what will be undone ("Page 3 turned") and offer Undo. HIG *Accessibility*: VoiceOver reads
  the page thumbnail as "Page 3, turned right".
- **Android** (Material 3 *Bottom app bar* / contextual actions, *Snackbar*): the actions sit in the selection bar
  with icons and labels; the result shows a snackbar with one action, Undo, that stays until used or dismissed
  (*Snackbar*: with an action it does not time out on its own). Icons: Material Symbols `rotate_left`, `rotate_right`.
- **HarmonyOS** (HDS *工具栏* toolbar, *即时反馈* toasts): the bottom toolbar of the multi-select state carries the
  actions with icon and label; HDS toasts carry no buttons (*即时反馈*: no buttons or links in a toast, at most
  3 s), so the toast says what turned and the opposite Rotate in the same toolbar undoes it. Icons: stand-ins drawn
  like the Material `rotate_left` / `rotate_right` until `design/icons` has them.

## Questions for the owner

- **Rotate in the page menu.** PAG-28 asks for Rotate left and Rotate right in the page's own menu too, but the M12
  drawings only show them in the overview. They are new menu items (new raw controls on iPad), so they wait on a
  branch of their own for the design-system element pages (#308–#341).

## Owner's feedback (#251)

None for this tool (new in M12). #287 asked for Rotate in the overview; Move to is already there.

## Tests

| Behaviour | Core | Apple | Android | HarmonyOS |
|---|---|---|---|---|
| T1 rotate, several pages | `notebook` `several_pages_turn_together_each_from_its_own_rotation` | `PageRotateTests.testRotateRightTurnsEverySelectedPage` | `PageRotateTest.rotateRightTurnsEverySelectedPage` | `PageRotate.test` `rotateRightTurnsEverySelectedPage` |
| T2 page keeps its ink, landscape outline | `notebook` `a_page_turns_a_quarter_at_a_time_and_keeps_its_ink`, `turn` unit tests | `PageRotateTests.testATurnedPortraitPageShowsAsLandscape` | `PageRotateTest.aTurnedPortraitPageShowsAsLandscape` | `PageRotate.test` `aTurnedPortraitPageShowsAsLandscape` |
| T3 touches through the turn | `turn` `to_page_undoes_to_view` | `PageRotateTests.testATouchOnATurnedPageLandsInPageCoordinates` | `PageRotateTest.aTouchOnATurnedPageLandsInPageCoordinates` | `PageRotate.test` `aTouchLandsInPageCoordinates` |
| T4 undo | `notebook` `a_page_turns_a_quarter_at_a_time_and_keeps_its_ink` (turning back) | `PageRotateTests.testUndoTurnsThePagesBack` | `PageRotateTest.undoTurnsThePagesBack` | `PageRotate.test` `undoTurnsThePagesBack` |
| T5 reopen, sync, preview, PDF | `notebook` `a_page_turns_…` (reopen, SVG), `a_rotated_page_exports_with_rotate_and_syncs_as_one_change` | | | (core) |
| T6 whiteboards | `Notebook::rotate_pages` skips them (`summary_of` gives 0) | | | (core) |

Known gaps, to check on a device: on a turned page some overlays that sit next to the ink (the live math answer
card, the long-press menu on HarmonyOS, Find's scroll target on iPad) still place themselves as on an unturned page.

Simulator and device checks still open (none booted for this change):
- iPad and iPhone: overview → Select two pages → Rotate right: both thumbnails turn, the toast says "2 pages turned",
  Undo turns them back; open a turned page, write and erase: ink lands under the Pencil/finger; screenshot next to
  `Pages: rotate` / `Pages: rotated`.
- Android tablet and phone: the same, with the snackbar.
- HarmonyOS (device): the same, Undo in the toolbar.
- All: export a turned page to PDF and open it in the system viewer: it shows turned.
