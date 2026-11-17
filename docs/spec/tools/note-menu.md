# The note's menu ("!" / ⋯ menu)

Feature specs: UI-02 (editor screens, title bar), PAG-12 (Linked from), PAG-20 (lock and read mode), AUD-21 (live
math switch); `09-interface.md` describes the menu since #246.
Designs: `e2-more`, `e2-page-menu`, `e2-moretools` (tablets); `e2-phone-more`, `e2-phone-page-menu` (phones).

## Behaviour

- **T1 A short top level.** Find in notebook, Add page, Bookmark page, Export as PDF, Share (on narrow screens; on
  iPad it is in the title bar), a planner's Today and calendar, then the submenus, and Delete page last. On an 11-inch
  iPad the top level fits without scrolling and leaves the page overview free.
- **T2 Grouped submenus, one level deep.** Page › (duplicate, change paper, whiteboard page, read mode, open in read
  mode, lock page, Live math, fit content, Linked from); Notebook › (info, settings, version history, lock now);
  Study › (study timer, focus mode, lasso picks cards, cards from tape); Audio and AI › only when it has something in
  it.
- **T3 Every item does what it says**, on iPad and iPhone, Android tablet and phone.
- **T4 Readable and easy to hit.** Every row is inside the window, readable at every text size, and meets each
  platform's touch target.
- **T5 Unavailable items are dimmed, not hidden**, unless they never apply to this kind of note.
- **T6 Destructive last, with Undo.** Delete page sits last, in the destructive style. It asks nothing: the page goes
  to Deleted pages for 30 days (PAG-08) and a toast above the tool tray offers Undo for 4 seconds (`e2-toast`,
  `e2-phone-deleted`). Neither app has the Undo or the Deleted pages yet; both say only "Page deleted" (#274).
- **T7 On phones** the page menu is a bottom sheet (`e2-phone-page-menu`), dismissed by a swipe down or Back.

## Platform guidelines

- **Apple** (HIG *Menus*): most-used items first, related items grouped with separators, a long menu split with
  submenus, submenus one level deep and kept short (about five items, else a separate menu), unavailable items dimmed
  (T1, T2, T5). HIG *Accessibility*: 44 × 44 pt is the default control size and 28 × 28 pt the minimum; the system menu
  gives 38 pt rows on iPad and 44 pt on iPhone, which the owner chose over a custom 44 pt popover in #246 (T4).
- **Android** (Material 3 *Menus*): menu items 48 dp high, 112–280 dp wide, items disabled rather than removed;
  submenus (cascading) are for large screens, and on compact screens a bottom sheet is the better fit (T7). Compose
  has no cascading submenu yet, so the regrouping of #246 (built on iPad) needs its own Android form: a nested
  menu on tablets, a bottom sheet on phones, chosen when it is built and checked against the Android designs. The Undo of T6 is a snackbar with one Undo action
  (Material 3 *Snackbar*).
- **HarmonyOS** (HDS *菜单*): most-used items on top, items unrelated to the current content left out; submenus
  expand in place, cascade or open as a context menu; phone menus are 224 vp wide. HDS *通用应用 UX 体验标准*: 48 vp
  targets recommended, 40 vp the minimum. HDS *即时反馈*: a toast has no buttons, so the Undo of T6 can't sit in a HarmonyOS toast (see the questions).

## Owner's feedback (#251)

- **#174 The "!" menu in a note doesn't work well** (open; fix in review in #246, concept A chosen by the owner).
  Acceptance: every item checked on iPad and iPhone; tap targets at least 44 pt. #246 brings the top level down from
  about twenty rows in one scrolling list to 8–9 rows with submenus. Its rows stay the system menu's (38 pt on iPad),
  so the second criterion is met on iPhone and, by the owner's choice of the native menu, not literally on iPad (see
  the question below). Evidence for Phase 2: #246 merged, the UI test below green on iPad and iPhone, the Android and
  phone checks added, and a screenshot per platform next to `e2-more` and `e2-phone-more`.

## Tests

| Behaviour | Core | Apple | Android | To write in Phase 2 |
|---|---|---|---|---|
| T1 short top level | | `testTheMoreMenuFitsAndGroupsItsItems` (in #246) | | Android tablet and phone UI: every top-level item is on screen without scrolling |
| T2 submenus | | same test; `InkToolsUITests.testThePageMenuHasTheLiveMathSwitch` (through Page ›) | | Android: Page, Notebook and Study open with their items |
| T3 each item works | | | | one UI test per submenu on Apple and Android that taps each item and checks its screen or state (read mode, lock, bookmark, add page, duplicate) |
| T4 targets | | | | Apple iPhone and Android: each row's frame is at least 44 pt / 48 dp high; at the largest text size every row is still inside the window |
| T5 dimmed | | | | Apple and Android: Delete page is dimmed on the only page |
| T6 delete with Undo | | | | core: a deleted page can be restored within 30 days; Apple and Android: Delete page shows the toast and Undo brings the page back in its place |
| T7 phone sheet | | | | iPhone and Android phone UI: the page menu opens as a sheet and closes with a swipe down / Back |

## Questions for the owner

- **Undo after Delete page on HarmonyOS.** The design offers Undo in a toast on every platform (`e2-toast`); HDS toasts
  carry no buttons and show at most 3 s. On HarmonyOS, use HDS's own pattern (Delete page with a short confirmation
  dialog, or a toast pointing to Deleted pages) or keep the design's toast with Undo?

- **Row height on iPad.** #174 asks for 44 pt; the iPad system menu draws 38 pt rows, and #246 kept the system menu
  by the owner's choice (keyboard, pointer and VoiceOver as in every iPad app). Apple's own minimum is 28 pt and the
  default control size 44 pt, so the native menu is within Apple's rules. Keep it, and close the 44 pt criterion as
  "met on iPhone, native size on iPad"?
