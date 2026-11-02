# OneNote test files

Sections saved by OneNote for Windows, taken from the test suites of two open source projects. They are used by
`src/exchange/onenote_tests.rs`; the `.onepkg` packages and the password-protected section are put together by the
tests themselves.

| File | Source | License |
| --- | --- | --- |
| `tables-lists.one` | Apache Tika, `testOneNoteTablesLists.one` | Apache-2.0 |
| `attached-file.one` | Apache Tika, `testOneNoteEmbeddedWordDoc.one` | Apache-2.0 |
| `picture.one` | Apache Tika, `testOneNoteEmbeddedImage.one` | Apache-2.0 |
| `simple.one` | Apache Tika, `testOneNote2016.one` | Apache-2.0 |
| `links-tags.one` | onenote.rs, `handwriting_recognition.one` | MPL-2.0 |
| `Open Notebook.onetoc2` | onenote.rs, `New Section Group/Open Notebook.onetoc2` | MPL-2.0 |

- Apache Tika: <https://github.com/apache/tika>, `tika-parsers/.../tika-parser-microsoft-module/src/test/resources/test-documents/`.
  Copyright The Apache Software Foundation, licensed under the Apache License 2.0.
- onenote.rs: <https://github.com/msiemens/onenote.rs>, `crates/parser/tests/samples/`. Copyright Markus Siemens, licensed under the
  Mozilla Public License 2.0 (<https://mozilla.org/MPL/2.0/>).

The files are unchanged apart from their names. `Open Notebook.onetoc2` is a table of contents as OneDrive stores it; it lists
`New Section 1.one` and `New Section 2.one`.
