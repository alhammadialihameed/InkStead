# App frame

The parts every screen shares, so the eight flows read as one app. The screens of each flow are built from these;
a flow never makes its own version of one of them.

## Map

```
First launch:  Welcome ── New to Inkstead ───────────────┐
                  └────── I use Inkstead on another tablet ── Pair (scan the code on the other tablet)
                                                          │
               Choose how to sync (can be skipped) ───────┤
                                                          ▼
Sidebar        Search ─────────────── search results
               Recent · Pinned · All notes · Folders · Tags ── library grid
                                       └─ open a tile: notebook, markdown note, PDF, ePub, saved view
               My library / shared library ── Libraries · Share library…
               Voice notes ─────────── conversations
               Study ───────────────── decks, review, statistics
               Tasks ───────────────── open tasks from every note
               Trash
               Sync status ─────────── status, devices, plans
               Settings (gear) ─────── settings sheet, incl. Sync and devices
Editors        notebook · markdown · PDF · ePub · recording · card maker
               "Make flashcard" in any selection menu ── card maker ── Study
```

## Components

| Component | Where | Rules |
|---|---|---|
| App sidebar | Library, Study, Voice notes, search results, Tasks | 264 px on tablets. Order: search field, Recent, Pinned, All notes, folders, Tags, the libraries block, Voice notes, Study (due count), Tasks, Today, todo.txt and calendar.txt, Trash. Sync status and the settings gear at the bottom. On phones it is the first screen of the stack. |
| Libraries block | App sidebar, under Tags, in builds with shared libraries (SYN-24) | Two rows. The open library: "My library" or the shared library's name, which opens Libraries (switch, join with a link). Then "Share library…" (the iPad says "People" once the library is shared, with the number of join requests), which opens the share sheet. On phones without a sidebar: Settings › Sync and devices › Libraries. |
| New menu | Library top bar | Notebook, Markdown note, Quick note, Recording, Scan, Deck. Import is a separate button for other apps, PDF and ePub. |
| Library tile | Library grid | One tile per kind: cover for notebooks, text preview for markdown, first page plus a PDF or EPUB label, layout preview for saved views. Opening a tile uses the book-open motion. |
| Editor title bar | Every editor | 60 px. Back, panel button, context line above the title (Literata). Trailing: undo, redo, the editor's tools, share, more. |
| Document panel | Every editor | Leading side. Tabs where they apply: Contents or Outline, Pages, Bookmarks, Notes. |
| Info panel | Every editor | Trailing side. Properties, tags, details (including sync), file path. |
| Pen tray | Notebook, PDF, ePub ink, handwriting blocks, card maker | Floating, bottom centre. Ballpoint, fountain pen, pencil, highlighter, eraser, lasso, one editor-specific slot (ruler or excerpt pen), colors, color wheel. Never shrunk by other bars. |
| Audio capsule | Notebook with a recording | Under the title bar, so the pen tray keeps its full width. |
| Find bar | Inside any document | Top of the page area: query, "2 of 5", previous, next, close. |
| Card panel | From "Make flashcard" | Front from the selection, back, deck, Add card. Opens the card maker of flow 6. |
| Toast | Everywhere | Dark, bottom centre, above the pen tray. One at a time. |
| Sync status | Sidebar footer | One line ("Synced, up to date", "Offline, 3 changes waiting"). Tap for the status screen. |

Type: the sans stack for every app screen and heading. Literata only for document titles, the big welcome line and
large empty-state headlines.

## Words

Use these everywhere, in the apps, the prototypes and the spec.

| Use | Not |
|---|---|
| All notes | All notebooks |
| Pinned | Favorites |
| Study | Flashcards (as a place) |
| Folder | Vault (except for an opened Obsidian vault) |
| Sync Plus | Inkstead Sync · Plus |
| Settings › Sync and devices | Settings › Devices |
| #physics (tags with #) | physics |
| Same Wi-Fi | LAN (in the interface) |
