# More fonts (fonts from Inkstead's own catalog)

Feature specs: UI-27 (more fonts), PAG-15 (text boxes), PAG-26 (sticky notes), MD-01 (Markdown notes), AUD-09 (the
signed manifest), Q-UI-15 (no font service). Designs: flow 2 "M12 additions": `Text box: font` (the font menu with
System, Fraunces, Monospace, Handwriting and "More fonts…"); the same under each platform switch.

## Behaviour

- **T1 The catalog.** "More fonts" shows the catalog: open fonts only (SIL Open Font License 1.1 or Apache 2.0), with
  search by name and the groups Serif, Sans, Handwriting, Display, Mono, Arabic and CJK, and which ones the library
  keeps already. The catalog is a list signed with the project's key (the model manifest's Ed25519 key, AUD-09) and
  served from Inkstead's own mirror; an unsigned, altered, older or non-open list is refused, so picking a font tells
  no third party anything (Q-UI-15).
- **T2 Picking downloads once.** Picking a family downloads its files once, checks each against the list's SHA-256,
  and keeps them in the library at `.inkstead/fonts/<family id>/` with a `font.json` that names the family. A file that
  doesn't match is deleted.
- **T3 Text in a kept font shows in it.** A text box, sticky note or Markdown note names the font by its family id in
  its `font` style. Each app registers the kept families when a notebook opens and draws such text in them; a name
  that isn't kept falls back to the system font (and Arabic to IBM Plex Sans Arabic, as in the interface).
- **T4 Fonts in this library.** Settings lists the kept families with their size and whether a note uses them, and can
  remove the unused ones.
- **T5 Offline.** Without a connection only kept families can be picked; the rest are grayed with "Needs a
  connection".

## Platform guidelines

- **Apple** (HIG *Typography*: custom fonts are fine for content, keep them legible at Dynamic Type sizes; the
  system's font picker is for system fonts, so the catalog is the app's own list; HIG *Menus*: "More fonts…" ends
  the font menu, with an ellipsis because it opens more choices). `CTFontManagerRegisterFontsForURL` with the process
  scope, as UI-27's platform notes say.
- **Android** (Material 3 *Typography*; *Downloadable fonts* are not used, because they go through a font provider,
  which Q-UI-15 rules out). `Typeface.Builder` from the kept file, made once per family.
- **HarmonyOS** (HDS *字体* typography; `font.registerFont` from the UI context with the kept file, registered under
  the family id).

## Owner's feedback (#251)

None for this tool (new in M12).

## Questions for the owner

- **The "More fonts" screen and "Fonts in this library"** need new controls (a search field, group filters, rows
  with a download state, a remove button). They wait for the design-system element pages (#308–#341). The core, the
  bindings and the apps' rendering of kept fonts are merged; the screens come with the element pages.
- **Fraunces in the font menu.** The drawing lists Fraunces where the apps ship Inkstead Text as the serif. Keep
  Inkstead Text (built in), or ship Fraunces too, or offer it from the catalog?

## Not built yet (follow-ups)

- Kept fonts syncing as blobs (SYN-18): `.inkstead/fonts/` is not in the blob sync yet. Until then a device that
  lacks a kept family shows the fallback and can download it from the catalog by the same id.
- PDF export embedding catalog fonts (subset); the export uses its built-in font for now.
- Markdown notes' `font` property in the Markdown editors (text boxes and the renderer use kept fonts already).
- Publishing the catalog itself: the list, the font files on the mirror and the signature (`tools/models/`-style).

## Tests

| Behaviour | Core | Apple | Android | HarmonyOS |
|---|---|---|---|---|
| T1 signed, open catalog; search, groups | `fonts` `only_a_signed_open_catalog_is_kept`, `the_catalog_searches_by_name_and_group`, `built_in_fonts_are_not_catalog_fonts` | | | (core) |
| T2 download once, checked, kept | `fonts` `a_picked_font_is_kept_once_in_the_library_and_removed_when_unused` | | | (core) |
| T3 text in a kept font | | `CatalogFontsTests.testAKeptFamilyShowsInTextThatNamesIt` | `CatalogFontsTest.aKeptFamilyIsFoundByItsIdAndMadeOnce`, `boldFallsBackAndUnknownNamesHaveNone` | `CatalogFonts.test` `aKeptFamilyRegistersFromItsRegularFile` |
| T4 kept, used, remove unused | `fonts` `a_picked_font_is_kept_once_in_the_library_and_removed_when_unused` | | | (core) |

Simulator and device checks still open (none booted for this change):
- iPad and iPhone: run `CatalogFontsTests`; with a kept family in `.inkstead/fonts/`, a text box whose style names it
  shows in it.
- Android tablet and phone: the same.
- HarmonyOS (device): the same; check that the canvas (CanvasRenderingContext2D) draws with a font registered by
  `font.registerFont` from a file path.
