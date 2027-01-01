# Import from other note apps

How `inkstead-core` brings in notes from Evernote, OneNote, Niman, Noteful and StarNote (ORG-19, M8; OneNote sections and packages M9; OneNote through a Microsoft account, ink from PDF exports, backups and the import options before 1.0). Goodnotes and Notability have their own page, [goodnotes-notability.md](goodnotes-notability.md).

| App | What the user exports there | What Inkstead makes of it | Where |
|---|---|---|---|
| Evernote | A notebook as `.enex` | A folder of Markdown notes with attachments, tags and dates | `exchange/enex.rs` |
| OneNote | A section (`.one`) or notebook (`.onepkg`) | A folder of Markdown notes, a folder per section, handwriting as notebooks | `exchange/onenote/` |
| OneNote | A page or section as "Single File Web Page" (`.mht`) | A folder with one Markdown note and its pictures | `exchange/mht.rs` |
| Niman | Its notes folder (Markdown) | A copy of the folder, notes and subfolders kept | `import_folder` (ORG-15) |
| OneNote | Sign-in to a Microsoft account | The chosen notebooks, like a `.onepkg` | `exchange/graph.rs` |
| Noteful | Notebooks as PDF, or a backup | PDF items with their handwriting as ink | `import/pdfink.rs`, `exchange/backup.rs` |
| StarNote | Notes as PDF, or a backup | PDF items with their handwriting as ink | `import/pdfink.rs`, `exchange/backup.rs` |
| Goodnotes, Notability | A whole backup folder | Every notebook in it, folders kept | `exchange/backup.rs` |

The apps show these under Import › From another app, each with one line on what to export first, and "How to export from each app" lists all of them.

## Import options

The import sheet's "3. Options" (flow 1) are `ImportOptions` in the core, passed to `import_notebook_with`, `import_pdf_export`, `import_app_export_with`, `import_backup` and the OneNote account's `import`:

| Option | On (default) | Off |
|---|---|---|
| `keep_folders` | Sections, section groups and a backup's folders become folders | Everything goes into the one new folder; taken names get " (2)" |
| `keep_ink` | Handwriting stays strokes | Goodnotes and Notability pages come in as a PDF of how they look (the notebook is written, exported with the vector PDF export and removed for good); a OneNote page's handwriting is a picture (`attachments/<note>/Handwriting.svg`) at the top of its note; a PDF export comes in as it is |
| `recordings` | Attached recordings and videos come along | They are left out (OneNote; Notability's recordings are not imported either way) |

"Recognize handwriting now" is the apps' own option: the new notebooks go to the front of the handwriting queue.

## Common to Evernote and OneNote

`Library::import_app_export(path, parent)` picks the reader by the file name (`.enex`; `.one` or `.onepkg`; `.mht` or `.mhtml`). Like a `.zip` import, the notes are first written to `.inkstead/import-tmp/<id>/` and only moved into the library when everything worked, as one new folder named after the file. A file that cannot be read leaves nothing behind. The result is the same `ImportReport` as for a `.zip` or a vault, with the source `evernote` or `onenote`.

Layout of the new folder:

```
Travel/                         one folder per export, named after the file
  Packing list.md
  Amsterdam.md
  Amsterdam (2).md              a second note with the same title
  attachments/
    Packing list/               one folder per note that has attachments
      photo.png
      ticket.pdf
```

Note file names follow [library-format.md](library-format.md#file-names): reserved characters are replaced and a taken name gets " (2)". Attachments keep their own file names where the export has one; `[`, `]`, `#`, `^` and `|` become `-` in attachment paths, so that `![[...]]` can name them.

### HTML to Markdown

Both apps store a note as HTML (Evernote's ENML is XHTML with a few extra elements). `exchange/html.rs` reads it forgivingly: HTML entities, unquoted attributes, unclosed tags and Office's conditional comments are all accepted, and unknown elements are dropped with their text kept.

| HTML | Markdown |
|---|---|
| `h1` to `h6` | `#` to `######` |
| `p`, `div` and other blocks | paragraphs (blocks inside a list item stay in the item) |
| `br` | a hard line break (`\` at the end of the line) |
| `b`, `strong`, `font-weight: bold` | `**bold**` |
| `i`, `em`, `font-style: italic` | `*italic*` |
| `s`, `del`, `text-decoration: line-through` | `~~strike~~` |
| `mark`, Evernote's `--en-highlight` | `==highlight==` |
| `code`, `pre`, Evernote's `-en-codeblock` | `` `code` `` and fenced code blocks |
| `ul`, `ol`, `li` | `-` and `1.` lists, nested lists indented |
| `blockquote` | `>` |
| `table` | a table; the first row is the header, cells are flattened to one line |
| `a href` | `[text](address)` |
| `img`, `en-media` | `![[attachments/...]]` for pictures, as Inkstead writes pasted pictures; `[name](attachments/...)` for other files |
| `hr` | `---` |

Text is escaped where Markdown would read it differently (`*`, `_` at word edges, `[`, `#` before a word, `1.` at the start of a line). Colors, fonts, sizes, alignment and positions are not kept. Arabic and other right-to-left text keeps its order; Inkstead sets the direction of each paragraph from its text, so the `dir` attribute is not needed.

Left out, and counted in the report:

| Issue kind | What |
|---|---|
| `encryptedText` | Evernote's encrypted text (`en-crypt`). It needs the password in Evernote. |
| `missingAttachment` | A picture or file the note shows but the export does not contain. |
| `unsupported` | `object`, `embed`, `iframe`, `video`, `audio`, `canvas` and `svg` elements; the detail names the element. Scripts and styles are dropped silently. |
| `appLink` | A link to a note of the other app that is not in the export. The link keeps its address, so it still opens that app. |
| `unreadable` | An attachment whose data could not be decoded. |

## Evernote (`.enex`)

Evernote exports one notebook at a time as an `.enex` file: XML with a root `<en-export>` and one `<note>` per note. This page follows Evernote's published DTDs (`evernote-export3.dtd`, `enml2.dtd`) and the ENEX and ENML descriptions on the Evernote developer site.

| ENEX | Inkstead |
|---|---|
| `<title>` | The file name; an empty title becomes "Untitled". |
| `<content>` (ENML, in CDATA or escaped) | The note's text, converted as above. |
| `<created>`, `<updated>` (`20240131T081500Z`, UTC) | `created` and `updated` in the front matter, RFC 3339. The file's modification time is set to `updated` (or `created`). |
| `<tag>` | `tags` in the front matter. White space inside a tag becomes `-`, a leading `#` is dropped. |
| `<note-attributes>`: `author`, `source-url`, `latitude` and `longitude` | `author`, `source` and `location` in the front matter. Other attributes (reminders, application data) are not kept. |
| `<resource>`: `<data encoding="base64">`, `<mime>`, `<resource-attributes><file-name>` | A file in `attachments/<note>/`. Without a file name: `Image.png`, `Attachment.pdf` and so on, the extension from the MIME type. |
| `<en-media hash="..." type="...">` | The resource whose MD5 is that hash, shown where the tag was. Resources the text does not show are listed at the end of the note. |
| `<en-todo checked="true"/>` at the start of a line, Evernote 10's `<ul style="--en-todo:true">` | `- [x]` and `- [ ]` task items; to-do lines one after another form one list |
| `<task>` (Evernote 10) with `<title>` and `<taskStatus>` | Task items at the end of the note, `completed` checked |
| A link `evernote:///view/...` or `https://www.evernote.com/shard/.../nl/...` | A link to the imported note whose title is the link's text, if there is one in the export; otherwise the original address and an `appLink` issue. |

Front matter values are written as double-quoted YAML strings, so any text is valid:

```yaml
---
created: "2024-01-31T08:15:00Z"
updated: "2024-02-01T09:30:00Z"
tags: ["travel", "to-do"]
author: "Ali"
source: "https://example.org/list"
---
```

The file is read as a stream (quick-xml). A note's text is kept in memory until its end tag, because the resources follow the text; each resource is decoded from base64 straight into a file while its MD5 is computed. Memory therefore grows with the largest single note text and the largest single base64 block, not with the size of the export.

Not imported: note history, reminders, notebook stacks (export each notebook separately; each becomes its own folder), shared notebook settings, and the ink of Evernote's old handwriting notes (they come in as their PNG preview when the export has one).

## OneNote

### What is possible without an account

| Route | Status |
|---|---|
| A section file (`.one`) from OneNote for Windows (2010 and later) | Imported (M9). |
| A notebook package (`.onepkg`, File › Export › Notebook in OneNote for Windows) | Imported (M9). |
| "Single File Web Page" (`.mht`) from OneNote for Windows | Imported. |
| PDF export (Windows, Mac, web) | Imported as a PDF item through the normal file import. |
| Microsoft Graph with a Microsoft account (ORG-19 step 3) | Imported, see "Through a Microsoft account" below. |

### `.one` and `.onepkg`

A section is a revision store ([MS-ONESTORE]): a 1024-byte header, then lists of file nodes that describe object spaces, their revisions and the objects of each revision as property sets. What the objects mean (pages, outlines, paragraphs, pictures, tables) is [MS-ONE]. Ink is not in the public specifications; its structures are known from reverse engineering. A `.onepkg` is a Microsoft Cabinet archive ([MS-CAB]), compressed with LZX, that holds the notebook's table of contents (`.onetoc2`), one `.one` per section and a folder with its own `.onetoc2` per section group.

**Libraries.** The core uses two crates rather than its own parser:

| Crate | License | What for | Why |
|---|---|---|---|
| `onenote_parser` 2.1 | MPL-2.0 | `.one` and `.onetoc2`, desktop files and OneDrive copies ([MS-FSSHTTPB]), ink | The only Rust reader of the format; by its documentation it reads files from OneNote 2016, 2019, LTSC and Microsoft 365, including ink. MPL-2.0 is file-level copyleft and allows use in a GPL-3.0 program (MPL-2.0 section 3.3); its files are used unchanged. |
| `cab` 0.6 (with `lzxd`) | MIT; MIT or Apache-2.0 | `.onepkg` | Reads LZX, MSZIP and stored cabinets; small. |

Both are pure Rust and work offline on every platform the core builds for. Their own dependencies (`encoding_rs`, `uuid`, `widestring`, `lru`, `typed-path` and others) are MIT, Apache-2.0 or BSD. Writing a parser in the core was considered; it would repeat the crate's work without its test corpus, and ink would still have to follow the same reverse engineering.

**The check before parsing** (`exchange/onenote/store.rs`, written from [MS-ONESTORE] 2.3 to 2.5). It reads the header and walks the file node lists, nothing else:

- `guidFileType` tells a section from a table of contents. A `.onetoc2` (or a section file that is one) is refused with a message that asks for the package or the `.one` files.
- A password-protected section keeps its pages encrypted. Every revision manifest of an encrypted object space holds an `ObjectDataEncryptionKeyV2FNDX` node (0x07C), and `RevisionManifestStart6FND.odcsDefault` is 2 ([MS-ONESTORE] 2.1.9, 2.5.7, 2.5.19). A single section fails with "the section is protected with a password: remove the password in OneNote (Review, Password) and export it again". In a package the section is left out with an `encrypted` issue that names it, and the other sections come in.
- Files from OneDrive use another packing and are left to the parser.

The walk stops at damaged references, at lists that point at each other and after 100,000 lists or 4 million nodes. It reads one list fragment at a time, so a large section is never read into memory as a whole.

**Unpacking a package** (`exchange/onenote/package.rs`). The cabinet is unpacked into the import's staging folder with the limits of a `.zip`: a name with `..` or a drive letter is skipped, and all files together may not unpack to more than 100 times the package (and never more than 64 GB). The top `.onetoc2` lists the sections in OneNote's order; the recycle bin (`OneNote_RecycleBin`) is skipped. A section the parser cannot read is an `unreadable` issue with the reason; the other sections come in.

**What a page becomes.** One Markdown note per page, named after the page's title (cut at a word after 100 characters; "Untitled" when there is none), in the section's folder:

```
School/                          the package, named after the file
  Biology/                       one folder per section
    Cell.md
    Cell.ink                     the handwriting of the page "Cell"
    Photosynthesis.md
    attachments/
      Cell/
        image.png
  Year 2/                        a section group
    Chemistry/
      Atoms.md
```

A single `.one` becomes one folder, named after the file, with the pages in it.

| OneNote | Markdown |
|---|---|
| Page created and modified time, author | `created`, `updated`, `author` in the front matter; the file's modification time is `updated` |
| Outlines (text boxes) | One after another, top to bottom, then left to right; positions are not kept |
| Paragraphs in the styles Heading 1 to Heading 6 | `#` to `######` |
| Bold, italic, strikethrough, highlight | `**bold**`, `*italic*`, `~~strike~~`, `==highlight==`. Underline, fonts, sizes and colors are not kept. |
| A soft line break (Shift+Enter) | A hard line break (`\` at the end of the line) |
| Bulleted and numbered lists, nested | `-` and `1.` lists, indented; a restarted numbering starts at its number |
| Indented paragraphs that are not a list | Paragraphs at the level of their parent (Markdown has no indent) |
| Links (`HYPERLINK` field) | `[text](address)`; the field code is not text |
| To Do tag | `- [ ]` or `- [x]` task item |
| Other tags (Important, Question, own tags) | `#Important` and so on after the paragraph |
| Tables | A table; the first row is the header, a cell's paragraphs are joined with `<br>`, a table in a cell becomes its text |
| Pictures | `attachments/<note>/` and `![[...]]`; the name is OneNote's file name or `image.<type>` |
| Attached files, audio and video recordings | `attachments/<note>/` and a link with the file name |
| Equations | Their text, in the Unicode math letters OneNote stores (`𝑎=𝑏`); the layout of fractions and roots is lost |

**Handwriting.** The strokes of a page go into a notebook named like the note, with one page that holds all of them, and the note links to it on its first line (`[[Cell.ink]]`). A page with nothing but handwriting becomes only the notebook. Per stroke:

| OneNote | Inkstead |
|---|---|
| Points (0.01 mm, the first absolute, then differences) | Points in pt: 1 unit is 72/2540 pt |
| Position of the ink object (half inches from the page corner, or from its outline) | Added to the points |
| Color (a COLORREF, red in the low byte) | The stroke color |
| Pen width and height | The stroke width (the larger of the two) |
| A translucent stroke | Highlighter; any other stroke is a ballpoint pen |

The ink page is at least A4 and grows to the farthest stroke plus half an inch. The page's text is not on it, so the handwriting moves up until its top stroke is half an inch below the top of the page (in OneNote it often stands below the text); strokes left of the page move onto it. The strokes keep their places to each other. Lost: pressure (OneNote stores it for some pens, the parser does not give it), the pen tip shape, the order of strokes against text, and handwriting recognition (OneNote's recognized words are not copied; Inkstead can recognize the notebook again). Handwriting written into a line of text (inline ink, between typed words) cannot stand in Markdown; it goes onto the ink page word by word from the corner of its outline, one line per paragraph, so it is readable but not laid out as in OneNote. Ink inside a table cell is left out with an `unsupported` issue.

Also not imported: page versions and the recycle bin, subpage levels (subpages become notes next to their parent page), page and section colors, page templates and backgrounds, OneNote's "printout" pictures of attached files (the file itself is attached), and the alt text OneNote fills with text it recognized in a picture.

**Errors.** The file is not touched and nothing is written when it cannot be read: "not a OneNote section: …" or "not a OneNote package: …" with the parser's reason, "the package holds no notebook (.onetoc2)", the table of contents message and the password message above.

**Tests.** `exchange/onenote_tests.rs` imports real sections saved by OneNote for Windows (from the test suites of Apache Tika and onenote.rs, licenses in `tests/fixtures/onenote/README.md`): lists, tables, formatting, links, tags, an equation, pictures, an attached file and handwriting. Packages are put together in the test with the `cab` crate from those sections; the password-protected section is built from [MS-ONESTORE] in `store.rs`, because no real one may be shipped. An ignored test, `onenote_samples`, imports every file in a folder and draws the handwriting as PNG; it was run on 28 sections from both projects (among them inline ink and scaled ink): all import except three damaged files from Tika's fuzzing set, which fail with a message.

### Through a Microsoft account

`exchange/graph.rs` reads notebooks with Microsoft Graph's OneNote API, read-only.

**Signing in.** OAuth 2 with PKCE as a public client, no secret: `onenote_sign_in_start(client_id, redirect_uri)` gives the URL for the platform's browser session (`ASWebAuthenticationSession`, a Custom Tab, the HarmonyOS browser) with the scopes `Notes.Read offline_access` and `prompt=select_account`; `onenote_sign_in_finish(redirect_url)` checks the `state`, exchanges the code with the verifier and returns a `OneNoteAccount`. The tokens stay in that object, never on disk or in a log, and are dropped by `sign_out` or when the object goes away; the refresh token only keeps a long import going. The access token is only sent to the Graph host itself: a picture in a page that points anywhere else is not fetched (it is reported as missing).

**The app registration** (Microsoft Entra admin center, App registrations): supported account types "Accounts in any organizational directory and personal Microsoft accounts" (the `common` endpoint), the delegated permission `Notes.Read` (and `offline_access`), no client secret. Redirect URIs:

| Platform | Entra platform | Redirect URI |
|---|---|---|
| iPad | iOS / macOS, bundle id `org.inkstead.app` | `msauth.org.inkstead.app://auth` |
| Android | Mobile and desktop applications, custom | `org.inkstead.app://onenote` |
| HarmonyOS | Mobile and desktop applications, custom | `org.inkstead.app://onenote` |

The client id comes from the build: `INKSTEAD_ONENOTE_CLIENT_ID` (iPad, `scripts/generate.sh`), `inkstead.onenoteClientId` (Android, `~/.gradle/gradle.properties`) and `BuildConfig.ONENOTE_CLIENT_ID` (HarmonyOS). When it is empty the OneDrive client id is used, so one Entra app can serve both (add `Notes.Read` and the redirects above to it); when both are empty, "Sign in with Microsoft" is shown dimmed with "Not configured in this build".

**Reading.** `notebooks()` lists the notebooks (`/me/onenote/notebooks`), all section groups and all sections (`/me/onenote/sectionGroups` and `/me/onenote/sections` with their parent notebook and group expanded), so a section knows its groups. `import(library, ids, parent, options)` takes notebook or section ids, lists the pages of each section (`/sections/{id}/pages`, `pagelevel=true`, sorted by OneNote's `order`), then reads each page's content with `includeInkML=true`. Lists come 100 at a time through `@odata.nextLink`. A request answered 429, 502, 503 or 504 is tried again up to six times, after `Retry-After` or a growing wait (at most a minute); a 401 refreshes the token once. A section whose pages cannot be listed with 403 (a password-protected section) is reported as `encrypted` with the hint to unlock it in OneNote; the rest comes in. More than 20,000 pages at once is refused with a message to import fewer notebooks. `progress()` gives sections and pages done of the total, and the page being read; `cancel()` stops after the current page, and nothing of the import is kept.

**What a page becomes.** The same layout as a `.onepkg`: one new folder, named after the notebook (or "OneNote" for several), with a folder per section group and section, a Markdown note per page with `created` and `updated` in the front matter. The page's HTML goes through the same HTML reader as an `.mht`, with Graph's own markup: `data-tag="to-do"` and `to-do:completed` on a paragraph or list item become task checkboxes; `<img>` is fetched from `data-fullres-src` (else `src`) into the note's attachments; `<object data-attachment="name" data="...">` is an attached file. The page's InkML (W3C Ink Markup Language) is read from the second part of the `multipart/related` answer: traces in HIMETRIC (1 unit is 72/2540 pt), with the explicit, first-difference and second-difference value qualifiers, pressure from the `F` channel over its `max`, the brush's width, color, and transparency or rectangle tip as a highlighter. The strokes go onto one ink page as for a `.one` file, and a page with nothing but handwriting becomes only the notebook.

**Tests.** `tests/onenote_graph.rs` runs the whole route against an in-test fake of the sign-in and Graph: PKCE, nested section groups, a second list page through `nextLink`, a throttled first request, pictures and files, To Do tags, InkML, an outside picture that must not get the token, the options, sign-out, and a cancelled import leaving nothing.

### `.mht`

An `.mht` is a MIME message (MHTML, RFC 2557): `multipart/related` with the page as `text/html` and every picture as its own part, base64 or quoted-printable, named by `Content-Location` (OneNote uses `file:///C:/.../<page>_files/image001.png`) or `Content-ID`. The reader:

1. Splits the message into parts and decodes them. The page's character set is taken from its `Content-Type`; UTF-8 (with or without a byte order mark), UTF-16 with a byte order mark, Windows-1252 and Latin-1 are read.
2. Takes the first `text/html` part as the page and its `<title>` as the note's name (the file name when there is none).
3. Converts the page as above. A picture is looked up by `cid:`, by its address relative to the page, or, if only one part has that file name, by the file name.

OneNote writes the page title and its date and time as the first paragraphs; they stay in the note as text. Handwriting is in the export only as pictures, so it comes in as pictures. A section saved as one web page becomes one note with all its pages one after another. Links to other OneNote pages (`onenote:`) keep their address and are reported as `appLink`.

`.mht` files from browsers and Word are read the same way.

## Niman

Niman keeps its notes as Markdown files in a folder, with subfolders and attachments next to them. Import › From another app › Niman opens the folder picker and imports the folder as a copy, exactly like an Obsidian vault without `.obsidian/` (ORG-15, ORG-16): notes, folders, pictures and links are kept and links that would point elsewhere in the library are rewritten. The report's source is `folder`.

## Noteful and StarNote

Neither app documents a file format of its own for exchange. Noteful's help pages describe exporting one or more notebooks, and its App Store page names PDF; StarNote's App Store page names PDF and PNG. Both PDFs import as PDF items that can be read, searched and written on in Inkstead, with page order kept, and their handwriting comes back as ink (below). Pages exported as PNG import as pictures.

### Ink recovered from a PDF export

`Library::import_pdf_export` reads the PDF with a small reader of its own (`import/pdflite.rs`, pure Rust, so it works where PDFium is not built in, such as HarmonyOS): cross-reference tables and streams (also hybrid files and object streams, with a rebuild by scanning when they are damaged), the page tree with inherited boxes and rotation, and streams in Flate (with PNG and TIFF predictors), ASCIIHex and ASCII85. `import/pdfink.rs` then interprets each page's content stream (the graphics state, `cm`, line width, caps and joins, colors in gray, RGB, CMYK and ICC-based spaces, `ExtGState` opacity and blend mode, and form XObjects) and looks at every painted path:

| What is drawn | Becomes |
|---|---|
| A stroked path with curves or six or more points, or with round caps or joins, 0.15 to 60 pt wide | A stroke along its points with its width and color |
| A filled path whose every piece is long and thin (4πA/P² under 0.3, average width 2A/P between 0.15 and 30 pt), the way most apps draw variable-width ink | A stroke along the middle of the outline: the two end caps are found where the outline turns by about half a circle within one width, the two sides between them are walked together, and the stroke's width is the median distance between them |
| A small round filled piece (radius up to 6 pt) | A dot |
| An `/Ink` annotation (not hidden) | A stroke per ink list, with its border width, color and opacity |

When the two sides span a loop instead of the ink, the importer can mistake the width of a letter for the width of the pen. It keeps the original fill in the PDF if the median distance exceeds 1.5 times the average width or any sampled distance exceeds three times that width. It also keeps a compound fill when the bounding boxes of its pieces overlap, since one piece may cut a hole in another. A stroked path stays in the PDF if the transform stretches the pen beyond a 2:1 axis ratio. These paths remain visible but are not editable.

Straight lines along the page (ruled and squared paper), rectangles, text, pictures, clipping paths and fills that are not ink stay in the PDF. A form XObject drawn more than once (a template or a stamp) or one that shows text (a page of an imported document) is left alone. Translucent ink, or ink with the Multiply or Darken blend mode, becomes highlighter.

The recovered paths and annotations are taken out of the PDF with an incremental update (new versions of the page dictionary, the page's content stream and the changed forms after the end of the file, with a cross-reference table or stream like the file's own); the rest of the file stays byte for byte. The copy is read back to check it still has every page, and it is written as a PDF item with the strokes on its pages, as if they had been written in Inkstead. A PDF that is encrypted, cannot be read, has damaged cross-references or holds no ink comes in unchanged.

Tests in `import/pdfink.rs` and `import/pdflite.rs` use PDFs built in the test: stroked curves with a ruled line and text beside them, a filled outline with round caps, an Ink annotation, a transformed page, damaged cross-references, an incremental update read back, and a notebook exported by Inkstead's own vector PDF export (strokes as filled outlines) that comes back as one stroke. No export from a real Noteful or StarNote account was available; the recovery follows what PDF writers produce for ink in general.

### Backups

Their own backup formats have no public description and no sample files. `Library::import_backup` takes a backup folder or archive best effort: a folder, or a zip archive (also with Noteful's `.nbk` name, which is said to be a zip), is opened, and every file Inkstead can read comes in through its own import (notebooks, PDFs with their ink, Evernote and OneNote exports, pictures, Markdown, EPUB), into one new folder named after the backup with its folders kept. A file that cannot be read is listed in the report as `unreadable`; a backup with nothing readable fails with "export your notebooks as PDF in the app and import those". The same route takes a Goodnotes backup folder of `.goodnotes` files and a Notability auto-backup folder of `.note` files.

## Sources

- Evernote, "Understanding the Evernote Markup Language (ENML)" and the ENEX DTDs `evernote-export3.dtd` and `enml2.dtd`, xml.evernote.com.
- Microsoft, [MS-ONESTORE]: OneNote Revision Store File Format (v20250520), [MS-ONE]: OneNote File Format, [MS-CAB]: Cabinet File Format, and [MS-FSSHTTPB], Open Specifications.
- `onenote_parser` (onenote.rs), documentation and sources, for the ink structures that the specifications leave out.
- IETF, RFC 2557: MIME Encapsulation of Aggregate Documents, such as HTML (MHTML); RFC 2045: MIME (base64, quoted-printable).
- Noteful Support Center, "Export one or more notebooks"; Noteful and StarNote listings on the App Store.

The test files in `exchange/app_tests.rs` and the unit tests next to the readers were written by hand from these descriptions; no export from a real account is used. The OneNote sections in `tests/fixtures/onenote/` come from open source test suites, see above.
