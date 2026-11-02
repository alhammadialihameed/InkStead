// SPDX-License-Identifier: GPL-3.0-or-later

//! Imports from other note apps. The exports are written here by hand,
//! after the published format descriptions; none comes from a real account.

use std::fs;
use std::path::Path;

use md5::{Digest as _, Md5};

use super::*;
use crate::{Library, SortOrder};

const PNG: &[u8] = b"\x89PNG\r\n\x1a\nnot really a picture";
const PDF: &[u8] = b"%PDF-1.4\n%%EOF\n";

fn b64(bytes: &[u8]) -> String {
    // Standard alphabet, wrapped at 76 like Evernote does.
    let url = crate::util::b64_encode(bytes);
    let mut std: String = url.replace('-', "+").replace('_', "/");
    while !std.len().is_multiple_of(4) {
        std.push('=');
    }
    std.as_bytes()
        .chunks(76)
        .map(|c| String::from_utf8_lossy(c).into_owned())
        .collect::<Vec<_>>()
        .join("\n")
}

fn md5_hex(bytes: &[u8]) -> String {
    crate::util::hex(&Md5::digest(bytes))
}

fn enex() -> String {
    let png = md5_hex(PNG);
    format!(
        r#"<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE en-export SYSTEM "http://xml.evernote.com/pub/evernote-export4.dtd">
<en-export export-date="20241005T101500Z" application="Evernote" version="10.105">
  <note>
    <title>Packlijst</title>
    <created>20240131T081500Z</created>
    <updated>20240201T093000Z</updated>
    <tag>reizen</tag>
    <tag>to do</tag>
    <note-attributes>
      <author>Ali</author>
      <source-url>https://example.org/lijst</source-url>
    </note-attributes>
    <content><![CDATA[<?xml version="1.0" encoding="UTF-8" standalone="no"?>
<!DOCTYPE en-note SYSTEM "http://xml.evernote.com/pub/enml2.dtd">
<en-note><div><b>Mee</b>nemen&nbsp;&amp; niet vergeten:</div>
<div><en-todo checked="true"/>Paspoort</div>
<div><en-todo/>Oplader</div>
<div><en-media hash="{png}" type="image/png" /></div>
<div>Zie <a href="evernote:///view/123/s1/aaaa/aaaa/">Amsterdam</a> en <a href="evernote:///view/123/s1/bbbb/bbbb/">Weg</a>.</div>
<div><en-crypt hint="pin">ZGF0YQ==</en-crypt></div>
<div dir="rtl">قائمة السفر</div>
<ul><li>Eén</li><li>Twee</li></ul>
<table><tr><td>Dag</td><td>Plaats</td></tr><tr><td>1</td><td>Utrecht</td></tr></table>
</en-note>]]></content>
    <resource>
      <data encoding="base64">
{png_data}
      </data>
      <mime>image/png</mime>
      <width>10</width>
      <height>10</height>
      <resource-attributes><file-name>foto.png</file-name></resource-attributes>
    </resource>
    <resource>
      <data encoding="base64">{pdf_data}</data>
      <mime>application/pdf</mime>
      <resource-attributes><file-name>ticket.pdf</file-name></resource-attributes>
    </resource>
  </note>
  <note>
    <title>Amsterdam</title>
    <created>20240102T120000Z</created>
    <content>&lt;en-note&gt;&lt;h1&gt;Musea&lt;/h1&gt;&lt;p&gt;Rijksmuseum&lt;/p&gt;&lt;/en-note&gt;</content>
    <task>
      <title>Tickets kopen</title>
      <taskStatus>completed</taskStatus>
    </task>
    <task>
      <title>Hotel bellen</title>
      <taskStatus>open</taskStatus>
    </task>
  </note>
  <note>
    <title>Amsterdam</title>
    <content><![CDATA[<en-note><div>Tweede notitie met dezelfde titel</div></en-note>]]></content>
  </note>
</en-export>
"#,
        png_data = b64(PNG),
        pdf_data = b64(PDF),
    )
}

fn names(dir: &Path) -> Vec<String> {
    let mut out: Vec<String> = fs::read_dir(dir)
        .unwrap()
        .filter_map(|e| e.ok())
        .map(|e| e.file_name().to_string_lossy().into_owned())
        .collect();
    out.sort();
    out
}

#[test]
fn evernote_notebook_becomes_a_folder_of_notes() {
    let src = tempfile::tempdir().unwrap();
    let path = src.path().join("Reizen.enex");
    fs::write(&path, enex()).unwrap();
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();

    let report = lib.import_app_export(&path, "").unwrap();
    assert_eq!(report.source, ImportSource::Evernote);
    assert_eq!(report.folder, "Reizen");
    assert_eq!((report.notes, report.files, report.folders), (3, 2, 0));

    let top = dir.path().join("Reizen");
    assert_eq!(
        names(&top),
        vec![
            "Amsterdam (2).md",
            "Amsterdam.md",
            "Packlijst.md",
            "attachments"
        ]
    );
    assert_eq!(
        names(&top.join("attachments/Packlijst")),
        vec!["foto.png", "ticket.pdf"]
    );
    assert_eq!(
        fs::read(top.join("attachments/Packlijst/foto.png")).unwrap(),
        PNG
    );
    assert_eq!(
        fs::read(top.join("attachments/Packlijst/ticket.pdf")).unwrap(),
        PDF
    );

    let note = fs::read_to_string(top.join("Packlijst.md")).unwrap();
    assert_eq!(
        note,
        "---\n\
         created: \"2024-01-31T08:15:00Z\"\n\
         updated: \"2024-02-01T09:30:00Z\"\n\
         tags: [\"reizen\", \"to-do\"]\n\
         author: \"Ali\"\n\
         source: \"https://example.org/lijst\"\n\
         ---\n\n\
         **Mee**nemen & niet vergeten:\n\n\
         - [x] Paspoort\n\
         - [ ] Oplader\n\n\
         ![[attachments/Packlijst/foto.png]]\n\n\
         Zie [Amsterdam](Amsterdam.md) en [Weg](evernote:///view/123/s1/bbbb/bbbb/).\n\n\
         قائمة السفر\n\n\
         - Eén\n\
         - Twee\n\n\
         | Dag | Plaats |\n\
         | --- | --- |\n\
         | 1 | Utrecht |\n\n\
         [ticket.pdf](attachments/Packlijst/ticket.pdf)\n"
    );
    // The library reads the tags from the front matter.
    let tags = crate::markdown::props::tags(&note);
    assert!(tags.contains(&"reizen".to_owned()) && tags.contains(&"to-do".to_owned()));

    let amsterdam = fs::read_to_string(top.join("Amsterdam.md")).unwrap();
    assert_eq!(
        amsterdam,
        "---\ncreated: \"2024-01-02T12:00:00Z\"\n---\n\n# Musea\n\nRijksmuseum\n\n\
         - [x] Tickets kopen\n- [ ] Hotel bellen\n"
    );

    // The file times are the note's.
    let modified = fs::metadata(top.join("Packlijst.md"))
        .unwrap()
        .modified()
        .unwrap()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap()
        .as_secs();
    assert_eq!(modified, 1_706_779_800);

    let issues: Vec<(ImportIssueKind, &str, &str)> = report
        .issues
        .iter()
        .map(|i| (i.kind, i.path.as_str(), i.detail.as_str()))
        .collect();
    assert!(issues.contains(&(ImportIssueKind::EncryptedText, "Reizen/Packlijst.md", "")));
    assert!(issues.contains(&(ImportIssueKind::AppLink, "Reizen/Packlijst.md", "Weg")));
    assert_eq!(report.issue_count, 2, "{issues:?}");
    assert_eq!(report.unresolved_links, 0);
}

#[test]
fn evernote_missing_and_broken_attachments_are_reported() {
    let src = tempfile::tempdir().unwrap();
    let path = src.path().join("Kapot.enex");
    fs::write(
        &path,
        r#"<?xml version="1.0" encoding="UTF-8"?>
<en-export><note><title></title>
<content><![CDATA[<en-note><en-media hash="00112233445566778899aabbccddeeff" type="image/png"/><object data="x"></object></en-note>]]></content>
<resource><data encoding="base64">!!!not base64</data><mime>image/jpeg</mime></resource>
</note></en-export>"#,
    )
    .unwrap();
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let report = lib.import_app_export(&path, "").unwrap();
    let kinds: Vec<ImportIssueKind> = report.issues.iter().map(|i| i.kind).collect();
    assert!(kinds.contains(&ImportIssueKind::MissingAttachment));
    assert!(kinds.contains(&ImportIssueKind::Unreadable));
    assert!(kinds.contains(&ImportIssueKind::Unsupported));
    assert!(dir.path().join("Kapot/Untitled.md").is_file());
}

#[test]
fn broken_exports_leave_nothing() {
    let src = tempfile::tempdir().unwrap();
    let not_xml = src.path().join("a.enex");
    fs::write(&not_xml, "<en-export><note><title>x</note>").unwrap();
    let other_xml = src.path().join("b.enex");
    fs::write(&other_xml, "<html><body/></html>").unwrap();
    let not_mime = src.path().join("c.mht");
    fs::write(&not_mime, "just text").unwrap();
    let wrong = src.path().join("d.txt");
    fs::write(&wrong, "x").unwrap();

    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    for p in [&not_xml, &other_xml, &not_mime, &wrong] {
        assert!(lib.import_app_export(p, "").is_err(), "{p:?}");
    }
    assert!(
        lib.list_folder("", SortOrder::default())
            .unwrap()
            .is_empty()
    );
    let tmp = dir.path().join(".inkstead/import-tmp");
    assert_eq!(fs::read_dir(&tmp).map(|d| d.count()).unwrap_or(0), 0);
}

#[test]
fn onenote_web_page_becomes_a_note_with_pictures() {
    // The shape of a page that OneNote for Windows saves as "Single File
    // Web Page": quoted-printable HTML, base64 pictures in `<page>_files/`.
    let html = "<html xmlns:o=3D\"urn:schemas-microsoft-com:office:office\">\r\n\
        <head><meta http-equiv=3DContent-Type content=3D\"text/html; charset=3Dutf-8\">\r\n\
        <title>Biologie =E2=80=93 cellen</title></head>\r\n\
        <body lang=3Dnl style=3D'font-family:Calibri;font-size:11.0pt'>\r\n\
        <div style=3D'direction:ltr;margin-top:0in'>\r\n\
        <p style=3D'margin:0in;font-size:20.0pt'><span lang=3Dnl>Biologie =E2=80=93 cellen</span></p>\r\n\
        <p style=3D'margin:0in;font-size:10.0pt;color:#767676'>maandag 7 oktober 2024</p>\r\n\
        </div>\r\n\
        <div style=3D'position:absolute;left:48px;top:115px'>\r\n\
        <p style=3D'margin:0in'><span style=3D'font-weight:bold'>Celkern</span> bevat het DNA.</p>\r\n\
        <ul type=3Ddisc><li><p style=3D'margin:0in'>Mitochondri=C3=ABn</p></li>\r\n\
        <li><p style=3D'margin:0in'>Ribosomen</p></li></ul>\r\n\
        <p><![if !vml]><img width=3D200 height=3D100 src=3D\"Biologie_files/image001.png\" alt=3D\"Ink\"><![endif]></p>\r\n\
        <p><a href=3D\"onenote:#Planten&amp;section-id=3D{1}\">Planten</a></p>\r\n\
        </div></body></html>\r\n";
    let mht = format!(
        "From: <Saved by OneNote>\r\nSubject: Biologie\r\nMIME-Version: 1.0\r\n\
         Content-Type: multipart/related;\r\n\tboundary=\"----=_NextPart_01DB18B4.5A0F3C20\"\r\n\r\n\
         This document is a Single File Web Page, also known as a Web Archive file.\r\n\r\n\
         ------=_NextPart_01DB18B4.5A0F3C20\r\n\
         Content-Location: file:///C:/D0B1E1F2/Biologie.htm\r\n\
         Content-Transfer-Encoding: quoted-printable\r\n\
         Content-Type: text/html; charset=\"utf-8\"\r\n\r\n\
         {html}\r\n\
         ------=_NextPart_01DB18B4.5A0F3C20\r\n\
         Content-Location: file:///C:/D0B1E1F2/Biologie_files/image001.png\r\n\
         Content-Transfer-Encoding: base64\r\n\
         Content-Type: image/png\r\n\r\n\
         {png}\r\n\
         ------=_NextPart_01DB18B4.5A0F3C20--\r\n",
        png = b64(PNG).replace('\n', "\r\n"),
    );
    let src = tempfile::tempdir().unwrap();
    let path = src.path().join("Biologie.mht");
    fs::write(&path, mht).unwrap();
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();

    let report = lib.import_app_export(&path, "").unwrap();
    assert_eq!(report.source, ImportSource::OneNote);
    assert_eq!(report.folder, "Biologie");
    assert_eq!((report.notes, report.files, report.folders), (1, 1, 0));
    let top = dir.path().join("Biologie");
    let note = fs::read_to_string(top.join("Biologie – cellen.md")).unwrap();
    assert_eq!(
        note,
        "Biologie – cellen\n\n\
         maandag 7 oktober 2024\n\n\
         **Celkern** bevat het DNA.\n\n\
         - Mitochondriën\n\
         - Ribosomen\n\n\
         ![[attachments/Biologie – cellen/image001.png]]\n\n\
         [Planten](onenote:#Planten&section-id={1})\n"
    );
    assert_eq!(
        fs::read(top.join("attachments/Biologie – cellen/image001.png")).unwrap(),
        PNG
    );
    let kinds: Vec<(ImportIssueKind, &str)> = report
        .issues
        .iter()
        .map(|i| (i.kind, i.detail.as_str()))
        .collect();
    assert_eq!(kinds, vec![(ImportIssueKind::AppLink, "Planten")]);
}

#[test]
fn source_by_file_name() {
    assert_eq!(
        app_export_source("My Notes.ENEX"),
        Some(ImportSource::Evernote)
    );
    assert_eq!(app_export_source("Page.mht"), Some(ImportSource::OneNote));
    assert_eq!(app_export_source("Page.mhtml"), Some(ImportSource::OneNote));
    assert_eq!(
        app_export_source("Notebook.onepkg"),
        Some(ImportSource::OneNote)
    );
    assert_eq!(app_export_source("Notebook.onetoc2"), None);
    assert_eq!(app_export_source("Notes.txt"), None);
}

#[test]
fn imported_pictures_show_in_the_reading_view() {
    let src = tempfile::tempdir().unwrap();
    let path = src.path().join("Reizen.enex");
    fs::write(&path, enex()).unwrap();
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    lib.import_app_export(&path, "").unwrap();
    let text = fs::read_to_string(dir.path().join("Reizen/Packlijst.md")).unwrap();
    let html = lib.markdown_html(&text, "Reizen/Packlijst.md").unwrap();
    assert!(html.contains("src=\"file://"), "{html}");
    assert!(html.contains("attachments/Packlijst/foto.png"), "{html}");
}
