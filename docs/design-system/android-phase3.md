# Phase 3 on Android: the design system in code

Where Android stands in ROADMAP Phase 3 ("the design system in code"), and what is left for later. The truth for
each element is `design/elements/*.json`; the code library is `android/inkdesign` (InkDesign).

## Done

- **All ten element groups** in InkDesign, each with Material 3 (Expressive) as its Android ladder step, the
  element's own tokens (`ElementTokens.kt`, generated), its states and TalkBack text, in all six themes. Every
  element has a gallery entry (`InkGallery.kt`) and device tests per window class (phone, tablet, foldable inner and
  outer), 126 tests in all.
- **Names** follow HarmonyOS's where both platforms have the piece (group 7 study, group 8 recording and assistant).
- **Shared design icons** for media and device kinds, and the plain skip arrows (`skip-back-plain`,
  `skip-forward-plain`) that players write their own seconds on.
- **The owner's choices** of 2026-11-24: the tray's pens drawn flat as `tool-tray.json`, three width steps per pen
  (`docs/spec/tools/width-steps.md`), the filled play icon; tapping a color with the eraser or lasso still picks the
  ballpoint.
- **App screens** move onto InkDesign batch by batch; `python3 tools/design/check_raw_controls.py` counts what is
  left (raw controls, fixed colors, tokens with opacity) and `design/library-exceptions.json` may only shrink.

## Where it stopped (2026-11-25, about 03:15)

- On main: everything up to #676 (audio, study bar, ePub reader). Raw controls on main: 331 screens / 2347 uses.
- **Not built yet:** branch `android/raw-controls-12`, pushed, three commits: study and speech screens on tokens;
  Tasks filters on InkFilterMenuChip ("Priority: High, +1") and named week arrows; the AI test reading "Checking…"
  and this file. With it: 326 / 2307. Next: build it in the next build turn (Gradle `--max-workers=2`, nice 19, one
  emulator), run the app and InkDesign device suites, open its PR and merge.
- **Also not built yet:** branch `android/raw-controls-13` (from main): scan review on crop-handles.json in the dark
  set, PDF overlays on pdf-form-field.json, import's spine and warning tint. With it alone: 329 / 2326.
- After that: the next screens by uses (NotebookEditor, PresenceUi, InkToolsLayer, the sync screens).

## Left on purpose

- **Page content colors**: the ePub reader's four reading theme swatches show the page's own CSS colors; the camera
  and slides take the dark set because they always sit on a dark picture or stage.
- **The study star** stays amber when set, as on HarmonyOS.
- **The Inkstead mark** in the import sheet keeps its brand colors (design/logo/inkstead-mark.svg), and the OneNote
  sign-in button stays a Material button while InkButton has no progress state.
- **Collaborators' colors**: the presence badges, name tags and pointer take the words' color by contrast with each
  person's own color (the ink palette's black or the light page's white, whichever contrasts more).
- **The pairing QR code** stays black on white so every camera reads it; the join camera's finder takes the dark set.
- **The six pairing word fields** stay Material fields: an error line under each would break their two-column grid.
- **The eye comfort schedule** keeps Material's time picker in its dialog: InkDesign has no clock face, and the
  system's is the one people know. Buttons that used to spin while working now say so instead (Saving…, Joining…).
- **The replay timeline** stays a bare seek bar inside the replay bar, between the times: InkSlider is a labelled
  slider with its value above it, which doesn't fit one row.
- **The study star** is a Material toggle with its amber fill: InkToolbarToggle draws the accent container, not a
  colored icon.
- **The library's sort and path buttons** stay Material text buttons for now: the sort label carries its chevron
  after the words and the path's last crumb is a heading; InkButton has neither yet.
- **Dense rows**: the sidebar's 32 dp expand arrow and the text size slider between its two A icons stay as they are.
- **Page paper**: PDF and rendered pages keep white paper and black ink, as the file draws them.

## For later (feature gaps, not Phase 3)

- **Sync has no "Test connection"** on Android. HarmonyOS's sync settings have one, which reads "Checking…" while it
  runs. Android only has it for the AI engine (Settings › AI), which now reads "Checking…" the same way. A sync
  connection test is a feature to add in Phase 4 (flow 7, Sync), not a design system change.
- **The voice notes input** is still a raw text field; it belongs on InkComposer (group 3), which needs a trailing
  photo button first.
