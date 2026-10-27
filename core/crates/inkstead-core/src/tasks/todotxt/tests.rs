// SPDX-License-Identifier: GPL-3.0-or-later

use super::*;

/// The examples of the todo.txt format description.
#[test]
fn format_examples() {
    let p = |l: &str| parse(l).unwrap();
    assert_eq!(p("(A) Call Mom").priority, Some('A'));
    assert_eq!(
        p("Really gotta call Mom (A) @phone @someday").priority,
        None
    );
    assert_eq!(p("(b) Get back to the boss").priority, None);
    assert_eq!(p("(B)->Submit TPS report").priority, None);
    let t = p("2011-03-02 Document +TodoTxt task format");
    assert_eq!(t.created.as_deref(), Some("2011-03-02"));
    assert_eq!(t.projects, ["TodoTxt"]);
    let t = p("(A) 2011-03-02 Call Mom");
    assert_eq!(
        (t.priority, t.created.as_deref()),
        (Some('A'), Some("2011-03-02"))
    );
    assert_eq!(p("(A) Call Mom 2011-03-02").created, None);
    let t = p("(A) Call Mom +Family +PeaceLoveAndHappiness @iphone @phone");
    assert_eq!(t.projects, ["Family", "PeaceLoveAndHappiness"]);
    assert_eq!(t.contexts, ["iphone", "phone"]);
    assert!(
        p("Email SoAndSo at soandso@example.com")
            .contexts
            .is_empty()
    );
    assert!(p("Learn how to add 2+2").projects.is_empty());
    assert!(p("x 2011-03-03 Call Mom").done);
    assert!(!p("xylophone lesson").done);
    assert!(!p("X 2012-01-01 Make resolutions").done);
    assert!(!p("(A) x Find ticket prices").done);
    let t = p("x 2011-03-02 2011-03-01 Review Tim's pull request +TodoTxtTouch @github");
    assert!(t.done);
    assert_eq!(t.completed.as_deref(), Some("2011-03-02"));
    assert_eq!(t.created.as_deref(), Some("2011-03-01"));
    assert_eq!(t.contexts, ["github"]);
    let t = p("Pay bills due:2026-10-30 t:2026-10-25 rec:1m h:1 https://x.org/a:b");
    assert_eq!(t.key("due"), Some("2026-10-30"));
    assert_eq!(t.key("t"), Some("2026-10-25"));
    assert_eq!(t.key("rec"), Some("1m"));
    assert_eq!(t.key("h"), Some("1"));
    assert_eq!(t.description(), "Pay bills https://x.org/a:b");
    assert!(parse("   ").is_none());
}

/// Completion, `rec:` and uncompletion, with the lines Simpletask writes
/// (completed on 2026-10-25).
const COMPLETIONS: &[(&str, &str, Option<&str>)] = &[
    ("Call Mom", "x 2026-10-25 Call Mom", None),
    ("(A) Call Mom", "x 2026-10-25 Call Mom pri:A", None),
    (
        "2026-10-01 Call Mom",
        "x 2026-10-25 2026-10-01 Call Mom",
        None,
    ),
    (
        "(B) 2026-10-01 Call Mom +Family @phone",
        "x 2026-10-25 2026-10-01 Call Mom +Family @phone pri:B",
        None,
    ),
    (
        "Water plants rec:1w",
        "x 2026-10-25 Water plants rec:1w",
        Some("Water plants rec:1w"),
    ),
    (
        "Water plants due:2026-10-20 rec:1w",
        "x 2026-10-25 Water plants due:2026-10-20 rec:1w",
        Some("Water plants due:2026-11-01 rec:1w"),
    ),
    (
        "Water plants due:2026-10-20 rec:+1w",
        "x 2026-10-25 Water plants due:2026-10-20 rec:+1w",
        Some("Water plants due:2026-10-27 rec:+1w"),
    ),
    (
        "Rent due:2026-10-01 rec:+1m",
        "x 2026-10-25 Rent due:2026-10-01 rec:+1m",
        Some("Rent due:2026-11-01 rec:+1m"),
    ),
    (
        "Rent due:2026-10-01 rec:1m",
        "x 2026-10-25 Rent due:2026-10-01 rec:1m",
        Some("Rent due:2026-11-25 rec:1m"),
    ),
    (
        "Review t:2026-10-24 rec:2d",
        "x 2026-10-25 Review t:2026-10-24 rec:2d",
        Some("Review t:2026-10-27 rec:2d"),
    ),
    (
        "Review t:2026-10-24 rec:+2d",
        "x 2026-10-25 Review t:2026-10-24 rec:+2d",
        Some("Review t:2026-10-26 rec:+2d"),
    ),
    (
        "Both due:2026-10-26 t:2026-10-24 rec:+1w",
        "x 2026-10-25 Both due:2026-10-26 t:2026-10-24 rec:+1w",
        Some("Both due:2026-11-02 t:2026-10-31 rec:+1w"),
    ),
    (
        "Both due:2026-10-26 t:2026-10-24 rec:1w",
        "x 2026-10-25 Both due:2026-10-26 t:2026-10-24 rec:1w",
        Some("Both due:2026-11-01 t:2026-11-01 rec:1w"),
    ),
    (
        "(A) 2026-10-01 Taxes due:2026-04-30 rec:+1y",
        "x 2026-10-25 2026-10-01 Taxes due:2026-04-30 rec:+1y pri:A",
        Some("(A) 2026-10-25 Taxes due:2027-04-30 rec:+1y"),
    ),
    (
        "Report due:2026-10-23 rec:+1b",
        "x 2026-10-25 Report due:2026-10-23 rec:+1b",
        Some("Report due:2026-10-26 rec:+1b"),
    ),
    (
        "Report due:2026-10-23 rec:3b",
        "x 2026-10-25 Report due:2026-10-23 rec:3b",
        Some("Report due:2026-10-28 rec:3b"),
    ),
    (
        "Month end due:2026-01-31 rec:+1m",
        "x 2026-10-25 Month end due:2026-01-31 rec:+1m",
        Some("Month end due:2026-02-28 rec:+1m"),
    ),
    (
        "Leap due:2028-02-29 rec:+1y",
        "x 2026-10-25 Leap due:2028-02-29 rec:+1y",
        Some("Leap due:2029-02-28 rec:+1y"),
    ),
    (
        "Habit rec:d",
        "x 2026-10-25 Habit rec:d",
        Some("Habit rec:d"),
    ),
    (
        "Habit due:2026-10-25 rec:d",
        "x 2026-10-25 Habit due:2026-10-25 rec:d",
        Some("Habit due:2026-10-26 rec:d"),
    ),
    (
        "2026-10-20 Habit due:2026-10-25 rec:1d",
        "x 2026-10-25 2026-10-20 Habit due:2026-10-25 rec:1d",
        Some("2026-10-25 Habit due:2026-10-26 rec:1d"),
    ),
    (
        "Note h:1 due:2026-10-25",
        "x 2026-10-25 Note h:1 due:2026-10-25",
        None,
    ),
    (
        "Link https://x.org/a:b +web",
        "x 2026-10-25 Link https://x.org/a:b +web",
        None,
    ),
    (
        "x 2026-10-24 Already done",
        "x 2026-10-24 Already done",
        None,
    ),
    (
        "(C) Mixed @home +house due:2026-10-25 rem:2026-10-25T09:00",
        "x 2026-10-25 Mixed @home +house due:2026-10-25 rem:2026-10-25T09:00 pri:C",
        None,
    ),
    ("(Z) Low", "x 2026-10-25 Low pri:Z", None),
    (
        "Weekly due:2026-10-25 rec:+2w @gym",
        "x 2026-10-25 Weekly due:2026-10-25 rec:+2w @gym",
        Some("Weekly due:2026-11-08 rec:+2w @gym"),
    ),
    (
        "Quarter due:2026-09-30 rec:3m",
        "x 2026-10-25 Quarter due:2026-09-30 rec:3m",
        Some("Quarter due:2027-01-25 rec:3m"),
    ),
    (
        "Arabic مهمة due:2026-10-25 rec:1w",
        "x 2026-10-25 Arabic مهمة due:2026-10-25 rec:1w",
        Some("Arabic مهمة due:2026-11-01 rec:1w"),
    ),
    (
        "Bad rule due:2026-10-25 rec:xyz",
        "x 2026-10-25 Bad rule due:2026-10-25 rec:xyz",
        None,
    ),
];

#[test]
fn thirty_completions() {
    assert_eq!(COMPLETIONS.len(), 30);
    for (line, done, next) in COMPLETIONS {
        let (d, n) = complete(line, "2026-10-25");
        assert_eq!(d, *done, "{line}");
        assert_eq!(n.as_deref(), *next, "{line}");
        if !line.starts_with("x ") {
            // Undoing gives the line back without the completion.
            let back = uncomplete(&d);
            assert_eq!(back, *line, "{line}");
        }
    }
}

#[test]
fn files_keep_bom_and_crlf() {
    let text = "\u{FEFF}(A) First\r\nSecond due:2026-10-20 rec:+1w\r\n";
    let out = complete_in(text, 1, "2026-10-25").unwrap();
    assert_eq!(
        out,
        "\u{FEFF}(A) First\r\nx 2026-10-25 Second due:2026-10-20 rec:+1w\r\nSecond due:2026-10-27 rec:+1w\r\n"
    );
    let out = complete_in(text, 0, "2026-10-25").unwrap();
    assert!(out.starts_with("\u{FEFF}x 2026-10-25 First pri:A\r\n"));
    assert!(complete_in(&out, 0, "2026-10-25").is_none());
    let (todo, done, n) = archive(&out, "");
    assert_eq!(n, 1);
    assert_eq!(todo, "\u{FEFF}Second due:2026-10-20 rec:+1w\r\n");
    assert_eq!(done, "x 2026-10-25 First pri:A\n");
    let (_, done2, _) = archive("x 2026-10-25 A\nB", "x old\r\n");
    assert_eq!(done2, "x old\r\nx 2026-10-25 A\r\n");
    assert_eq!(append_line("a", "b"), "a\nb\n");
    assert_eq!(append_line("", "b"), "b\n");
    assert_eq!(
        new_line("(A) Call", "2026-10-25", true),
        "(A) 2026-10-25 Call"
    );
    assert_eq!(new_line("Call", "2026-10-25", false), "Call");
}

#[test]
fn highlighting() {
    let s = todo_spans(
        "(A) Call +Mom @phone due:2026-10-20 2026-10-01\nx 2026-10-25 Done\n",
        "2026-10-25",
    );
    let kinds: Vec<&str> = s.iter().map(|s| s.kind.as_str()).collect();
    assert_eq!(
        kinds,
        [
            "priority", "project", "context", "overdue", "date", "done", "date"
        ]
    );
    assert_eq!(s[0].level, 1);
}

#[test]
#[ignore = "timing: run with --release -- --ignored"]
fn ten_thousand_lines() {
    let mut text = String::from("\u{FEFF}");
    for i in 0..10_000 {
        text.push_str(&format!(
            "({}) 2026-10-{:02} Task {i} +proj{} @ctx due:2026-11-{:02} rec:1w\r\n",
            (b'A' + (i % 5) as u8) as char,
            1 + i % 28,
            i % 7,
            1 + i % 28
        ));
    }
    let start = std::time::Instant::now();
    let tasks: Vec<TodoTask> = text.lines().filter_map(parse).collect();
    let spans = todo_spans(&text, "2026-10-25");
    let ms = start.elapsed().as_secs_f64() * 1000.0;
    eprintln!("todo.txt 10,000 lines: {ms:.1} ms");
    assert_eq!(tasks.len(), 10_000);
    assert!(spans.len() > 40_000);
    assert!(ms < 300.0, "{ms} ms");
}
