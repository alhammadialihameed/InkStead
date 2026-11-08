# Design coverage

Which spec features already have their visual language in the design system, and which still need screens. The design system covers the foundations (color, type, spacing, motion, icons, logo) and the shared components. Feature-specific screens are drawn as prototypes, one flow at a time, and any new component they need goes back into the system.

Legend: **ready** means the components exist, **prototype** means the screen is designed in the flow prototypes, **new** means it needs a component that doesn't exist yet.

| Area | Ready | Still to design |
|---|---|---|
| Pen and ink (01) | Toolbar, ToolTray, ToolButton, Swatch, WidthPicker, WidthSlider, Popover, Menu (lasso edit bar) | prototype: finger modifier chip, fill within lines and Settings → Finger held (flow 12, chosen A1). new: lasso handles and transform box, layers panel, ruler and protractor overlay, shape tool options, pen box presets, zoom window, laser pointer trail |
| Pages and canvas (02) | NotebookTile, PageThumbnail, Sheet, SegmentedControl | new: template picker, cover picker, outline tree, text box, table editor, sticker picker, link chip, whiteboard minimap, connector handles, lock badge |
| Markdown (03) | TextField, Checkbox, Tag, type styles `md-*`, `ar-*`, `code` | new: editor surface (headings, callouts, code, quotes, tasks), wikilink and backlink panel, properties panel, template variables, local graph, table and kanban views |
| PDF and ePub (04) | Toolbar, PageThumbnail, Popover, Banner | new: PDF text selection and highlight menu, outline panel, extra margin, ePub reader settings, excerpt pen, form fields |
| Audio and recognition (05) | Toast, Banner, SyncStatus pattern | new: recording bar, audio player with speed, waveform scrubber, transcript view, voice chat bubbles, AI panel, consent sheet, AI log. prototype: live math variables, answers, answer card, “?” and “Loop”, Live math in the page menu (flow 12) |
| Study and tasks (06) | Checkbox, Motion (counts, streak) | new: flashcard, review buttons, study statistics, streak calendar, timer, focus mode, todo.txt and calendar.txt screens |
| Library and search (07) | ListRow, NotebookTile, SearchField, Tag, EmptyState, Tabs, import report (flow 1, Report A2) | new: search results with snippets and filters, quick switcher, version history, trash, quick capture |
| Sync (08) | SyncStatus, Banner, Sheet, Switch | new: pairing with QR code, recovery code, device list, sharing and roles, presence cursors, plan and payment sheet |
| Interface (09) and platforms (10) | Themes, Motion, Tabs, Toolbar, app frame ([app-frame.md](app-frame.md)), phone layouts ([phone.md](phone.md)) | prototype: settings screens, app lock, onboarding (hand, first library, first note, tips), Tasks screen, scanning, dark theme with page choice ([dark-pages.md](dark-pages.md)). new: document tabs, quick switcher, split view layouts |

## Order of the flow prototypes

1. Library and import: first launch, empty library, import from another app, library grid and sidebar.
2. Editor: writing, tools, pen settings, lasso, pages and templates.
3. Markdown note with links, properties and backlinks.
4. PDF reading and annotation, ePub reader.
5. Recording, transcript and search in handwriting.
6. Flashcards and study session.
7. Sync: turning it on, pairing a device, sharing a library, plans.
8. Settings, onboarding and app lock.
