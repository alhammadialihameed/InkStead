# Import from other note apps

How `inkstead-core` brings in notes from Evernote, OneNote, Niman, Noteful and StarNote (ORG-19, M8). Goodnotes and Notability have their own page, [goodnotes-notability.md](goodnotes-notability.md).

| App | What the user exports there | What Inkstead makes of it | Where |
|---|---|---|---|
| Evernote | A notebook as `.enex` | A folder of Markdown notes with attachments, tags and dates | `exchange/enex.rs` |
| OneNote | A page or section as "Single File Web Page" (`.mht`) | A folder with one Markdown note and its pictures | `exchange/mht.rs` |
| Niman | Its notes folder (Markdown) | A copy of the folder, notes and subfolders kept | `import_folder` (ORG-15) |
| Noteful | Notebooks as PDF | PDF items, to read and write on | the normal file import |
| StarNote | Notes as PDF | PDF items, to read and write on | the normal file import |

The apps show these under Import › From another app, each with one line on what to export first.

## Common to Evernote and OneNote

`Library::import_app_export(path, parent)` picks the reader by the file name (`.enex`; `.mht` or `.mhtml`). Like a `.zip` import, the notes are first written to `.inkstead/import-tmp/<id>/` and only moved into the library when everything worked, as one new folder named after the file. A file that cannot be read leaves nothing behind. The result is the same `ImportReport` as for a `.zip` or a vault, with the source `evernote` or `onenote`.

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
| "Single File Web Page" (`.mht`) from OneNote for Windows (2016 and Microsoft 365) | Imported. |
| PDF export (Windows, Mac, web) | Imported as a PDF item through the normal file import. |
| `.one` sections and `.onepkg` notebook packages | Not imported in this version; see below. |
| Microsoft Graph with a Microsoft account (ORG-19 step 3) | Not in this version: the task was to stay without an online account. |

A `.onepkg` is a Microsoft Cabinet archive holding a notebook's `.one` section files and its `.onetoc2` table of contents. The `.one` files use the revision store format described in Microsoft's open specifications [MS-ONESTORE] and [MS-ONE]. Reading them is a large piece of work (object spaces, revisions, property sets, ink as its own binary structures), and the desktop files differ from the copies OneDrive hands out ([MS-FSSHTTPB]). The open-source `onenote_parser` crate (MPL-2.0) reads both kinds of `.one`; a later version could use it, together with a CAB reader for `.onepkg`. It was not added now because test files have to be made with OneNote itself, which this Mac does not have, and a parser that cannot be tested against real files should not ship. Until then the app asks for a web page or PDF export.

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

Neither app documents a file format of its own for exchange. Noteful's help pages describe exporting one or more notebooks, and its App Store page names PDF; StarNote's App Store page names PDF and PNG. Both PDFs import as PDF items that can be read, searched and written on in Inkstead, with page order kept. Handwriting in such a PDF stays part of the PDF; it is not turned back into editable strokes. ORG-19 step 5 asks for `/Ink` annotations to be recovered as strokes; that is not done yet. Pages exported as PNG import as pictures.

Their own backup or sync formats are not read: there is no public description and no sample files to test against. ORG-19 step 5 asks for native import only once there is a sample corpus.

## Sources

- Evernote, "Understanding the Evernote Markup Language (ENML)" and the ENEX DTDs `evernote-export3.dtd` and `enml2.dtd`, xml.evernote.com.
- Microsoft, [MS-ONESTORE]: OneNote Revision Store File Format, and [MS-ONE]: OneNote File Format, Open Specifications.
- IETF, RFC 2557: MIME Encapsulation of Aggregate Documents, such as HTML (MHTML); RFC 2045: MIME (base64, quoted-printable).
- Noteful Support Center, "Export one or more notebooks"; Noteful and StarNote listings on the App Store.

The test files in `exchange/app_tests.rs` and the unit tests next to the readers were written by hand from these descriptions; no export from a real account is used.
