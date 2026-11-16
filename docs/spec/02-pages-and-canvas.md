# 02 Pages and canvas

What you write on: notebooks and pages, paper sizes and templates, the infinite whiteboard, and everything besides ink that can go on a page (text boxes, tables, images, stickers, diagrams). Also navigation, bookmarks, links, planners, and how a notebook's structure is stored and synced.

## Conventions

- A **notebook** is a folder with the `.ink` extension in the library, such as `Subjects/Biology.ink/`. It holds `book.json` (structure), an `.inkj` and an `.svg` per page, and the folders `assets/` (images, stickers), `templates/` (custom templates this book uses) and `audio/` (AUD).
- A **page** has a fixed random ID (`p-7f3k9q2m`). The file name follows the ID, not the position (see Q-PAG-1). Order lives in `book.json`.
- An **object** is anything on a page that isn't a stroke: text box, table, image, sticker, connector, link. Objects live in the `objects` field of the `.inkj` file (PEN-16) and share the same base fields (PAG-19).
- Units: millimeters in the UI (inches for en-US), points (pt) in files. Paper sizes are stored in pt.
- Synced settings live in the synced `settings` document (SYN-10) (via CRDT), device settings in app storage. See the conventions in [01-pen-and-ink.md](01-pen-and-ink.md).
- Cross-references: `PEN-xx` (pen), `MD-xx` (markdown), `DOC-xx` (PDF and ePub), `AUD-xx` (audio and recognition), `LRN-xx` (study and tasks), `ORG-xx` (library), `SYN-xx` (sync), `UI-xx` (interface).

## Contents

| ID | Feature | Milestone |
|---|---|---|
| [PAG-01](#pag-01-create-a-notebook) | Create a notebook | M1 |
| [PAG-02](#pag-02-paper-sizes-and-orientation) | Paper sizes and orientation | M1 |
| [PAG-03](#pag-03-built-in-paper-templates) | Built-in paper templates | M1 |
| [PAG-04](#pag-04-multiple-templates-per-notebook) | Multiple templates per notebook | M1 |
| [PAG-05](#pag-05-import-custom-templates) | Import custom templates | M3 |
| [PAG-06](#pag-06-covers) | Covers | M9 |
| [PAG-07](#pag-07-add-and-insert-pages) | Add and insert pages | M1 |
| [PAG-08](#pag-08-page-overview-with-thumbnails) | Page overview with thumbnails | M1 |
| [PAG-09](#pag-09-page-navigation-and-view-modes) | Page navigation and view modes | M1 |
| [PAG-10](#pag-10-bookmarks) | Bookmarks | M1 |
| [PAG-11](#pag-11-multi-level-outline) | Multi-level outline | M4 |
| [PAG-12](#pag-12-links-between-pages-and-notes) | Links between pages and notes | M4 |
| [PAG-13](#pag-13-infinite-whiteboard) | Infinite whiteboard | M4 |
| [PAG-14](#pag-14-free-canvas-write-and-type-anywhere) | Free canvas: write and type anywhere | M4 |
| [PAG-15](#pag-15-text-boxes) | Text boxes | M4 |
| [PAG-16](#pag-16-tables) | Tables | M4 |
| [PAG-17](#pag-17-images) | Images | M4 |
| [PAG-18](#pag-18-stickers) | Stickers | M4 |
| [PAG-19](#pag-19-objects-select-arrange-group-and-rotate) | Objects: select, arrange, group and rotate | M4 |
| [PAG-20](#pag-20-locking-objects-pages-and-read-mode) | Locking: objects, pages and read mode | M4 |
| [PAG-21](#pag-21-diagrams-with-connectors) | Diagrams with connectors | M4 |
| [PAG-22](#pag-22-planners-with-calendar-integration) | Planners with calendar integration | M6 |
| [PAG-23](#pag-23-dark-paper-and-smart-color-inversion) | Dark paper and smart color inversion | M2 |
| [PAG-24](#pag-24-notebook-format-bookjson-and-structure-sync) | Notebook format `book.json` and structure sync | M0 / M1 / M2b |
| [PAG-25](#pag-25-locked-notebooks) | Locked notebooks | M9 |
| [PAG-26](#pag-26-sticky-notes) | Sticky notes | M12 |
| [PAG-27](#pag-27-videos-on-the-page) | Videos on the page | M12 |
| [PAG-28](#pag-28-rotate-pages) | Rotate pages | M12 |

---

### PAG-01 Create a notebook

**Goal:** a new notebook with the right paper in a few taps.
**Milestone:** M1 (cover choice arrives in M9)

**Behavior**
1. In the library the user taps "New" and picks "Notebook" (other options: markdown note, whiteboard, planner; see MD, PAG-13, PAG-22).
2. A sheet opens with:
   - name (default "Untitled notebook" plus date, e.g. "Notebook Oct 25, 2026"),
   - paper size and orientation (PAG-02),
   - template (PAG-03), with large previews,
   - cover (PAG-06, from M9),
   - folder (defaults to the open folder).
3. "Create" makes the folder `Name.ink/` with `book.json` and one empty page, and opens it on page 1 with the pen ready.
4. Long press on "New" creates a notebook immediately with the last used settings, no sheet.

**Settings:**
- "Defaults for new notebooks": paper size, orientation, template, cover. Default: A4 portrait (Letter for en-US), lined normal. Synced.
- "Quick create on long press": on (default).

**Edge cases:**
- Name already exists in the folder: the app appends " 2" without a separate message.
- Characters not allowed in file names (`/ \ : * ? " < > |`) become a hyphen in the folder name; the title in `book.json` keeps the original characters.
- Arabic names are allowed. The folder name is stored in Unicode NFC so it's identical on every system.
- Read-only folder (a cloud folder without write access): "Can't create a notebook here", with the option to pick another folder.

**Data:** new folder `Name.ink/` with `book.json` (PAG-24) and `p-xxxxxxxx.inkj`. The notebook is a CRDT document from the start and syncs as a whole.

**Platform notes**
- iPad: SwiftUI `.sheet` with `.large` detent; template previews rendered by the core.
- Android: Compose `ModalBottomSheet` or full-screen dialog (a centered dialog on tablets).
- HarmonyOS: ArkUI `bindSheet`.

**Done when:**
- From tapping "New" to writing on page 1 takes at most three taps, or one long press.
- A notebook created on Android appears in the iPad library within 2 s with the same name, cover and template.

---

### PAG-02 Paper sizes and orientation

**Goal:** write on paper you know (A4, Letter) or paper that never ends. A page has a fixed size, so it looks the same on every device and in a PDF export.
**Milestone:** M1 (fixed sizes and endless vertical), M4 (whiteboard, see PAG-13)

**Behavior**
1. The user picks a size when creating a notebook or per page.
2. Available sizes:

| Size | Dimensions | In pt (portrait) |
|---|---|---|
| A4 | 210 × 297 mm | 595.28 × 841.89 |
| A5 | 148 × 210 mm | 419.53 × 595.28 |
| A3 | 297 × 420 mm | 841.89 × 1190.55 |
| B5 (ISO) | 176 × 250 mm | 498.90 × 708.66 |
| Letter | 8.5 × 11 in | 612 × 792 |
| Legal | 8.5 × 14 in | 612 × 1008 |
| Tablet 3:4 | fixed ratio, fits an iPad screen exactly | 768 × 1024 |
| Wide 10:16 | fixed ratio, fits most Android tablets | 800 × 1280 |
| Endless vertical | A4 width, height grows | 595.28 × ∞ |
| Whiteboard | unbounded in every direction (PAG-13) | ∞ × ∞ |
| Custom | 50 to 2000 mm per side | free |

3. Orientation: portrait or landscape. Landscape swaps width and height.
4. Endless vertical: writing in the bottom 20 % adds one screen height. On close, empty space at the bottom is trimmed to 10 cm below the last content.
5. Size belongs to the page, not the screen. A Tablet page on an Android tablet with a different screen gets margins (like a PDF) but doesn't change.

**Settings:** default size and orientation for new notebooks (PAG-01). A4 portrait; Letter for en-US and Canada. Synced.

**Edge cases:**
- Resizing a page with content: content stays put, measured from the top left. If something falls outside, the app warns ("3 strokes fall outside the page") and offers "scale content to fit".
- Exporting endless vertical to PDF: one long page or split into A4 pages (default split, with soft breaks between lines where possible).
- Custom sizes under 50 mm or over 2000 mm aren't allowed; the field shows the limit.
- RTL: the coordinate origin stays top left; only the UI mirrors.

**Data:** per page in `book.json` → `pages[].size` (`"A4"`, `"Letter"`, ..., `"custom"`, `"endless-v"`, `"whiteboard"`), `orientation` (`"portrait"`, `"landscape"`), plus `width` and `height` in pt for custom sizes. The `.inkj` repeats the dimensions in `page.width` and `page.height` (`null` for an infinite direction) so the file stands on its own.

**Platform notes:** the size list and conversions live in the core. Native pickers with small thumbnail previews.

**Done when:**
- An A4 page exported to PDF is exactly 210 × 297 mm (checked in a PDF reader).
- A "Tablet 3:4" page looks the same on iPad, Android and HarmonyOS (same content in the same place, margins where the screen differs).
- Endless vertical grows without hitches while writing and trims empty space on close.

---

### PAG-03 Built-in paper templates

**Goal:** the paper you're used to (blank, lined, grid, dots, Cornell and more) in the colors you want.
**Milestone:** M1

**Behavior**
1. Templates are picked from a grid of previews, grouped as Basic, Study, Writing, Music and math, Planning.
2. Built-in templates:

| Group | Template | Defaults |
|---|---|---|
| Basic | Blank | (none) |
| Basic | Lined narrow / normal / wide | line spacing 6 / 7.1 / 8.7 mm, 25 mm margin on the left (right for Arabic) |
| Basic | Grid | 5 mm |
| Basic | Dots | 5 mm |
| Study | Cornell | 64 mm cue column, 50 mm summary box at the bottom |
| Study | Graph paper | 1 mm fine, 5 and 10 mm heavier |
| Study | Isometric | 5 mm triangle grid |
| Study | Hexagons (chemistry) | 8 mm |
| Writing | Penmanship (four lines) | for handwriting practice |
| Writing | Arabic script | baseline with guides for ascenders and descenders |
| Writing | Tasks | lines with a checkbox in front |
| Music and math | Staves | 10 staves per A4 |
| Music and math | Coordinate grid | grid with axes in the middle |
| Planning | Storyboard | 6 panels with lines |

3. Each template has adjustable values: spacing or grid size, line color, line width, paper color, margin on or off.
4. Paper colors: white (default), cream, light gray, light yellow, light blue, dark (graphite), custom.
5. The core generates templates as vectors (not images), so they're sharp and identical everywhere.
6. The template always sits below all layers and can't be erased or selected.

**Settings:** template values are stored per notebook. "My default template" for new notebooks (PAG-01). Synced.

**Edge cases:**
- Line spacing is limited to 3 to 20 mm.
- Margin side follows the notebook's reading direction (PAG-24 `direction`), not the viewing device's language. Right for Arabic.
- Choosing a dark paper color sets the line color to a light tint and suggests smart ink inversion (PAG-23).
- Endless vertical and whiteboard: the pattern continues. Cornell and Storyboard aren't available there (grayed out with an explanation).
- Export includes the template in PDF and PNG by default, with a "without template" option.

**Data:** `book.json` → `templates`: a map from template ID to `{ kind, spacing, lineColor, lineWidth, paperColor, margin, ... }`, e.g. `"t-lined-n": { "kind": "lined", "spacing": 20.13, "margin": 70.87, "lineColor": "#B8C7DBFF", "paperColor": "#FFFFFFFF" }` (sizes in pt). Each page points to an ID with `template`.

**Platform notes:** the core supplies patterns as vector lines and the renderer draws them as the bottom layer (PEN-15). The picker is native.

**Done when:**
- All templates look the same on the three platforms and in PDF export (image diff).
- 7.1 mm line spacing measures 7.1 mm in the PDF export (± 0.1 mm).
- Changing line or paper color applies immediately to every page using that template.

---

### PAG-04 Multiple templates per notebook

**Goal:** mix paper types in one notebook, such as lined for text and grid for math.
**Milestone:** M1

**Behavior**
1. When adding a page (PAG-07) the user picks a template. Default: same as the current page.
2. To change existing pages, use "Change paper" in the page menu, or select several pages in the overview (PAG-08).
3. Scope: "this page only", "selected pages" or "all pages in this notebook".
4. Ink and objects stay where they are; only the background changes.
5. The notebook's default template (for new pages) is set separately.

**Settings:** "New page gets": current page's template (default) or the notebook's default template. In the apps this is Notebook settings → "New pages get": the paper of the page before, or this notebook's paper (`defaults`, also set by "Use for new pages" in Add page).

**Edge cases:**
- Template with a different size (a Letter PDF template in an A4 book): the page takes the template's size, after a notice.
- Two devices change the same page's template at once: last write wins (CRDT field).
- Template no longer exists (a deleted custom template): the page shows blank with a small "Template missing" label; content stays.

**Data:** `book.json` → `pages[].template` (reference) and `defaults.template`. Only templates in use are kept in `templates`; unused ones are pruned on save.

**Platform notes:** same everywhere; native picker.

**Done when:**
- Switching the template on all pages of a 200-page notebook takes under 1 s and one undo reverts it.
- Each page shows its own template in the overview (PAG-08).

---

### PAG-05 Import custom templates

**Goal:** use your own paper: a school timetable, a purchased planner, or a page you designed. Goodnotes has a template marketplace; StarNote added custom page templates in December 2025.
**Milestone:** M3 (PDF rendering is available by then)

**Behavior**
1. "Import template" in the template picker. Sources: Files (PDF, PNG, JPEG, SVG), Photos, or "save current page as template".
2. A single-page PDF becomes one template. A multi-page PDF becomes either "one template per page" or a "template set" (left and right pages that alternate, for example).
3. An image covers the whole page (fill, fit or center). The app warns below 150 dpi at the chosen size.
4. Current page as template: template, ink and objects are merged into one vector template. That content isn't editable on pages that use it.
5. The user names the template and picks a group. It shows up under "My templates" in every notebook.
6. Long press a custom template → "Share" exports the original file.

**Settings:** none.

**Edge cases:**
- Password-protected PDF: the app asks for the password; no password, no import.
- Very large PDF (over 50 MB or 500 pages): imported in the background with progress; at most 1,000 template pages per import.
- PDF with hyperlinks (planners): links pointing to a page in the same PDF keep working as internal links (PAG-12). This is what makes purchased planners usable.
- Different size: the page takes the template's size.
- SVG with external references or scripts: scripts are stripped and external resources aren't loaded.
- Template deleted on another device while in use: pages already using it keep their copy in the notebook (see Data).

**Data:**
- Library catalog: `.inkstead/templates/<id>/` with the original file and `template.json` (`{ id, name, group, kind: "file", src, pages, size }`). Syncs as library data.
- In a notebook that uses the template: a copy in `Name.ink/templates/` and a reference in `book.json` → `templates` (`{ "kind": "file", "src": "templates/timetable.pdf", "page": 1 }`). A shared notebook is then self-contained (Q-PAG-3).

**Platform notes**
- iPad: `UIDocumentPickerViewController` (PDF, images, SVG) and `PHPickerViewController`; PDF rendering via PDFKit, SVG via the core (resvg).
- Android: Storage Access Framework (`ACTION_OPEN_DOCUMENT`) and Photo Picker; PDF via pdfium in the core or `PdfRenderer`.
- HarmonyOS: `DocumentViewPicker` and `PhotoViewPicker`; PDF via PDF Kit.

**Done when:**
- A 400-page Goodnotes planner PDF with internal links imports as a template set and the links work.
- A custom template made on iPad is available on Android within 5 s.
- A shared notebook (as `.zip`) opens on another device with all its custom templates.

---

### PAG-06 Covers

**Goal:** recognize notebooks at a glance by their cover.
**Milestone:** M9

**Behavior**
1. When creating a notebook (PAG-01), or later via "Change cover", the user picks one of:
   - a color: 16 presets or custom, optionally with a pattern (linen, dots, stripes),
   - an image from Photos or Files, cropped to the cover ratio,
   - first page: the cover is a thumbnail of page 1.
2. The cover shows the title (automatically in a readable color) and optionally a short label.
3. The library shows covers as tiles, and as small squares in list view.
4. The cover is not a page. PDF export can include it as the first page (off by default).

**Settings:** "Default cover": color derived from the name (default; each name maps to a fixed palette color) or always the first page. Synced.

**Edge cases:**
- Image missing (partly synced): the cover shows the color until the image arrives.
- Long titles are cut after two lines with "...".
- Arabic titles are right-aligned with correct letter joining.
- Whiteboards and planners have their own default cover (an icon) with the same options.

**Data:** image as `Name.ink/cover.webp` (same convention as ORG). `book.json` → `cover`: `{ "kind": "color" | "image" | "firstPage", "color": "#2A6F4EFF", "pattern": "linen", "image": "cover.webp", "label": "BIO" }`.

**Platform notes:** the core renders covers (title in the platform's system font, fixed layout) so they look the same everywhere.

**Done when:**
- A cover picked on Android shows up on iPad and HarmonyOS within 2 s.
- A library with 500 notebooks scrolls all covers smoothly (60 fps).

---

### PAG-07 Add and insert pages

**Goal:** a new page, exactly where you want it, with the right paper.
**Milestone:** M1

**Behavior**
1. Below the last page is a large "+ Page" button. One tap adds a page with the previous page's template.
2. Scrolling past the last page and pulling shows "Release for new page". Optionally, a new page is added as soon as you write in the bottom 10 % of the last page.
3. "Insert page" in the toolbar offers: before this page, after this page (default), at the end.
4. The new page can be:
   - a template (PAG-03, PAG-05),
   - an image (becomes the page background, page-sized),
   - pages from a PDF (the PDF page becomes the background; annotation is covered in DOC),
   - a camera scan (document scanner; result as image or PDF page, see DOC),
   - a copy of the current page (PAG-08 "duplicate").
5. The app scrolls to the new page.

**Settings** (synced):
- "Pull to add page": on (default).
- "Add page automatically when writing at the bottom of the last page": off (default).
- Default insert position: after this page (default).

**Edge cases:**
- At most 10,000 pages per notebook. Beyond that the app suggests starting a new notebook.
- Two devices insert a page at the same spot: both pages are kept in a fixed order (fractional index, PAG-24).
- Camera permission denied: the scan option explains why and links to system settings.
- RTL notebook with horizontal paging: "after this page" is on the left.

**Data:** a new entry in `book.json` → `pages` with its own ID and an `order` between its neighbors, plus a new empty `.inkj`. For an image or PDF page background: the file in `assets/` and `pages[].background = { "kind": "image" | "pdf", "src": "...", "page": 3 }`.

**Platform notes**
- iPad: document scanner via `VNDocumentCameraViewController` (VisionKit).
- Android: ML Kit Document Scanner when Google Play services are present; otherwise a plain CameraX capture with manual cropping (also for F-Droid and older Huawei tablets).
- HarmonyOS: Vision Kit `DocumentScanner`, or a Camera Kit capture.

**Done when:**
- Adding a page at the end takes one tap and the page is ready to write on within 100 ms.
- Two devices inserting a page at the same time end up with the same order on both.

---

### PAG-08 Page overview with thumbnails

**Goal:** see all pages on one screen and reorder, duplicate, delete or move them.
**Milestone:** M1

**Behavior**
1. The overview comes in two forms:
   - Sidebar: a narrow column of thumbnails next to the page, with tabs for Pages, Bookmarks (PAG-10), Outline (PAG-11) and Layers (PEN-20). Its width is draggable.
   - Full screen: a grid of large thumbnails (pinch to resize them).
2. Each thumbnail shows the page number, a bookmark marker if set, and a lock on locked pages.
3. Tap a thumbnail to go to that page. Select via the "Select" button or a long press, then tap more pages or "Select all".
4. Actions on a selection: move (drag), duplicate, delete, copy or move to another notebook, rotate (portrait/landscape), change paper (PAG-04), toggle bookmark, export (PDF, PNG), share.
5. Drag pages to a new position; dragging to the edge scrolls the grid. In Split View, pages can be dragged into a notebook in the other window.
6. Deleted pages go to "Deleted pages" at the bottom of the overview and can be restored to their old position for 30 days.
7. The "Bookmarks only" filter shows only bookmarked pages.

**Settings:**
- Thumbnail size: small, medium (default), large. Device setting.
- "Sidebar open by default": off (default). Device setting.

**Edge cases:**
- Notebook with 2,000 pages: the grid only loads visible thumbnails (virtualized). Thumbnails are rendered and cached in the background, with a gray tile and page number until ready.
- Deleting a page someone is writing on from another device: the page goes to the trash with the new strokes in it (PEN-17). The other device shows "This page was deleted on iPad" with "Restore".
- Deleting the last page: a notebook always has at least one page, so an empty one comes back automatically.
- RTL: the grid runs right to left.

**Data:**
- Order: `book.json` → `pages[].order` (fractional index). Moving only changes that field.
- Duplicate: new page ID, copy of the `.inkj` with new stroke IDs.
- Trash: `pages[].deletedAt` (Unix ms). The `.inkj` stays for 30 days, then the core deletes the file and the entry.
- Thumbnails live in the app cache (not in the library) and can be regenerated from the `.inkj`.

**Platform notes**
- iPad: `UICollectionView` with compositional layout and drag and drop (or SwiftUI `LazyVGrid` if it stays smooth at 2,000 items).
- Android: Compose `LazyVerticalGrid` with drag to reorder.
- HarmonyOS: ArkUI `Grid` with `editMode` and `onItemDragStart`/`onItemDrop`.

**Done when:**
- The overview of a 1,000-page notebook opens within 300 ms and scrolls at 60 fps.
- Moving ten pages at once works, and one undo puts them back.
- A deleted page can be restored to its old position after 29 days.

---

### PAG-09 Page navigation and view modes

**Goal:** move through a notebook quickly and read it your way: continuous scrolling or paging like a book.
**Milestone:** M1

**Behavior**
1. Page flow (words as in `GLOSSARY.md`):
   - *Vertical* (default): the pages below each other, scrolling continuously, each centred on the widest page.
   - *Horizontal*: one page at a time, like a book; swipe to the next.
   - *Two-page spread*: in landscape, like an open book. Later; not part of the touch input decisions (#179).
2. In the vertical flow the editor shows several pages and draws only those near the view. The page the view comes to rest on becomes the live page; a drawing touch on a page near it makes that page live and writes on it. A whiteboard (PAG-13) is not in the flow and shows alone.
3. The page number ("12 / 48") sits bottom right (bottom left in RTL) and hides after 2 s without scrolling.
4. Drag the page indicator to scrub through the book; a thumbnail of the target page appears while dragging.
5. Tap the page number to jump to a number.
6. Keyboard and pedals: arrows, Page Up/Down, space. Bluetooth page-turn pedals send these keys too.
7. After following a link (PAG-12) or an outline item, a "← Back to page 12" button appears.
8. The pen can scroll and turn pages in read mode (PAG-20), never in write mode. One finger scrolls unless finger drawing is on; two fingers always scroll (PEN-05).
9. A notebook opens at the last page and position, even if that was on another device (SYN).
10. Screen readers hear the page's label ("Page 3 of 12") when the page changes, not after every stroke (UI-20).

**Settings:**
- Page flow: vertical (default), horizontal, two-page spread (later). Per notebook, synced.
- Paging direction: follows the notebook's reading direction (default).
- "Gap between pages": 8 pt (default) or 0 pt (joined).

**Edge cases:**
- Pages of different sizes in one book: in the vertical flow each page is centred on the widest; with horizontal paging each page fits the screen. iPad fits the largest page, so the zoom does not jump when the page turns; in the horizontal flow the zoom can go below 50 % of page width so the whole page always fits.
- RTL notebook (`direction: "rtl"` in `book.json`): with horizontal paging the next page is on the left, and spreads start on the right. This follows the notebook, not the device language.
- Whiteboard (PAG-13) has no pages, so the page number and paging are off.
- Last position points to a deleted page: go to the nearest existing page.

**Data:** `book.json` → `view: { "layout": "continuous" | "paged" | "spread", "gap": 8 }`. Last position per notebook syncs as "continue where you left off" (SYN) and is cached in app storage.

**Platform notes**
- iPad: custom scroll layer driving the Metal renderer (PEN-15); keyboard via `UIKeyCommand`.
- Android: custom Compose scroll and zoom layer; keys via `Modifier.onKeyEvent`.
- HarmonyOS: ArkUI `Scroll`/`Swiper` for the outer layer, camera in the native layer; keys via `onKeyEvent`.

**Done when:**
- Scrubbing from page 1 to page 900 takes under 1 s and the target page is sharp within 200 ms.
- Horizontal paging in an RTL notebook goes the right way (tested with an Arabic notebook).
- A Bluetooth pedal turns pages on all three platforms.

---

### PAG-10 Bookmarks

**Goal:** mark important pages and find them again fast.
**Milestone:** M1 (with the page overview, Q-PAG-15)

**Behavior**
1. Tap the bookmark icon at the top right of the page (or in the page menu) to toggle a bookmark.
2. Long press the icon to set a name and color (six colors).
3. The Bookmarks tab in the sidebar (PAG-08) lists all bookmarks with thumbnail, name and page number. Tap to go there.
4. Bookmarks always follow page order; dragging in the list doesn't reorder them.
5. Library search (ORG) finds bookmarks by name.

**Settings:** none.

**Edge cases:**
- Deleting a bookmarked page sends the bookmark to the trash with it; restoring brings it back.
- No bookmarks: the tab shows "No bookmarks yet. Tap the ribbon at the top right of a page."
- PDF export: bookmarks become PDF outline items if the outline is empty.

**Data:** `book.json` → `pages[].bookmark: { "name": "Cell division", "color": "#D62828FF" }` (absent means no bookmark).

**Platform notes:** same everywhere; native list.

**Done when:**
- A bookmark set on HarmonyOS appears on iPad within 2 s.
- A PDF export contains the bookmarks as navigable items.

---

### PAG-11 Multi-level outline

**Goal:** a table of contents with chapters and subchapters that jumps straight to the right spot.
**Milestone:** M4

**Behavior**
1. Page menu → "Add to outline". The user types a title. The item points to the page and the current scroll position.
2. From a lasso selection, "Add to outline" uses the selection's position. From M5 the app suggests a title from handwriting recognition of the selection.
3. The Outline tab in the sidebar shows a tree with collapsible levels.
4. Drag left or right (or use indent/outdent) to change the level. Up to six levels; three visible by default.
5. Sort manually (drag) or "by page order" (button).
6. Tap an item to go to its page and position, briefly highlighting the spot.
7. Headings found in the handwriting (flow 2, Pages A4): under the user's own items the Outline tab lists the recognized lines that look like headings, "Headings found in your handwriting. Tap one to jump there." A short line (at most eight words, no `=`) is a heading when it is written at least 1.4 times as tall as the notebook's usual line, or when a straight stroke underlines it; the tallest ones are level 0, the others level 1. Nothing is stored: the list follows the ink and its recognition. Without items of its own the pages panel groups the pages under the level 0 headings.

**Settings:** "Outline levels expanded by default": 1, 2 (default), all.

**Edge cases:**
- An item's page is deleted: the item grays out with "Page deleted" and works again after restore.
- Two devices move the same item: last write wins per field (`parent`, `order`).
- Arabic titles are right-aligned and indent from the right.
- PDF export: the outline becomes the PDF table of contents with the same levels.

**Data:** `book.json` → `outline`: a list of `{ id, title, page, y, parent, order }` (`parent` empty at the top level). In the CRDT each item is a map, so concurrent nesting and renaming merge.

**Platform notes:** native tree views (SwiftUI `OutlineGroup`/`List`, Compose `LazyColumn` with indentation, ArkUI `List` with `ListItemGroup`).

**Done when:**
- A three-level outline with 50 items works on all platforms and exports correctly as a PDF table of contents.
- Tapping an item lands on the right position within 300 ms.

---

### PAG-12 Links between pages and notes

**Goal:** jump from a spot in your handwriting to another page, another notebook, a markdown note, a PDF or a website, so handwriting connects to the rest of your notes.
**Milestone:** M4

**Behavior**
1. To create a link, lasso handwriting or an object → "Add link", or select text in a text box → "Link".
2. Targets:
   - a page in this notebook (page picker with thumbnails),
   - a page in another notebook,
   - a markdown note (optionally a heading),
   - a PDF or ePub (with page number),
   - a web address.
3. Linked content gets a light blue background and a small link icon in the corner.
4. Follow a link with a finger tap. The pen only follows links in read mode (PAG-20), so you don't trigger one while writing.
5. Web addresses in text boxes become clickable automatically.
6. Backlinks: "Linked from" in the page menu lists everything pointing to this page, including markdown notes.
7. Markdown notes link to a handwritten page with the same wikilink form (see Data and MD).

**Settings:** "Follow links with the pen": read mode only (default), always.

**Edge cases:**
- Target moved or renamed inside Inkstead: the core updates all links (as Obsidian does). Links also carry the fixed notebook and page IDs, so they survive renames made outside Inkstead.
- Target gone: the link grays out; tapping shows "Target not found" with options to change or remove it.
- Web addresses open in the system browser (or a side window in Split View). No built-in browser.
- A link on a page being deleted on another device goes to the trash with it.

**Data:** a link is an object (PAG-19) of type `link` covering an area, or a `link` property on a text fragment or object:
`{ "type": "link", "rect": [x, y, w, h], "target": "[[Subjects/Biology.ink#p-7f3k9q2m]]", "targetId": { "book": "b-2k9d7x1q", "page": "p-7f3k9q2m" } }`.
Web addresses are plain URLs. The core's search index keeps a table of all links for backlinks.

**Platform notes:** same everywhere; native page picker. Web addresses via `UIApplication.open` (iPad), `Intent.ACTION_VIEW` (Android), `startAbility` with a browser `want` (HarmonyOS).

**Done when:**
- A link to a page in another notebook keeps working after that notebook is renamed and moved (inside and outside Inkstead).
- A markdown note containing `[[Biology.ink#p-7f3k9q2m]]` opens the right page.
- "Linked from" shows all backlinks within 1 s in a library of 10,000 notes.

---

### PAG-13 Infinite whiteboard

**Goal:** a borderless canvas for mind maps, brainstorms, diagrams and large drawings.
**Milestone:** M4

**Behavior**
1. "New" → "Whiteboard" creates a notebook with a single whiteboard page (Q-PAG-10). A whiteboard can also be inserted as a page in a normal notebook.
2. The canvas is unbounded. Pan with two fingers (or one, if finger drawing is off), zoom from 10 % to 800 % (#179).
3. Background: blank, dots (default) or grid. The pattern adapts to zoom (finer when zoomed in, coarser when zoomed out).
4. A minimap at the bottom right (bottom left in RTL) shows where you are; tap or drag in it to move. It can be hidden.
5. A "fit content" button zooms to show everything. Two-finger double tap toggles between "everything" and the previous view.
6. Frames: named rectangles ("Chapter 1") that appear in a list for quick jumps. Each frame can be exported or presented as its own page (LRN).
7. All pen tools, objects and diagrams work as on a page.

**Settings:** background (dots by default), show minimap (on). Per whiteboard, synced.

**Edge cases:**
- Very large whiteboards (200,000 strokes, 5,000 objects): the spatial index and tiles (PEN-15) keep panning smooth. Content far out of view isn't loaded.
- Coordinates far from the origin: `f64` in the core, renderer relative to the camera (PEN-15).
- Empty whiteboard: a faint hint in the middle, "Write, tap to type, or drop an image here".
- Export: a single PDF page that exactly bounds all content (vector), one PDF page per frame, or PNG (at most 16,384 px on the long side; above that resolution drops, with a notice).
- On a device with a smaller screen the content is the same; the view opens at the last position or "fit content".

**Data:** a page with `size: "whiteboard"` in `book.json`; its `.inkj` has `page.width` and `page.height` set to `null`. Frames are objects of type `frame` (`{ id, name, rect }`). Background in `pages[].template`.

**Platform notes:** same as PEN-15. The minimap renders from a heavily simplified copy of the content, updated every 2 s.

**Done when:**
- Panning and zooming a whiteboard with 200,000 strokes runs at 60 fps or better on the reference devices.
- "Fit content" shows everything within 300 ms.
- A frame exports as a PDF page with exactly the content inside the frame.

---

### PAG-14 Free canvas: write and type anywhere

**Goal:** as in OneNote, tap anywhere and type, drop something anywhere, and the page grows as needed.
**Milestone:** M4

**Behavior**
1. With the text tool, tapping anywhere creates a text box (PAG-15) with the cursor in it.
2. With a hardware keyboard, typing on a page starts a text box at the last tap position (or below the last content, if there was no tap). No tool switch needed.
3. Long press an empty spot → "Paste". Text becomes a text box, an image an image object, a web address a link card (title and address; nothing is fetched from the web unless the user allows it), and Inkstead ink stays ink.
4. Images, text and files can be dragged in from other apps (Files, a browser in Split View). A PDF becomes a link to the file in the library, or inserted pages on request (PAG-07).
5. On an endless vertical page (PAG-02) or a whiteboard, space grows automatically. On a fixed-size page everything stays inside; something pasted past the edge is moved inside.

**Settings:**
- "Typing starts a text box": on (default).
- "Fetch web address previews": off (default, for privacy). When on, the app fetches the page title and image.

**Edge cases:**
- Tapping an existing text box with the text tool edits it instead of creating a new one.
- Pasting very long text (over 20,000 characters): the app suggests turning it into a markdown note and pasting a link.
- The on-screen keyboard covers the spot: the app scrolls so the cursor stays visible.
- RTL: a new text box takes the direction of the first character typed (PAG-15).

**Data:** objects as in PAG-15, PAG-17 and PAG-12. A link card is an object of type `linkcard` with `url`, `title` and optional `image` in `assets/`.

**Platform notes**
- iPad: `UIDropInteraction` and `UIPasteboard`; keyboard via `UIKeyCommand` and `UITextInput`.
- Android: `View.setOnDragListener`/`Modifier.dragAndDropTarget` and `ClipboardManager`; hardware keyboard via `onKeyEvent`.
- HarmonyOS: ArkUI `onDrop` and `pasteboard`; keyboard via `onKeyEvent` and IME Kit.

**Done when:**
- Dragging an image from the browser onto a page works on all three platforms.
- Typing on a page with a keyboard creates a text box immediately, without picking a tool first.

---

### PAG-15 Text boxes

**Goal:** typed text with formatting and lists next to your handwriting.
**Milestone:** M4

**Behavior**
1. Create by tapping with the text tool (the box grows with the text) or by dragging a rectangle (fixed width, text wraps).
2. Formatting via a toolbar above the keyboard:
   - font: System (default), Serif, Monospace, Handwriting-style, and Naskh and Sans for Arabic; at most five bundled fonts under open licenses (such as Noto),
   - size 8 to 96 pt, bold, italic, underline, strikethrough, color, highlight (text background color),
   - headings (three levels), bulleted list, numbered list, checklist,
   - alignment: start, center, end, justify,
   - link (PAG-12), inline code.
3. Box style: background color, border (width, color, style), rounded corners, padding. Default: no background, no border.
4. Rotate and scale like any object (PAG-19). Scaling a fixed-width box changes its width, not the font size; corner handles with a second finger scale everything.
5. Writing with the pen in a text box: system handwriting input turns it into text (Scribble on iPad, stylus handwriting on Android, and on HarmonyOS where the system offers it).
6. Markdown shortcuts: `# ` at line start makes a heading, `- ` a bullet, `1. ` a numbered list, `[ ] ` a task, `**text**` bold.
7. Keyboard: Cmd/Ctrl+B, I, U, K (link); Tab and Shift+Tab indent list items.

**Settings:** default font, size and color for new text boxes (System, 14 pt, black). Synced. "Markdown shortcuts": on (default).

**Edge cases:**
- RTL: each paragraph takes its direction from the first strong character (Unicode bidi) unless the user pins it per paragraph. Mixed Arabic and Dutch on one line renders correctly. Bullets sit on the correct side.
- All fonts ship with the app. An unknown font from a newer version falls back to System.
- Two devices typing in the same box at once: merged per character (CRDT text).
- Very long text (over 5,000 words) is allowed; the app suggests making it a markdown note.
- Spell checking comes from the system, in the paragraph's language.
- Text box content is in the search index (ORG).

**Data:** an object of type `text` in `.inkj`:
`{ "type": "text", "id": "o-...", "layer": "l-main", "z": "a5", "x": 72, "y": 140, "w": 300, "h": null, "rot": 0, "md": "## Cell division\n- prophase\n- metaphase", "style": { "font": "system", "size": 14, "color": "#1A1A1AFF", "bg": null, "border": null, "align": "start", "dir": "auto" } }`.
Content is a markdown subset (CommonMark inline, headings, lists, tasks) so it stays readable and matches the markdown side (Q-PAG-5). In the CRDT the content is a `Y.Text` holding the markdown source. `h: null` means the height grows with the content.

**Platform notes**
- iPad: TextKit 2 (`UITextView` with custom storage); Scribble via `UIScribbleInteraction` or `UIIndirectScribbleInteraction`.
- Android: Compose `BasicTextField` with a custom formatting layer; stylus handwriting via Android 14+ handwriting input (`handwritingDelegate`, or the default on text fields).
- HarmonyOS: ArkUI `RichEditor` with a custom formatting layer; input via IME Kit.
- Markdown-to-formatting runs through the core's markdown parser (comrak), so output is identical everywhere.

**Done when:**
- A text box with headings, lists, tasks, Arabic and Dutch text looks the same on the three platforms.
- Two devices typing in the same box for 1 minute lose no text.
- Scribble on iPad and stylus handwriting on Android convert handwriting to text in a text box.

---

### PAG-16 Tables

**Goal:** data in neat rows and columns, typed or handwritten.
**Milestone:** M4

**Behavior**
1. "Insert" → "Table": pick a grid up to 20 × 10. The table appears at the last tap or in the center.
2. Tap a cell to type (inline markdown: bold, italic, link), with a finger or the pen. Tab moves to the next cell, Shift+Tab back, Enter in the last cell adds a row. While a cell is open, the bar above the keyboard adds, moves and deletes rows and columns; editing stays open in the new (or neighbouring) cell, so a finger alone can build the table (#173).
3. Plus buttons at the edges add rows and columns; long press a row or column header to insert, delete or move.
4. Drag grid lines to resize. Double tap a line to fit the column.
5. Style: header row (bold, background), alternating row colors, borders (all, horizontal only, none), per-cell background.
6. Strokes that start in a cell are anchored to it and move with the table. When a column changes width they keep their position inside the cell (no reflow).
7. Copy as text puts a markdown table on the clipboard (plus TSV for spreadsheets).

**Settings:** default style for new tables (header row on, all borders). Synced.

**Edge cases:**
- Merged cells are not in 1.0 (Q-PAG-12).
- Deleting a row with ink in it deletes the ink too, after a warning. Undoable.
- Table larger than the page runs past the edge; the app warns and offers "fit to page".
- RTL: in an rtl table the first column is on the right. Direction follows the first typed text or the notebook's reading direction.
- Two devices editing different cells: both changes stay. Same cell: text merges per character.

**Data:** an object of type `table`: `{ "type": "table", "id": "o-...", "x", "y", "rot", "cols": [{ "id": "c1", "w": 120 }], "rows": [{ "id": "r1", "h": 28, "header": true }], "cells": { "r1:c1": { "md": "Phase", "bg": null } }, "style": { ... } }`. Rows and columns have IDs instead of numbers, so concurrent inserts don't shift cells. Anchored strokes get `anchor: { "object": "o-...", "cell": "r1:c1" }` with coordinates relative to the cell. In the CRDT, `rows` and `cols` are ordered by fractional index and each cell is a `Y.Text`.

**Platform notes:** the renderer draws the table (lines and text); cell editing uses the PAG-15 text editor.

**Done when:**
- A 20 × 10 table with text edits and moves smoothly.
- Ink in a cell moves with the table.
- Copying produces a valid markdown table.

---

### PAG-17 Images

**Goal:** put photos, screenshots and drawings on a page, crop them and write on them.
**Milestone:** M4

**Behavior**
1. "Insert" → "Image": Photos (up to 10 at once), Camera, Files. Or drag and paste (PAG-14).
2. Several images are laid out in a grid with a small gap. A single image is fit to the width of the visible area (at most 80 % of the page width) and selected.
3. Edit menu on selection: crop (free or fixed ratio), rotate 90°, flip, opacity, border and rounded corners, description (alt text), replace, save to Photos or Files.
4. Strokes added after the image sit on top of it automatically. An image doesn't move when you write on it; lock it (PAG-20) if it should never move.
5. GIFs loop; tap to pause. Animations can be turned off (accessibility).
6. SVG stays vector and sharp at any zoom.

**Settings** (synced):
- "Image quality": optimized (default; long side at most 4,096 px, JPEG quality 90) or original.
- "Strip location from photos": on (default, privacy).
- "Play animations": on (default; follows the system reduce-motion setting).

**Edge cases:**
- HEIC photos are converted to JPEG on import so the library stays readable in any viewer (Q-PAG-7). With "original" the HEIC is kept with a JPEG preview next to it.
- Very large images (100 megapixels, say) load in tiles; the original file is kept if the user chose that.
- An image used more than once is stored once (content-addressed).
- Image not yet synced on the other device: a gray box with a loading icon at the right position and size.
- Limited photo access (selected photos only): the system picker works without full access, and the app never asks for more.
- Empty alt text: from M5, on-device OCR or image description can suggest one (AUD). Otherwise the screen reader says "Image".

**Data:** file at `Name.ink/assets/<first 16 chars of SHA-256>.<ext>`. Object of type `image`: `{ "type": "image", "id", "layer", "z", "x", "y", "w", "h", "rot", "src": "assets/3f9a0c2e7b1d4a55.jpg", "crop": [x, y, w, h], "flip": false, "opacity": 1, "border": null, "radius": 0, "alt": "Diagram of cell division", "locked": false }`. Images sync as separate encrypted blobs; only the object goes through the CRDT (SYN).

**Platform notes**
- iPad: `PHPickerViewController` (selectionLimit 10), `UIImagePickerController` or AVFoundation for the camera, `UIDocumentPickerViewController`; decoding via ImageIO, GIF frames via ImageIO.
- Android: Photo Picker (`PickMultipleVisualMedia(10)`), CameraX, Storage Access Framework; decoding via `ImageDecoder` (including animated GIF and HEIF).
- HarmonyOS: `PhotoViewPicker` (maxSelectNumber 10), Camera Kit, `DocumentViewPicker`; decoding via Image Kit (`image.createImageSource`).

**Done when:**
- Inserting ten photos at once takes under 2 s and lays them out in a tidy grid.
- Cropping, rotating and locking an image looks the same on all three platforms.
- GPS data is stripped from imported photos (tested with a geotagged photo).

---

### PAG-18 Stickers

**Goal:** decorate pages and planners or drop in a symbol quickly, with built-in and custom stickers.
**Milestone:** M4

**Behavior**
1. "Insert" → "Stickers" opens a panel with tabs: Recent, My stickers, and built-in packs (School, Planner, Arrows and shapes, Emoji, Nature, for example).
2. Tap a sticker to place it in the center of the view, or drag it into place.
3. A sticker is an object: move, scale, rotate, flip, lock.
4. Custom stickers can be made:
   - from an image (with "remove background"),
   - from a lasso selection of ink and objects ("Make sticker" in the lasso menu, PEN-13); these stay vector.
5. Search stickers by name. Each sticker has a name and keywords, in three languages for built-in packs.
6. Export a custom pack as a `.zip` with a `stickers.json`, and import such a `.zip`.

**Settings:** built-in packs can be hidden one by one. Synced.

**Edge cases:**
- Background removal unavailable on the device (see Platform notes): the option is grayed out with an explanation; a transparent PNG works instead.
- A sticker deleted from the library while used on pages: the pages keep their copy.
- Large sticker library (2,000 stickers): the panel loads thumbnails as you scroll.
- RTL: the panel mirrors; stickers don't (they can be flipped individually).

**Data:**
- Library: `.inkstead/stickers/<pack-id>/` with `stickers.json` (`[{ id, name, keywords, src }]`) and the files (PNG, SVG or `.inkj` fragment). Syncs as library data.
- On a page: an object of type `sticker` with `src` pointing to a copy in `Name.ink/assets/`, plus `x`, `y`, `w`, `h`, `rot`, `flip`. The notebook stays self-contained.
- Built-in packs ship with the app and are copied into `assets/` only when used.

**Platform notes**
- iPad: background removal with Vision (`VNGenerateForegroundInstanceMaskRequest`).
- Android: ML Kit Subject Segmentation where Google Play services are present. Without them (F-Droid, older Huawei tablets), an open model in the core, or the option is unavailable (Q-PAG-6).
- HarmonyOS: Core Vision Kit subject segmentation, where available.

**Done when:**
- A sticker made from a lasso selection stays sharp at 400 % zoom.
- A custom pack created on iPad shows up on Android and HarmonyOS within 10 s.
- Background removal works on iPad and on an Android tablet with Google Play services.

---

### PAG-19 Objects: select, arrange, group and rotate

**Goal:** one way to edit everything on a page: text boxes, images, stickers, tables, shapes and connectors.
**Milestone:** M4

**Behavior**
1. Select with the lasso (PEN-13), a finger long press on an object, or a tap on a text box with the text tool. A pen tap on an object doesn't select it (the pen writes), except with the lasso.
2. Bounding box and handles: move, scale (corners keep proportions, sides are free), rotate (free, snapping at 15° with haptics; alignment per PEN-24).
3. Object menu: cut, copy, duplicate, delete, bring forward, send backward, bring to front, send to back, group, ungroup, lock (PAG-20), move to layer (PEN-20), align and distribute (PEN-24), add link (PAG-12), plus type-specific actions (crop for images, for example).
4. Grouping turns several objects and strokes into one group that moves together. Double tap a group to edit a member on its own.
5. Objects and strokes share one z-order within a layer. New items go on top.
6. With several objects selected, the menu only shows actions that apply to all of them.

**Settings:** "Snap when rotating": on (default). Synced.

**Edge cases:**
- An object dragged almost off the page keeps at least 1 cm inside (not on whiteboards).
- A group containing a locked object stays locked as long as one member is locked; the app says so.
- Two devices moving the same object: last write wins per field. One deletes, the other moves: delete wins.
- Unknown object type (from a newer version): shown as a gray box with "Update the app to see this", preserved, and can only be moved.

**Data:** all objects are in the `.inkj`'s `objects`. Shared fields: `type`, `id`, `layer`, `z` (fractional index, shared with strokes), `x`, `y`, `w`, `h` (pt), `rot` (degrees), `locked`, `group` (optional), `link` (optional). In the CRDT, `objects` is a `Y.Map` with a `Y.Map` per object; text content is `Y.Text`.

**Platform notes:** selection, handles and menu are native (`UIEditMenuInteraction`, Compose `DropdownMenu` or a custom context menu, ArkUI `bindContextMenu`). Hit testing and geometry in the core.

**Done when:**
- Every object type supports move, scale, rotate, z-order, grouping and locking on all three platforms.
- A group of 50 objects and 500 strokes moves smoothly (60 fps).
- An unknown object type survives editing and saving (core test).

---

### PAG-20 Locking: objects, pages and read mode

**Goal:** stop accidental moves or erasing: an image used as a background, a finished page, a notebook you only want to read.
**Milestone:** M4

**Behavior**
1. "Lock" in the object menu. A locked object:
   - isn't picked up by the lasso,
   - isn't erased,
   - can't be moved or edited,
   - shows a small lock and an "Unlock" menu on a finger long press.
2. "Locked objects" in the page menu lists them for unlocking one by one or all at once.
3. Lock a page from the page menu. A locked page can't be written on or edited (all tools off) and shows a lock in the overview. Unlock from the same menu.
4. Read mode: the "Read" button in the toolbar (or the book icon). The toolbar disappears, the page fills the screen, the pen scrolls and turns pages, follows links (PAG-12) and opens tape (PEN-22). "Edit" or a pen double tap returns to write mode.

**Settings:**
- "Open notebook in": edit mode (default) or read mode. Per notebook, synced.
- "Lock images automatically after placing": off (default).

**Edge cases:**
- Locking is not security: anyone with access can unlock. Real protection comes from locked notebooks (PAG-25).
- Another device unlocks while you're writing here: the state updates immediately.
- A locked page can be deleted, after an extra confirmation.
- Search and export work on locked pages.

**Data:** `locked: true` on an object in the `.inkj`; `pages[].locked: true` and `view.openIn: "read"` in `book.json`.

**Platform notes:** same everywhere. In read mode the status bar is hidden on iPad (`prefersStatusBarHidden`), Android goes immersive (`WindowInsetsControllerCompat.hide(systemBars())`), and HarmonyOS uses `setWindowSystemBarEnable([])` or its equivalent in the target API.

**Done when:**
- A locked image is untouched by lasso, eraser and scribble (PEN-12).
- Five minutes of paging with the pen in read mode creates no strokes.
- A page lock syncs within 2 s.

---

### PAG-21 Diagrams with connectors

**Goal:** flowcharts, mind maps and diagrams whose lines stay attached to shapes when you move things.
**Milestone:** M4

**Behavior**
1. Draw a line from one shape to another with the shape tool (PEN-19) or the "Connector" tool. Near a shape, anchor points appear (side midpoints and corners) and the line snaps to them.
2. Moving a shape moves the attached line ends with it.
3. Line types: straight, elbow (rounded corners, default radius 6 pt) or curved. Arrowheads: none, one end, both ends.
4. Double tap a line to type a label ("yes", "no"). The label stays at the line's midpoint.
5. In "Diagram" mode, hand-drawn rectangles, ellipses and diamonds become shapes with an empty text box, and a line between two shapes becomes a connector (as in Goodnotes).
6. Type inside a shape for shape text (PEN-19 step 6).
7. "Copy as Mermaid" on a selected diagram makes the core produce a `flowchart` block (shapes, labels, connections) that works in a markdown note (MD). Simple flowcharts only.

**Settings:** default line (elbow, arrow at the end, 0.5 mm black). Synced.

**Edge cases:**
- Connected shape deleted: that line end detaches and stays at its last position.
- A shape on a locked layer or a locked object can be an endpoint, but since it can't move, the line doesn't either.
- An elbow line crossing another shape isn't rerouted automatically in 1.0; the user can drag waypoints.
- RTL: labels follow bidi; Mermaid export keeps text unchanged.
- Two devices moving both connected shapes at once: both moves stay and the line is recomputed from the new positions.

**Data:** an object of type `connector`: `{ "type": "connector", "id", "layer", "z", "from": { "object": "s-...", "anchor": "right" }, "to": { "object": "s-...", "anchor": "left" }, "route": "elbow", "radius": 6, "heads": "end", "waypoints": [], "label": "yes", "style": { "color": "#1A1A1AFF", "width": 1.42 } }`. A loose end has `point: [x, y]` instead of `object`. The line isn't stored as points but computed each time; the `.svg` does contain the computed path.

**Platform notes:** routing and anchors in the core, drawing in the renderer, label editing with the PAG-15 text editor.

**Done when:**
- A flowchart with 20 shapes and 25 lines stays connected when any shape is moved.
- "Copy as Mermaid" yields a valid `flowchart` that renders the same diagram in the markdown view (apart from ordering and shape style).
- Quick diagramming recognizes 9 out of 10 drawn rectangles and lines.

---

### PAG-22 Planners with calendar integration

**Goal:** a digital planner to write in, with linked year, month, week and day pages, optionally showing your real appointments.
**Milestone:** M6

**Behavior**
1. "New" → "Planner" opens a builder with:
   - a year (2027, say) or a 12- or 18-month period from a chosen month,
   - structure: year overview, month pages, week pages, day pages (each on or off),
   - first day of the week (Monday by default in the Netherlands; Sunday or Saturday optional),
   - language for day and month names (Dutch, English, Arabic),
   - secondary calendar: none (default) or Hijri as a small date next to the regular one,
   - style (light, calm, colorful) and paper size.
2. The core generates the notebook: each page gets a computed vector template and locked links (PAG-12) between year, month, week and day, plus edge tabs.
3. Calendar integration: with "Show appointments" on and calendars chosen, appointments appear on day and week pages as a light layer over the template. They aren't written to the file and refresh on open.
4. Long press a shown appointment → "Put on page" turns it into a regular text box that is stored in the file.
5. Appointments from `calendar.txt` in the library (LRN) show the same way, and sync because the file lives in the library.
6. "Today" jumps to today's day page (or week page).

**Settings:** per planner: calendars shown, "Show appointments" (off by default), secondary calendar. The calendar choice is a device setting, since calendar accounts differ per device.

**Edge cases:**
- No calendar permission: the planner works without appointments, with an explanation and a link to system settings.
- A device without the same calendar accounts shows different (or no) appointments. Only appointments put on the page are the same everywhere. The setting's description says so.
- Hijri dates use the Umm al-Qura calendar via ICU and can be a day off from local observation. The app mentions this once.
- Arabic planner: RTL layout (`direction: "rtl"`), weekdays right to left, Arabic month names.
- An 18-month planner with day pages is about 600 pages; it generates in the background in under 10 s.
- Purchased PDF planners work as custom templates (PAG-05), links intact.

**Data:** a regular notebook with `book.json` → `planner: { "start": "2027-01", "months": 12, "weekStart": "monday", "secondary": "islamic-umalqura", "locale": "nl" }` and `pages[].plannerDate` per page (`"2027-03-15"` or `"2027-W11"`). Templates are computed (`kind: "planner-day"` etc.). Shown appointments aren't stored.

**Platform notes**
- iPad: EventKit (`EKEventStore`, `requestFullAccessToEvents`), read-only.
- Android: `CalendarContract` with `READ_CALENDAR`, read-only.
- HarmonyOS: Calendar Kit (`calendarManager`) with calendar read permission.

**Done when:**
- A 2027 planner (year, month, week, day) is generated within 10 s with all links working.
- System calendar appointments land on the right day and time, also in another time zone.
- An Arabic planner with Hijri dates is correctly mirrored.

---

### PAG-23 Dark paper and smart color inversion

**Goal:** write at night without bright white paper, while ink stays readable and files don't change.
**Milestone:** M2 (together with light and dark themes)

**Behavior**
1. "Paper in dark theme": follows the theme (default), always light, or always dark.
2. In dark view the paper becomes dark gray (`#1E1E1E`) and template lines light gray.
3. Smart ink inversion: black and gray ink turns light; colored ink keeps hue and saturation and gets a lightness that contrasts enough with the dark paper (at least 4.5:1). This happens in OKLCH: neutrals get inverted lightness, colors get adjusted lightness.
4. Highlights use "screen" blending instead of "multiply" (PEN-07).
5. Images and stickers aren't inverted (optionally dimmed 15 %). PDF pages can optionally be inverted (DOC).
6. It's display only. Files keep the real colors. A new stroke in "white" on dark paper is stored as black, so it's correct on light paper too.

**Settings:**
- "Paper in dark theme": follows theme (default), always light, always dark. Synced.
- "Dim images in dark mode": off (default).
- "Export as shown": off (default; export always uses the real colors).

**Edge cases:**
- A notebook whose template already uses a dark paper color (PAG-03) isn't inverted again; its real colors are already dark.
- In dark view the color picker shows each color as it looks on dark paper, with a small swatch of the real color.
- The eyedropper (PEN-08) in dark view picks the stored color, not the displayed one.
- Two colors that differ on light paper but nearly merge when inverted: the inversion keeps a minimum lightness difference.
- E-ink mode and the warm-tint eye comfort mode: see UI.

**Data:** no file changes. Setting `paper.darkMode` in the synced `settings` document (SYN-10).

**Platform notes:** the color mapping (real to displayed) is a core function that the renderer applies in the shader, so results match on every platform. The theme follows `UITraitCollection.userInterfaceStyle` (iPad), `Configuration.uiMode` (Android) and the system color mode via `ConfigurationConstant.ColorMode` (HarmonyOS).

**Done when:**
- All 16 default colors are readable on dark paper (contrast at least 4.5:1, measured automatically).
- A page written in dark view looks in light view as if it had been written there.
- Switching between light and dark takes under 200 ms without flicker.

---

### PAG-24 Notebook format `book.json` and structure sync

**Goal:** a notebook's structure (pages, order, templates, layers, bookmarks, outline) lives in one open, readable file and syncs between devices without conflicts. See ARCHITECTURE.md.
**Milestone:** M0 (spec in `docs/`), M1 (read and write), M2b (sync).

**Behavior**
1. Each notebook (`Name.ink/`) has one `book.json`. The core rewrites it after every structural change, after 500 ms of quiet, atomically (temp file and rename).
2. In the CRDT a notebook is one Yrs document with the pages as subdocuments (PEN-17). The notebook document holds the structure; pages hold strokes and objects.
3. All orderings (pages, outline, layers) use fractional indexes, so two devices can move or insert pages at the same time without duplicated or lost pages.
4. If `book.json` is changed externally (another app, by hand), the core notices via the hash and turns the differences into CRDT operations, as with `.inkj` (PEN-16).
5. Readers ignore and keep unknown fields.

**Example**

```json
{
  "format": "inkstead-book",
  "version": 1,
  "id": "b-2k9d7x1q",
  "title": "Biology",
  "direction": "ltr",
  "created": 1761390000000,
  "cover": { "kind": "color", "color": "#2A6F4EFF", "label": "BIO" },
  "defaults": { "size": "A4", "orientation": "portrait", "template": "t-lined-n" },
  "view": { "layout": "continuous", "gap": 8, "openIn": "edit" },
  "templates": {
    "t-lined-n": { "kind": "lined", "spacing": 20.13, "margin": 70.87,
                   "lineColor": "#B8C7DBFF", "paperColor": "#FFFFFFFF" },
    "t-timetable": { "kind": "file", "src": "templates/timetable.pdf", "page": 1 }
  },
  "layers": [
    { "id": "l-main", "name": "Layer 1", "order": "a0", "visible": true, "locked": false, "opacity": 1 }
  ],
  "pages": [
    { "id": "p-7f3k9q2m", "order": "a0", "size": "A4", "orientation": "portrait",
      "template": "t-lined-n",
      "bookmark": { "name": "Cell division", "color": "#D62828FF" } },
    { "id": "p-q81mz4ta", "order": "a1", "size": "A4", "orientation": "portrait",
      "template": "t-timetable", "locked": true }
  ],
  "outline": [
    { "id": "o-1", "title": "Chapter 1: The cell", "page": "p-7f3k9q2m", "y": 72, "parent": null, "order": "a0" }
  ]
}
```

**Fields** (summary; full spec in `docs/book-format.md`)

| Field | Meaning |
|---|---|
| `id` | Fixed notebook ID; doesn't change on rename or move. Links use it (PAG-12). |
| `title` | Display name (may contain characters not allowed in folder names). |
| `direction` | Reading direction, `ltr` or `rtl`. Drives paging direction, margin side and overview grid. Defaults from the language at creation. |
| `cover`, `defaults`, `view` | Cover (PAG-06), defaults for new pages (PAG-01, PAG-04), view (PAG-09, PAG-20). |
| `templates` | Only templates the book uses (PAG-03, PAG-05). |
| `layers` | The notebook's layers (PEN-20). |
| `pages[]` | Per page: `id`, `order`, size, template, optional `background`, `bookmark`, `locked`, `deletedAt`, `plannerDate`. The page file is `<id>.inkj`. Pages are written sorted by `order`. |
| `outline` | Outline items (PAG-11). |
| `planner`, `penbox` | Optional (PAG-22, PEN-09). |

**Settings:** none.

**Edge cases:**
- Corrupt or missing `book.json`: the core rebuilds it from the CRDT. If that's missing too, it builds a new `book.json` from all `.inkj` files in the folder (ordered by creation date) and says so.
- An `.inkj` not listed in `book.json` (after a half-finished copy, say) is appended at the end with "1 page recovered".
- A listed page without an `.inkj`: empty page with a warning; nothing else is lost.
- Two devices move the same page to different spots: the last `order` write wins, and the page never appears twice.
- Notebook duplicated in a file manager (two folders with the same `id`): on open the core gives the copy a new `id` and new page IDs and flags it as a copy.

**Data:** this is the format. CRDT structure of the notebook document: `meta` (Y.Map), `templates` (Y.Map), `layers` (Y.Map per layer), `pages` (Y.Map per page with `order`), `outline` (Y.Map per item). Pages are Yrs subdocuments whose GUID equals the page ID. History in `.inkstead/crdt/<book-id>/`.

**Platform notes:** only the core reads and writes `book.json`. Platforms receive events ("page added", "order changed") and update their views.

**Done when:**
- `docs/book-format.md` and `docs/book-format.schema.json` describe every field.
- Concurrent reordering test: iPad and Android move, insert and delete pages in the same book for 3 minutes, partly offline. Afterwards the order is identical on both and no page is missing or duplicated.
- A notebook whose `book.json` was deleted opens with all pages after recovery.
- A `book.json` edited in a text editor (title, order) shows up correctly in Inkstead and syncs.

---

### PAG-25 Locked notebooks

**Goal:** lock one notebook so nobody can read it without your Face ID, fingerprint or password, on the device and in cloud folders and backups too. Samsung Notes has this, and Goodnotes users ask for it.
**Milestone:** M9

**Behavior**
1. "Lock notebook" in the notebook's context menu in the library, or in the notebook menu. The first time, the user sets the password for encrypted notes (or reuses it, SYN-23) and can turn on biometric unlock.
2. The core encrypts the notebook with per-file encryption (SYN-23): every page, the structure, assets and audio. `.svg` previews and thumbnails are deleted; the library shows the cover with a lock.
3. Opening the notebook asks for Face ID, fingerprint or face unlock, with the password as fallback. Decrypted content lives only in memory.
4. The notebook locks again after the auto-lock time, or right away with "Lock now" in the notebook menu.
5. "Remove lock" (password required) turns it back into normal files.
6. This is separate from the app lock (UI-26), which only covers the interface. A locked notebook stays unreadable with the app open and with the files copied elsewhere.

**Settings:**
- Auto-lock after: shared with SYN-23 (default 5 minutes).
- Use biometrics: shared with SYN-23 (default off).
- Show title in library: on (default). Off shows "Locked notebook".

**Edge cases:**
- Password forgotten and no recovery code: the notebook can't be opened, by us either. The lock sheet says so before locking.
- Sync and sharing keep working as in SYN-23: other devices and members see the notebook but need the password.
- Search: never indexed and never in system search (ORG). Searching inside works after unlocking, in memory only.
- Biometrics change: the keystore key is invalidated. Unlock once with the password and biometrics are set up again.
- A link into a locked notebook (PAG-12) shows the unlock prompt; its preview shows the title only.
- Export requires unlocking and warns that the result is unencrypted (SYN-21).

**Data:** `Name.ink/p-<id>.inkj.age`, `book.json.age`, and `.age` files in `assets/` and `audio/`. A plain `book.json` keeps only `id`, `title` (empty when hidden), `cover` and `encrypted: { scheme: "age-scrypt", recipients }`. CRDT updates are encrypted with the file key (SYN-23). Lock state syncs.

**Platform notes**
- iPad: key behind `SecAccessControlCreateWithFlags(.biometryCurrentSet)`; hide the window snapshot while a locked notebook is open, as in UI-26.
- Android: Keystore key with `BiometricPrompt.CryptoObject`; `FLAG_SECURE` on the notebook screen.
- HarmonyOS: HUKS key with User Authentication Kit; `window.setWindowPrivacyMode(true)`.

**Done when:**
- Every page of a locked notebook opens outside Inkstead with `age -d` and the password.
- While locked, no readable content of the notebook exists on the device (library, cache, index, thumbnails, log), checked by searching for known text box words and stroke IDs.
- A locked 200-page notebook shows its first page within 1 s of biometric unlock on the reference tablets.

---

### PAG-26 Sticky notes

**Goal:** a small note on the page that holds text, a picture or handwriting, moves as one piece and folds away when it is in the way.
**Milestone:** M12

**Behavior**
1. Insert › Sticky note, or the sticky note tool, puts a square note (60 × 60 mm) where the user taps. Five paper colors; the last one used is the default.
2. Inside it the user types, writes with the pen, or drops a picture. Everything inside moves, scales and rotates with the note.
3. A tap on a folded note opens it; a tap outside folds it back if it was folded before. A double tap starts typing. The fold button folds it to a small square with its first line.
4. The lasso can pick notes up together with other ink. "Ungroup" in the lasso menu turns a note's content into loose objects on the page.
5. Sticky notes can also live on the whiteboard (PAG-13) and on PDF pages.

**Settings:** default color **yellow**; "New sticky notes start folded": **off**. Synced.

**Edge cases:**
- Text longer than the note: the note grows down to 3 times its height, then scrolls inside.
- Folded notes in export: open in PDF export by default, with an option "as they are".
- Search finds text and recognized handwriting inside notes; the hit opens the note.
- Screen readers read a note as "Sticky note: <first line>, folded".

**Data:** object `{ "type": "sticky", "id": "o-…", "color": "…", "folded": false, "children": [ … ] }` in `p-<ULID>.inkj`, with the base fields every object has. `children` are text, image and stroke items in the note's own coordinates. The SVG preview shows the open note.

**Platform notes**
- All three: hit testing, folding and layout of the children in the core; the apps draw the note with the paper shadow token and reuse the text box editor (PAG-15).

**Done when:**
- A note with text, a picture and handwriting moves, folds and opens the same on iPad, Android and HarmonyOS, and survives a round trip through sync.

---

### PAG-27 Videos on the page

**Goal:** keep a lecture clip, a lab video or a screen recording next to the notes about it.
**Milestone:** M12

**Behavior**
1. Insert › Video picks a video from Photos, Files or the camera. It lands on the page as a frame showing its first image, a play button and its length.
2. A tap plays it in place; the frame can be moved and resized like an image. "Open large" plays it in a window over the page, and picture-in-picture (UI-14) keeps it playing while the user writes.
3. While a video plays, ink written on the same page can be tied to the playing time, the same way audio is (AUD-01): tapping such a stroke later jumps the video there.
4. Videos never play by themselves (UI-23).

**Settings:** largest video **500 MB**; sync videos **over Wi-Fi only** (as audio, Q-AUD-4). Synced.

**Edge cases:**
- A video bigger than the limit: the user can still link to it (a file link, PAG-12) instead of copying it in.
- A format the platform can't play (for example HEVC on an old Android tablet): the frame shows "Can't play here" with "Open in another app".
- E-ink mode: shows the first image only, with an explanation (UI-10).
- Another device hasn't downloaded the video yet: the frame shows its first image and "Downloading".

**Data:** the file goes into the notebook's `assets/` folder; object `{ "type": "video", "id": "o-…", "src": "assets/<hash>.mp4", "poster": "assets/<hash>.jpg", "duration": 734.2 }` in the page. Stroke time links as in AUD-01 with `media: "<object id>"`. The video itself syncs as a blob (SYN-18).

**Platform notes**
- iPad: AVKit (`AVPlayerLayer`), poster with `AVAssetImageGenerator`.
- Android: Media3 ExoPlayer in a `PlayerView`, poster with `MediaMetadataRetriever`.
- HarmonyOS: `AVPlayer` on an `XComponent` surface, poster with `AVImageGenerator`.

**Done when:**
- An MP4 from each platform's camera plays on the other two (test files in the repo).
- Writing on the page while a video plays keeps the pen latency budget of PEN-01.

---

### PAG-28 Rotate pages

**Goal:** turn a scanned page or a landscape diagram the right way up.
**Milestone:** M12

**Behavior**
1. The page menu and the page overview (PAG-08) get "Rotate left" and "Rotate right". In the overview, several selected pages rotate together.
2. The page turns with everything on it: paper, ink, objects and, on PDF pages, the PDF page itself.
3. Undo puts it back (one step per rotate, PEN-14).

**Settings:** none.

**Edge cases:**
- Template lines turn with the page; a rotated A4 portrait page becomes landscape.
- A PDF page that already has `/Rotate`: the two add up.
- Shared notebooks: rotating is one change that syncs like moving a page.

**Data:** page key `rotation` (0, 90, 180 or 270) in `book.json` for notebook pages and in the PDF's ink folder for PDF pages. Ink keeps its own coordinates; the page is drawn turned. PDF export writes the turn as `/Rotate`.

**Platform notes**
- All three: the core turns hit testing, the outline of the page and the export; the apps turn the drawing.

**Done when:**
- A rotated page looks the same after a reopen, on another device and in the exported PDF.

---

## Decisions

**Q-PAG-1 Page file names: by position (`p001.inkj`) or by fixed ID (`p-7f3k9q2m.inkj`)?**
ARCHITECTURE.md shows `p001.inkj`. Positional numbers have to be renamed on every move, which clashes with sync between devices.
Decision: fixed ID as file name, order only in `book.json`. Update ARCHITECTURE.md.

**Q-PAG-2 Default paper size per language, or always A4?**
Decision: per region: A4 everywhere, Letter for the US and Canada. Users can always change it.

**Q-PAG-3 Where do custom templates live: in the notebook, in the library, or both?**
Decision: both. A catalog in `.inkstead/templates/` for reuse, plus a copy in each notebook that uses the template, so a shared notebook is complete.

**Q-PAG-4 Do objects (text boxes, images) go in the `.inkj` or in a separate file per page?**
Decision: in the `.inkj` under `objects`, with the files themselves in `assets/`. One file per page keeps things simple and the z-order with strokes is always consistent.

**Q-PAG-5 Is text box content a markdown subset?**
Decision: yes: CommonMark inline, headings, lists and tasks. Readable without Inkstead, consistent with the markdown side, and it makes "convert to note" easy.

**Q-PAG-6 Sticker background removal on Android without Google Play services?**
ML Kit doesn't work on F-Droid installs or older Huawei tablets.
Decision: a small open segmentation model in the core as fallback, so the feature works everywhere. If that doesn't make M4, disable the option there for now with an explanation.

**Q-PAG-7 Convert HEIC photos to JPEG on import?**
Decision: yes, by default (quality 90), so the `.svg` preview works in every browser. With "original" quality the HEIC is kept with a JPEG preview.

**Q-PAG-8 Which sticker packs ship with the app, and under what license?**
Decision: a small set of our own (school, planner, arrows) under CC0, plus an emoji set under an open attribution license (Twemoji graphics under CC BY 4.0, for example). No marketplace in 1.0.

**Q-PAG-9 Planners: Hijri calendar and first day of the week in 1.0?**
Decision: yes. Hijri as an optional secondary date (Umm al-Qura via ICU) and a free choice of first weekday. Little work, and it matters to Arabic users.

**Q-PAG-10 Is a whiteboard its own document type or a page type inside a notebook?**
Decision: a page type. "New whiteboard" creates a notebook with one whiteboard page. Notebooks can then mix normal pages and whiteboards, and there's only one format.

**Q-PAG-11 Lock notebooks with a passcode or Face ID in 1.0?**
Decision: yes, both in M9. App lock with Face ID, fingerprint or passcode (UI-26), and locked notebooks (PAG-25) built on per-file encryption (SYN-23) with biometric unlock. Samsung Notes has this and people ask for it in Goodnotes; the encryption also keeps the files themselves protected in the folder.

**Q-PAG-12 Merged table cells in 1.0?**
Decision: no. It makes the table data model and sync much more complex. Revisit after 1.0.

**Q-PAG-13 Calendar integration read-only, or also create events from a planner?**
Decision: read-only in 1.0, plus "put on page". Writing events to the system calendar comes after 1.0.

**Q-PAG-14 Is `[[Biology.ink#p-7f3k9q2m]]` the right link form from markdown to a handwritten page?**
It has to match what the markdown spec (MD) settles on, and Obsidian shows it as a normal (non-working) link.
Decision: yes, this form, with the fixed IDs as fallback. Align with the markdown spec before M4 starts.

**Q-PAG-15 Bookmarks, outline and links in M4, or bookmarks already in M1?**
The roadmap doesn't mention them explicitly. Bookmarks are small and belong with the page overview.
Decision: bookmarks in M1 (with the overview), outline and links in M4.

**Q-PAG-16 Videos inside the notebook or as a link?**
Decision: copied into the notebook's `assets/` up to 500 MB, so the notebook stays one folder that works offline and syncs whole (PAG-27). Bigger files are linked. Videos sync over Wi-Fi only, like audio.

**Q-PAG-17 Sticky notes as their own object, or a grouped text box?**
Decision: their own object (`sticky`, PAG-26). Folding, the paper color and "move everything as one" are what people want from them, and a group can't fold.
