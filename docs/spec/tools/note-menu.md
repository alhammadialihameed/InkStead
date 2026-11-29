# The note's menu ("!" / ⋯ menu)

Feature specs: UI-02 (editor screens, title bar), PAG-12 (Linked from), PAG-20 (lock and read mode), AUD-21 (live
math switch); `09-interface.md` describes the menu. The owner chose the finished design over #246's submenus
(17 November 2026).
Designs: `e2-more`, `e2-page-menu`, `e2-moretools` (tablets); `e2-phone-more`, `e2-phone-page-menu` (phones).

## Behaviour

- **T1 Everything that isn't on the bar, in groups, no submenus** (`e2-more`). The page: Find in notebook, Bookmark
  this page, Add page, Page overview, Change paper…; how you work: Recordings and transcript, Read mode, Summarize and
  Ask (when AI is on), Focus mode, Draw with finger; the notebook: Notebook settings, Info, Version history, Share (when
  it isn't in the bar), Export…, Lock now (an encrypted notebook); Delete page last. On a tablet a menu from the More
  button with 44 pt (iPad) or 48 dp (Android) rows, in two columns when the window is 700 pt or wider; it fits without
  scrolling.
- **T2 The page's own settings are in the page menu.** Holding a page (Pages panel, strip, overview) opens Duplicate,
  Change paper…, Move up, Move down, Bookmark, Lock page, Linked from, Read mode, Open in read mode, Live math and
  Delete page last (`e2-page-menu`, `f12-toggle`). Tools that aren't in the tray are in More tools / Insert
  (`e2-moretools`).
- **T3 Every item does what it says**, on iPad and iPhone, Android tablet and phone.
- **T4 Readable and easy to hit.** Every row is inside the window, readable at every text size, and meets each
  platform's touch target. On iPhone the More sheet opens at full height only: iOS 26 draws a sheet at the medium
  detent at about 96 %, so 44 pt rows would measure 42 pt on screen (#284).
- **T5 Unavailable items are dimmed, not hidden**, unless they never apply to this kind of note.
- **T6 Destructive last, with Undo.** Delete page sits last, in the destructive style. It asks nothing: the page goes
  to Deleted pages for 30 days (PAG-08) and a toast above the tool tray offers Undo for 4 seconds (`e2-toast`,
  `e2-phone-deleted`). On HarmonyOS the toast has no button (HDS): it says "Page moved to Deleted pages", and the
  page comes back from Deleted pages (the owner's choice, 17 November 2026). Deleted pages is a row at the end of the
  page overview (`e2-overview`) that opens the deleted pages, each with its days left and Restore
  (`e2-deleted-pages`); a restored page goes back in its old place (#274).
- **T7 On phones** the page menu is a bottom sheet (`e2-phone-page-menu`), dismissed by a swipe down or Back.
- **T8 Page overview** (`e2-overview`, `e2-overview-select`, `e2-phone-overview`). More › Page overview, or the
  overview button in the Pages panel, shows every page full screen: about six to a row on a tablet, three on a phone,
  the current page ringed, bookmarks with their ribbon. Tap a page to go there; hold one for its page menu. Select picks
  several pages for a bar at the bottom: Duplicate, Paper, Bookmark, Export (with the canvas) and Delete, last and in
  the danger color, with Undo (HarmonyOS: a toast without a button, as T6). Deleted pages waits at the end. Rotate and
  Move to another notebook, also in the design, wait for the core (#287).
- **T9 Replay strokes** (`e2-replay`, `e2-phone-replay`), between Recordings and Read mode in More: the page redraws
  its strokes in the order they were written (the time in each stroke's ULID; pauses at most 0.6 s), a dot where the
  pen is, ink not reached yet hidden. A bar takes the tray's place: play/pause, the times (not on a phone), the
  timeline (drag to scrub), the speed (tap for 1×, 2×, 4×, 8×) and close; tools are off while it is open. A stroke
  appears whole when its turn comes; drawing it point by point would change the renderer, which stays as it is
  until the Phase 1 test.

## Platform guidelines

- **Apple** (HIG *Menus*): most-used items first, related items grouped with separators, a long menu split with
  submenus, submenus one level deep and kept short (about five items, else a separate menu), unavailable items dimmed
  (T1, T2, T5). HIG *Accessibility*: 44 × 44 pt is the default control size and 28 × 28 pt the minimum; the system menu
  gives 38 pt rows on iPad and 44 pt on iPhone; the design's own menu has 44 pt rows on both, so T4 meets #174's
  44 pt.
- **Android** (Material 3 *Menus*): menu items 48 dp high, 112–280 dp wide, items disabled rather than removed;
  submenus (cascading) are for large screens, and on compact screens a bottom sheet is the better fit (T7). Compose
  has no cascading submenu yet, so the regrouping of #246 (built on iPad) needs its own Android form: a nested
  menu on tablets, a bottom sheet on phones, chosen when it is built and checked against the Android designs. The Undo of T6 is a snackbar with one Undo action
  (Material 3 *Snackbar*).
- **HarmonyOS** (HDS *菜单*): most-used items on top, items unrelated to the current content left out; submenus
  expand in place, cascade or open as a context menu; phone menus are 224 vp wide. HDS *通用应用 UX 体验标准*: 48 vp
  targets recommended, 40 vp the minimum. HDS *即时反馈*: a toast has no buttons, so on HarmonyOS
  T6's toast says where the page went and the page is restored from Deleted pages.

## Owner's feedback (#251)

- **#174 The "!" menu in a note doesn't work well** (open). Acceptance: every item checked on iPad and iPhone; tap
  targets at least 44 pt. The owner chose the finished design (17 November 2026) over #246's system menu with
  submenus: the menu of 44 pt rows in two columns (iPad, Android tablet), a sheet of cards on phones, and the page's
  settings in the page menu. Evidence: the tests below green on iPad, iPhone, Android tablet and phone, plus a
  screenshot per platform next to `e2-more` and `e2-phone-more`; the owner's device check stays under Before release.

## Tests

| Behaviour | Core | Apple | Android | To write in Phase 2 |
|---|---|---|---|---|
| T1 groups, fits | | `InkToolsUITests.testTheMoreMenuFollowsTheDesign` (iPad), `PhoneUITests.testNotesTabPinsAFolderAndTheEditorFits` (iPhone sheet) | `MoreMenuTest` (tablet: in the window; phone: the sheet) | |
| T2 page menu |  | `InkToolsUITests.testThePageMenuHasTheLiveMathSwitch` (hold a page), `NoteMenuUITests.testThePageMenuIsASheetOnAnIPhone` | `MoreMenuTest.holdingAPageOpensThePageMenu`, `NoteMenuTest.holdingAPageShowsLockPageAndLiveMath` (native core) |  |
| T3 each item works | | `NoteMenuUITests.testEachMoreItemDoesWhatItSays`, `testEachPageMenuItemDoesWhatItSays` (iPad) | `NoteMenuTest.eachMoreItemDoesWhatItSays`, `eachPageMenuItemDoesWhatItSays` | |
| T4 targets | | the two tests of T1 (44 pt rows), `NoteMenuUITests.testAtTheLargestTextSizeEveryRowIsInsideTheWindow` | `MoreMenuTest` (48 dp, also at 1.5x text) | |
| T5 dimmed | | `NoteMenuTests.testDeletePageIsDimmedOnlyOnTheOnlyPage`, `NoteMenuUITests.testDeletePageIsDimmedOnTheOnlyPage` | `PageMenuTest.deletePageIsDimmedOnlyOnTheOnlyPage`, `NoteMenuTest.deletePageIsDimmedOnTheOnlyPage` | |
| T6 delete with Undo | `deleted_pages_come_back_in_their_place_for_30_days`, `undoing_the_delete_of_the_last_page_drops_its_empty_stand_in` | `DrawingUITests.testAddPageFromThePaperPicker` (Undo, iPad and iPhone), `testDeletedPagesRestoreAPage` (iPad) | `DeletedPagesTest` (phone and tablet) | HarmonyOS: the toast and Restore on a device (hypium covers the controller) |
| T7 phone sheet | | `NoteMenuUITests.testThePageMenuIsASheetOnAnIPhone` (from the page overview) | `NoteMenuTest.onAPhoneThePageMenuIsASheetThatBackCloses` | |

HarmonyOS (local ArkTS tests; not part of the gate): T2 `PageMenu.test` `theRowsInOrderDeleteLast`, `aHoldIsNotAlsoATap`; T3 `PageMenu.test` `eachRowDoesWhatItSays`; T5 `PageMenu.test` `theFirstAndLastPageShowTheOtherMoveDimmedAndABookmarkComesOff`, `readModeAndALockDimChangePaperAndDeleteNotDuplicate`; T6 `PageMenu.test` `theRowsInOrderDeleteLast`, `Paper.test` `deletedPagesComeBackInTheirPlace`; T7 `PageMenu.test` `theSheetClosesWhenTheWindowGrowsToATablet`.
The More menu itself (T1) and reading and hitting the rows (T4) are a screen, on a HarmonyOS device (ohosTest
`PageMenu.test` `aLongPressOnAPageOpensItsMenu`).
