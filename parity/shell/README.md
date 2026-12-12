# Apple shell comparison

The left side is the Library or Markdown board from design/lumen-proto-src at 7d478d980. The right side is the simulator with the real library backend, demo notes, folders and the handwriting performance notebook. The iPhone captures use eb73e55d1. The iPad captures use d94f5fa3a, which adds only the final sidebar spacing and initial tag disclosure changes.

Each screen has English light, English dark and Arabic light pairs at 402 × 874, 1180 × 820 and 820 × 1180 points. The portrait renders use a portrait viewport and root frame. The board keeps its fixed internal landscape dimensions, including the 800-point sidebar height, so some board content is clipped. The app adapts to the available space.

## Visible differences

- The library is local. Its status says where the files live. No devices, sync success, pin totals, shared badges or folder colours were fabricated. Uncoloured folders use the accent. Counts include empty folders. School has a real subfolder and a disclosure target.
- System typography, symbols, material, contrast, status bar, separators, selection outline and scroll indicators differ from the HTML. The sidebar has 44-point targets and a fixed sync footer. Lower destinations scroll in landscape. Knowledge destinations and saved views depend on flags. The two simulators had different saved extra-place settings.
- Notes keeps the native Search tab. The search button and row select it. The quick switcher is under More. The four demo board tabs and extra destinations depend on actual open files and release switches.
- The library grid, recent shelf, floating search, sort, import and creation controls belong to the separate Library work. This branch shows the existing grid and filters, without the board's indexing banner or recent activity on a new seed.
- A single document has no tab strip. The Markdown board shows multiple documents. The live editor retains its own typography, properties, markers, keyboard tools and separate undo group. Reader adoption of the shared header, including the PDF page label, is separate work. The locked document state and two-document transition have no screenshot in this set.

## Checks

All 13 design checks passed. Each simulator ran 1,481 unit tests with 1,477 passes and four keychain skips. The iPhone passed ten UI tests. The iPad passed eleven of twelve. LibraryAllNotesUITests.testNewHasTheFiveKindsAndMore failed twice with the saved Library flag on. With -lumen.fresh, the old menu showed More, then Scan document and Import. With the saved flag, Scan document and Import appeared directly. After the final phone and sidebar adjustments, each device passed the 25 shell and workspace unit tests and two targeted UI tests again.
