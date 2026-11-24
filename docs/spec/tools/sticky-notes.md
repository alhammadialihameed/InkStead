# Sticky notes (a note on the page that folds away)

Feature specs: PAG-26 (sticky notes), PAG-15 (the text box editor it reuses), PEN-13 (lasso), Q-PAG-17 (a note is
its own object). Designs: flow 2 "M12 additions": `Insert: sticky note and video` (Insert › Sticky note, marked New),
`Sticky note: open` (a yellow note with handwriting and typed text), `Sticky notes: folded` (two folded notes, one
selected, with the bar Open · Color · Ungroup · Delete); the same under each platform switch, tablets and phones.

## Behaviour

- **T1 Insert.** Insert › Sticky note puts a square note, 60 × 60 mm, where the person taps (or in the middle of the
  view from the bar). Five paper colors (yellow, pink, blue, green, orange); the last one used is the default, yellow
  at first. "New sticky notes start folded" (off by default) makes new notes start folded.
- **T2 Text, a picture and handwriting.** A double tap on an open note starts typing in it (the text box editor of
  PAG-15); the text tool's tap does too, and on Android and HarmonyOS a tap, as for a text box (#193, #203). The pen writes on an open note: that ink belongs to the note. A picture dropped on it joins it. Text longer
  than the note grows it down to three times its height, then scrolls inside.
- **T3 One piece.** Moving, scaling or turning the note moves, scales and turns everything in it, its ink included.
- **T4 Fold and open.** The fold corner folds the note to a 20 mm square that shows its first line. A tap on a folded
  note opens it; a tap outside folds it back if it was folded before. Folding and opening sync, like a move.
- **T5 Lasso.** The lasso picks notes up with other ink. Selected folded notes get Open, Color, Ungroup and Delete
  (`Sticky notes: folded`). Ungroup turns the note's text and pictures into loose objects on the page and its ink into
  loose ink, in place; one undo step. Deleting a note deletes its ink with it.
- **T6 Everywhere.** Notes live on paper pages, the whiteboard (PAG-13) and PDF pages.
- **T7 Search, export, preview.** Search finds a note's text and its recognized handwriting; a hit opens the note. The
  PDF export and the page's SVG preview show every note open.
- **T8 Screen readers** read a note as "Sticky note: <first line>, folded" (or "open"), with actions to open, fold
  and edit it.

## Platform guidelines

- **Apple** (HIG *Menus*: Insert keeps related items together, Sticky note next to Text box; HIG *Gestures*: tap
  opens, double tap edits, as for a text box; HIG *Accessibility*: the note is one element with a label that says it
  is a sticky note, its first line and whether it is folded, and custom actions Open / Fold / Edit; HIG *Color*: the
  paper colors stay the same in dark mode, as paper does).
- **Android** (Material 3 *Menus* for Insert; *Gestures*: tap and double tap; *Accessibility*: a
  `contentDescription` built the same way, `stateDescription` folded / open, custom actions; touch target 48 × 48 dp:
  a folded note is 20 mm, larger than 48 dp at every zoom from 50 %; the fold corner has a 48 dp touch area).
- **HarmonyOS** (HDS *菜单* for Insert; *通用应用 UX 体验标准*: 48 × 48 vp touch targets, the fold corner included;
  *无障碍* (accessibility): `accessibilityText` and `accessibilityDescription` the same way).

## Owner's feedback (#251)

None for this tool (new in M12).

## How it is stored

`{ "type": "sticky", "id": "o-…", "x", "y", "w", "h", "rot", "color": "#FFE9A8FF", "folded": false, "children": [ … ] }`
in the page's `.inkj`, with the base fields every object has (`objects::sticky`). `children` hold the note's text
(`{ "type": "text", "md": … }`) and pictures (`{ "type": "image", "src": … }`) in the note's own coordinates.

## Questions for the owner

- **Handwriting in `children` or anchored.** PAG-26's data line puts strokes in `children` in the note's own
  coordinates. The core keeps a note's handwriting as page ink anchored to the note instead (`anchor: { "object":
  <note>, "cell": "" }`, as ink in a table cell, PAG-16): it moves, scales and turns with the note and is hidden while
  the note is folded, and every app already draws, erases, recognizes, searches and syncs it as ink. Strokes nested in
  an object would need a second ink path in every app and in recognition. Keep anchored ink (recommended), or move
  strokes into `children`?
- **New controls wait for the design-system element pages (#308–#341):** the fold corner on an open note, the
  folded-note bar Open · Color · Ungroup · Delete, and the color picker. Until then a note folds back only after a tap
  opened it (T4); Ungroup, Color and Delete with its ink are in the core and the apps' models, with tests.
- **Typing on a tap.** HIG and the drawings say a double tap types (iPad: double tap, or the text tool). Android and
  HarmonyOS already type in a text box on a single tap (#193, #203); an open note does the same there. Keep one rule
  per platform, or make all three double tap?

## Not built yet (follow-ups)

- Dropping a picture onto a note (the core keeps and ungroups picture children; no app drops them in yet).
- The two settings synced through Settings › Pen and handwriting (now: the last color is kept on the device on iPad,
  for the open editor on Android and HarmonyOS; "start folded" is a model switch without a screen).
- Search over a note's typed text (its handwriting is page ink and is found already), and a hit that opens the note.
- PDF export "as they are" (export always shows notes open, as PAG-26's default).

## Tests

| Behaviour | Core | Apple | Android | HarmonyOS |
|---|---|---|---|---|
| T1 insert, defaults | `objects::sticky` `a_new_note_is_a_yellow_60_mm_square`; `edit::objects` `a_sticky_note_is_added_with_its_defaults` | `StickyNoteTests.testInsertPutsAYellowNoteWhereTapped`, `PhoneToolsUITests.testMoreToolsInsertsAStickyNoteAndOpensTheVideoPickerOnAPhone` (iPhone) | `StickyNoteTest.insertPutsAYellowNoteWhereTapped` | `StickyNote.test` `insertPutsAYellowNote` |
| T2 text grows, scrolls | `objects::sticky` `long_text_grows_the_note_to_three_times_then_scrolls`; `edit::objects` `typing_in_a_note_edits_its_text` | `StickyNoteTests.testTypingGoesIntoTheNote` | `StickyNoteTest.typingGoesIntoTheNote` | `StickyNote.test` `typingGrowsTheNote` |
| T2 pen ink joins the note | `edit::objects` `ink_written_on_an_open_note_belongs_to_it` | (core) | (core) | (core) |
| T3 one piece | `edit::objects` `the_notes_ink_moves_scales_and_turns_with_it` | (core) | (core) | (core) |
| T4 fold, open | `objects::sticky` `a_folded_note_is_a_small_square_with_its_first_line`; `edit::objects` `folding_hides_the_notes_ink_and_opening_shows_it` | `StickyNoteTests.testATapOpensAFoldedNoteAndATapOutsideFoldsIt` | `StickyNoteTest.aTapOpensAFoldedNoteAndATapOutsideFoldsIt` | `StickyNote.test` `aTapOpensAFoldedNote` |
| T5 ungroup, delete | `edit::objects` `ungroup_leaves_text_and_ink_on_the_page`, `deleting_a_note_deletes_its_ink` | | | (core) |
| T7 preview and export | `edit::objects` `the_preview_and_pdf_show_a_folded_note_open` | | | (core) |
| T8 screen readers | `objects::sticky` `first_line` | `StickyNoteTests.testVoiceOverReadsTheFirstLineAndFolded` | `StickyNoteTest.talkBackReadsTheFirstLineAndFolded` | `StickyNote.test` `readerReadsTheFirstLine` |

Simulator and device checks still open (none booted for this change):
- iPad and iPhone: run `StickyNoteTests`; More tools › Insert › Sticky note; double tap and type two lines; write on it
  with the Pencil (finger on the simulator); move it with the lasso: text and ink follow; insert one with "start
  folded" on, tap to open, tap elsewhere to fold; screenshot next to `Sticky note: open` and `Sticky notes: folded`;
  VoiceOver reads "Sticky note: …, folded".
- Android tablet and phone: Insert › Sticky note (and More tools); the same; TalkBack.
- HarmonyOS (device): Insert › Sticky note; the same; the screen reader.
- All: export a page with a folded note to PDF: it shows open with its ink; a note synced to a second device.
