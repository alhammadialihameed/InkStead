// Writes $P/coverage/ink.json: one row per capability of the Ink Areas (Notebook, Whiteboard, Scan, Math,
// Slides), from core-features.md and inventory.md, including the "Not in inventory" pen-engine gaps.
'use strict';
const fs = require('fs'), path = require('path');
const rows = [];
const r = (capability, core, device, artboard, how) => rows.push({ capability, core, device, artboard, how });
const NB = 'ipad/Notebook', NBP = 'iphone/Notebook', WB = 'ipad/Whiteboard', SC = 'ipad/Scan', MA = 'ipad/Math', SL = 'ipad/Slides';

// ---------- Notebook: drawing and pens ----------
r('Draw ink on the page (wet ink, pressure-like width)', 'ink, canvas', 'both', NB, 'Pick any pen in the tray and draw on the page');
r('Pen tools: Fountain, Ballpoint, Pencil, Highlighter, Brush, Marker, Calligraphy, Watercolor, Soft paint, Tape', 'ink (PenTool)', 'both', NB, 'Tray barrels; More tools for the rest (iPhone: tray sheet "Pens and tools")');
r('Pen tray: tap the active pen again for the pen card (width presets 0.3 / 0.5 / 0.7 / 1.0 mm, opacity, pressure)', 'ink (tool settings)', 'both', NB, 'Tap the active pen again > pen card; All pen settings opens the inspector');
r('Colour picker: Palette, Spectrum, recent colours', 'ink', 'both', NB, 'Pen panel > More colours > Palette / Spectrum tabs, Recent row');
r('Undo and redo', 'ink (history)', 'both', NB, 'Title bar Undo / Redo; two-finger tap hint in the first tip');
r('Whole-stroke and precise eraser', 'canvas (erase)', 'both', NB, 'Eraser > panel > Whole stroke / Precise');
r('Eraser filters: Ink / Highlights / Shapes / Tape, only this colour', 'canvas (erase)', 'both', NB, 'Eraser panel > Erases chips and Only this colour');
r('Erase all of this kind with a count', 'canvas (erase)', 'both', NB, 'Eraser panel > Erase all highlights (n)');
r('Scribble to erase', 'canvas', 'both', NB, 'Pen box > All pen and handwriting settings > Scribble to erase; scribble over ink to remove it');
r('Circle to lasso (held loop selects instead of inking)', 'circle', 'both', NB, 'Settings > Circle to select; draw a closed loop around ink with the pen');
r('Lasso: freeform or rectangle, what it picks, mostly or fully inside', 'canvas (selection)', 'both', NB, 'Lasso > panel > Shape, What it picks up chips, Selection rule');
r('Selection: move, recolour, width, duplicate, delete, copy, cut, paste', 'canvas (selection)', 'both', NB, 'Lasso strokes on page 3 > selection bar and its More menu');
r('Z-order, align, distribute, group, lock in place', 'canvas (selection)', 'ipad', NB, 'Selection bar > More > Bring to front / Send to back / Align left / Space evenly / Group / Lock in place');
r('Move selection to another page or layer', 'canvas (selection)', 'both', NB, 'Selection More > Move to page… / Move to layer…');
r('Insert space (or remove empty space)', 'canvas', 'both', NB, 'More tools > Insert space');
r('Handwriting tools: Straighten, Reflow to width', 'canvas (handwriting tools)', 'both', NB, 'Selection More > Straighten / Reflow to width');
r('Restyle (Tidier) with amount slider and live preview', 'canvas (restyle)', 'both', NB, 'Selection More > Restyle (Tidier)… > drag the amount, strokes update live');
r('Restore original after tidying', 'canvas (restyle)', 'both', NB, 'Restyle popover > Restore original');
r('Lasso menu: To text, Make card, Ask AI, Look up, Translate, Search web, Share', 'recognize, selection, ai', 'both', NB, 'Lasso > selection bar > More for the selection');
r('Math on a lasso selection', 'math', 'both', NB, 'Lasso menu > Solve or graph in Math (opens the Math Area)');
r('Shapes: hold to shape, shapes panel, line styles, fill, arrows', 'shapes, canvas', 'both', NB, 'Shapes tool > panel (basic, lines, marks), Line style Solid / Dashed / Dotted, Fill');
r('Hold to shape delay Off / Short / Long and finger chip', 'touch', 'both', NB, 'Settings > Hold to shape; Shapes panel shows "Hold to shape: Short"');
r('Rulers: ruler, set square, protractor', 'canvas (aids)', 'both', NB, 'Ruler barrel > Aids panel > Ruler / Set square / Protractor');
r('Ruler snapping', 'canvas', 'both', NB, 'Ruler panel > Snap to ruler; strokes along the ruler straighten onto it');
r('Mirror drawing axes', 'canvas', 'both', NB, 'Ruler panel > Mirror > vertical / horizontal / both axes; strokes are mirrored live');
r('Measure length, angle, area, perimeter', 'canvas (measure)', 'both', NB, 'Selection More > Measure');
r('Copy as Mermaid', 'canvas (connectors)', 'both', NB, 'Selection More > Copy as Mermaid (full flow in Whiteboard)');
r('Laser pointer on the page', 'canvas', 'both', NB, 'More tools > Laser');
r('Zoom window for writing small', 'canvas', 'both', NBP, 'More tools > Zoom window; write in the lower pane, ink lands small on the page');
r('Pen box: presets, save favourite pen', 'ink (pen presets)', 'both', NB, 'Hold a pen or More tools > Pen box');
r('Pen options: width, opacity, nib angle, wetness, paper texture', 'ink (stroke style), watercolor', 'both', NB, 'Pen box > sliders and Wetness Dry / Medium / Wet');
r('Pressure curve with custom curve', 'ink', 'both', NB, 'Pen card > Pressure Soft / Natural / Firm; inspector Pen tab shows the curve');
r('Held-finger modifier map per tool group (8 behaviours)', 'fill', 'both', NB, 'Pen box > Held finger > Fill within lines / Straight line / Other eraser / Add to / Remove from selection / Keep proportions / From center / Nothing');
r('Fill within lines and close gaps up to 0 to 5 mm', 'fill', 'both', NB, 'Pen box > Held finger Fill within lines + Close gaps up to slider');
r('Palm size Small / Medium / Large, Draw with finger', 'touch (ADR 0001)', 'both', NB, 'Pen box > All pen and handwriting settings > Pen and touch');
r('Tap actions: two-finger undo, three-finger redo, double-tap zoom', 'touch', 'both', NB, 'Settings > Pen and touch footnote; first tip');
r('Toolbar position Floating / Top / Side', 'display', 'ipad', NB, 'Settings > Toolbar segmented control');
r('Customize toolbar', 'display', 'both', NB, 'More tools > Customize toolbar…');
r('First pen seen tip "Pen draws, finger scrolls"', 'touch', 'both', NB, 'Shown on open; Draw with finger switch, Got it');
r('Phone tray with inline colours and an all-tools sheet', 'ink', 'iphone', NBP, 'Bottom tray (62 pt); More > All pens and tools sheet; second tap opens the pen card');
r('Phone fan of tools on hold ("Slide to a tool and lift")', 'ink', 'iphone', NBP, 'Hold a pen in the tray, slide along the fan of 9 tools, lift to pick; follows the dock side; also on Whiteboard, PDF and ePub');

// ---------- Notebook: objects ----------
r('Text box, sticky note, photo, table, sticker objects', 'canvas (ObjectKind)', 'both', NB, 'Insert (+) > Text box / Sticky note / Photo / Table / Sticker…; drag by the grip, x removes');
r('Table: add row, copy as Markdown or for a spreadsheet', 'canvas', 'both', NB, 'Insert > Table > bar under the table');
r('Sticky note ungroup', 'canvas', 'both', NB, 'Insert > Sticky note > Ungroup (text becomes a text box)');
r('Checkbox object, tick (read-only task source)', 'canvas, tasks', 'both', NB, 'Insert > Checkbox > tick it');
r('Link card object', 'canvas', 'both', NB, 'Insert > Link card');
r('Video object with time-linked ink; tap ink to seek', 'canvas', 'both', NB, 'Insert > Video > tap 0:42 / 1:15 under "Ink on this video"');
r('Sticker packs: search, hide a pack, export as zip, import, sticker from PNG or lasso', 'planner (stickers)', 'both', NB, 'Insert > Sticker… sheet');
r('Image: crop and alt text', 'canvas', 'both', NB, 'Insert > Photo > object shows Crop · Alt text');
r('Links from ink (Page / Note or file / Web) and Linked from', 'planner (ink links)', 'both', NB, 'Insert > Link… sheet; Linked from footnote');

// ---------- Notebook: pages, panels, sheets ----------
r('Page panel: Pages, Bookmarks, Outline, Layers tabs', 'ink, canvas', 'both', NB, 'Panel button > tabs (iPhone: sheet)');
r('Page menu: bookmark, lock, read mode, fit content, duplicate, move, delete', 'ink (page operations)', 'both', NB, 'Panel > This page');
r('Page labels', 'ink', 'both', NB, 'Panel > This page > Page label… > chips or type > Done; label shows in the title line');
r('Live math per page from the page menu', 'livemath', 'both', NB, 'Panel > This page > Live math Off / This page / Notebook (full flow in Math)');
r('Add whiteboard page', 'canvas', 'both', NB, 'Page menu > Add whiteboard page (opens Whiteboard)');
r('Bookmarks empty state', 'ink', 'both', NB, 'Panel > Bookmarks with none set');
r('Outline: add heading, sort by page', 'canvas (outline)', 'both', NB, 'Panel > Outline');
r('Layers: add, rename, hide, lock, duplicate, merge down, opacity, deleted layers (max 64)', 'canvas (layers)', 'both', NB, 'Panel > Layers');
r('Page overview: select, rotate, duplicate, paper, export, delete, move to another notebook (undo)', 'ink, lib', 'both', NB, 'More > Overview > Move to notebook…');
r('Add page / paper: template, colour, size, Endless, orientation, where, use for new pages', 'paper', 'both', NB, 'Panel > Add page, or More > Change paper…');
r('Scan paper into new pages and planner pages', 'planner, scan', 'both', NB, 'Paper sheet rows (Scan opens the Scan Area)');
r('Notebook settings: new pages get, reading direction, page flow, open in read mode, live math', 'paper, pageflow', 'both', NB, 'More > Notebook settings');
r('Deleted pages kept for 30 days, restore', 'ink', 'both', NB, 'Panel > Deleted pages');
r('Export: format, pages, template, include options', 'ink, document', 'both', NB, 'Share > Export…');
r('Notebook inspector: Pen / Page / Info tabs', 'library, ink, paper', 'both', NB, 'Toolbar inspector button or pen card > All pen settings (iPad right panel, iPhone sheet; iPhone: More > Pen, page and info)');
r('Find in notebook bar', 'search', 'both', NB, 'More > Find; type, previous / next, Done');
r('Read mode bar', 'touch', 'both', NB, 'More > Read mode; Edit to leave');
r('Locked page', 'canvas', 'both', NB, 'Page menu > Lock page');
r('Per-page version history: preview, restore page, name, copy as new notebook', 'history', 'both', NB, 'More > Version history of this page');
r('Notebook states: empty page, read only, locked notebook, cannot open', 'ink, encryption', 'both', NB, 'Tweak "screen": Empty page / Read only / Locked notebook / Cannot open');
r('Lock this notebook; locked cover opens with Face ID, Touch ID or the device passcode, no per-notebook password', 'crypto (NotebookAccess)', 'both', NB, 'More > Lock this notebook; Locked notebook cover > Unlock / Use passcode');
r('Live math on handwriting: answer after "=" in the answer colour', 'livemath', 'both', NB, 'Inspector Page tab (iPhone: More > Pen, page and info) > Live math This page; page 3 "1 − 300 / 500 =" shows 0.4');
r('Focus mode, open side by side', 'workspace', 'ipad', NB, 'More > Focus mode / Open side by side');
r('Present the notebook', 'slides', 'both', NB, 'More > Present (opens Slides)');

// ---------- Notebook: recording and replay ----------
r('Record audio with ink, capsule with level, pause, mark moment', 'audio', 'both', NB, 'Mic button > capsule');
r('Name a marked moment (mark labels)', 'audio', 'both', NB, 'Capsule flag marks the moment and shows it in the player; naming is only described in the recordings sheet footnote');
r('Ask AI during a recording', 'ai, audio', 'both', NB, 'Capsule > Ask AI');
r('Recordings list and player', 'audio', 'both', NB, 'More > Recordings and transcript; tap a recording');
r('Replay modes: Follow / Dim the future / Build up / Off', 'audio', 'both', NB, 'Player > Replay look menu; ink dims or builds with the audio');
r('Write along with import', 'audio', 'both', NB, 'Recordings sheet > Write along with import');
r('Playback options: skip silence, follow page, lead-in, keep playing', 'audio', 'both', NB, 'Recordings sheet toggles');
r('Import audio, clear audio time stamps', 'audio', 'both', NB, 'Recordings sheet rows');
r('Replay strokes', 'canvas', 'both', NB, 'More > Replay');
r('Listen (read aloud)', 'speech', 'both', NB, 'More > Listen');
r('Make cards from this note, occlusion cards from tape', 'study', 'both', NB, 'More > Make cards from this note');
r('Summarize and Ask about this notebook (AI)', 'ai', 'both', NB, 'More > Summarize / Ask about this notebook');
r('Recording clean-up and audio usage per notebook', 'audio', 'both', null, 'Storage-level maintenance; belongs in Settings (screens role), not on the editor');
r('Calendar events "Put on page"', 'planner (Q-PAG-13)', 'both', 'ipad|iphone/Today', 'Today › Agenda menu › This week in the planner › tap an event › Put on page (becomes a text box in the file)');

// ---------- Pen surfaces shared by Notebook, Whiteboard, PDF and ePub (gen/pen) ----------
const PDF = 'ipad/PDF', PDFP = 'iphone/PDF', EP = 'ipad/ePub';
r('Lower pen tray with inline colours (current ring, recents, wheel)', 'ink', 'both', NB, 'Bottom tray: 68 pt on iPad (was 100), 62 pt on iPhone (was 84)');
r('Dock the tray bottom, top, left or right', 'ink (toolbar position)', 'both', NB, 'Drag the tray by its grip (or hold anywhere on it) > drop zones > tray snaps, vertical on left and right');
r('Fold the tray to one round button and expand it at the same dock', 'ink (toolbar position)', 'both', NB, 'Tap the grip or the fold chevron; tap the round button to expand');
r('Pen card: width, opacity, pressure without the Pen box', 'ink (stroke style)', 'both', NB, 'Second tap on the active pen; also on Whiteboard, PDF and ePub');
r('Same tray on the Whiteboard (with board tools) and docking that moves the minimap and zoom aside', 'ink, canvas', 'both', WB, 'Drag the grip to the left or right; the minimap or zoom steps aside');
r('PDF annotation uses the notebook tray, pen card and inspector', 'ink, pdf', 'both', PDF, 'Annotate (iPhone: pen button) > the notebook tray; More tools adds Excerpt, Add page, Extra margin');
r('PDF Read or Write like a notebook', 'pdf, ink', 'both', PDF, 'iPad toolbar Read | Write; More > Write like a notebook / Back to reading');
r('Write mode: pages bound to PDF pages, your pages between them, page templates', 'pdf, paper', 'both', PDF, 'Write > Add page (toolbar) or inspector Page tab > Blank / Lined / Dotted / Grid > Add a page after this one');
r('Write mode keeps the PDF text selectable and searchable', 'pdf', 'both', PDF, 'Write > note "Still a PDF"; inspector Page tab > It stays a PDF');
r('PDF inspector Pen / Page / Info', 'pdf, ink', 'both', PDFP, 'More > Pen, page and info (iPad: toolbar button)');
r('PDF your outline: add a heading on this page, edit title and level, remove', 'pdf (own_outline)', 'both', PDF, 'Contents > Add a heading on this page; Edit next to a heading of yours');
r('PDF page labels from the file', 'pdf (page_label)', 'both', PDF, 'More > Page labels…');
r('PDF form fill: text fields and checkboxes, filled count', 'pdf (form_fields, set_form_value)', 'both', PDF, 'Problem set 6 pages: type into fields, tick boxes; header shows n of 6 filled');
r('ePub ink notes with the same tray (fountain, highlighter, eraser, lasso; ePub colours)', 'ink, epub', 'ipad', EP, 'Ink notes beside the text > tray at the bottom right; second tap opens the pen card');

// ---------- Whiteboard ----------
r('Endless board with pan and zoom (pinch, ctrl-wheel, zoom menu)', 'canvas, touch', 'both', WB, 'Hand tool or drag the background; zoom control and menu');
r('Fit content and minimap', 'canvas', 'both', WB, 'Zoom menu > Fit; minimap button (iPhone: More > Minimap)');
r('Pens draw on the board', 'ink, canvas', 'both', WB, 'Shared pen tray: Select, pens, sticky, shape, connector, Add; second tap opens the pen card');
r('Sticky notes with colours, edit in place', 'canvas', 'both', WB, 'Dock sticky > tap the board; selection bar colours (iPhone: More for this note)');
r('Shapes: rectangle, ellipse, diamond', 'shapes', 'both', WB, 'Dock shape popover');
r('Frames carry objects; present frames', 'canvas (Frame)', 'both', WB, 'Move the frame and its stickies move; More > Present frames');
r('Connectors Straight / Elbow / Curved with labels and anchors', 'canvas (connectors)', 'both', WB, 'Dock connector > drag from one object to another; connector bar');
r('Copy as Mermaid and Mermaid sheet', 'canvas', 'both', WB, 'More > Mermaid');
r('Move objects with snap, tap again to edit', 'canvas', 'both', WB, 'Drag any object; More > Snap');
r('Image object, text object', 'canvas', 'both', WB, 'Seeded board');
r('Undo and redo across ink and objects', 'canvas', 'both', WB, 'Title undo / redo');
r('Export area and formats', 'canvas, document', 'both', WB, 'More > Export');
r('Add the board to a notebook, background, lock, version history, share, clear board', 'canvas, history', 'both', WB, 'More menu; Clear board asks first');
r('Empty board state', 'canvas', 'both', WB, 'Tweak "screen": Empty board');

// ---------- Scan ----------
r('Camera permission pre-prompt and system alert', 'scan', 'both', SC, 'Start > "Scan pages with the camera" > Continue > alert');
r('Camera off state', 'scan', 'both', SC, 'Deny in the alert, or tweak "screen": Camera off');
r('Capture with edge detection, Auto / Manual, flash', 'scan', 'both', SC, 'Camera > shutter; Auto ring');
r('Review: crop corners, rotate, filter Original / Greyscale / B&W, use for all', 'scan', 'both', SC, 'Review > page tools');
r('Retake, delete, reorder pages by drag', 'scan', 'both', SC, 'Review > page strip');
r('Save as PDF, Note or Notebook pages; name, folder', 'scan, library', 'both', SC, 'Save sheet');
r('Recognize text with recognition languages', 'recognize', 'both', SC, 'Save sheet > Recognize text > Languages');
r('OCR progress per page and recognized text, copy text', 'recognize', 'both', SC, 'Done screen');
r('Discard alert "They are not saved anywhere yet."', 'scan', 'both', SC, 'Cancel with pages > Keep scanning / Discard');

// ---------- Math ----------
r('Live math: answers after "=" on the page', 'livemath', 'both', MA, 'Open; answers appear in the answer pen colour');
r('Live math switch Off / This page / Notebook', 'livemath', 'both', MA, 'Top segmented control (iPhone: More menu)');
r('Read as correction recomputes answers', 'livemath, recognize', 'both', MA, 'Tap line 1 > Read as > v = 8 m/s; s becomes 20 m');
r('Formula sheet: handwriting read as LaTeX, other readings', 'math', 'both', MA, 'Tap a line > Math');
r('Edit LaTeX and Symbols palette', 'math', 'both', MA, 'Math sheet > LaTeX field, Symbols');
r('Evaluate and Solve for x', 'math', 'both', MA, 'Tap line 4 > Math > Solve for x > "x = 2 or x = 3"');
r('Insert result or insert as formula', 'math', 'both', MA, 'Math sheet > Insert result / Insert as formula');
r('Copy LaTeX and copy as plain text', 'math', 'both', MA, 'Selection bar Copy LaTeX; sheet Copy as text');
r('Angles Radians / Degrees', 'math', 'both', MA, 'Math sheet > Angles; sin 30° answer changes');
r('Number format Auto / 2 decimals / Fraction', 'math', 'both', MA, 'Math sheet > Numbers');
r('Answer pen colour', 'livemath', 'both', MA, 'Math sheet > Answer pen colour');
r('Math model download, progress, delete', 'math', 'both', MA, 'Math sheet > Better math reading > Get, then Delete');
r('Graph: several series, slider for a parameter', 'math (graphs)', 'both', MA, 'Graph button > Functions, slider a');
r('Graph marks: Zero, Minimum, Maximum, Intersection', 'math (graphs)', 'both', MA, 'Graph sheet chips');
r('Trace nearest point on tap, zoom, reset view', 'math (graphs)', 'both', MA, 'Tap the graph; zoom buttons; Reset view');
r('Insert graph on the page', 'math (graphs)', 'both', MA, 'Graph sheet > Insert graph');
r('Write on the problem page', 'ink', 'both', MA, 'Tray pens');

// ---------- Slides ----------
r('Slides from a note: split on ---', 'slides', 'both', SL, 'Deck overview (14 slides)');
r('Split by level 1 or level 2 headings, or one scrolling slide', 'slides', 'both', SL, 'Split: … > sheet; counts 14 / 4 / 11 / 1; merged slides marked "Shrunk to fit"');
r('Speaker notes pulled into notes', 'slides', 'both', SL, 'Present > Speaker notes card, A− / A+');
r('Presenter view: slide n of N, previous / next, next slide, timer with pause and reset', 'slides', 'both', SL, 'Present (iPhone: adapted portrait presenter)');
r('Slide only (audience) mode', 'slides', 'ipad', SL, 'Presenter top bar > Slide only');
r('Laser pointer', 'slides, canvas', 'both', SL, 'Laser > move over the slide');
r('Pen on slides with colours, undo, clear', 'slides, ink', 'both', SL, 'Pen > draw; Red / Blue / Highlighter; Clear');
r('End presentation; keep or discard pen marks', 'slides', 'both', SL, 'End > alert: Export PDF with marks / Discard marks');
r('Export slides as PDF: slides, with notes, handout; pen marks; slide numbers', 'slides, document', 'both', SL, 'Export button > sheet > Export PDF > progress > Share / Save to Files');
r('Empty state "No slides yet / Separate slides with a line of three dashes (---)"', 'slides', 'both', SL, 'Note title > Reading notes · week 6, or tweak "screen": No slides');

fs.writeFileSync(path.join(__dirname, '../../coverage/ink.json'), '[\n' + rows.map((x) => ' ' + JSON.stringify(x)).join(',\n') + '\n]\n');
console.log(rows.length + ' rows, ' + rows.filter((x) => !x.artboard).length + ' unplaced');
