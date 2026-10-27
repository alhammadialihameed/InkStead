// SPDX-License-Identifier: GPL-3.0-or-later

use std::collections::HashMap;

use chrono::TimeZone;

use super::*;
use crate::library::Library;

fn fixed() -> DateTime<FixedOffset> {
    // Sunday 25 October 2026, 14:32:07 in Amsterdam (UTC+1).
    FixedOffset::east_opt(3600)
        .unwrap()
        .with_ymd_and_hms(2026, 10, 25, 14, 32, 7)
        .unwrap()
}

fn run(template: &str, lang: &str, answers: &HashMap<String, String>) -> Expanded {
    expand(
        template,
        &Expand {
            title: "Biology",
            folder: "Courses/Science",
            now: fixed(),
            locale: Locale::parse(lang),
            clipboard: "copied text",
            answers,
            date_format: DEFAULT_DATE_FORMAT,
            time_format: DEFAULT_TIME_FORMAT,
            deterministic: false,
        },
    )
}

/// Thirty templates in Obsidian's core Templates syntax, with the text
/// Obsidian gives at the same time and title.
const FIXTURES: &[(&str, &str)] = &[
    ("# {{title}}", "# Biology"),
    ("{{date}}", "2026-10-25"),
    ("{{time}}", "14:32"),
    ("{{date:YYYY-MM-DD}}", "2026-10-25"),
    ("{{date:dddd D MMMM YYYY}}", "Sunday 25 October 2026"),
    ("{{time:HH:mm:ss}}", "14:32:07"),
    ("{{date:DD/MM/YY}}", "25/10/26"),
    ("{{date:MMM Do, YYYY}}", "Oct 25th, 2026"),
    ("{{date:[Week] W, YYYY}}", "Week 43, 2026"),
    ("{{time:h:mm A}}", "2:32 PM"),
    ("{{date:ddd}} {{time:a}}", "Sun pm"),
    ("Created {{date}} {{time}}", "Created 2026-10-25 14:32"),
    (
        "---\ncreated: {{date}}\ntags: [daily]\n---\n# {{title}}\n",
        "---\ncreated: 2026-10-25\ntags: [daily]\n---\n# Biology\n",
    ),
    ("## {{date:YYYY}}-Q{{date:Q}}", "## 2026-Q4"),
    ("{{date:gggg-[W]ww}}", "2026-W44"),
    ("{{date:X}}", "1792935127"),
    ("{{date:YYYYMMDDHHmm}}", "202610251432"),
    ("{{title}} - {{date:MMMM}}", "Biology - October"),
    ("{{date:D.M.YYYY}}", "25.10.2026"),
    (
        "- [ ] Review {{title}} on {{date:dddd}}",
        "- [ ] Review Biology on Sunday",
    ),
    ("{{unknown}} stays", "{{unknown}} stays"),
    ("\\{{title}} is literal", "{{title}} is literal"),
    ("{{ title }}", "Biology"),
    ("{{date:DDDD}}", "298"),
    ("{{date:E}}", "7"),
    ("{{time:HH}}h{{time:mm}}", "14h32"),
    (
        "> [!note] {{title}}\n> {{date}}",
        "> [!note] Biology\n> 2026-10-25",
    ),
    ("{{date:YYYY-MM-DD[T]HH:mm}}", "2026-10-25T14:32"),
    ("{{date:Do MMMM}}", "25th October"),
    (
        "Line one\n\n{{title}}\n{{date:YY}}",
        "Line one\n\nBiology\n26",
    ),
];

#[test]
fn thirty_obsidian_templates() {
    let none = HashMap::new();
    assert_eq!(FIXTURES.len(), 30);
    for (template, want) in FIXTURES {
        let got = run(template, "en", &none);
        assert_eq!(got.text, *want, "{template}");
        assert!(got.prompts.is_empty());
        assert_eq!(got.warning, None);
    }
}

#[test]
fn inkstead_extensions() {
    let none = HashMap::new();
    assert_eq!(
        run("{{date+7d:YYYY-MM-DD}}", "en", &none).text,
        "2026-11-01"
    );
    assert_eq!(run("{{date-1w}}", "en", &none).text, "2026-10-18");
    assert_eq!(run("{{date+1M:MMMM}}", "nl", &none).text, "november");
    assert_eq!(run("{{date-1y:YYYY}}", "en", &none).text, "2025");
    assert_eq!(run("{{folder}}", "en", &none).text, "Science");
    assert_eq!(run("{{clipboard}}", "en", &none).text, "copied text");
    let u = run("{{uuid}}", "en", &none).text;
    assert_eq!(u.len(), 36);
    assert_eq!(&u[14..15], "4");
    let c = run("# {{title}}\n{{cursor}}\nend", "en", &none);
    assert_eq!(c.text, "# Biology\n\nend");
    assert_eq!(c.cursor, Some(10));
    assert_eq!(
        run("{{date:dddd D MMMM}}", "ar", &none).text,
        "الأحد 25 تشرين الأول"
    );
    assert_eq!(
        run("{{date:dddd D MMMM}}", "nl", &none).text,
        "zondag 25 oktober"
    );
    let t = run("<% tp.date.now() %>", "en", &none);
    assert_eq!(t.text, "<% tp.date.now() %>");
    assert_eq!(t.warning.as_deref(), Some(TEMPLATER_WARNING));
}

#[test]
fn prompts_ask_then_fill() {
    let none = HashMap::new();
    let first = run(
        "Mood: {{select:How do you feel?|good, ok,bad}}\nGoal: {{prompt:Goal for today}}\nAgain: {{prompt:Goal for today}}",
        "en",
        &none,
    );
    assert_eq!(first.prompts.len(), 2);
    assert_eq!(first.prompts[0].options, ["good", "ok", "bad"]);
    assert_eq!(first.prompts[1].key, "prompt:Goal for today");
    let mut answers = HashMap::new();
    answers.insert(first.prompts[0].key.clone(), "good".to_owned());
    answers.insert(first.prompts[1].key.clone(), "Read".to_owned());
    let second = run(
        "Mood: {{select:How do you feel?|good, ok,bad}}\nGoal: {{prompt:Goal for today}}\nAgain: {{prompt:Goal for today}}",
        "en",
        &answers,
    );
    assert!(second.prompts.is_empty());
    assert_eq!(second.text, "Mood: good\nGoal: Read\nAgain: Read");
}

#[test]
fn deterministic_daily_expansion() {
    let none = HashMap::new();
    let e = expand(
        "{{date}} {{time}} {{uuid}} {{clipboard}} {{prompt:x}} {{yesterday}} {{tomorrow}}",
        &Expand {
            title: "2026-10-25",
            folder: "Daily",
            now: fixed(),
            locale: Locale::parse("en"),
            clipboard: "secret",
            answers: &none,
            date_format: "YYYY-MM-DD",
            time_format: "HH:mm",
            deterministic: true,
        },
    );
    assert_eq!(
        e.text,
        "2026-10-25 00:00 {{uuid}} {{clipboard}} {{prompt:x}} 2026-10-24 2026-10-26"
    );
}

#[test]
fn insert_merges_properties_and_places_cursor() {
    let note = "---\ntags: [a]\n---\n# Note\nSome text\n";
    let e = Expanded {
        text: "---\ntags: [b]\nstatus: new\n---\nInserted {{c}}\n".replace("{{c}}", ""),
        cursor: None,
        prompts: Vec::new(),
        warning: None,
    };
    let at = "---\ntags: [a]\n---\n# Note\n".encode_utf16().count() as u32;
    let (text, cursor) = insert_expanded(note, at, &e);
    assert!(text.contains("status: new\n"));
    assert!(text.contains("tags:\n  - a\n  - b\n"));
    assert!(text.contains("# Note\nInserted \nSome text\n"));
    assert_eq!(&text[cursor..], "Some text\n");
}

#[test]
fn library_templates_and_folder_defaults() {
    let dir = tempfile::tempdir().unwrap();
    let lib = Library::open(dir.path()).unwrap();
    assert!(lib.templates().unwrap().is_empty());
    lib.create_folder("", "Templates").unwrap();
    let t = lib.create_note("Templates", "Meeting").unwrap();
    let note = lib.open_note(&t.path).unwrap();
    note.set_text("---\ntype: meeting\n---\n# {{title}}\nWhen: {{date}}\n{{cursor}}");
    note.save().unwrap();
    drop(note);
    let list = lib.templates().unwrap();
    assert_eq!(list.len(), 1);
    let ctx = TemplateContext {
        lang: "en".into(),
        ..TemplateContext::default()
    };
    let item = lib
        .create_note_from_template("", "Standup", &t.path, &ctx)
        .unwrap();
    let text = std::fs::read_to_string(dir.path().join("Standup.md")).unwrap();
    assert!(text.starts_with("---\ntype: meeting\n---\n# Standup\nWhen: "));
    assert_eq!(item.name, "Standup");
    // A folder default.
    lib.create_folder("", "Work").unwrap();
    lib.set_folder_template("Work", &t.path).unwrap();
    assert_eq!(
        lib.folder_template("Work/Sub").as_deref(),
        Some(t.path.as_str())
    );
    lib.create_note_from_template("Work", "Plan", "", &ctx)
        .unwrap();
    let plan = std::fs::read_to_string(dir.path().join("Work/Plan.md")).unwrap();
    assert!(plan.contains("# Plan"));
    // Insert.
    let r = lib
        .insert_template("Work/Plan.md", 0, &t.path, &ctx)
        .unwrap();
    assert!(r.prompts.is_empty());
    assert!(r.cursor.is_some());
    assert_eq!(r.text.matches("type: meeting").count(), 1);
}

#[test]
fn vault_template_settings() {
    let dir = tempfile::tempdir().unwrap();
    let o = dir.path().join(".obsidian");
    std::fs::create_dir_all(&o).unwrap();
    std::fs::write(
        o.join("templates.json"),
        r#"{"folder":"Meta/Templates","dateFormat":"DD-MM-YYYY","timeFormat":"HH.mm"}"#,
    )
    .unwrap();
    let before = std::fs::read(o.join("templates.json")).unwrap();
    let lib = Library::open(dir.path()).unwrap();
    let s = lib.template_settings();
    assert_eq!(s.folder, "Meta/Templates");
    assert_eq!(s.date_format, "DD-MM-YYYY");
    assert_eq!(s.time_format, "HH.mm");
    lib.set_setting("obsidian.follow", "false").unwrap();
    assert_eq!(lib.template_settings().folder, DEFAULT_FOLDER);
    assert_eq!(std::fs::read(o.join("templates.json")).unwrap(), before);
}
