// SPDX-License-Identifier: GPL-3.0-or-later

//! The Inkstead sticker pack (CC0): 40 small drawings made of shapes and
//! pen lines, built as `.inkj` fragments in a 100 x 100 pt box. They are
//! built the same way on every platform, so a sticker looks the same
//! everywhere and in exported PDFs.

use serde_json::{Map, Value, json};

use crate::ids::{LayerId, PageId, StrokeId};
use crate::ink::inkj::InkjFile;
use crate::ink::{Color, InkPoint, Stroke, StrokeStyle, Tool, fields};

/// One part of a drawing.
enum Part {
    /// A panel shape in a box, with a line color and an optional fill.
    Shape(&'static str, [f64; 4], &'static str, Option<&'static str>),
    /// A pen line through points.
    Line(&'static [(f64, f64)], &'static str, f64),
}

use Part::{Line, Shape};

pub(crate) struct Def {
    pub id: &'static str,
    /// English, Dutch, Arabic.
    pub names: [&'static str; 3],
    pub keywords: &'static [&'static str],
    parts: &'static [Part],
}

const INK: &str = "#2B2B2B";
const GOLD: &str = "#F2B705";
const RED: &str = "#E0393E";
const GREEN: &str = "#2E9E5B";
const BLUE: &str = "#2F6FDB";
const ORANGE: &str = "#F28C28";
const BROWN: &str = "#8B5A2B";
const SKY: &str = "#8EC9F0";
const PINK: &str = "#F27BA7";
const PURPLE: &str = "#8A5CD6";
const GRAY: &str = "#9AA0A6";
const WHITE: &str = "#FFFFFF";

pub(crate) const DEFS: &[Def] = &[
    Def {
        id: "star",
        names: ["Star", "Ster", "نجمة"],
        keywords: &["favorite", "good", "ster", "نجمة"],
        parts: &[Shape("star", [8.0, 8.0, 84.0, 84.0], INK, Some(GOLD))],
    },
    Def {
        id: "heart",
        names: ["Heart", "Hart", "قلب"],
        keywords: &["love", "like", "hart", "قلب"],
        parts: &[Shape("heart", [10.0, 12.0, 80.0, 76.0], INK, Some(RED))],
    },
    Def {
        id: "check",
        names: ["Done", "Klaar", "تم"],
        keywords: &["check", "done", "ok", "vinkje", "تم"],
        parts: &[
            Shape("circle", [6.0, 6.0, 88.0, 88.0], GREEN, Some(GREEN)),
            Line(&[(28.0, 52.0), (44.0, 68.0), (74.0, 34.0)], WHITE, 9.0),
        ],
    },
    Def {
        id: "cross",
        names: ["Cross", "Kruis", "خطأ"],
        keywords: &["wrong", "no", "fout", "خطأ"],
        parts: &[
            Shape("circle", [6.0, 6.0, 88.0, 88.0], RED, Some(RED)),
            Line(&[(32.0, 32.0), (68.0, 68.0)], WHITE, 9.0),
            Line(&[(68.0, 32.0), (32.0, 68.0)], WHITE, 9.0),
        ],
    },
    Def {
        id: "important",
        names: ["Important", "Belangrijk", "مهم"],
        keywords: &["attention", "!", "let op", "مهم"],
        parts: &[
            Shape("triangle", [6.0, 8.0, 88.0, 82.0], INK, Some(ORANGE)),
            Line(&[(50.0, 34.0), (50.0, 62.0)], INK, 8.0),
            Line(&[(50.0, 74.0), (50.0, 75.0)], INK, 9.0),
        ],
    },
    Def {
        id: "question",
        names: ["Question", "Vraag", "سؤال"],
        keywords: &["ask", "?", "vraag", "سؤال"],
        parts: &[
            Shape("speechBubble", [6.0, 8.0, 88.0, 80.0], INK, Some(SKY)),
            Line(
                &[
                    (38.0, 34.0),
                    (44.0, 26.0),
                    (56.0, 26.0),
                    (62.0, 34.0),
                    (58.0, 42.0),
                    (50.0, 46.0),
                    (50.0, 54.0),
                ],
                INK,
                6.0,
            ),
            Line(&[(50.0, 64.0), (50.0, 65.0)], INK, 7.0),
        ],
    },
    Def {
        id: "arrow-right",
        names: ["Arrow right", "Pijl rechts", "سهم لليمين"],
        keywords: &["next", "pijl", "سهم"],
        parts: &[Shape("arrow", [10.0, 50.0, 80.0, 0.0], BLUE, None)],
    },
    Def {
        id: "arrow-left",
        names: ["Arrow left", "Pijl links", "سهم لليسار"],
        keywords: &["back", "pijl", "سهم"],
        parts: &[Shape("arrow", [90.0, 50.0, -80.0, 0.0], BLUE, None)],
    },
    Def {
        id: "arrow-up",
        names: ["Arrow up", "Pijl omhoog", "سهم للأعلى"],
        keywords: &["up", "pijl", "سهم"],
        parts: &[Shape("arrow", [50.0, 90.0, 0.0, -80.0], BLUE, None)],
    },
    Def {
        id: "arrow-both",
        names: ["Double arrow", "Dubbele pijl", "سهم مزدوج"],
        keywords: &["both", "pijl", "سهم"],
        parts: &[Shape("doubleArrow", [10.0, 50.0, 80.0, 0.0], BLUE, None)],
    },
    Def {
        id: "arrow-curved",
        names: ["Curved arrow", "Gebogen pijl", "سهم منحني"],
        keywords: &["turn", "pijl", "سهم"],
        parts: &[Shape("curvedArrow", [12.0, 70.0, 76.0, -30.0], BLUE, None)],
    },
    Def {
        id: "speech",
        names: ["Speech bubble", "Tekstballon", "فقاعة كلام"],
        keywords: &["say", "talk", "ballon", "كلام"],
        parts: &[Shape(
            "speechBubble",
            [6.0, 10.0, 88.0, 76.0],
            INK,
            Some(WHITE),
        )],
    },
    Def {
        id: "cloud",
        names: ["Cloud", "Wolk", "غيمة"],
        keywords: &["weather", "wolk", "طقس"],
        parts: &[Shape(
            "cloud",
            [6.0, 20.0, 88.0, 60.0],
            GRAY,
            Some("#E8EEF4"),
        )],
    },
    Def {
        id: "sun",
        names: ["Sun", "Zon", "شمس"],
        keywords: &["weather", "summer", "zon", "شمس"],
        parts: &[
            Shape("circle", [28.0, 28.0, 44.0, 44.0], ORANGE, Some(GOLD)),
            Line(&[(50.0, 4.0), (50.0, 18.0)], ORANGE, 5.0),
            Line(&[(50.0, 82.0), (50.0, 96.0)], ORANGE, 5.0),
            Line(&[(4.0, 50.0), (18.0, 50.0)], ORANGE, 5.0),
            Line(&[(82.0, 50.0), (96.0, 50.0)], ORANGE, 5.0),
            Line(&[(17.0, 17.0), (27.0, 27.0)], ORANGE, 5.0),
            Line(&[(73.0, 73.0), (83.0, 83.0)], ORANGE, 5.0),
            Line(&[(83.0, 17.0), (73.0, 27.0)], ORANGE, 5.0),
            Line(&[(27.0, 73.0), (17.0, 83.0)], ORANGE, 5.0),
        ],
    },
    Def {
        id: "rain",
        names: ["Rain", "Regen", "مطر"],
        keywords: &["weather", "regen", "طقس"],
        parts: &[
            Shape("cloud", [6.0, 8.0, 88.0, 54.0], GRAY, Some("#D5DDE6")),
            Line(&[(30.0, 70.0), (26.0, 84.0)], BLUE, 4.0),
            Line(&[(50.0, 70.0), (46.0, 84.0)], BLUE, 4.0),
            Line(&[(70.0, 70.0), (66.0, 84.0)], BLUE, 4.0),
        ],
    },
    Def {
        id: "lightning",
        names: ["Lightning", "Bliksem", "برق"],
        keywords: &["energy", "storm", "bliksem", "برق"],
        parts: &[Line(
            &[
                (60.0, 6.0),
                (30.0, 54.0),
                (52.0, 54.0),
                (40.0, 94.0),
                (72.0, 40.0),
                (50.0, 40.0),
                (60.0, 6.0),
            ],
            GOLD,
            6.0,
        )],
    },
    Def {
        id: "flower",
        names: ["Flower", "Bloem", "زهرة"],
        keywords: &["nature", "spring", "bloem", "زهرة"],
        parts: &[
            Shape("circle", [34.0, 6.0, 32.0, 32.0], PINK, Some(PINK)),
            Shape("circle", [62.0, 34.0, 32.0, 32.0], PINK, Some(PINK)),
            Shape("circle", [34.0, 62.0, 32.0, 32.0], PINK, Some(PINK)),
            Shape("circle", [6.0, 34.0, 32.0, 32.0], PINK, Some(PINK)),
            Shape("circle", [36.0, 36.0, 28.0, 28.0], ORANGE, Some(GOLD)),
        ],
    },
    Def {
        id: "leaf",
        names: ["Leaf", "Blad", "ورقة شجر"],
        keywords: &["nature", "autumn", "blad", "ورقة"],
        parts: &[
            Shape("ellipse", [14.0, 26.0, 72.0, 48.0], GREEN, Some("#7CC47F")),
            Line(&[(10.0, 66.0), (50.0, 50.0), (84.0, 40.0)], GREEN, 3.0),
        ],
    },
    Def {
        id: "tree",
        names: ["Tree", "Boom", "شجرة"],
        keywords: &["nature", "boom", "شجرة"],
        parts: &[
            Shape("rectangle", [42.0, 58.0, 16.0, 36.0], BROWN, Some(BROWN)),
            Shape("circle", [16.0, 6.0, 68.0, 68.0], GREEN, Some("#5DB760")),
        ],
    },
    Def {
        id: "mountain",
        names: ["Mountains", "Bergen", "جبال"],
        keywords: &["nature", "trip", "bergen", "جبال"],
        parts: &[
            Shape("triangle", [2.0, 30.0, 64.0, 64.0], INK, Some(GRAY)),
            Shape("triangle", [36.0, 14.0, 62.0, 80.0], INK, Some("#6B7480")),
        ],
    },
    Def {
        id: "drop",
        names: ["Drop", "Druppel", "قطرة"],
        keywords: &["water", "druppel", "ماء"],
        parts: &[
            Shape("triangle", [30.0, 6.0, 40.0, 50.0], BLUE, Some(SKY)),
            Shape("circle", [26.0, 40.0, 48.0, 48.0], BLUE, Some(SKY)),
        ],
    },
    Def {
        id: "book",
        names: ["Book", "Boek", "كتاب"],
        keywords: &["school", "read", "boek", "كتاب"],
        parts: &[
            Shape("rectangle", [16.0, 10.0, 68.0, 80.0], INK, Some(BLUE)),
            Shape("rectangle", [24.0, 10.0, 6.0, 80.0], INK, Some("#1E4FA8")),
            Shape("rectangle", [40.0, 24.0, 34.0, 14.0], INK, Some(WHITE)),
        ],
    },
    Def {
        id: "pencil",
        names: ["Pencil", "Potlood", "قلم رصاص"],
        keywords: &["school", "write", "potlood", "قلم"],
        parts: &[
            Shape("rectangle", [16.0, 38.0, 58.0, 24.0], INK, Some(GOLD)),
            Shape("triangle", [74.0, 38.0, 22.0, 24.0], INK, Some("#F3D3A4")),
            Shape("rectangle", [6.0, 38.0, 10.0, 24.0], INK, Some(PINK)),
        ],
    },
    Def {
        id: "ruler",
        names: ["Ruler", "Liniaal", "مسطرة"],
        keywords: &["school", "measure", "liniaal", "مسطرة"],
        parts: &[
            Shape("rectangle", [4.0, 34.0, 92.0, 32.0], INK, Some(GOLD)),
            Line(&[(16.0, 34.0), (16.0, 48.0)], INK, 2.0),
            Line(&[(28.0, 34.0), (28.0, 42.0)], INK, 2.0),
            Line(&[(40.0, 34.0), (40.0, 48.0)], INK, 2.0),
            Line(&[(52.0, 34.0), (52.0, 42.0)], INK, 2.0),
            Line(&[(64.0, 34.0), (64.0, 48.0)], INK, 2.0),
            Line(&[(76.0, 34.0), (76.0, 42.0)], INK, 2.0),
            Line(&[(88.0, 34.0), (88.0, 48.0)], INK, 2.0),
        ],
    },
    Def {
        id: "calculator",
        names: ["Calculator", "Rekenmachine", "آلة حاسبة"],
        keywords: &["math", "school", "rekenen", "حساب"],
        parts: &[
            Shape("roundedRectangle", [18.0, 6.0, 64.0, 88.0], INK, Some(GRAY)),
            Shape("rectangle", [26.0, 14.0, 48.0, 18.0], INK, Some("#DDEBD6")),
            Shape("square", [26.0, 42.0, 12.0, 12.0], INK, Some(WHITE)),
            Shape("square", [44.0, 42.0, 12.0, 12.0], INK, Some(WHITE)),
            Shape("square", [62.0, 42.0, 12.0, 12.0], INK, Some(ORANGE)),
            Shape("square", [26.0, 60.0, 12.0, 12.0], INK, Some(WHITE)),
            Shape("square", [44.0, 60.0, 12.0, 12.0], INK, Some(WHITE)),
            Shape("square", [62.0, 60.0, 12.0, 12.0], INK, Some(ORANGE)),
        ],
    },
    Def {
        id: "notebook",
        names: ["Notebook", "Schrift", "دفتر"],
        keywords: &["school", "notes", "schrift", "دفتر"],
        parts: &[
            Shape("rectangle", [18.0, 8.0, 64.0, 84.0], INK, Some(WHITE)),
            Line(&[(30.0, 28.0), (72.0, 28.0)], SKY, 2.0),
            Line(&[(30.0, 42.0), (72.0, 42.0)], SKY, 2.0),
            Line(&[(30.0, 56.0), (72.0, 56.0)], SKY, 2.0),
            Line(&[(30.0, 70.0), (72.0, 70.0)], SKY, 2.0),
            Line(&[(26.0, 8.0), (26.0, 92.0)], RED, 2.0),
        ],
    },
    Def {
        id: "idea",
        names: ["Idea", "Idee", "فكرة"],
        keywords: &["lightbulb", "think", "lamp", "فكرة"],
        parts: &[
            Shape("circle", [22.0, 6.0, 56.0, 56.0], INK, Some(GOLD)),
            Shape("rectangle", [38.0, 62.0, 24.0, 22.0], INK, Some(GRAY)),
            Line(&[(40.0, 90.0), (60.0, 90.0)], INK, 4.0),
        ],
    },
    Def {
        id: "clock",
        names: ["Clock", "Klok", "ساعة"],
        keywords: &["time", "deadline", "tijd", "وقت"],
        parts: &[
            Shape("circle", [6.0, 6.0, 88.0, 88.0], INK, Some(WHITE)),
            Line(&[(50.0, 50.0), (50.0, 22.0)], INK, 5.0),
            Line(&[(50.0, 50.0), (70.0, 60.0)], INK, 5.0),
        ],
    },
    Def {
        id: "calendar",
        names: ["Calendar", "Kalender", "تقويم"],
        keywords: &["date", "plan", "agenda", "تقويم"],
        parts: &[
            Shape("rectangle", [10.0, 14.0, 80.0, 76.0], INK, Some(WHITE)),
            Shape("rectangle", [10.0, 14.0, 80.0, 18.0], INK, Some(RED)),
            Line(&[(30.0, 6.0), (30.0, 20.0)], INK, 4.0),
            Line(&[(70.0, 6.0), (70.0, 20.0)], INK, 4.0),
            Line(&[(10.0, 52.0), (90.0, 52.0)], GRAY, 1.5),
            Line(&[(10.0, 70.0), (90.0, 70.0)], GRAY, 1.5),
            Line(&[(36.0, 32.0), (36.0, 90.0)], GRAY, 1.5),
            Line(&[(64.0, 32.0), (64.0, 90.0)], GRAY, 1.5),
        ],
    },
    Def {
        id: "pin",
        names: ["Pin", "Punaise", "دبوس"],
        keywords: &["location", "mark", "punaise", "دبوس"],
        parts: &[
            Line(&[(50.0, 50.0), (50.0, 94.0)], INK, 4.0),
            Shape("circle", [24.0, 6.0, 52.0, 52.0], INK, Some(RED)),
        ],
    },
    Def {
        id: "flag",
        names: ["Flag", "Vlag", "علم"],
        keywords: &["goal", "finish", "vlag", "هدف"],
        parts: &[
            Line(&[(24.0, 6.0), (24.0, 94.0)], INK, 5.0),
            Shape("rectangle", [24.0, 8.0, 56.0, 36.0], INK, Some(GREEN)),
        ],
    },
    Def {
        id: "trophy",
        names: ["Trophy", "Beker", "كأس"],
        keywords: &["win", "prize", "beker", "فوز"],
        parts: &[
            Shape("trapezoid", [22.0, 8.0, 56.0, 50.0], INK, Some(GOLD)),
            Shape("rectangle", [44.0, 58.0, 12.0, 20.0], INK, Some(GOLD)),
            Shape("rectangle", [28.0, 78.0, 44.0, 14.0], INK, Some(BROWN)),
        ],
    },
    Def {
        id: "medal",
        names: ["Medal", "Medaille", "ميدالية"],
        keywords: &["award", "best", "medaille", "جائزة"],
        parts: &[
            Line(&[(36.0, 4.0), (46.0, 44.0)], BLUE, 8.0),
            Line(&[(64.0, 4.0), (54.0, 44.0)], RED, 8.0),
            Shape("circle", [24.0, 40.0, 52.0, 52.0], INK, Some(GOLD)),
            Shape("star", [36.0, 52.0, 28.0, 28.0], INK, Some(WHITE)),
        ],
    },
    Def {
        id: "gift",
        names: ["Gift", "Cadeau", "هدية"],
        keywords: &["present", "birthday", "cadeau", "هدية"],
        parts: &[
            Shape("rectangle", [12.0, 36.0, 76.0, 56.0], INK, Some(PURPLE)),
            Shape("rectangle", [6.0, 24.0, 88.0, 16.0], INK, Some(PURPLE)),
            Shape("rectangle", [44.0, 24.0, 12.0, 68.0], INK, Some(GOLD)),
            Shape("heart", [30.0, 4.0, 40.0, 24.0], INK, Some(GOLD)),
        ],
    },
    Def {
        id: "cake",
        names: ["Cake", "Taart", "كعكة"],
        keywords: &["birthday", "party", "taart", "عيد ميلاد"],
        parts: &[
            Shape("rectangle", [14.0, 46.0, 72.0, 44.0], INK, Some(PINK)),
            Line(&[(14.0, 62.0), (86.0, 62.0)], WHITE, 4.0),
            Shape("rectangle", [46.0, 24.0, 8.0, 22.0], INK, Some(SKY)),
            Shape("ellipse", [44.0, 8.0, 12.0, 16.0], ORANGE, Some(GOLD)),
        ],
    },
    Def {
        id: "balloon",
        names: ["Balloon", "Ballon", "بالون"],
        keywords: &["party", "ballon", "حفلة"],
        parts: &[
            Line(&[(50.0, 70.0), (46.0, 82.0), (54.0, 94.0)], INK, 2.0),
            Shape("ellipse", [24.0, 4.0, 52.0, 66.0], INK, Some(RED)),
        ],
    },
    Def {
        id: "music",
        names: ["Music", "Muziek", "موسيقى"],
        keywords: &["song", "note", "muziek", "موسيقى"],
        parts: &[
            Line(
                &[(40.0, 78.0), (40.0, 14.0), (80.0, 6.0), (80.0, 68.0)],
                INK,
                5.0,
            ),
            Shape("ellipse", [16.0, 66.0, 26.0, 20.0], INK, Some(INK)),
            Shape("ellipse", [56.0, 58.0, 26.0, 20.0], INK, Some(INK)),
        ],
    },
    Def {
        id: "coffee",
        names: ["Coffee", "Koffie", "قهوة"],
        keywords: &["break", "pauze", "استراحة"],
        parts: &[
            Shape("ellipse", [62.0, 36.0, 30.0, 34.0], INK, None),
            Shape("rectangle", [14.0, 30.0, 56.0, 58.0], INK, Some(BROWN)),
            Line(&[(30.0, 6.0), (34.0, 14.0), (30.0, 22.0)], GRAY, 3.0),
            Line(&[(48.0, 6.0), (52.0, 14.0), (48.0, 22.0)], GRAY, 3.0),
        ],
    },
    Def {
        id: "house",
        names: ["Home", "Huis", "بيت"],
        keywords: &["house", "home", "huis", "منزل"],
        parts: &[
            Shape("rectangle", [18.0, 46.0, 64.0, 46.0], INK, Some("#F3D3A4")),
            Shape("triangle", [8.0, 8.0, 84.0, 40.0], INK, Some(RED)),
            Shape("rectangle", [42.0, 62.0, 16.0, 30.0], INK, Some(BROWN)),
        ],
    },
    Def {
        id: "smile",
        names: ["Smile", "Lach", "ابتسامة"],
        keywords: &["happy", "good", "blij", "سعيد"],
        parts: &[
            Shape("circle", [6.0, 6.0, 88.0, 88.0], INK, Some(GOLD)),
            Shape("ellipse", [32.0, 30.0, 10.0, 16.0], INK, Some(INK)),
            Shape("ellipse", [58.0, 30.0, 10.0, 16.0], INK, Some(INK)),
            Line(
                &[
                    (28.0, 60.0),
                    (38.0, 70.0),
                    (50.0, 74.0),
                    (62.0, 70.0),
                    (72.0, 60.0),
                ],
                INK,
                5.0,
            ),
        ],
    },
    Def {
        id: "target",
        names: ["Target", "Doel", "هدف"],
        keywords: &["goal", "focus", "doel", "هدف"],
        parts: &[
            Shape("circle", [6.0, 6.0, 88.0, 88.0], RED, Some(RED)),
            Shape("circle", [20.0, 20.0, 60.0, 60.0], RED, Some(WHITE)),
            Shape("circle", [34.0, 34.0, 32.0, 32.0], RED, Some(RED)),
        ],
    },
    Def {
        id: "badge",
        names: ["Badge", "Badge", "شارة"],
        keywords: &["done", "achievement", "prestatie", "إنجاز"],
        parts: &[
            Shape("hexagon", [6.0, 10.0, 88.0, 80.0], INK, Some(GREEN)),
            Shape("star", [28.0, 28.0, 44.0, 44.0], INK, Some(WHITE)),
        ],
    },
    Def {
        id: "box",
        names: ["Box", "Doos", "صندوق"],
        keywords: &["3d", "cube", "kubus", "مكعب"],
        parts: &[Shape(
            "cube",
            [10.0, 10.0, 80.0, 80.0],
            INK,
            Some("#F3D3A4"),
        )],
    },
];

fn style(color: &str, width: f64) -> StrokeStyle {
    let color = Color::parse(color).unwrap_or_else(|_| Color::rgba(0, 0, 0, 255));
    StrokeStyle::for_pen(Tool::Ballpoint, color, width)
}

/// The fragment of one sticker.
pub(crate) fn fragment(def: &Def) -> String {
    let mut strokes = Vec::new();
    let mut z: Option<String> = None;
    let layer = LayerId::main();
    for part in def.parts {
        let key = crate::order::key_after(z.as_deref()).unwrap_or_else(|_| "a0".into());
        z = Some(key.clone());
        let (points, style, extra) = match part {
            Shape(kind, r, line, fill) => {
                let Some(fit) = crate::shapes::panel_shape(kind, (r[0], r[1], r[2], r[3])) else {
                    continue;
                };
                let Some(params) = fit.params_map() else {
                    continue;
                };
                let approx = crate::shapes::render::approximation(&params);
                let points: Vec<InkPoint> = approx
                    .iter()
                    .enumerate()
                    .map(|(i, p)| InkPoint::new(p.0, p.1, i as u32))
                    .collect();
                let mut extra = Map::new();
                extra.insert(fields::SHAPE.into(), Value::Object(params));
                if let Some(f) = fill {
                    extra.insert(
                        fields::FILL.into(),
                        json!(
                            Color::parse(f)
                                .map(|c| c.as_str().to_owned())
                                .unwrap_or_default()
                        ),
                    );
                }
                (points, style(line, 3.0), extra)
            }
            Line(pts, color, width) => (
                pts.iter()
                    .enumerate()
                    .map(|(i, p)| InkPoint::new(p.0, p.1, i as u32 * 40))
                    .collect(),
                style(color, *width),
                Map::new(),
            ),
        };
        if points.is_empty() {
            continue;
        }
        strokes.push(Stroke {
            id: StrokeId::parse(&format!("s-{}{:02}", sticker_ulid(def.id), strokes.len()))
                .unwrap_or_else(|_| StrokeId::generate()),
            layer: layer.clone(),
            z: key,
            style,
            created: 0,
            author: "inkstead".into(),
            transform: None,
            points,
            extra,
        });
    }
    let page = PageId::parse(&format!("p-{}", sticker_ulid(def.id)))
        .unwrap_or_else(|_| PageId::generate());
    let mut file = InkjFile::new(page, Some(100.0), Some(100.0));
    file.generator = "Inkstead stickers".into();
    file.strokes = strokes;
    file.to_json()
}

/// A stable id body for a built-in sticker, so its fragment is the same
/// bytes every time (and its asset name too).
fn sticker_ulid(id: &str) -> String {
    let h = blake3::hash(id.as_bytes());
    const ALPHABET: &[u8] = b"0123456789ABCDEFGHJKMNPQRSTVWXYZ";
    h.as_bytes()[..24]
        .iter()
        .map(|b| ALPHABET[(*b as usize) % 32] as char)
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_builtin_sticker_draws() {
        assert_eq!(DEFS.len(), 43);
        let mut ids = std::collections::HashSet::new();
        for def in DEFS {
            assert!(ids.insert(def.id), "{} twice", def.id);
            let frag = fragment(def);
            assert_eq!(frag, fragment(def), "{} is not stable", def.id);
            let art = crate::assets::art::art_of_inkj(frag.as_bytes()).unwrap();
            assert!(!art.paths.is_empty(), "{} has no art", def.id);
            let b = art.bounds().unwrap();
            assert!(
                b[0] > -10.0 && b[1] > -10.0 && b[2] < 110.0 && b[3] < 110.0,
                "{} {b:?}",
                def.id
            );
        }
    }
}
