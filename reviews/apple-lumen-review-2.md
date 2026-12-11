# Apple Lumen review 2: notebook, PDF, sync, share, import

Date: 2026-12-11. Read only. Sources: `origin/review/lumen-apple-shots` (notebook/, pdf/, sync/, share/, import/, 141 PNGs) and the iPad boards from `proto/lumen/project/ipad/{Notebook,PDF,Sync,Share,Import}.dc.html` (rendered with `work/render/play.js`).
Decisions applied: dock edges are physical in RTL, the inspector is trailing (left in RTL), reskin only (no shared libraries, invites or presence).
Shot names below drop the folder prefix.

## 1. Notebook + tray + inspector

### Must-fix
1. **Dark mode: the tray icons disappear.** The floating, left and right trays, and the trays on iPhone, render as light glass over the white page, but use dark-mode foregrounds. Pen glyphs, eraser, lasso and the grid button are near invisible (well under 3:1). Seen in `ipad-dark-en-floating`, `ipad-dark-en-inspector` (left tray), and `iphone-dark-en-{top,left,right,floating,bottom}`. Fix: take the tray's foreground from the resolved material/background under it, not from the app color scheme, or force the tray material to the app scheme. Then check that glyphs are at least 3:1 in both schemes and with Increase Contrast.
2. **A docked tray covers content.** The top dock hides the page heading (`ipad-light-en-top`, `iphone-light-{en,ar}-top`). On iPhone the left and right docks cover the text column (`iphone-light-en-left/right`, `iphone-light-ar-left/right`). Fix: a docked tray reserves its edge, so inset the canvas scroll content by tray thickness + 8 pt. Only a floating tray may overlap content.
3. **The title is cut off.** iPad shows "Welcome to Inkst…" in a bar with free space. iPhone shows "Page 1… / Wel…", and AR shows "الصفحة… / مرحبًا…". Fix: give the title a flexible minimum width of about 240 pt on iPad. On iPhone, drop the title from the bar while the tab strip already shows it, or hide the tab strip when only one tab is open.
4. **Built-in pen names are not localized in AR.** The pen box, inspector and name field show "Black ballpoint", "Yellow highlighter" and "Gray pencil" (`ipad-light-ar-pencard`, `ipad-light-ar-inspector`, `iphone-light-ar-pencard`). Fix: preset names come from the area string table (EN/NL/AR). Only names the user typed stay verbatim.
5. **Pen box text is truncated.** "Black fountain…", the hint "Tap to switch, hold to reo…" (iPad inspector) and "hold t…" (iPhone). Fix: names wrap to 2 lines, and the hint gets its own line under the "Pen box" title. Give the horizontal rows a content margin so the last item ("Gray penci", "Fountain p", AR "il") does not stop mid-word.
6. **The inspector opens over the page without reflow, and the left tray lands on the text** (`ipad-light-en-inspector`, `ipad-dark-en-inspector`, `ipad-light-ar-inspector`). Fix: with the inspector open, narrow the canvas to the remaining width, or keep the tray in the page margin beside the inspector as decided in #1122, not on the text column.

### Nice-to-have
- iPad shows the title twice (tab + toolbar). Consider a subtitle-only bar when the tab strip is visible.
- The board's page navigator (chevrons + "3 / 12" at the trailing bottom) is missing; only the "1 / 4" pill is there.
- The left/right tray uses glyph icons, while the bottom and floating trays use pen illustrations. Pick one language.
- The board's first-use coachmark ("Pen draws, finger scrolls", Draw with finger switch) does not appear in any shot. Verify it exists.
- RTL behaves as decided: docks stay physical, the inspector is on the left, and the tray's inner order is mirrored. No issues found.

## 2. PDF

### Must-fix
1. **The Write mode snackbar has the wrong text.** It shows "Still a PDF: the text stays selectable and searchable." (`*-pdf-write`, EN and AR). The decided text: EN "Write mode on. You can add pages between the PDF pages.", NL "Schrijfmodus aan. Je kunt pagina's tussen de PDF-pagina's toevoegen.", AR "وضع الكتابة مفعّل. يمكنك إضافة صفحات بين صفحات PDF." The current sentence can stay in the inspector's "It stays a PDF" block.
2. **iPhone: the PDF page is cropped on the right.** "hung from a l…" in `iphone-*-pdf-reading/write/annotate-*` and in AR. Fix: fit to width on open, on rotation and when the tray docks.
3. **iPhone dark: the bottom bar buttons are white glass with near-invisible glyphs** (sidebar, next, bookmark, share in `iphone-dark-en-pdf-annotate-*`). Same fix as notebook must-fix 1.
4. **The default tray position covers text.** On entering Write/Annotate, the floating tray sits in the middle of the page (`ipad-*-pdf-write`, `iphone-*-pdf-write`, `ipad-*-pdf-inspector-info`). Fix: the default is a bottom dock (the decision maps old floating to bottom). Floating only after the user drags it.
5. **The iPhone Page inspector is missing "Extra margin for ink"** (iPad has it). Add the row.
6. **Verify AR:** the PDF body text renders right-aligned in the AR shots (`*-ar-pdf-reading`, `iphone-light-ar-pdf-*`) but left-aligned in EN. A PDF must look the same in every locale. If the fixture is generated per locale, fix the fixture. If it is a PDFKit view/semantic flip, remove the flip.

### Nice-to-have
- Vertical dock: the pen illustrations lie sideways, and the tray floats with a gap instead of hugging the edge (`*-pdf-annotate-left`).
- The PDF pen inspector (Ballpoint/Fountain/…, red width swatches) differs from the notebook pen box. Aligning them would save learning.
- From the board: a page scrubber with ticks ("12 / 38"), an "Annotate" text button and a Contents/Pages/Notes sidebar. Only thumbnails exist now.
- The snackbar covers the page heading. Place it under the toolbar with a page inset, or above the tray.

## 3. Sync

### Must-fix
1. **States are missing.** Only Off and Offline were shot. The board has Synced, Problem and **Key missing**. Key missing is the ADR 0002 `SecretsMissing` → recovery path and must exist and be reviewed. Add Synced/Problem/Key missing (EN/AR/dark).
2. **Light mode has no grouped background.** Rows sit on white (`*-light-2-on`), while dark uses cards. Fix: page `surface-grouped` (#F2F2F7) with white cards, matching the token decision and the board.
3. **"OFFLINE" is a small orange caption on white.** System orange on white is about 2.2:1, below AA. Use a darker warning text token, or label color with only the icon in orange.
4. **iPhone: the device name is cut off** ("Inkstead verify iPho…"), and "This iPhone" appears both as a chip and in the subtitle. Fix: drop the chip on compact width, or allow 2 lines.
5. **iPhone Add a device says "other tablet"** (AR "بجهازك اللوحي الآخر"). On iPhone use "your other device" (AR "بجهازك الآخر").
6. **AR timer caption** starts its second line with a stray "·" ("· بانتظار المسح…"). Fix: two lines, no separator.
7. **Add a device has no expired-code state (timer at 0) and no "codes match / added" state.** Add both.

### Nice-to-have
- "Done" should sit at the trailing edge, with "Change method" before it (now reversed). On iPhone, Back + Done + Change method is three controls; drop Done when Back is present.
- Sync now while offline is a grey outline. The board uses a filled primary when it can act. Keep it disabled, but check that the label meets 3:1 for legibility.
- The board's hero (status ring) and a "How your devices sync" list with an iCloud Drive row. The Apple word is "iCloud Drive", not "your own cloud", if that option means iCloud.

## 4. Share / export

### Must-fix
1. **Notebook export: the primary action is not visible.** The iPad form sheet is too short ("Hidden layers" cut off at the bottom). iPhone needs a scroll to reach Export (`*-share-notebook-export`, EN/AR/dark). Fix: a pinned bottom action bar like PDF export, a taller sheet on iPad and a `.large` detent on iPhone.
2. **iPad PDF export sheet is too short.** Only the "Pages" header is visible above the buttons (`ipad-*-share-pdf-export`). Fix: a taller detent so Pages + its picker are visible.
3. **The exported state is stale.** "Estimated size: 169 KB" stays under "Ready to share · 30 KB" (`iphone-light-en-share-notebook-exported`). Hide the estimate once the file exists.
4. **Scrolled content reads through the header.** The format cards and "Looks the same everywhere…" sit behind Close/Export (iPhone exported), and "All pages" ghosts in the iPad header. Fix: a scroll edge effect or a solid header background. Glass belongs on the controls, not as a see-through layer over text.

### Nice-to-have
- "Close" (notebook) vs "Cancel" (PDF): use Cancel before export and Done after.
- RTL is correct (mirrored format cards, toggles and picker). Sizes in AR use "ك.ب". This is fine.
- The board's Sharing place (shared libraries) is out of scope by decision. Not reviewed.

## 5. Import

### Must-fix
1. **Goodnotes and Notability show Inkstead's own notebook glyph** (the arch "A" on blue). It reads as Inkstead or as their logo. Fix: a neutral pen/notebook symbol, as on the board ("GoodNotes and Notability" with a pencil).
2. **The hero illustration is clipped.** The source stack shows broken "C G" fragments (`*-1-home`, iPad and iPhone). Fix: the tile bounds/clipping of the stacked source icons.
3. **The scrolled list shows through the "Import notes" header** (`*-2-more`, EN/AR; `iphone-ar-light-2-more` even shows "Goodnotes" behind the title). Same scroll edge fix as share must-fix 4.
4. **AR section header "النصوص وMarkdown":** the conjunction و glued to a Latin word breaks in bidi (renders as "Markdown النصوص"). Fix: "النصوص و Markdown" with a space, or insert U+200F after و.

### Nice-to-have
- Obsidian steps are numbered twice ("1. GET YOUR NOTES…" header + "1." list). Drop the number from the uppercase headers.
- On the board, Apple Notes has its own first tile. Here it is only inside "Other files".
- The board's "Earlier imports" list is missing. It is fine with no data, but needs an empty/filled shot.
- The iPad grid matches the board well. The disabled "Start import" works as a state.

## Count
| Area | Must-fix | Nice-to-have |
|---|---|---|
| Notebook | 6 | 5 |
| PDF | 6 (1 is verify-first) | 4 |
| Sync | 7 | 3 |
| Share | 4 | 3 |
| Import | 4 | 4 |
