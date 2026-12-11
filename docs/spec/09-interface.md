# 09: Interface and accessibility

How Inkstead looks and how you operate it: navigation, the toolbar, themes, languages and right-to-left, windows and tabs, onboarding, empty states, errors, shortcuts, gestures and accessibility. The design system section sets the principles for the tokens, icons and prototypes that come with this spec.

The rule is one brand, three native apps. An iPad user should see a real iPad app, an Android user a real Material app, a HarmonyOS user a real HarmonyOS app. Features are the same everywhere; only the feel differs (see [10-platforms.md](10-platforms.md)).

Reference apps: Goodnotes and Noteful (customizable toolbar, sidebar), Notability 16.13.1 and Obsidian 1.14 (Arabic and RTL), Goodnotes and StarNote (split view, tabs, picture-in-picture), StarNote (eye comfort and e-ink modes).

Accessibility is not a separate milestone. The roadmap schedules the final pass for M9, but every feature is built with labels, scalable text and keyboard shortcuts from M0 on. M9 is the audit and the gap-filling.

## Contents

- [Information architecture and screens](#information-architecture-and-screens)
  - [UI-01 Library and sidebar](#ui-01-library-and-sidebar)
  - [UI-02 Editor screens](#ui-02-editor-screens)
  - [UI-03 Settings](#ui-03-settings)
- [Toolbar](#toolbar)
  - [UI-04 Toolbar position and shape](#ui-04-toolbar-position-and-shape)
  - [UI-05 Customizable toolbar](#ui-05-customizable-toolbar)
  - [UI-06 Left- and right-handed use](#ui-06-left--and-right-handed-use)
- [Appearance and language](#appearance-and-language)
  - [UI-07 Themes: light, dark, paper](#ui-07-themes-light-dark-paper)
  - [UI-08 Languages and right-to-left](#ui-08-languages-and-right-to-left)
  - [UI-09 Eye comfort mode](#ui-09-eye-comfort-mode)
  - [UI-10 E-ink mode](#ui-10-e-ink-mode)
- [Windows and multitasking](#windows-and-multitasking)
  - [UI-11 Tabs](#ui-11-tabs)
  - [UI-12 Two notes side by side](#ui-12-two-notes-side-by-side)
  - [UI-13 System multi-window](#ui-13-system-multi-window)
  - [UI-14 Picture-in-picture](#ui-14-picture-in-picture)
- [Guidance and feedback](#guidance-and-feedback)
  - [UI-15 Onboarding](#ui-15-onboarding)
  - [UI-16 Empty states](#ui-16-empty-states)
  - [UI-17 Error messages](#ui-17-error-messages)
- [Input](#input)
  - [UI-18 Keyboard shortcuts](#ui-18-keyboard-shortcuts)
  - [UI-19 Gestures](#ui-19-gestures)
- [Accessibility](#accessibility)
  - [UI-20 Screen readers](#ui-20-screen-readers)
  - [UI-21 Dynamic text size](#ui-21-dynamic-text-size)
  - [UI-22 Contrast and color](#ui-22-contrast-and-color)
  - [UI-23 Reduced motion](#ui-23-reduced-motion)
  - [UI-24 Other input methods](#ui-24-other-input-methods)
- [Design system](#design-system)
  - [Design system principles](#design-system-principles)
  - [UI-25 Shared design tokens](#ui-25-shared-design-tokens)
- [Privacy](#privacy)
  - [UI-26 App lock](#ui-26-app-lock)
- [Text and fonts](#text-and-fonts)
  - [UI-27 More fonts](#ui-27-more-fonts)
  - [UI-28 Look up, translate and search the web](#ui-28-look-up-translate-and-search-the-web)
- [Decisions](#decisions)

## Rules for all UI features

- Storage. Settings that follow you (theme, toolbar, language preference, gestures) live in the `settings` document of the profile space from SYN-10 ([08-sync.md](08-sync.md)). Where this file says the synced `settings` document (SYN-10), it means that synced document (its readable copy on disk, same as in 01 to 05). Per-folder views and positions live in the `state` document (SYN-10, SYN-11). Any setting can be overridden per device through `settings.devices[deviceId]`. Settings that only make sense on one device (window layout, e-ink mode, open tabs) go in local app storage: `UserDefaults` on iPad, Jetpack DataStore on Android, `@ohos.data.preferences` on HarmonyOS.
- Keys. Every setting has a fixed key such as `ui.theme`, identical on all platforms. The core holds the list of keys, types and defaults.
- Units: points (pt) on iPad, dp and sp on Android, vp and fp on HarmonyOS.
- Minimum touch targets: 44 × 44 pt on iPad (HIG), 48 × 48 dp on Android (Material 3), 48 × 48 vp on HarmonyOS (HarmonyOS Design).
- Leading and trailing. Layout uses start and end instead of left and right, so RTL mirrors on its own. The one exception is handedness (UI-06), which is about your physical hand.

---

## Information architecture and screens

The app has four levels:

```
Library (folder)
 ├── Sidebar: Search · Recent · Pinned · All notes · Folders · Tags · Voice notes · Study · Tasks · Trash · sync status and settings
 ├── Content: grid or list of notes in the selected folder
 └── Editor: handwriting · markdown · PDF · ePub · whiteboard
      └── Inspectors: pages, outline, layers, backlinks, properties
Settings (separate screen or window)
```

### UI-01 Library and sidebar

**Goal:** all notes, folders and tags in one place, with a fast way to jump to what you need. Based on Goodnotes and Noteful (tablet layout with sidebar) and Obsidian (folder tree).
**Milestone:** M0 (empty layout), M2 (complete)

**Behavior**
1. The app opens in the library, unless "Resume where you left off" is on. Then it opens the last note at the last page.
2. On a tablet in landscape there are three columns: sidebar, content, and a preview or the last opened note. In portrait there are two: a collapsible sidebar and content.
3. Sidebar order: the search field, Recent, Pinned, All notes, then the folder tree, then Tags (nested tags as a tree), Voice notes, Study (due count), Tasks (open tasks and todo.txt), Calendar (calendar.txt, shown once the file exists), and Trash. Every part of the app uses this one sidebar: the library, Study, Voice notes, search results and Tasks. Editors open full screen over it and return to it with Back.
4. The library name sits at the top of the sidebar. Tap it to switch libraries or open another one.
5. Sync status sits at the bottom: an icon and a short line ("Synced", "Offline, 3 changes waiting"). Tap it for the status screen (SYN in 08). The gear next to it opens settings.
6. The content area shows items as a grid (thumbnails with covers) or a list (name, type, date, size). Its top bar has sort, the view toggle, **Import** (other apps, PDF, ePub) and **New** (notebook, markdown note, quick note, recording, scan, deck). Every kind of item gets a tile: notebooks show their cover, markdown notes a text preview, PDFs and ePubs their first page with a small type label, and saved views (`.base`) their layout.
7. Long press or right-click opens a context menu: open in new tab, open side by side, open in new window, rename, move, pin, color, share, export, move to trash.
8. Dropping items on a sidebar folder moves them. Dropping them on another window or app shares a copy.
9. On a phone (compact width) the sidebar is the first screen of a stack, and content and editor push over it.

**Settings:**
- `ui.library.view`: grid or list. Default grid.
- `ui.library.sort`: name, modified, created, type. Default modified, newest first.
- `ui.sidebar.sections`: which sections show and in what order. Default all.
- `ui.resumeLastNote`: resume where you left off. Default on.
- Sidebar in portrait: auto-hide or always show. Default auto-hide (device setting).

**Edge cases:**
- Empty library: empty state with two actions (UI-16).
- Folder with 10,000 items: the grid loads lazily and scrolls smoothly. Thumbnails come from the cache in `.inkstead/`, or from the `.svg` preview when the cache is empty.
- Folder no longer reachable (external folder removed, permission expired): a banner with "Grant access again" (UI-17).
- Offline: everything works and the status reads "Offline".
- CRDT content has no sync conflicts. A rename on two devices at once follows the rules in 07 and 08; the sidebar updates live without jumping, and the selection stays put.
- RTL: sidebar on the right, folder tree indents from the right, disclosure arrows point left.

**Data:** the folder tree is the real folder on disk. Sort and view per folder are stored in the profile space `state` document (key `folders.<path>.view`, SYN-10) and sync through the core. Pinned items and folder colors are library metadata (07). Current selection and scroll position are local.

**Platform notes**
- iPad: three-column `NavigationSplitView` (`.balanced` in landscape, `.prominentDetail` in portrait). Sidebar is a `List` with `.listStyle(.sidebar)`. Context menu via `.contextMenu`, with a preview through `contextMenu(menuItems:preview:)`. Drag and drop with `.draggable` and `.dropDestination`. On iPadOS 26 and later the sidebar picks up the Liquid Glass style automatically.
- Android: `NavigationSuiteScaffold` and `ListDetailPaneScaffold` from `androidx.compose.material3.adaptive`, laid out by `WindowSizeClass` (compact, medium, expanded). Sidebar is a `PermanentNavigationDrawer` at expanded and a `ModalNavigationDrawer` at medium and compact. Context menu is a `DropdownMenu` on long press and on right-click (`Modifier.onClick` with `PointerButton.Secondary`). Drag and drop with `Modifier.dragAndDropSource` and `dragAndDropTarget`.
- HarmonyOS: `SideBarContainer` (`SideBarContainerType.Embed` on tablets, `Overlay` on phones) containing a `Navigation` in `NavigationMode.Auto` (split on wide screens, stack on narrow ones). Responsive grid with `GridRow`/`GridCol` and the sm, md, lg breakpoints. Context menu with `bindContextMenu` (long press and right-click). Drag and drop with `onDragStart`/`onDrop` and UDMF (`@ohos.data.unifiedDataChannel`).

**Done when:**
- The library opens within 1 second (cold start to first interaction) with 5,000 notes on a reference tablet from PLT-02.
- Scrolling a folder of 10,000 items holds at least 60 fps (120 fps on ProMotion), measured with Instruments, Macrobenchmark (`FrameTimingMetric`) and DevEco Profiler.
- Every action from step 7 is also reachable without long press, from the keyboard (UI-18) and as screen reader actions (UI-20).
- The layout holds at every window width from 320 pt to 1366 pt, tested in Split View, Stage Manager, Android multi-window and HarmonyOS floating windows.

### UI-02 Editor screens

**Goal:** each note type has its own editor, but every editor has the same structure, so there is one pattern to learn. Based on Goodnotes (handwriting), Obsidian and Niman (markdown), Notability (PDF), Niman and StarNote (ePub).
**Milestone:** M1 (handwriting), M2 (markdown), M3 (PDF, ePub), M4 (whiteboard)

**Behavior**
1. Every editor has four zones: the title bar, the toolbar (tools, see UI-04), the canvas or text, and an optional inspector on the trailing side. The title bar is the same in every editor: Back and the document panel button on the leading side, then the context line (folder, page or chapter) above the document title. On the trailing side, in this order: undo, redo, the editor's own tools (mode or pen toggle, insert, search, bookmark, info), share, more.
   - The document panel opens on the leading side, with tabs in this order where they apply: Contents or Outline, Pages, Bookmarks, Notes.
   - Info opens on the trailing side with the same layout in every editor: properties, tags, details (including sync), file path.
   - Pen-based editors share one floating pen tray: ballpoint, fountain pen, pencil, highlighter, eraser, lasso, one editor-specific slot (ruler in notebooks, excerpt pen in PDFs), your colors and the color wheel. Players and other bars never shrink the tray; an audio player sits under the title bar.
   - Every selection menu (lasso, text, transcript) offers "Make flashcard", which opens the card maker (LRN in 06).
2. Tap the title to rename. The title bar also shows this file's sync status when something is wrong.
   More (⋯) in a notebook fits without scrolling (#174, flow 2 `e2-more`): the page (Find in notebook, Bookmark this page, Add page, Page overview, Change paper…), how you work (Recordings and transcript, Read mode, Summarize and Ask, Focus mode, Draw with finger), the notebook (Notebook settings, Info, Version history, Share where the bar has no room, Export…, Lock now) and Delete page last in the danger color. Rows are 44 pt (48 dp on Android), in two columns on a window 700 pt or wider. On a phone More is a sheet of the same groups as cards (`e2-phone-more`), where Record and the study rows of the bar also live. The page's own settings (lock, read mode, Linked from, live math) are in the page menu, which opens by holding a page.
3. Inspector tabs per editor:
   - Handwriting: pages (thumbnails), layers, bookmarks, audio recordings.
   - Markdown: outline (headings), backlinks, outgoing links, properties (YAML), tags.
   - PDF: pages, document outline, annotations, bookmarks.
   - ePub: contents, highlights, notes, reading settings (font size, line spacing, margins).
   - Whiteboard: objects, layers, minimap.
4. Handwriting: the page fills the width. Scrolling is vertical (default) or horizontal by page. Only the pen draws; fingers scroll and zoom (see 01).
5. Markdown: two views, source and reading/WYSIWYG, toggled from the title bar or with ⌘E. On a wide tablet you can show both side by side. A formatting bar above the keyboard offers bold, italic, heading, list, task, link, wikilink, code, math and handwriting block.
6. PDF: continuous or single-page scrolling. Pen and highlighter work directly on the page. Select text with a finger, or with the pen in selection mode.
7. ePub: reflowable text, paginated or scrolling. Highlight by selecting text. Handwrite in the margin through a pull-out note panel.
8. Focus mode: tap the focus icon or press ⌃⌘F. Sidebar, inspector and title bar disappear. Two-finger tap on the edge or Esc brings them back.
9. On a phone, inspectors become a bottom sheet.

**Settings:**
- `ui.editor.inspectorDefault`: inspector open or closed by default. Default closed.
- `md.defaultView`: source or WYSIWYG. Default WYSIWYG.
- Page flow (vertical or horizontal, default vertical) is a notebook setting that syncs, in Notebook settings (PAG-09).
- `doc.pdf.layout`: continuous or single page. Default continuous.
- `ui.editor.showTitleBarInFocus`: show the title bar in focus mode. Default off.

**Edge cases:**
- File can't be opened (corrupt, unknown format version): the editor opens it read-only with a banner, or shows an error state with "View as text" and "Restore an earlier version" (UI-17).
- Very large file (2,000-page PDF, 50 MB markdown): show the first page or screen right away and load the rest in the background, with a progress bar in the title bar.
- File moved to trash on another device while you edit: banner "This note was moved to the trash on another device" with "Restore" and "Close".
- Offline: no difference apart from the sync indicator.
- RTL: title bar and inspector mirror. Handwritten page content never mirrors. Markdown paragraphs each get their own direction (UI-08).

**Data:** the editor writes nothing of its own. Last page, scroll position and zoom per file travel through the core as "resume where you left off" (08). The open inspector tab and view mode are local to the device.

**Platform notes**
- iPad: editors in SwiftUI. The ink canvas is a `UIViewRepresentable` wrapping a Metal view (`MTKView`). Markdown source uses TextKit 2 (`UITextView` with `NSTextLayoutManager`). PDF uses PDFKit (`PDFView`). Inspector via `.inspector(isPresented:)` (iPadOS 17+). Formatting bar via `inputAccessoryView` or `.toolbar { ToolbarItemGroup(placement: .keyboard) }`.
- Android: editors in Compose. The ink canvas is an `AndroidView` using `androidx.ink` and `CanvasFrontBufferedRenderer` (androidx.graphics). Markdown source uses `BasicTextField` with `TextFieldState`. PDF via pdfium in the core or `PdfRenderer`. Inspector as a `SupportingPane` in `SupportingPaneScaffold`, or a `ModalBottomSheet` at compact width.
- HarmonyOS: editors in ArkUI. The ink canvas is an `XComponent` with native rendering. Markdown source uses `RichEditor` or `TextArea`. PDF uses PDF Kit (`PdfView`). Inspector as a side panel in `Navigation`, or `bindSheet` on phones.

**Done when:**
- Switching between source and WYSIWYG takes under 100 ms for a 1 MB file.
- A 500-page PDF shows its first page within 500 ms of opening.
- The four zones from step 1 are in the same place in all five editors (checked with per-editor screenshots in the UI tests).
- Focus mode toggles by touch, keyboard and screen reader.

### UI-03 Settings

**Goal:** every option in one predictable place, grouped the way users expect on their platform.
**Milestone:** M0 (skeleton), extended in each later milestone

**Behavior**
1. Open settings from the gear at the bottom of the sidebar, or with ⌘, (comma).
2. Groups, in this order: General (language, startup, resume where you left off), Appearance (theme, eye comfort, e-ink, text size), Pen and handwriting, Toolbar, Gestures and keyboard, Markdown, PDF and ePub, Audio and AI, Study, Sync and devices, Backup and export, Privacy (app lock), Accessibility, About Inkstead (version, licenses, source code, diagnostics).
3. A search field sits at the top and also matches synonyms ("dark" finds Theme).
4. Changes apply immediately. There is no Save button.
5. Each setting carries a small label saying whether it follows you (synced) or applies to this device only.
6. Settings with big consequences (switching library, turning sync off) ask for confirmation.
7. The Accessibility group repeats options that also live elsewhere (text size, contrast, motion, gestures) so you can find them in one place.

**Settings:** not applicable (this is the screen itself). Each group has a "Restore defaults" button.

**Edge cases:**
- A setting changes on another device while the screen is open: the value updates without animation under reduced motion, with a brief highlight otherwise.
- A setting that works differently per platform (for example squeeze on Apple Pencil Pro): show it only where the hardware supports it, with the equivalent option on other platforms (PLT-03 in 10).
- RTL: switches sit on the trailing side, which is the left.

**Data:** synced settings in the synced `settings` document (SYN-10), local ones in platform storage (see the rules above). If a newer app version wrote a key this version doesn't know, the core leaves the value alone.

**Platform notes**
- iPad: SwiftUI `Form` inside a `NavigationSplitView` (groups on the left, details on the right), search with `.searchable`. A link to the app's page in system Settings via `UIApplication.openSettingsURLString` for permissions.
- Android: Compose screen with Material 3 lists (`ListItem`, `Switch`), two panes via `ListDetailPaneScaffold` on wide screens. Per-app language through the system page (`Settings.ACTION_APP_LOCALE_SETTINGS`, Android 13+).
- HarmonyOS: `Navigation` with one `NavDestination` per group, lists with `List` and `ListItemGroup`, switches with `Toggle`, search with `Search`.

**Done when:**
- Every setting in this spec (01 through 10) is in exactly one group and can be found by search.
- Every setting is labeled "follows you" or "this device only".
- A change on device A shows up on device B within 2 seconds (with live sync).

---

## Toolbar

### UI-04 Toolbar position and shape

**Goal:** put the pen tray where you want it, docked to an edge or floating, so your hand doesn't cover it and the page stays clear. Based on Goodnotes (docked top), Noteful (floating) and StarNote (side toolbar).
**Milestone:** M1 (docked bottom), M9 (floating, sides)

**Behavior**
1. By default the pen tray is docked at the bottom centre of the canvas.
2. In settings, or by long-pressing the tray handle, pick docked top, bottom, left or right, or floating.
3. Drag the tray by its handle. When you let go within 48 pt (48 dp on Android) of a canvas edge, it docks to the nearest edge; on a tie the bottom wins, then top, left and right. Anywhere else it floats where you let go, moved just enough to stay fully on the canvas. The core decides where it lands (`toolbar_snap`), so all apps agree; the app animates the move with the quick motion token, and jumps without motion under reduced motion and in e-ink mode.
4. A toolbar docked left or right is vertical; buttons and their order rotate with it.
5. Collapse: tap the handle. The toolbar shrinks to a small round button showing the active tool. Tap to expand.
6. When the toolbar doesn't fit (narrow window), the least-used items move into a "More" menu, dropped in the UI-05 order from last to first.
7. While you write, a floating toolbar fades to 40% opacity when the pen comes within 40 pt (on iPad also while hovering), so you can write "under" it.

**Settings:**
- `ui.toolbar.position`: top, bottom, left, right, or floating with a place. Default bottom. Stored separately per device class (`ui.toolbar.position.tablet`, `ui.toolbar.position.phone`), because phones have different room; never per notebook. A floating tray's place is the centre of the tray as a fraction (0 to 1) of the canvas width and height, so it keeps its place when the screen rotates or the window changes size.
- `ui.toolbar.autoDim`: fade when the pen approaches. Default on.
- `ui.toolbar.size`: normal or compact. Default normal.

**Edge cases:**
- Window shrinks (Split View) or the screen rotates: a floating tray keeps its fractional place and is pulled back so it stays fully on the canvas. A docked side tray moves to the top when width drops below 500 pt.
- Phone: docked bottom by default (thumb reach). Left and right aren't offered on phones.
- Keyboard appears in markdown: a docked top toolbar stays; a floating one moves above the keyboard.
- RTL: a horizontal tray reverses button order. Left and right stay physical left and right and never mirror (UI-06).
- Older app versions: they know top, left, right and "floating" (their bottom-centre tray). They read bottom, an unknown value and a floating tray's place as that bottom-centre tray. A layout they saved with "floating" reads as bottom in newer apps.
- E-ink mode: no fading, no shadows (UI-10).

**Data:** `ui.toolbar.*` in the synced `settings` document (SYN-10), with a sub-key per device class (`tablet`, `phone`). It syncs, so a new tablet gets the same tray in the same place. The position is JSON such as `{"position":"left"}` or `{"position":"floating","x":0.25,"y":0.8}`; damaged or unknown values read as bottom. Because the place is a fraction of the canvas, not pixels, it syncs between screens of different sizes.

**Platform notes**
- iPad: a custom SwiftUI view above the canvas, not `UIToolbar` (it can't float). Dragging with `DragGesture`. Hover detection with `.onContinuousHover` and `UIHoverGestureRecognizer` (zOffset on iPadOS 16.1+). On iPadOS 26 use Liquid Glass via `.glassEffect()` where available, otherwise `.regularMaterial`.
- Android: custom Compose component with `Modifier.draggable2D` or `pointerInput { detectDragGestures }`. Styled after the Material 3 floating toolbar (`HorizontalFloatingToolbar`/`VerticalFloatingToolbar` in Material 3 Expressive once stable). Hover via `Modifier.pointerInput` with `PointerEventType.Enter` and stylus hover (`MotionEvent.ACTION_HOVER_MOVE`).
- HarmonyOS: custom ArkUI component in a `Stack` above the `XComponent`, dragged with `PanGesture`. Hover via `onHover`, plus the pen distance value when the system provides it.

**Done when:**
- All five positions work in landscape and portrait with no buttons off screen.
- A dropped tray settles within 200 ms of release (immediately under reduced motion and in e-ink mode).
- After pairing a new device, the tray position matches the old device of the same class.
- In no position does the toolbar cover more than 8% of the canvas on an 11-inch tablet.

### UI-05 Customizable toolbar

**Goal:** choose which tools are in the toolbar and in what order. Based on Goodnotes and Noteful.
**Milestone:** M9 (fixed default set from M1)

**Behavior**
1. Choose **Customize toolbar** from the toolbar's "More" menu, or go to Settings > Toolbar.
2. A sheet opens with two parts: In the toolbar (current order) and Available (all tools and actions).
3. Drag items between and within the lists. With a keyboard or screen reader, select an item and choose Move up, Move down, Add or Remove.
4. Available items: pen presets from the pen box, eraser, lasso, highlighter, shapes, ruler, tape, laser pointer, text box, image, sticker, undo, redo, add page, record audio, Excerpt Pen, search, separator.
5. Each editor type has its own layout: handwriting, PDF, ePub and whiteboard. Markdown has its own formatting bar, customized the same way.
6. **Reset** restores the default layout.
7. The real toolbar updates live while you edit the layout.

**Settings:**
- `ui.toolbar.items.<editor>`: ordered list of item IDs. Default per editor is 10 items (pen 1, pen 2, highlighter, eraser, lasso, shapes, text box, image, undo, redo).
- `ui.toolbar.showLabels`: labels under icons. Default off; turns on automatically at the largest text sizes when there's room.

**Edge cases:**
- Empty toolbar: not allowed. At least one item stays, and "More" can't be removed.
- An item added by a newer version that an older app doesn't know: the older app skips it but keeps it in the list.
- Items that need platform-specific hardware (for example a "squeeze palette"): per the rule in PLT-03, no such item exists. The feature is called Quick palette and is available everywhere.
- RTL: the editing list runs top to bottom, so nothing mirrors. In the toolbar itself the first item sits on the leading side (right).

**Data:** `ui.toolbar.items.<editor>` is a list of stable item IDs (for example `tool.pen.preset.3`, `action.undo`) in the synced `settings` document (SYN-10). It syncs as a CRDT list (`Y.Array`), so concurrent edits on two devices merge cleanly.

**Platform notes**
- iPad: `List` with `.onMove` in `EditMode`, plus dragging from Available with `.draggable`. Screen reader actions via `.accessibilityAction(named:)`.
- Android: `LazyColumn` with draggable items (`Modifier.draggable`, or the Compose Foundation reorder API once stable). Screen reader actions via `semantics { customActions = … }`.
- HarmonyOS: `List` with `editMode(true)` and `onItemMove`, or `ListItem` with `onDragStart`. Screen reader actions via `accessibilityText` and dedicated buttons.

**Done when:**
- A user can add, move and remove an item in under 30 seconds (usability test with 5 people, median).
- Customizing works fully with only a keyboard, and fully with only a screen reader.
- A layout made on iPad is identical on Android and HarmonyOS after sync.

### UI-06 Left- and right-handed use

**Goal:** left-handed users get the same comfortable layout as right-handed users. Your hand should never cover what you need.
**Milestone:** M1 (palm rejection and direction), M9 (full panel mirroring)

**Behavior**
1. On first launch onboarding asks "Which hand do you write with?" (UI-15). Skipping means right.
2. Right-handed: inspectors and floating panels open on the left or trailing side (not under your hand), pen pop-ups appear above and to the left of the pen tip, and the color picker slides in from the left.
3. Left-handed: all of the above mirrors physically. Pop-ups appear above and to the right of the tip.
4. Palm rejection uses handedness to predict where the hand rests (01).
5. Handedness is physical and independent of text direction. A right-handed Arabic user also gets pop-ups on the left.
6. The pen tray's left and right docks (UI-04) are physical too: a tray docked left stays on the left in Arabic, so it follows the writing hand, not the reading direction. Its position is synced per device class (tablet, phone), not per notebook, and defaults to the bottom dock.

**Settings:**
- `ui.handedness`: right or left. Default right, or the system value if one exists (Apple Pencil settings have none; Android and HarmonyOS usually don't either).
- `ui.handedness.mirrorInspector`: put the inspector on the other side. Default on.

**Edge cases:**
- Switching hands mid-session applies immediately, no restart.
- Phone: only pop-up placement changes; the layout stays.
- RTL plus left-handed: the inspector goes on the leading side (right in RTL), because the hand is on the left. Physical wins over logical, on purpose.

**Data:** `ui.handedness` in the synced `settings` document (SYN-10). It syncs, since it belongs to the person, not the device.

**Platform notes**
- iPad: place with SwiftUI `alignment` using physical `.left`/`.right` (not `.leading`/`.trailing`), with a local `.environment(\.layoutDirection, …)` where needed. Popovers set `arrowEdge` from handedness.
- Android: for handedness-dependent elements, replace `Alignment.CenterStart` with `AbsoluteAlignment.Left`/`Right`.
- HarmonyOS: for handedness-dependent elements, use `alignRules` with `left`/`right` instead of `start`/`end`; `bindPopup` with `placement` based on handedness.

**Done when:**
- In left-handed mode no pop-up or panel covers the area between pen tip and hand (test: screen recording with the hand at 12 fixed positions, zero overlap).
- Changing handedness updates the layout within 1 frame without restart.
- All four combinations of RTL/LTR and left/right are covered by UI tests.

---

## Appearance and language

### UI-07 Themes: light, dark, paper

**Goal:** the app fits your surroundings and taste: light, dark, or a warm paper theme. Based on Goodnotes and Noteful (light and dark) and StarNote (paper feel).
**Milestone:** M2 (light and dark), M9 (paper)

**Behavior**
1. Choose System (follows the device's light/dark setting), Light, Dark or Paper.
2. Light and Dark use the platform's surface colors with the Inkstead accent.
3. Paper is a warm light theme: off-white surfaces, slightly brown text, no pure white and no pure black. It's meant for long reading and writing sessions.
4. Page color is separate from the theme. Settings › Appearance › **Pages in dark theme** offers Keep light (the default: pages stay white, ink exactly as written) or Dark (Ali, 2026-11-27, A8-3; the stored values stay paper and tinted).
5. With Tinted, the page turns dark gray, template lines get a matching lighter tone, neutral ink is shown light, colored ink is lifted to at least 5:1 against the page and highlighters are dimmed. This is display only: the stored color doesn't change, and export, print and share always use the real colors. The exact rules are in `design/dark-pages.md`.
6. In dark theme, PDFs can be shown inverted ("Dark PDF"); images inside the PDF stay normal. Dark PDF is on by default when pages are Tinted and off with Paper, and can be changed either way.
7. Markdown follows the theme completely.
8. Switching is immediate with a short transition (none under reduced motion).

**Settings:**
- `ui.theme`: system, light, dark, paper. Default system.
- `ui.theme.darkPages`: paper, tinted. Default paper.
- `ui.theme.darkPdf`: dark PDF. Default follows `darkPages` (on with tinted).
- `ui.theme.scheduleDark`: paper by day and dark at night, following the system. Default off.

**Edge cases:**
- An ink color that would vanish on a tinted page (black on dark gray): the display transform keeps at least 5:1 contrast with the page. White ink is shown near-white with a thin dark outline so it stays visible.
- Highlighter on a tinted page: not inverted, but dimmed. Typed text on a dimmed highlight is shown in the light ink color so it keeps 4.5:1.
- Different theme on another device: the theme syncs, but System means each device's own system setting.
- E-ink mode overrides the theme (UI-10).

**Data:** `ui.theme*` in the synced `settings` document (SYN-10), synced. Ink colors in `.inkj` never change; the transform is display only.

**Platform notes**
- iPad: `@Environment(\.colorScheme)` and `.preferredColorScheme(_:)` for forced light or dark. Colors are named colors in the asset catalog with Any, Dark and High Contrast variants, generated from the tokens (UI-25). Paper is its own token set on a light base. The Metal renderer applies the color transform in the fragment shader.
- Android: `MaterialTheme` with three `ColorScheme`s (light, dark, paper) from the tokens. `isSystemInDarkTheme()` for System. `AppCompatDelegate.setDefaultNightMode` or `UiModeManager.setApplicationNightMode` (Android 12+) to force a mode. The ink renderer applies the transform through a `ColorFilter`/shader.
- HarmonyOS: color resources in `resources/base/element/color.json` and `resources/dark/element/color.json`. Force a mode with `applicationContext.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK)`. Paper is a custom theme through `ThemeControl` or `WithTheme` (API 12+).

**Done when:**
- Every screen is checked in all four themes with snapshot tests (iPad: swift-snapshot-testing; Android: Roborazzi or Paparazzi; HarmonyOS: screenshots via arkxtest).
- All text meets at least WCAG 2.2 AA in every theme (4.5:1; 3:1 for large text and UI elements), checked automatically on the tokens.
- Exporting a note created in dark theme with tinted pages is byte-identical to exporting it in light theme.

### UI-08 Languages and right-to-left

**Goal:** Inkstead works fully in Dutch, English and Arabic. In Arabic the whole interface mirrors to right-to-left with no rough edges. Based on Notability 16.13.1 and Obsidian 1.14 (RTL support).
**Milestone:** M2 (all three languages and RTL), then with every new feature

**Behavior**
1. The app follows the system language. You can pick a different language for the app in the system's per-app language setting, or through Settings > General > Language (which opens that system page where possible).
2. Supported: Dutch (`nl`), English (`en`, also the fallback), Arabic (`ar`).
3. In Arabic the interface mirrors: sidebar on the right, back arrow points right, toolbar order reversed, inspector on the left, scroll bars on the left, swipe actions reversed.
4. What does not mirror:
   - the content of a handwritten page, a PDF or an image;
   - media controls (play, rewind, audio timeline), which Material and the HIG keep left-to-right;
   - clocks, charts with a time axis, code blocks, math;
   - icons without direction (search, settings, star).
5. Markdown and text get a direction per paragraph via the Unicode bidi algorithm (UAX #9): the first strong character decides. An Arabic paragraph in an English note aligns right; an English line of code in an Arabic note stays left. Bullets and checkboxes sit on the leading side of their own paragraph.
6. Page direction of a notebook: each notebook has a binding direction. New notebooks take it from the app language (right-bound in Arabic). In a right-bound notebook, page 1 is on the right in the page overview and you swipe right for the next page. ePub follows `page-progression-direction` in the OPF file. PDF follows the document's `/Direction` preference, or the setting if there is none.
7. Numbers in the interface follow the system locale's digit setting (Western or Eastern Arabic digits). The app never changes digits in content.
8. Dates and times are formatted with the system formatters, never assembled by hand.
9. Plurals follow CLDR rules. Arabic has six forms (zero, one, two, few, many, other), and every string with a number has all six.
10. Font: the system font for the interface. Arabic text gets 1.25 times the Latin line height so diacritics (tashkeel) don't collide.

**Settings:**
- App language: through the system (per-app language). Default is the system language.
- `ink.book.direction` per notebook: ltr or rtl. Default set from the app language at creation.
- `md.paragraphDirection`: automatic, always ltr, always rtl. Default automatic.

**Edge cases:**
- Missing translation: fall back to English, never show a key name. CI fails a release build if any key is missing in `nl` or `ar`.
- Long Dutch words ("synchronisatie-instellingen"): text may hyphenate (`hyphens`) or wrap to two lines. Never truncate without "…" and a tooltip.
- Mixed direction in one line (Arabic with an English file name): wrap inserted names in Unicode isolates (U+2068 FSI … U+2069 PDI) so punctuation doesn't jump.
- Arabic file names and wikilinks just work; the core treats them as NFC-normalized UTF-8 (07).
- Shortcuts with an Arabic keyboard: ⌘Z stays ⌘Z because shortcuts bind to the physical key (UI-18).
- Arrow keys for paging follow the binding direction: in a right-bound notebook ← goes to the next page.
- Sync between an Arabic and a Dutch device: a language chosen in the app syncs (SYN-10) but can be overridden per device. If you follow the system language, each device uses its own.

**Data:**
- Translations use each platform's own format: String Catalog (`.xcstrings`) on iPad, `res/values-*/strings.xml` and `plurals` on Android, `resources/<lang>/element/string.json` and `plural.json` on HarmonyOS.
- Source of truth: one source file set in the repository (`i18n/` in ICU MessageFormat), from which a script generates the three formats. Translators work in one tool (Q-UI-5).
- Binding direction: field `direction` (`"ltr"` or `"rtl"`) in the notebook's `book.json` (PAG-24 in 02). Syncs.

**Platform notes**
- iPad: String Catalogs with plural variations. Mirroring comes from SwiftUI and `semanticContentAttribute`; use `.flipsForRightToLeftLayoutDirection(true)` for custom directional icons. SF Symbols pick mirrored variants where appropriate. Per-app language appears in iOS Settings automatically once the app supports the language. Test with the "Right-to-Left Pseudolanguage" and "Double-Length Pseudolanguage" scheme options in Xcode. Paragraph direction in TextKit with `NSWritingDirection.natural`.
- Android: `android:supportsRtl="true"`; Compose mirrors through `LocalLayoutDirection`. Directional icons via `autoMirrored` (Material Symbols `Icons.AutoMirrored`). Per-app language with `LocaleManager` and `locales_config.xml` (Android 13+), and `AppCompatDelegate.setApplicationLocales` on older versions. Pseudolocales `en-XA` and `ar-XB` in debug builds (`pseudoLocalesEnabled true`). Bidi with `TextDirectionHeuristics.FIRSTSTRONG_LTR`, and `BidiFormatter` for inserted names. Plurals with `pluralStringResource`.
- HarmonyOS: resource folders `resources/en_US`, `resources/nl_NL`, `resources/ar` (plus `base` as fallback). Mirroring with `direction(Direction.Auto)` on the root; ArkUI mirrors components that use `start`/`end` rules. Check direction with `i18n.isRTL()` from `@ohos.i18n`. Per-app language with `i18n.System.setAppPreferredLanguage` (API 11+). Plurals with `getPluralStringValue`/`getIntPluralStringValueSync`.

**Done when:**
- 100% of interface strings are translated in `nl`, `en` and `ar` in every release (CI check).
- Every string with a number has all Arabic plural forms (CI check on the source files).
- Snapshot tests of all main screens in `ar` show full mirroring, and a native speaker's manual check each milestone finds zero mirroring errors against the lists in steps 3 and 4.
- A markdown test file mixing Arabic, Dutch and code paragraphs (`core/tests/fixtures/bidi.md`) aligns identically on all three platforms (screenshot comparison).
- No text is truncated with the double-length pseudolanguage on an 11-inch tablet in portrait.

### UI-09 Eye comfort mode

**Goal:** less eye strain during long reading and writing, especially in the evening. Based on StarNote.
**Milestone:** M9

**Behavior**
1. Turn on Eye comfort in Settings > Appearance, from a quick toggle in the editor's "More" menu, or on a schedule.
2. The app lays a warm tint over the interface and pages: less blue light, slightly dimmer whites. Strength is adjustable.
3. In dark theme the mode also tones down bright accent colors and turns pure white text into light gray.
4. Optional break reminder following the 20-20-20 rule: every 20 minutes, a gentle notification to look away for 20 seconds. Default off.
5. Stored colors don't change, and export is unaffected.
6. If the system's own filter is already on (Night Shift on iPad, Bedtime mode/Night Light on Android, Eye Comfort on HarmonyOS), the app points that out so you don't filter twice.

**Settings:**
- `ui.eyeComfort.enabled`: on, off, scheduled. Default off.
- `ui.eyeComfort.strength`: 0 to 100%. Default 40%.
- `ui.eyeComfort.schedule`: sunset to sunrise (from the system time zone, no location) or custom times. Default 21:00 to 07:00.
- `ui.eyeComfort.breakReminder`: on or off. Default off.

**Edge cases:**
- Picking a color with the mode on: the color picker warns "Colors look warmer because eye comfort is on" and offers to turn it off temporarily.
- E-ink mode: not needed there, so it's off.
- Screenshots include the tint (it's in the app layer). Exports don't.

**Data:** `ui.eyeComfort.*` in the synced `settings` document (SYN-10). The schedule syncs; the current on/off state is local, because your phone shouldn't turn orange just because your tablet did.

**Platform notes**
- iPad: a color matrix on the root view (`.colorMultiply` with a warm tint in SwiftUI) and the same matrix in the Metal shader. Notifications through `UNUserNotificationCenter`. Night Shift state can't be read, so the app only shows a general hint.
- Android: a `ColorMatrixColorFilter` via `Modifier.graphicsLayer { renderEffect = … }` (API 31+), or a translucent overlay (`drawWithContent`) on API 29 and 30. Notifications through `NotificationManagerCompat`.
- HarmonyOS: an overlay with `blendMode` or a `ColorFilter` on the root `Stack`. Notifications through `@ohos.notificationManager`.

**Done when:**
- At 40% strength, blue drops by at least 25% (measured as the mean B value of a white screen in an app-layer screenshot).
- Body text contrast stays at least 4.5:1 at every strength.
- Toggling the mode has no effect on exported files (byte comparison).

### UI-10 E-ink mode

**Goal:** Inkstead works well on e-ink tablets such as BOOX and Huawei MatePad Paper: no smearing, no slow animations, crisp lines. Based on StarNote (BOOX).
**Milestone:** M9

**Behavior**
1. The app recognizes known e-ink devices by manufacturer and model (for example `Build.MANUFACTURER` "ONYX") and offers on first launch: "This looks like an e-ink screen. Turn on e-ink mode?". You can always turn it on by hand.
2. In e-ink mode:
   - all animations and transitions are off;
   - no shadows, translucency or gradients;
   - only black, white and at most four grays; the accent color becomes black with an underline or outline;
   - thicker dividers and borders (at least 1.5 dp);
   - scrolling moves a full screen at a time (paging) instead of smoothly, with large previous and next buttons;
   - no toolbar fading and no pulsing indicators; sync status is a static icon;
   - optionally, ink colors display as grays with distinct line patterns for colors that differ a lot.
3. A **Refresh screen** button in the toolbar does a full refresh to clear ghosting.
4. On BOOX the app uses the device's fast writing mode for low ink latency when available (Q-UI-8).
5. On color e-ink (Kaleido) ink colors are kept, using saturated variants.

**Settings:**
- `ui.eink.enabled`: on or off. Default on after confirmation when a device is recognized, otherwise off.
- `ui.eink.paging`: paging or scrolling. Default paging.
- `ui.eink.grayscaleInk`: show colors as patterned grays. Default off on color e-ink, on for black and white.
- `ui.eink.autoRefreshEvery`: full refresh every N page turns. Default 10.

**Edge cases:**
- Video and picture-in-picture are disabled in e-ink mode, with an explanation.
- Theme and eye comfort are ignored while e-ink mode is on and come back when you turn it off.
- Unrecognized device: turn it on by hand; the app won't ask again.
- RTL: paging buttons follow the binding direction.

**Data:** `ui.eink.*` is local to the device and doesn't sync. Your color tablet shouldn't suddenly go gray.

**Platform notes**
- iPad: there are no e-ink iPads. The setting still exists for users who want the calmest possible UI, without detection and without the refresh button.
- Android: detection via `Build.MANUFACTURER`/`Build.MODEL` against a list in the app. Animations off by setting our own `MotionDurationScale` to 0. Optionally the Onyx SDK (`onyxsdk-device` for `EpdController` refresh modes, `onyxsdk-pen` for `TouchHelper` raw drawing) in a separate build variant (Q-UI-8). Huawei MatePad Paper running Android-compatible HarmonyOS 2/3 also falls under Android.
- HarmonyOS: HarmonyOS NEXT does not (yet) run on any e-ink tablet we know of. The setting exists anyway, as on iPad, so the feature set stays identical.

**Done when:**
- In e-ink mode no screen contains an animation longer than 0 ms (UI test that counts animations).
- On a BOOX reference tablet there is no distracting ghosting after 50 page turns (manual test with photos).
- All text and icons reach 7:1 contrast in e-ink mode.

---

## Windows and multitasking

### UI-11 Tabs

**Goal:** keep several notes open and switch quickly, like in a browser. Based on Goodnotes and StarNote (tabs) and Obsidian.
**Milestone:** M9

**Behavior**
1. Open a note in a new tab from the context menu, with ⌘T (empty tab with quick open), or with ⌘-tap or middle-click on an item.
2. The tab bar sits at the top of the editor, below the title bar. Each tab shows a type icon and title; the active one is highlighted.
3. Tap to switch, drag to reorder. Drag a tab to the screen edge to open it beside the current one (UI-12), or out of the window to make a new window (UI-13).
4. Close with the × (shown on hover or on the active tab), ⌘W, or a two-finger swipe down on the tab.
5. When tabs don't fit, the bar scrolls horizontally and a button lists all tabs.
6. Long press on a tab: pin (stays on the left and can't be closed by accident), close, close others, show in library.
7. Tabs survive an app restart.
8. Inactive tabs keep their state (page, zoom, scroll) but are unloaded from memory after 5 minutes. Returning reloads them, showing the thumbnail in the meantime.

**Settings:**
- `ui.tabs.enabled`: on or off. Default on for tablets, off for phones.
- `ui.tabs.restoreOnLaunch`: restore tabs at launch. Default on.
- `ui.tabs.openLinksIn`: open links in the current or a new tab. Default current; ⌘-tap opens a new tab.

**Edge cases:**
- The note in a tab is deleted (here or on another device): the tab shows "Deleted" with "Restore" and "Close".
- The same note in two tabs is allowed; both show the same content live (one CRDT document in memory).
- System memory pressure: the app first unloads inactive tab content, never the tabs themselves.
- Phone: no tab bar; a button opens a grid of tabs, like a mobile browser.
- RTL: tabs start on the right; dragging and pinning mirror.

**Data:** open tabs per window are local (a list of library-relative paths plus position). "Resume where you left off" (08) carries only the active tab to another device.

**Platform notes**
- iPad: custom SwiftUI tab bar (iPadOS has no system tab bar for documents inside an app). Restore with `@SceneStorage` and `NSUserActivity`. Memory pressure via `UIApplication.didReceiveMemoryWarningNotification`.
- Android: custom tab bar with Material 3 `PrimaryScrollableTabRow` or a custom `LazyRow`. Restore with `rememberSaveable` and local storage. Memory pressure via `ComponentCallbacks2.onTrimMemory`.
- HarmonyOS: custom tab bar using a horizontal `List` (the `Tabs` component is meant for fixed sections). Restore through `UIAbility.onSaveState` and local storage. Memory pressure via `onMemoryLevel` in the `AbilityStage`.

**Done when:**
- Switching between two loaded tabs takes under 100 ms; returning to an unloaded tab under 500 ms.
- With 20 open tabs (mixed PDF, handwriting and markdown) memory stays under 1 GB on a reference tablet.
- After a force quit and relaunch, tabs come back in the same order and position.

### UI-12 Two notes side by side

**Goal:** see two notes in one window: read a PDF while writing in your notebook, or keep a markdown summary next to a handwritten page. Based on Goodnotes and StarNote.
**Milestone:** M9

**Behavior**
1. Choose **Open side by side** from the context menu, drag a tab to the edge, or press ⌘\ (opens quick open for the second note).
2. The window splits into two panes with a movable divider. Default 50/50, with snap points at 33, 50 and 67%.
3. Each pane has its own toolbar and tabs. The active pane gets a 2 pt colored border (and a label for the screen reader).
4. Dragging between panes works: a lasso selection, a piece of text, an excerpt from a PDF (with source link, see 04), and an image embedded in a note. The image goes as the image file itself, so it also drops into other apps: on iPad drag the embed (`![[photo.png]]`) like any text; on Android and HarmonyOS hold the "Drag image" chip that the formatting bar shows while the caret is on an image embed. A notebook page makes the dropped image an image object; another note embeds a copy next to itself.
5. Swap panes with the button on the divider. Close a pane by dragging the divider to the edge or with its ×.
6. A **Top and bottom** option replaces side by side (useful on a tablet in portrait).
7. A **Scroll together** option for two versions of the same document (say, original and translation).

**Settings:**
- `ui.split.orientation`: side by side or top and bottom. Default side by side in landscape, top and bottom in portrait.
- `ui.split.syncScroll`: scroll together. Default off.

**Edge cases:**
- Window narrower than 700 pt: the second pane becomes an overlay you can swipe away. Phones don't get side by side; top and bottom works from 600 pt height.
- Pen with two panes: only the pane under the pen receives ink, and it becomes active automatically.
- The same note in both panes is allowed (for example page 1 and page 40 at once).
- RTL: the first pane is on the right.

**Data:** local per window (paths, ratio, orientation). Doesn't sync.

**Platform notes**
- iPad: custom split with SwiftUI `HStack`/`VStack` and a draggable divider (`HSplitView` exists only on macOS). Dragging between panes with `Transferable` and `.draggable`/`.dropDestination`.
- Android: custom split in Compose (`Row` with `Modifier.weight` and a draggable divider), or the `TwoPaneLayout` patterns from `material3.adaptive`. Dragging with `dragAndDropSource`/`dragAndDropTarget`.
- HarmonyOS: `RowSplit`/`ColumnSplit` (built-in draggable divider) or a custom `Row` with `PanGesture`. Dragging through UDMF.

**Done when:**
- Writing and scrolling in two notes side by side holds 60 fps in both panes (120 on ProMotion).
- Dragging a lasso selection from pane A to pane B takes under 3 actions and keeps color, width and pressure.
- Side by side works together with system Split View as long as the window is at least 700 pt wide.

### UI-13 System multi-window

**Goal:** Inkstead works with each platform's multitasking: Split View, Slide Over and Stage Manager on iPad, multi-window and freeform windows on Android, multi-window on HarmonyOS. Use Inkstead next to another app, or two Inkstead windows next to each other.
**Milestone:** M0 (window size and restore), M9 (multiple windows)

**Behavior**
1. The app adapts to any window width (UI-01). No locked orientation, and no minimum size beyond what the system requires.
2. New window from the context menu ("Open in new window"), with ⌘⌥N, or by dragging a tab out of the window.
3. Each window has its own tabs and panes. All windows share the same library and the same in-memory documents, so a change in one shows up in the other immediately.
4. Drag and drop between windows and apps: text, images, PDF pages and notes (as files) can go to other apps, and Inkstead imports whatever you drop into it.
5. After a restart, windows come back with their content (as far as the system supports it).
6. On an external display (Stage Manager, Samsung DeX, HarmonyOS projection) the window behaves like a desktop window: hover, right-click and shortcuts work.

**Settings:**
- `ui.windows.restore`: restore windows. Default on.

**Edge cases:**
- Very narrow window (Slide Over, 320 pt): compact phone layout.
- Two windows editing the same document: no conflict, it's one document in memory.
- Closing a window with unsaved ink can't happen. The core writes every edit immediately (08).
- Resizing faster than 16 ms per step (dragging the window): the editor pauses heavy relayout until the drag stops and shows a scaled thumbnail meanwhile.

**Data:** window state is local (per window: tabs, panes, position in the app). Doesn't sync.

**Platform notes**
- iPad: scenes via `WindowGroup` and `UIApplicationSupportsMultipleScenes = YES` in `Info.plist`. New window with `openWindow(value:)` or `UIApplication.requestSceneSessionActivation`. Restore with `NSUserActivity` and `@SceneStorage`. Stage Manager: free sizing, with `UIWindowScene.sizeRestrictions` only for a sensible minimum. Cross-app drag via `NSItemProvider`. On iPadOS 26 the app also works in the new freely resizable windowing system, with no extra code as long as the layout is responsive.
- Android: `android:resizeableActivity="true"` (default since API 24). New window with `Intent.FLAG_ACTIVITY_NEW_DOCUMENT | FLAG_ACTIVITY_MULTIPLE_TASK`, adjacent with `FLAG_ACTIVITY_LAUNCH_ADJACENT`. Jetpack WindowManager (`WindowInfoTracker`, `FoldingFeature`) for foldables. On Android 16, large screens ignore locked orientation and resize restrictions for apps targeting SDK 36; the app is already built for that. Desktop windowing (Android desktop windowing, Samsung DeX, ChromeOS) is tested. Cross-app drag via `View.startDragAndDrop` and `DragAndDropPermissions`.
- HarmonyOS: in `module.json5`, set `supportWindowMode: ["fullscreen", "split", "floating"]` per `UIAbility`. Multiple instances with `launchType: "specified"` and an `AbilityStage.onAcceptWant` that returns a key per document. Open in a floating or adjacent window with `StartOptions.windowMode`. Restore via `onSaveState` and the app recovery API (`appRecovery`). Cross-app drag through UDMF.

**Done when:**
- Tested at every system window size: iPad Split View 1/3, 1/2, 2/3, Slide Over and free-size Stage Manager; Android 50/50 and freeform; HarmonyOS split and floating.
- Two windows on the same document show a stroke in the other window within 1 frame.
- After a restart at least 2 windows come back with tabs and position (iPad and Android; HarmonyOS where the system offers restore).

### UI-14 Picture-in-picture

**Goal:** watch a video or listen to audio in a small floating window while taking notes. Based on Goodnotes and StarNote (video while studying).
**Milestone:** M9

**Behavior**
1. A video in the library (`.mp4`, `.mov`, and `.webm` where the platform supports it) or embedded in a note has a **Picture-in-picture** button.
2. Tap it and the video moves into a floating system window. Inkstead stays fully usable underneath.
3. The window has play/pause, skip back and forward 10 seconds, and close. Android and HarmonyOS add a **Timestamp** button; on iPad that button lives in the note's toolbar.
4. Timestamp inserts a link to that moment into the active note ("[[Lesson3.mp4#t=12:34]]"). Tapping the link jumps to it (see 05 for the time format).
5. Switching to another app keeps the video playing in picture-in-picture, if the system allows.
6. Web video in 1.0 means direct video files only (a URL to an `.mp4`). Pages like YouTube open in the browser (Q-UI-9).
7. In-app floating note: separate from system PiP, you can float a note as a small window over another note (a formula sheet, for example). This is an in-app panel, not a system feature.

**Settings:**
- `ui.pip.autoStart`: enter PiP automatically when leaving the video screen. Default on.
- `ui.pip.skipSeconds`: 5, 10, 15 or 30. Default 10.

**Edge cases:**
- Unsupported video format: message with "Open in another app".
- PiP disabled in system settings: the button is hidden and the help text explains why.
- E-ink mode: no PiP (UI-10).
- Audio without video: no PiP, but the mini player at the bottom of the screen (05).
- RTL: video controls stay left-to-right (media rule).

**Data:** videos are ordinary files in the library. Timestamp links are text in the note. Playback position per video syncs as "resume where you left off".

**Platform notes**
- iPad: `AVPlayerViewController` with `allowsPictureInPicturePlayback`, or a custom `AVPictureInPictureController`. `AVAudioSession` category `.playback` and the `audio` background mode in `Info.plist`. The in-app floating note is a SwiftUI overlay.
- Android: `Activity.enterPictureInPictureMode(PictureInPictureParams)` with `setAutoEnterEnabled(true)` (Android 12+), `setSourceRectHint`, and `RemoteAction`s for the buttons. `android:supportsPictureInPicture="true"` on a separate video activity so the note activity stays put. Playback with Media3 ExoPlayer.
- HarmonyOS: `@ohos.PiPWindow` with `PiPController` (`PiPTemplateType.VIDEO_PLAY`) and an `XComponent` as source. Playback with `AVPlayer` from `@ohos.multimedia.media`. The custom button uses the PiP control events (`on('controlPanelActionEvent')`).

**Done when:**
- Video in PiP keeps playing through 10 minutes of writing with no ink stutter (pen latency stays within the target from 01).
- A timestamp link jumps to the right second (±0.5 s) within 300 ms.
- PiP works on all three platforms with the same buttons (except the timestamp button's location on iPad, as described).

---

## Guidance and feedback

### UI-15 Onboarding

**Goal:** from install to writing within a minute, with the right library and, if you want it, sync. No account required.
**Milestone:** M2 (library choice), M2b (sync), M9 (polish)

**Behavior**
1. Welcome. One screen: logo, one line ("Your notes, by pen, in plain files"), and a **Get started** button. Language follows the system; a small language button opens the system picker.
2. Choose a library. Three options:
   - New library on this device (recommended). Default name "Inkstead".
   - Open an existing folder, such as an Obsidian vault or a folder in iCloud Drive or Google Drive.
   - Pair with another device: the library arrives through sync (jumps to step 4).
3. Hand and pen. "Which hand do you write with?" (left/right) and a scratch area to write in. The app shows whether the pen is recognized (pressure, tilt) and suggests a double-tap action. On a phone without a pen this step becomes "Write with your finger?" (on/off).
4. Sync (optional). Three options plus skip:
   - Pair with another device: show or scan a QR code (08).
   - Inkstead Sync: sign up for the hosted subscription.
   - Own server: enter an address or scan a QR code.
   - Later: clearly visible and the same size as the others.
5. Done. The library opens. A new library contains one sample notebook, "Welcome to Inkstead", with a short intro in handwriting and text. You can delete it.
6. Contextual tips afterwards: one at a time, only when you first meet a feature (for example "Tap with two fingers to undo" after your first erase). At most one tip per session. Can be turned off.
7. Onboarding can be restarted from Settings > General.

**Settings:**
- `ui.tips.enabled`: contextual tips. Default on.
- `ui.onboarding.completed`: local, internal.
- Create sample notebook: on for a new library, off for an existing folder.

**Edge cases:**
- User quits halfway: next launch resumes at the same step. After step 2 the app is already usable.
- Existing folder is huge (50,000 files): the library opens right away and indexing runs in the background with progress at the bottom of the sidebar.
- Folder permission denied: back to step 2 with an explanation. Never get stuck.
- No network during sync setup: "You can set up sync later", and the step is skipped without an error.
- QR scan without camera permission: show the code as text (an 8-character pairing code) instead.
- RTL: all screens mirror; the scratch page doesn't.
- Screen reader on: every step has a heading and a clear order; the scratch area can be skipped.

**Data:** the chosen library folder is stored as a bookmark with persistent access (PLT-04 in 10). Handedness in the synced `settings` document (SYN-10). Onboarding progress is local.

**Platform notes**
- iPad: SwiftUI steps in a `NavigationStack` presented as `.fullScreenCover`. Folder picking with `.fileImporter(allowedContentTypes: [.folder])` or `UIDocumentPickerViewController(forOpeningContentTypes: [.folder])`, then `startAccessingSecurityScopedResource()` and a bookmark via `bookmarkData(options: [])`. QR scanning with `DataScannerViewController` (VisionKit) or `AVCaptureMetadataOutput`.
- Android: Compose steps with `HorizontalPager` or navigation. Folder picking with `ActivityResultContracts.OpenDocumentTree()` and `contentResolver.takePersistableUriPermission(uri, FLAG_GRANT_READ_URI_PERMISSION or FLAG_GRANT_WRITE_URI_PERMISSION)`. QR scanning with CameraX and an open source decoder (ZXing core), no Google Play services.
- HarmonyOS: ArkUI steps with `Swiper` or `Navigation`. Folder picking with `picker.DocumentViewPicker` (folder selection where the API supports it) and persistent access via `fileShare.persistPermission` (permission `ohos.permission.FILE_ACCESS_PERSIST`). QR scanning with Scan Kit (`@kit.ScanKit`, `scanBarcode.startScanForResult`).

**Done when:**
- Median time from first launch to first stroke on the page is under 60 seconds (usability test with 8 people, no sync).
- Every step except the library choice can be skipped, and skipping takes one tap.
- Onboarding can be completed entirely with VoiceOver, TalkBack and the HarmonyOS screen reader.
- No onboarding screen asks for an email address or account unless you choose Inkstead Sync.

### UI-16 Empty states

**Goal:** an empty screen says what belongs there and what you can do now. Never a bare white area.
**Milestone:** M2 (basics), then per feature

**Behavior**
1. Every empty state has three parts: a simple illustration in the brand style (optional on small screens), one short sentence about what goes here, and at most two actions (one primary).
2. Fixed empty states (English copy; Dutch and Arabic come from the translation files):

| Location | Text | Primary action | Secondary action |
|---|---|---|---|
| Empty library | "Nothing here yet. Start writing." | New notebook | Import |
| Empty folder | "This folder is empty." | New in this folder | Move here |
| Recent | "Notes you open show up here." | None | None |
| Pinned | "Pin notes to see them here." | None | How? (tip) |
| Search, no results | "Nothing found for ‘…’." | Search whole library | Clear filters |
| Tags | "Use #tags in your notes." | None | None |
| Backlinks | "No notes link here yet." | None | None |
| Flashcards, nothing due | "All reviewed. Next round: tomorrow." | Extra practice | None |
| Trash | "The trash is empty." | None | None |
| Tasks (todo.txt) | "No tasks. Add one." | New task | None |
| Sync not set up | "Sync is off. Your notes are only on this device." | Set up sync | None |
| Audio recordings | "Record while you write." | Record | None |

3. For search, the empty state also says where it did not search yet (for example "Handwriting is still being indexed: 40%").
4. Empty states are not errors. Neutral tone, no red.

**Settings:** none.

**Edge cases:**
- Loading takes longer than 300 ms: show a loading skeleton first and only then an empty state. Never flash "empty" while data is still loading.
- Offline and empty right after pairing: "Waiting for your other device…" instead of "Empty".
- E-ink mode: no illustration, just text and buttons.
- RTL: directional illustrations (arrows) have a mirrored version.

**Data:** none. Copy lives in the translation files.

**Platform notes**
- iPad: `ContentUnavailableView` (iPadOS 17+) with custom label, description and actions; `ContentUnavailableView.search(text:)` for search.
- Android: custom Compose component following Material 3 (illustration, `Text` in `titleMedium`, `Button` and `TextButton`).
- HarmonyOS: custom ArkUI component following HarmonyOS Design (illustration, text, `Button` with `ButtonType.Capsule`).

**Done when:**
- All twelve states in the table exist on all three platforms in all three languages, covered by snapshot tests.
- No list shows an empty state while loading (UI test with a delayed core).
- A screen reader reads each empty state as one coherent message plus its buttons.

### UI-17 Error messages

**Goal:** when something goes wrong, you know what happened, whether you lost anything (almost never), and what to do. No cryptic codes on screen.
**Milestone:** M0 (error catalog in the core), then per feature

**Behavior**
1. Every error has a fixed code in the core, such as `SYNC-003`. The core returns a structured error (code, parameters, severity), and the app turns it into translated text.
2. Each message answers three things in plain language: what happened, whether anything was lost (usually "Your changes are safe on this device"), and what you can do (one button).
3. Four levels, lightest to heaviest:
   - Status: no message, just an icon. Example: offline.
   - Toast at the bottom, gone after 4 seconds (longer with a screen reader or on request): "Couldn't export. Try again".
   - Banner at the top that stays until resolved: "Inkstead can no longer open the folder ‘Study’. Grant access again".
   - Dialog, only when you must choose before continuing: "This note was made with a newer version of Inkstead. Open read-only or update the app?".
4. Every message has **Details**: code, time, technical text and a **Copy** button, so users can paste it into a bug report.
5. Common errors and responses:

| Code | Situation | Response |
|---|---|---|
| `LIB-001` | Lost access to library folder | Banner, "Grant access again" (opens the folder picker on the same folder) |
| `LIB-002` | Storage full | Banner, "Free up space" (shows largest files and cache) |
| `FMT-001` | File corrupt | Open what can be opened read-only; "Restore earlier version" button (07) |
| `FMT-002` | Newer format version | Dialog: read-only or update |
| `SYNC-001` | Server unreachable | Status icon; toast after 10 minutes; changes wait locally |
| `SYNC-003` | Key mismatch (E2E) | Banner, "Pair again" via QR |
| `SYNC-004` | Subscription expired | Banner, "Manage"; local work continues |
| `IMP-001` | Import failed | Toast with the reason ("PDF is password protected") |
| `AI-001` | Model not downloaded | Banner in the AI panel, "Download (420 MB)" |
| `PERM-001` | Microphone denied | Banner, "Open settings" |

6. Errors are logged locally (no note content) in a 1 MB ring buffer, viewable and shareable from Settings > About > Diagnostics (PLT-13 in 10).

**Settings:**
- `ui.errors.showDetails`: technical details expanded by default. Default off.

**Edge cases:**
- Many errors at once (100 files failing on import): one combined message, "12 of 100 files were not imported", with "View list".
- Repeating error: the same message at most once per 10 minutes.
- Error while writing with the pen: never a dialog that blocks the pen, only a banner.
- Offline: no network errors for actions that will happen later on their own.
- RTL: codes and technical text go in an LTR-isolated block.

**Data:** the error catalog lives in the core (`core/src/errors.rs`, with a stable name and parameters per code). Translated text per platform. The local log lives in the app cache, not in the library, and doesn't sync.

**Platform notes**
- iPad: toasts as a custom overlay (iPadOS has no system snackbar), banners as a view above the content, dialogs with `.alert` or `.confirmationDialog`. VoiceOver announcements via `AccessibilityNotification.Announcement`.
- Android: `SnackbarHost` with `SnackbarDuration.Long` or `Indefinite` (with action), banners per Material 3, dialogs with `AlertDialog`. Announcements with `LiveRegionMode.Polite` in semantics.
- HarmonyOS: toasts with `promptAction.showToast`, banners as a custom component, dialogs with `AlertDialog` or `promptAction.showDialog`. Announcements with `accessibility.sendAccessibilityEvent` (type `announceForAccessibility`) where available.

**Done when:**
- Every error code in the core has a translation in `nl`, `en` and `ar` and a defined level (CI check: the code lists in the core and in the translation files match).
- No error scenario in the table loses data (automated tests with fault injection in the core).
- Every message is read by the screen reader without moving focus.
- A test panel of 5 people can say what to do for every message in the table (4 of 5 correct).

---

## Input

### UI-18 Keyboard shortcuts

**Goal:** with a hardware keyboard (Magic Keyboard, Smart Keyboard, Bluetooth, Book Cover) you can work fast without touching the screen. Based on Obsidian's shortcuts and iPadOS and Android conventions.
**Milestone:** M2 (basics), M9 (complete)

**Behavior**
1. Default shortcuts follow the platform: ⌘ on iPad, Ctrl on Android and HarmonyOS. The letters are the same everywhere.
2. Shortcut overview: on iPad, hold ⌘ for the system overview. On Android, Meta + / shows the system overview (the app supplies its list). Everywhere, Ctrl/⌘ + / also opens an in-app overview.
3. Default set:

| Action | iPad | Android and HarmonyOS |
|---|---|---|
| New markdown note | ⌘N | Ctrl+N |
| New notebook | ⇧⌘N | Ctrl+Shift+N |
| New window | ⌥⌘N | Ctrl+Alt+N |
| Quick open (find file) | ⌘O | Ctrl+O |
| Command palette | ⌘P | Ctrl+P |
| Find in note | ⌘F | Ctrl+F |
| Search library | ⇧⌘F | Ctrl+Shift+F |
| Undo | ⌘Z | Ctrl+Z |
| Redo | ⇧⌘Z | Ctrl+Shift+Z and Ctrl+Y |
| New tab | ⌘T | Ctrl+T |
| Close tab | ⌘W | Ctrl+W |
| Next / previous tab | ⌃Tab / ⌃⇧Tab | Ctrl+Tab / Ctrl+Shift+Tab |
| Go to tab 1 to 9 | ⌘1 … ⌘9 | Ctrl+1 … Ctrl+9 |
| Open side by side | ⌘\ | Ctrl+\ |
| Show/hide sidebar | ⌃⌘S | Ctrl+Alt+S |
| Show/hide inspector | ⌥⌘I | Ctrl+Alt+I |
| Focus mode | ⌃⌘F | F11 or Ctrl+Alt+F |
| Settings | ⌘, | Ctrl+, |
| Toggle source / WYSIWYG | ⌘E | Ctrl+E |
| Bold / italic / link | ⌘B / ⌘I / ⌘K | Ctrl+B / Ctrl+I / Ctrl+K |
| Insert wikilink | ⌘L | Ctrl+L |
| Zoom in / out / fit | ⌘= / ⌘- / ⌘0 | Ctrl+= / Ctrl+- / Ctrl+0 |
| Next / previous page | → / ← or PageDown / PageUp | Same |
| New page after this one | ⌥⌘↓ | Ctrl+Alt+↓ |
| Start/stop voice note | ⇧⌘R | Ctrl+Shift+R |
| Shortcut overview | ⌘/ (and hold ⌘) | Ctrl+/ (and Meta+/) |

4. Single-key tools (only when the canvas has focus and no text field is active): P pen, M highlighter, E eraser, L lasso, S shapes, T text box, R ruler, 1 to 9 pen presets from the pen box. Holding Space gives a temporary hand tool (scroll with mouse or trackpad).
5. Esc closes menus, sheets and focus mode, in that order.
6. Tab and arrow keys move through the interface (full keyboard access, UI-24).
7. Custom shortcuts: read-only in 1.0; remapping comes after 1.0 (Q-UI-13).

**Settings:**
- `ui.keyboard.singleKeyTools`: single-key tools. Default on.
- `ui.keyboard.pageKeysFollowBinding`: arrow keys follow binding direction. Default on.

**Edge cases:**
- Non-Latin keyboard (Arabic): shortcuts bind to the physical key, not the character. ⌘Z stays the key next to left Shift.
- Conflicts with system shortcuts: the system wins. The app avoids keys the system reserves (for example ⌘H, ⌘Space, ⌘Tab on iPad; Meta combinations on Android).
- A shortcut for a feature the current editor doesn't have: not listed in the overview, does nothing.
- Keyboard with trackpad: hover effects, right-click for context menus, two-finger scroll and pinch to zoom.
- RTL: ← and → in text follow the system's visual direction. For paging they follow the binding direction.

**Data:** the shortcut table lives in the core as a shared list (action ID, key, modifiers per platform), so all three apps and the overview read from one source. No user data.

**Platform notes**
- iPad: SwiftUI `.keyboardShortcut(_:modifiers:)` on buttons, plus `Commands`/`CommandMenu` on the app scene so shortcuts appear in the ⌘ overview and (iPadOS 26) the menu bar. Single keys on the canvas via `UIKeyCommand` with `wantsPriorityOverSystemBehavior` where needed, and `pressesBegan` for keys without modifiers. Physical key via `UIKey.keyCode`.
- Android: `Modifier.onPreviewKeyEvent`/`onKeyEvent` in Compose with `KeyEvent.isCtrlPressed`; physical key via `KeyEvent.key` (keycode, not character). System overview by implementing `Activity.onProvideKeyboardShortcuts` with `KeyboardShortcutGroup`.
- HarmonyOS: `.keyboardShortcut(value, keys, action)` on components and `onKeyEvent` for the canvas; physical key via `KeyEvent.keyCode`.

**Done when:**
- Every shortcut in the table works on all three platforms with a physical keyboard (automated test with simulated keys).
- The overview shows exactly the working shortcuts for the active screen.
- With an Arabic keyboard layout, all modifier shortcuts work.

### UI-19 Gestures

**Goal:** common actions with your fingers, without reaching for the toolbar. Two-finger tap undoes, three-finger tap redoes. Based on Goodnotes, Notability, Noteful and the Procreate convention.
**Milestone:** M1 (undo and redo), M9 (full set and settings)

**Behavior**
1. Two-finger tap on the canvas: undo. A short label "Undo: pen stroke" shows at the top for 1 second.
2. Three-finger tap: redo.
3. Two-finger tap and hold (fingers stay down after the tap): keeps undoing, faster over time (every 300 ms at first, every 100 ms after 1 second). Lifting stops it.
4. One-finger drag scrolls (when finger drawing is off). Two-finger drag always scrolls. Pinch zoom follows the fingers around the point between them, from 50 % to 400 % of page width in a notebook and 10 % to 800 % on a whiteboard (PEN-15). A double tap with one finger (two while finger drawing is on) switches between page width and the previous zoom; on a whiteboard it fits everything (#179).
5. Long press with one finger (500 ms, resting still) on an object or selection: its menu. On an empty spot: Paste (when there is something to paste), Text box, Image and Table, each inserting at that spot. A long press never scrolls or draws.
6. One-finger tap on an object (text box, table cell, link, checkbox, tape, image): acts on it, also while one finger scrolls. A drag that starts on an object scrolls (or draws).
7. One still finger resting on the page while the pen writes is the held finger (PEN-31). A finger on its own never is.
8. Two-finger swipe from the page edge in the page direction: next or previous page (with the horizontal page flow, PAG-09).
9. Pen gestures (double tap, squeeze, pen button) are in 01. This section covers fingers, and a mouse or trackpad: click and drag draws, a two-finger scroll scrolls, a pinch zooms, a secondary click never draws.
10. Every gesture has an equivalent button or shortcut. Gestures are a shortcut, never the only way.

**Recognition rules** (in the core, the same on every platform; ADR 0001)
- A tap counts when all fingers land and lift within the tap timeout (250 ms by default) and move less than 10 pt. A one-finger tap on an object may take up to 500 ms.
- Fingers landing within 80 ms of each other count as one gesture.
- A palm (a contact radius of at least the palm size, PEN-04, or flagged by the system) doesn't count as a finger.
- Finger taps are ignored while the pen writes and for 300 ms after it lifts, and when a palm or the held finger took part in them.

**Settings:**
- `gestures.twoFingerTap`: the undo tap, on or off. Default on.
- `gestures.threeFingerTap`: the redo tap, on or off. Default on.
- Draw with finger: the device setting `pen.fingerDrawing` of PEN-04 (automatic, always, never), also a switch in the editor's toolbar. Automatic draws with a finger until a pen is seen on the device, so phones without a pen draw with a finger. When on, scrolling takes two fingers. Not synced: it belongs to the device.
- Palm size (PEN-04) and hold to shape (PEN-18) are with the pen settings.
- `ui.gestures.tapTimeout`: 200, 250 or 350 ms. Default 250 (the longer value helps users with motor impairments).

**Edge cases:**
- System three-finger gestures: iPadOS uses them for cut, copy, paste and undo. The app turns those off inside the canvas so a three-finger tap reaches Inkstead. In text fields the system gestures keep working.
- Android vendors with three-finger gestures (three-finger swipe for screenshots on Samsung, Xiaomi, Huawei): a swipe isn't a tap, so no conflict. If a vendor claims three-finger tap, the app shows a notice and offers the button instead.
- HarmonyOS: knuckle gestures and three-finger screenshot swipes don't interfere with taps.
- Screen reader on: it takes over finger gestures, and its own gestures apply (for example the VoiceOver "magic tap", a two-finger double tap for the primary action). Undo goes through the button or a custom action (UI-20).
- Undo across sync: undo only affects your own edits on this device, never another device's (08, Yrs undo manager).
- RTL: no effect on taps; page swipes follow the binding direction.

**Data:** `gestures.twoFingerTap`, `gestures.threeFingerTap` and `ui.gestures.tapTimeout` in the synced `settings` document (SYN-10). `pen.fingerDrawing` stays on the device (PEN-04). Undo history is in memory per document and per device (Yrs `UndoManager` with the device's own client ID as origin).

**Platform notes**
- iPad: `UITapGestureRecognizer` with `numberOfTouchesRequired = 2` and `3`, `allowedTouchTypes = [.direct]` (no pen). System three-finger gestures off via `editingInteractionConfiguration = .none` on the canvas responder. Palm via `UITouch.majorRadius`. Undo through our own bridge to the core, also registered with `UndoManager` so ⌘Z and the system menu stay correct.
- Android: `Modifier.pointerInput` with custom recognition on `PointerType.Touch` (`awaitPointerEventScope`, count of simultaneous pointers, time and distance). Filter out the stylus with `PointerType.Stylus`/`MotionEvent.TOOL_TYPE_STYLUS`. Palm via `MotionEvent.FLAG_CANCELED` (Android 13+) and `getTouchMajor`.
- HarmonyOS: `TapGesture({ count: 1, fingers: 2 })` and `fingers: 3`, combined in a `GestureGroup(GestureMode.Exclusive, …)`. Filter out the pen with `event.source`/`SourceTool.Pen`.

**Done when:**
- Two-finger tap undoes in 99 of 100 attempts with zero accidental strokes (protocol: 5 people, 20 taps each).
- On iPad a three-finger tap reaches Inkstead and never opens the system edit bar in the canvas.
- Every gesture has a working button or shortcut alternative (checklist).
- Undo never removes a stroke made on another device (automated sync test).

---

## Accessibility

Baseline: WCAG 2.2 level AA (also the basis of EN 301 549 in Europe), the accessibility chapters of the Apple HIG, Material accessibility guidance, and the HarmonyOS accessibility design guidelines. Every feature gets labels from the start. M9 adds a full audit with people who use screen readers every day.

### UI-20 Screen readers

**Goal:** blind and low-vision users can use all of Inkstead with VoiceOver (iPad), TalkBack (Android) and Screen Reader (HarmonyOS): browse, write markdown, read PDFs and have handwriting read aloud.
**Milestone:** M0 (labels from the start), M5 (handwriting read aloud via recognition), M9 (audit)

**Behavior**
1. Every control has a label (what it is), a value (for example "Red, width 0.5 mm"), a trait (button, selected, heading) and, where needed, a hint ("Double-tap to change the color").
2. Order: sidebar, content, editor, inspector, in reading direction. Right to left in Arabic.
3. Every section of the sidebar, settings and inspector is a heading, so you can jump with the rotor or heading navigation.
4. Library items read as "Biology, notebook, 12 pages, modified yesterday". Actions (open side by side, move, share, delete) are custom actions, not only behind long press.
5. Markdown: the native text editor works with the screen reader. In WYSIWYG, headings, lists, links and tasks are announced as such.
6. PDF: the document text is readable through the platform PDF viewer. Annotations are announced ("Highlight: ‘…’, yellow").
7. ePub: reflowable text, fully readable.
8. Handwriting: a page is one element with a summary: "Page 3 of 12. 45 strokes. Recognized text: …". Recognized text comes from local handwriting recognition (05). Without recognition: "Handwriting, not recognized. Three-finger double tap to recognize", or an equivalent action. Text boxes, images (with alt text) and shapes on the page are separate elements.
9. Rotor and reading controls: custom rotors (iPad) and navigation items (Android, HarmonyOS) for pages, headings, links, highlights and audio anchors.
10. Undo and redo are custom actions on the canvas, and also available through the screen reader's undo gesture where the platform has one.
11. Drawing with the screen reader on: the canvas allows direct touch, so pen and finger draw without a double tap first. The screen reader announces the selected tool when it changes.
12. Colors have names: each pen box color reads as a name ("Dark blue"), not a hex code. Custom colors get the closest name from a fixed list.
13. Things you need to know (sync failed, export finished) are announced without moving focus.

**Settings:**
- `a11y.readRecognizedInk`: read recognized text for pages. Default on.
- `a11y.announceToolChanges`: announce tool changes. Default on.

**Edge cases:**
- Very long page (whiteboard with 5,000 strokes): the summary stays short, and recognized text is offered per block (recognition paragraphs) as separate elements.
- Recognition still running: "Recognizing page…", then an announcement when done.
- Live changes from another device: no announcement per stroke, but "New content from <device name>" at most once per 30 seconds while the page is on screen (can be turned off).
- RTL: the screen reader reads in the right direction; mixed Arabic/Latin labels carry the correct language tag so the voice switches.

**Data:** image alt text is stored in the notebook (field `alt` per object in `book.json`, or `![alt](…)` in markdown) and syncs. Recognized text is in the index (05 and 07). No extra storage.

**Platform notes**
- iPad: SwiftUI `.accessibilityLabel`, `.accessibilityValue`, `.accessibilityHint`, `.accessibilityAddTraits(.isHeader/.isSelected)`, `.accessibilityActions`, `.accessibilityRotor` and `.accessibilityElement(children:)`. Canvas with the `.allowsDirectInteraction` trait. Per-label language via `accessibilityLanguage` or an `AttributedString` with `languageIdentifier`. Announcements with `AccessibilityNotification.Announcement`. Audit with Accessibility Inspector and `XCUIApplication().performAccessibilityAudit()` (Xcode 15+) in the UI tests.
- Android: Compose `Modifier.semantics { contentDescription; stateDescription; heading(); customActions; traversalIndex; liveRegion }`, and `Modifier.clearAndSetSemantics` for the page summary. Canvas: a custom `AccessibilityDelegate` with virtual nodes (`ExploreByTouchHelper` in the View layer) and direct touch for the pen. Audit with Accessibility Scanner, `AccessibilityChecks.enable()` (Espresso) and the Compose UI test API `onNode(...).assert(...)`.
- HarmonyOS: `accessibilityText`, `accessibilityDescription`, `accessibilityLevel("yes"/"no-hide-descendants")`, `accessibilityGroup(true)` and `accessibilityVirtualNode` for the canvas. Screen reader state via `accessibility.isScreenReaderOpenSync()` and `on('screenReaderStateChange')`. Announcements with `accessibility.sendAccessibilityEvent`. Test with the built-in Screen Reader and the accessibility checks in DevEco Testing.

**Done when:**
- Zero failures in the automated audits (performAccessibilityAudit, AccessibilityChecks, DevEco checks) on all main screens.
- Three testers who use a screen reader daily complete these tasks unaided on each platform: open the library, find a note, create and save a markdown note, read a PDF, have a handwritten page read aloud, switch tabs, check sync status.
- Every button in the app has a label (automated test: no unlabeled elements).

### UI-21 Dynamic text size

**Goal:** people who need larger text get it everywhere, with no clipped buttons or overlapping text.
**Milestone:** M0 (scalable fonts), M9 (audit)

**Behavior**
1. All interface text follows the system text size: Dynamic Type on iPad, font size on Android and HarmonyOS.
2. Layout adapts: rows get taller, labels wrap, and horizontal rows turn vertical at the largest sizes.
3. Toolbar buttons stop growing at 1.5 times (beyond that the toolbar won't fit). Instead, long-pressing a button shows a large label (Large Content Viewer on iPad, tooltip on Android and HarmonyOS).
4. Content: markdown text follows the system size by default, with a separate "Reading text size" slider on top (50 to 300%). Handwriting doesn't scale (it's a drawing); zoom covers that.
5. ePub uses its own reading settings, starting from the system size.
6. Minimum interface text size is 11 pt / 11 sp / 11 fp at the default setting. Nothing smaller.

**Settings:**
- `md.fontScale`: reading text size on top of the system size. Default 100%.
- `ui.toolbar.showLabels` (see UI-05).

**Edge cases:**
- Largest accessibility size (iPad AX5, Android 200%, HarmonyOS maximum): every screen must still work. Tables in settings become lists; the sidebar widens or overlays the canvas.
- Long Arabic and Dutch strings at large sizes: no truncation without "…" and a way to read the full text.
- E-ink: text size works normally.

**Data:** the system size belongs to the system. `md.fontScale` in the synced `settings` document (SYN-10), synced (it's relative, so it fits any device).

**Platform notes**
- iPad: text styles (`.font(.body)`, `.headline` and so on), custom fonts via `Font.custom(_:size:relativeTo:)` or `UIFontMetrics.scaledFont(for:)`, dimensions with `@ScaledMetric`. Switch layout with `@Environment(\.dynamicTypeSize)` and `ViewThatFits`. Large labels with `.accessibilityShowsLargeContentViewer()`.
- Android: all text in `sp`, Material 3 `Typography`. Test Android 14's nonlinear scaling (up to 200%). Switch layout on `LocalDensity.current.fontScale`. Tooltips with `TooltipBox` and `PlainTooltip`.
- HarmonyOS: all text in `fp`. In `app.json5`, set `configuration.fontSizeScale` to `"followSystem"` and `fontSizeMaxScale` as high as the layout allows (target: the maximum). Switch layout on `fontSizeScale` from `Configuration` (via `onConfigurationUpdate`).

**Done when:**
- Snapshot tests of all main screens at the default size, 150% and the largest size on each platform show no clipped or overlapping text.
- At the largest size every feature is still reachable (UI test that walks all main actions at maximum text size).

### UI-22 Contrast and color

**Goal:** the interface is readable for people with low vision or color blindness. Color never carries meaning on its own.
**Milestone:** M2 (basics via tokens), M9 (audit)

**Behavior**
1. All color tokens meet WCAG 2.2 AA: 4.5:1 for text, 3:1 for large text, icons and control borders.
2. Increased contrast: when the system setting (or our own) is on, the app switches to tokens with 7:1 for text and thicker borders. Translucent backgrounds become solid.
3. Not color alone: sync status and errors use icon plus text; selected items get a checkmark or border, not just a color; pen colors in the picker have names (tooltip and screen reader).
4. Color-blind-friendly pen box: an optional default palette that stays distinguishable under deuteranopia, protanopia and tritanopia (based on the Okabe-Ito palette).
5. Focus indicator: with a keyboard there is always a visible focus ring of at least 2 pt with 3:1 contrast.
6. Smart Invert (iPad) and color inversion (Android, HarmonyOS): images, PDF pages and ink are not inverted a second time where that would ruin them.

**Settings:**
- `a11y.increaseContrast`: follow system, on, off. Default follow system.
- `a11y.colorblindPalette`: color-blind-friendly default palette. Default off.

**Edge cases:**
- User picks an ink color with poor contrast against the page: no block (it's your drawing), just a small warning in the picker, "Low contrast with this page".
- Paper and dark themes both have an increased-contrast variant.
- E-ink: always high contrast.

**Data:** values in the design tokens (UI-25). Settings in the synced `settings` document (SYN-10).

**Platform notes**
- iPad: asset catalog colors with a High Contrast variant; `@Environment(\.colorSchemeContrast)` for custom drawing; `accessibilityDifferentiateWithoutColor` to show extra icons; `.accessibilityIgnoresInvertColors()` on images, PDF and canvas.
- Android: a separate high-contrast `ColorScheme`; Android 14+ contrast level via `UiModeManager.getContrast()` and Material 3 contrast variants; the system's high-contrast text setting works automatically. Inversion: `View.setForceDarkAllowed(false)` on canvas views.
- HarmonyOS: separate high-contrast color resources; read the state from the accessibility configuration (`@ohos.accessibility.config` where available), otherwise use only our own setting.

**Done when:**
- A script checks every token pair (text on surface) and fails below 4.5:1 (normal) or 7:1 (high contrast).
- Simulating the three forms of color blindness on the main screens (Xcode Accessibility Inspector, Android color correction simulation, screenshots through a simulation filter) leaves every status distinguishable.
- Every element that uses color for meaning has a second cue (checklist per screen).

### UI-23 Reduced motion

**Goal:** users bothered by motion (dizziness, nausea, distraction) get a calm app.
**Milestone:** M0 (motion tokens), M9 (audit)

**Behavior**
1. When the system reduce-motion setting is on, or our own setting:
   - sliding, zooming and page-turn animations become a short cross-fade (150 ms) or happen instantly;
   - no parallax, no spring effects, no auto-moving illustrations;
   - automatic scrolling (for example to a search hit) jumps instead of gliding;
   - the toolbar snaps into place immediately;
   - loading indicators are static or minimal (no spinning spinners larger than 24 pt).
2. Pinch zoom keeps working; it's driven by you, not an animation.
3. Video and animated stickers don't autoplay.

**Settings:**
- `a11y.reduceMotion`: follow system, on, off. Default follow system.

**Edge cases:**
- E-ink mode: always reduced motion, and stricter (everything 0 ms).
- Live ink from another device appears without a drawing animation.

**Data:** `a11y.reduceMotion` in the synced `settings` document (SYN-10). Motion durations are tokens (UI-25) with a reduced variant.

**Platform notes**
- iPad: `@Environment(\.accessibilityReduceMotion)` and `UIAccessibility.isReduceMotionEnabled` with `reduceMotionStatusDidChangeNotification`; also `accessibilityPrefersCrossFadeTransitions`. Animations via `withAnimation(reduceMotion ? nil : .smooth)`.
- Android: `Settings.Global.ANIMATOR_DURATION_SCALE` (0 means "Remove animations"), plus Android 14+ `AccessibilityManager` where available. In Compose, our own `MotionDurationScale` in the context so all animations shorten or stop together.
- HarmonyOS: read the system animation setting where a public API exists (to verify in the SDK; the accessibility configuration has an `animationOff` field). Otherwise use our own setting. Animations with `animateTo` get `duration: 0` or a cross-fade.

**Done when:**
- With reduced motion on, no transition contains translation or scaling (UI test that logs animation types through a debug hook in the motion tokens).
- Changing the system setting takes effect immediately without restart on all three platforms (on HarmonyOS, for our own setting).

### UI-24 Other input methods

**Goal:** Inkstead also works with only a keyboard, with switch control and with voice control.
**Milestone:** M9

**Behavior**
1. Full keyboard access: Tab and arrow keys reach every element. Focus order follows reading direction. Space or Enter activates.
2. Switch control: every element can be selected as part of a group or on its own; no action is gesture-only.
3. Voice control: every button has a visible label, or a label matching its tooltip, so "Tap Eraser" works. Buttons without text get a short spoken name.
4. Pointer (mouse, trackpad): hover effect on every button, right-click for context menus, tooltips with name and shortcut.
5. Outside the canvas the pen acts as a finger.

**Settings:** none of its own; follows the system.

**Edge cases:**
- Canvas with keyboard: arrow keys move a selection by 1 pt (10 pt with Shift); Enter on a stroke selects it.
- Voice control in Arabic: Arabic labels, with an English spoken name as fallback where the system doesn't support Arabic.

**Data:** none.

**Platform notes**
- iPad: Full Keyboard Access (focus via `.focusable()`, `@FocusState`, `.focusSection()`), Switch Control and Voice Control (labels via `.accessibilityInputLabels`). Pointer with `.hoverEffect()` and `.help()` for tooltips.
- Android: focus with `Modifier.focusable()`, `FocusRequester`, `focusProperties`; Switch Access and Voice Access (labels via `contentDescription`). Hover with `Modifier.hoverable` and `TooltipBox`.
- HarmonyOS: focus with `focusable(true)`, `tabIndex`, `defaultFocus` and `focusScopeId`; system accessibility features use the same labels as the screen reader. Hover with `onHover`.

**Done when:**
- Every task from the screen reader test (UI-20) can also be done with only a keyboard.
- On iPad and Android, voice control activates every toolbar button by name (tested with the default set of 10 buttons).

---

## Design system

### Design system principles

The design system (colors, type, icons, components) for all three platforms is built from these principles. Screens are designed as interactive HTML prototypes, one per flow, that can be clicked through on a tablet. There are no Penpot or Figma files.

1. One brand. Logo, name, accent color, ink palette, illustration style, the voice of the copy (short, friendly, informal "you") and the pen tool icons are the same everywhere. Someone using an iPad and an Android tablet should see the same app.
2. Native patterns per platform. Navigation, buttons, switches, menus, sheets, dialogs, lists and shortcuts follow the platform:
   - iPad: Apple Human Interface Guidelines, SF Symbols, SF Pro and SF Arabic as system fonts, standard SwiftUI components (`NavigationSplitView`, `.sheet`, `.popover`, `Menu`, `Toggle`), Liquid Glass on iPadOS 26 and later.
   - Android: Material 3 (including Material 3 Expressive where stable), Material Symbols, Roboto/Roboto Flex and Noto Sans Arabic as system fonts, standard Compose components (`NavigationRail`, `ModalBottomSheet`, `DropdownMenu`, `Switch`).
   - HarmonyOS: HarmonyOS Design, HarmonyOS Symbol (HM Symbol), HarmonyOS Sans (with Arabic) as system font, standard ArkUI components (`SideBarContainer`, `Navigation`, `bindSheet`, `bindMenu`, `Toggle`).
3. Custom icons only for our own concepts. Pen presets, fountain pen, highlighter, lasso, Excerpt Pen, tape and the ink format get their own icons, drawn from one source and shipped per platform: a custom symbol (SVG template from the SF Symbols app) on iPad, a vector drawable on Android, an SVG/symbol resource on HarmonyOS. Stroke width and corner rounding match the neighboring system symbols on each platform.
4. Tokens, not loose values. Colors, text sizes, spacing, corner radii, shadows and motion durations come from one token set (UI-25). No hardcoded colors in code.
5. Semantics over appearance. Tokens are named for their role (`surface`, `onSurface`, `accent`, `danger`, `inkBlack`), not their color, so light, dark, paper, high contrast and e-ink all run on the same code.
6. Accessible from the first design. Every component is designed with a contrast check, focus ring, label, the largest text size and RTL. A component missing any of these five isn't done.
7. RTL is a full variant, not an afterthought mirror. Every screen is also designed in Arabic.
8. Content first. The interface stays quiet so handwriting, text and PDFs stand out. Use color sparingly; the accent only marks the current selection and the primary action.
9. Feel may differ, function may not. A Pencil Pro can squeeze and an S Pen has a button: the interaction differs, but the function (open the quick palette) exists everywhere (PLT-03 in 10).
10. Open tooling. The design system lives in the repository (tokens as JSON, icons as SVG, HTML prototypes per flow) so contributors don't need a design tool account (Q-UI-6).
11. Haptics in moderation. A short tick on snapping (toolbar, alignment, shape recognition), never during normal writing. iPad: `.sensoryFeedback` and `UICanvasFeedbackGenerator` (Pencil Pro); Android: `HapticFeedbackConstants` via `View.performHapticFeedback`; HarmonyOS: `@ohos.vibrator` with system effects. Off under reduced motion if the user chooses.

### UI-25 Shared design tokens

**Goal:** one source for all colors, sizes and motion, so three native apps carry the same brand and themes behave the same everywhere.
**Milestone:** M0 (base set), M2 (themes), M9 (complete)

**Behavior**
1. Tokens live in the repository as JSON in the W3C Design Tokens Community Group format, in `design/tokens/*.json`. They are the only source; no design file holds its own copy.
2. Three layers: base values (color scales, spacing scale 4/8/12/16/24/32, type scale), semantic tokens (`color.surface`, `color.onSurface`, `color.accent`, `space.inset.m`, `motion.duration.short`) and component tokens (`toolbar.background`, `toolbar.item.size`).
3. Every semantic color has values for light, dark, paper, high contrast (light and dark) and e-ink.
4. A generator (Style Dictionary or a small Rust script in `tools/`) produces Swift, Kotlin and ArkTS per platform:
   - iPad: an asset catalog `Colors.xcassets` with variants, and a Swift file with `extension Color` and spacing constants;
   - Android: a Kotlin file with `ColorScheme`s, `Typography`, `Shapes` and spacing constants in `dp`;
   - HarmonyOS: `resources/base/element/color.json`, `resources/dark/element/color.json`, `float.json` and an ArkTS file with constants.
5. CI runs the generator and fails if the output differs from what's committed.
6. The HTML prototypes in `design/prototypes/` (one per flow) load a CSS file generated from the same tokens, so prototypes and apps show the same colors and spacing.
7. Platform-specific values are allowed (corner radius per platform, for example) but are explicit exceptions in the tokens (`radius.card.ios`, `radius.card.android`).

**Settings:** none for users. The theme choice decides which variant loads (UI-07).

**Edge cases:**
- A platform lacks a variant (HarmonyOS has no separate high-contrast resource folder): the generator emits a custom theme that the app selects based on the setting.
- Android 12+ dynamic color (Material You): not used by default, because the brand has to stay consistent (Q-UI-1).
- RTL: spacing tokens use start/end, never left/right.

**Data:** `design/tokens/*.json` in the repository (no user data). Generated files go in `apple/`, `android/`, `harmony/` and `design/prototypes/`.

**Platform notes**
- iPad: named colors via `Color("surface")` or the generated `Color.surface`; spacing as `CGFloat` constants; motion durations as `Animation` presets.
- Android: `MaterialTheme(colorScheme = …, typography = …, shapes = …)` from generated code; spacing as `Dp` constants; motion as `AnimationSpec` presets.
- HarmonyOS: `$r('app.color.surface')` and `$r('app.float.inset_m')`; motion as constants for `animateTo`.

**Done when:**
- No hardcoded color or size values in UI code (lint rule per platform: SwiftLint custom rule, Android Lint/detekt rule, ArkTS Code Linter rule).
- A token change (the accent color, say) shows up on all three platforms after one generator run, with no manual work.
- The contrast script from UI-22 runs on the tokens in CI.
- Every flow in this file has a clickable HTML prototype in `design/prototypes/` that uses the generated tokens, including an Arabic RTL variant.

---

## Privacy

### UI-26 App lock

**Goal:** keep the whole app closed to anyone who picks up your tablet, with Face ID, fingerprint or a passcode. Goodnotes and Notability offer a similar lock.
**Milestone:** M9

**Behavior**
1. Settings, Privacy, "Lock Inkstead". Turning it on asks for the device's biometrics or system passcode once to confirm.
2. When the app opens, or returns after the timeout, a lock screen covers everything. Unlock with Face ID, fingerprint or face unlock, with the system passcode as fallback.
3. The app switcher shows a blank Inkstead screen instead of a snapshot while the lock is on.
4. The lock covers the interface only. Files on disk stay readable by the system and by sync. For content that must stay unreadable, use locked notebooks (PAG-25), which build on per-file encryption (SYN-23).
5. Quick capture from a widget or shortcut opens a new blank note without unlocking, but shows nothing else until you unlock.

**Settings:**
- Lock Inkstead: off.
- Lock after: immediately (immediately, 1, 5, 15 minutes).
- Allow quick capture while locked: on.

**Edge cases:**
- Biometrics change or are removed: fall back to the system passcode. No device passcode set: the option is disabled with a short explanation.
- Pen input on the lock screen does nothing; no stroke reaches a page.
- External display or second window: every window of the app locks together.
- Sync and background audio recording keep running while locked.
- RTL: the lock screen mirrors like any other screen.

**Data:** the setting is device-only, in local app storage (never synced, so locking one device doesn't lock another). No secret is stored by Inkstead; the system handles authentication.

**Platform notes**
- iPad: `LAContext.evaluatePolicy(.deviceOwnerAuthentication)` (Face ID or Touch ID, then passcode); cover the window in `sceneWillResignActive` to hide the snapshot. `NSFaceIDUsageDescription` in Info.plist.
- Android: `BiometricPrompt` with `BIOMETRIC_STRONG or DEVICE_CREDENTIAL`; `FLAG_SECURE` or `setRecentsScreenshotEnabled(false)` (API 33+) for the recents screen.
- HarmonyOS: User Authentication Kit (`userAuth.getUserAuthInstance`) with face, fingerprint and PIN; `window.setWindowPrivacyMode(true)` for the task view.

**Done when:**
- With the lock on, no note content is visible on open, in the app switcher, or in a second window until you authenticate.
- Unlock with biometrics takes under 1 second on the reference tablets.
- The lock works with VoiceOver, TalkBack and the HarmonyOS screen reader, and with a hardware keyboard.

---

## Text and fonts

### UI-27 More fonts

**Goal:** pick a font that fits the note: a rounded one for a planner, a serif for an essay, a good Arabic or Japanese face.
**Milestone:** M12

**Behavior**
1. The font menu in text boxes, sticky notes and Markdown notes (PAG-15, MD-01) keeps the built-in fonts on top and adds "More fonts".
2. "More fonts" shows a catalog of open fonts (several hundred, all under the SIL Open Font License or Apache 2.0), with search, groups (Serif, Sans, Handwriting, Display, Mono, Arabic, CJK) and a preview in the person's own words.
3. Picking one downloads it once. A font used in a note is kept in the library, so other devices and exports show the same font.

**Settings:** "Fonts in this library" lists the kept fonts with their size, and can remove unused ones. Synced.

**Edge cases:**
- Offline: only downloaded fonts can be picked; the rest are grayed with "Needs a connection".
- A font without Arabic letters on Arabic text: the Arabic falls back to IBM Plex Sans Arabic, as in the interface.
- Exported PDFs embed the fonts (subset).

**Data:** fonts used are copied to `.inkstead/fonts/<family>/` in the library and sync as blobs (SYN-18). The catalog is part of the signed manifest (AUD-09), served from Inkstead's own mirror, so picking fonts sends nothing to a font service.

**Platform notes**
- iPad: `CTFontManagerRegisterFontURLs` for the session. Android: `Typeface.Builder` from the file. HarmonyOS: `font.registerFont`.

**Done when:**
- A note with a downloaded font looks the same on all three platforms and in its PDF export.

---

### UI-28 Look up, translate and search the web

**Goal:** understand a word or a sentence without leaving the note.
**Milestone:** M12

**Behavior**
1. The selection menu on text (Markdown, text boxes, sticky notes, PDF and ePub text, recognized handwriting) gets "Look up", "Translate" and "Search the web".
2. Look up shows the system dictionary. Translate shows the translation in a card with "Copy" and "Replace" (Replace only where the text is the person's own). Search the web opens the default browser with the text.
3. Translation runs on the device where the platform offers it; otherwise the text is handed to the person's translation app.

**Settings:** web search engine: **the system default**. Device setting.

**Edge cases:**
- Translation language not downloaded: the system asks to download it.
- Encrypted notes: Search the web asks before sending text out of the app.

**Data:** none.

**Platform notes**
- iPad: `UIReferenceLibraryViewController`, the Translation framework (`translationPresentation`), `UIApplication.open` for the web.
- Android: Translate hands the text to the person's own translation app with `ACTION_PROCESS_TEXT` (one build without ML Kit since 11 December 2026, PLT-03; in text fields the system's own menu already lists those apps, so Inkstead adds only Look up and Search the web there); web search with `ACTION_WEB_SEARCH`.
- HarmonyOS: the system translation where the device has it, otherwise sharing to a translation app; the browser through `startAbility`.

**Done when:**
- All three actions work from every text selection menu listed above, on all three platforms.

---

## Decisions

**Q-UI-1 Material You (dynamic color) on Android?**
Android 12+ can derive app colors from the wallpaper. That fits Android but breaks a consistent brand.
Decision: off by default, using Inkstead colors. After 1.0, possibly a "System colors" option for the interface only, never for ink.

**Q-UI-2 Default toolbar position: docked top or floating?**
Decision: docked bottom, as the shared pen tray of the editor screens (UI-02). It sits away from the title bar and in thumb reach on phones. Top, the sides and floating are one drag away and get a mention in the onboarding tips.

**Q-UI-3 Digits in Arabic: Western or Eastern Arabic?**
Decision: follow the system locale (for example `ar-EG` uses Eastern Arabic digits, `ar-MA` Western). Never convert content. No in-app choice for 1.0.

**Q-UI-4 Gestures on by default?**
Decision: two-finger tap (undo) and three-finger tap (redo) on by default, since Goodnotes and Notability users expect them. Both can be turned off, and the tap timeout is adjustable for motor impairments.

**Q-UI-5 Which translation workflow and source format?**
Decision: one ICU MessageFormat source in `i18n/`, with a generator for `.xcstrings`, `strings.xml` and HarmonyOS `string.json`/`plural.json`. Translate in Weblate (open source; Hosted Weblate is free for libre projects). A native speaker reviews the Arabic each milestone.

**Q-UI-6 Design tool: Figma or Penpot?**
Decision: neither. Screens are designed as interactive HTML prototypes per flow, and design tokens live in the repository as JSON, generated into Swift, Kotlin and ArkTS (UI-25). Prototypes can be clicked through on a real tablet, and generated tokens keep the three apps in step without a separate design file.

**Q-UI-7 Custom content font or system fonts only?**
Decision: system fonts for the interface. Markdown content also defaults to the system font, with a bundled choice of open fonts (for example Noto Sans, Noto Serif, Noto Naskh Arabic and a monospace such as JetBrains Mono) so export and display can match across platforms.
Update, October 2026: the reading font is Inkstead Text, built from Literata and the Arabic of Markazi Text (both OFL) and bundled in every app. It is used for document titles, Markdown and the reader. See `design/fonts/README.md`.

**Q-UI-8 E-ink: generic mode only, or also the BOOX SDK?**
The Onyx SDK gives lower ink latency and better refresh modes, but it isn't open source, which conflicts with F-Droid.
Decision: generic e-ink mode in every build for 1.0. The Onyx SDK only in a separate "boox" variant outside F-Droid, after 1.0, if measurements show a large latency gap.

**Q-UI-9 Picture-in-picture for YouTube and other web video?**
Decision: not in 1.0. Only local video files and direct links to video files. Embedding YouTube with our own PiP conflicts with their terms and needs a webview. YouTube links open in the browser or the YouTube app.

**Q-UI-10 Maximum number of tabs?**
Decision: no hard limit, but unload inactive tabs after 5 minutes (UI-11). Past 30 tabs, show a gentle hint to close a few.

**Q-UI-11 Sync step in onboarding, or later?**
Decision: show it, because switching devices freely is a core promise. But "Later" is the same size as the other options and the app works fully without sync.

**Q-UI-12 iPad sidebar in portrait?**
Decision: hidden by default in portrait (more room for the page), visible in landscape. One tap or ⌃⌘S toggles it, and the choice is remembered per orientation.

**Q-UI-13 Custom shortcuts in 1.0?**
Decision: not in 1.0. The fixed set follows platform conventions and Obsidian. Remapping comes after 1.0, built on the shortcut table in the core.

**Q-UI-14 Sample notebook "Welcome to Inkstead" in a new library?**
Decision: yes. One short notebook in the app language, with handwriting and a markdown section, that you can delete with one tap. Not created when opening an existing folder.

**Q-UI-15 Fonts straight from Google Fonts?**
Decision: no. The catalog is open fonts mirrored on Inkstead's own server and listed in the signed manifest (UI-27), so choosing a font tells no third party anything. Fonts used in a note travel with the library.
