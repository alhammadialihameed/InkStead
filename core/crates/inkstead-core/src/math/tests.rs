// SPDX-License-Identifier: GPL-3.0-or-later

use std::f64::consts::PI;

use super::graph::{self, FeatureKind, GraphSpec, Series};
use super::recognize::{candidates_from_text, recognize_math};
use super::*;
use crate::recognize::{RecognizeOptions, TextFile, Word};

fn s() -> MathSettings {
    MathSettings::default()
}

fn value(src: &str) -> f64 {
    evaluate(src, &s())
        .unwrap_or_else(|e| panic!("{src}: {e}"))
        .value
}

fn close(a: f64, b: f64) -> bool {
    (a - b).abs() <= 1e-9 * b.abs().max(1.0)
}

#[test]
fn evaluates_typed_and_latex() {
    assert!(close(value("\\frac{3}{4}+2^5"), 32.75));
    assert!(close(value("3/4 + 2^5"), 32.75));
    assert_eq!(evaluate("3/4 + 2^5", &s()).unwrap().text, "32.75");
    assert!(close(value("2(3+4)"), 14.0));
    assert!(close(value("\\sqrt{16} + \\sqrt[3]{-8}"), 2.0));
    assert!(close(value("|-3| + |2-5|"), 6.0));
    assert!(close(value("\\left|-3\\right|"), 3.0));
    assert!(close(value("sin(pi/2)"), 1.0));
    assert!(close(value("\\sin\\left(\\frac{\\pi}{2}\\right)"), 1.0));
    assert!(close(value("log(1000)"), 3.0));
    assert!(close(value("\\log_{2} 8"), 3.0));
    assert!(close(value("ln(e^2)"), 2.0));
    assert!(close(value("2^-1"), 0.5));
    assert!(close(value("-2^2"), -4.0));
    assert!(close(value("2^3^2"), 512.0));
    assert!(close(value("\\left(\\frac{1}{2}\\right)^{2}"), 0.25));
    assert!(close(value("3² + 4²"), 25.0));
    assert!(close(value("2 × 3 ÷ 4 − 1"), 0.5));
    assert!(close(value("٣ + ٤"), 7.0));
    assert!(close(value("2pi"), 2.0 * PI));
    assert!(close(value("3 \\cdot 4"), 12.0));
    // Live mode writes a trailing equals sign.
    assert!(close(value("3+4="), 7.0));
}

#[test]
fn settings_change_angles_and_separators() {
    let deg = MathSettings {
        degrees: true,
        ..MathSettings::default()
    };
    let a = evaluate("cos 90", &deg).unwrap();
    assert_eq!(a.value, 0.0);
    assert_eq!(a.text, "0");
    assert!(close(evaluate("sin 30", &deg).unwrap().value, 0.5));
    assert_eq!(evaluate("tan 90", &deg), Err(MathError::Undefined));
    assert!(close(evaluate("arcsin(1)", &deg).unwrap().value, 90.0));
    let nl = MathSettings {
        separator: ',',
        ..MathSettings::default()
    };
    let a = evaluate("3,5 + 1", &nl).unwrap();
    assert!(close(a.value, 4.5));
    assert_eq!(a.text, "4,5");
    let ar = MathSettings {
        separator: '\u{066B}',
        ..MathSettings::default()
    };
    assert_eq!(format_number(0.25, &ar), "0\u{066B}25");
    assert!(close(evaluate("2\u{066B}5 * 2", &s()).unwrap().value, 5.0));
}

#[test]
fn errors_are_named() {
    assert_eq!(evaluate("1/0", &s()), Err(MathError::Undefined));
    assert_eq!(evaluate("ln(0)", &s()), Err(MathError::Undefined));
    assert_eq!(evaluate("sqrt(-1)", &s()), Err(MathError::Undefined));
    assert_eq!(
        evaluate("2x + 1", &s()),
        Err(MathError::Unknowns(vec!["x".into()]))
    );
    assert!(matches!(
        evaluate("\\int_0^1 x dx", &s()),
        Err(MathError::Unsupported(_))
    ));
    assert!(matches!(
        evaluate("\\sum_{i=1}^{n} i", &s()),
        Err(MathError::Unsupported(_))
    ));
    assert!(matches!(
        evaluate("x^2 = 4", &s()),
        Err(MathError::Syntax(_))
    ));
    assert!(matches!(evaluate("3 +", &s()), Err(MathError::Syntax(_))));
    assert!(matches!(
        evaluate("(1 + 2", &s()),
        Err(MathError::Syntax(_))
    ));
    assert!(matches!(evaluate("2 3", &s()), Err(MathError::Syntax(_))));
    assert!(matches!(evaluate("", &s()), Err(MathError::Syntax(_))));
    assert!(matches!(
        evaluate("\\foo{2}", &s()),
        Err(MathError::Syntax(_))
    ));
    // Deep nesting is refused, not a stack overflow.
    let deep = format!("{}1{}", "(".repeat(2000), ")".repeat(2000));
    assert!(matches!(evaluate(&deep, &s()), Err(MathError::Syntax(_))));
    assert_eq!(MathError::Undefined.code(), "undefined");
}

#[test]
fn identities_hold_with_variables() {
    let e = parse_expression("\\sin^2 x + \\cos^2 x", false).unwrap();
    for x in [0.0, 0.7, -3.1, 12.5] {
        let v = e.eval(&|n: &str| (n == "x").then_some(x), false).unwrap();
        assert!(close(v, 1.0), "{x}: {v}");
    }
    let e = parse_expression("x_1 + x_{2}", false).unwrap();
    assert_eq!(
        e.variables().into_iter().collect::<Vec<_>>(),
        ["x_1", "x_2"]
    );
    let e = parse_expression("2\\theta + θ", false).unwrap();
    assert_eq!(e.variables().into_iter().collect::<Vec<_>>(), ["theta"]);
}

#[test]
fn formats_numbers() {
    assert_eq!(format_number(2.0 / 3.0, &s()), "0.6667");
    assert_eq!(format_number(1e20, &s()), "1e20");
    assert_eq!(format_number(1.5e-7, &s()), "1.5e-7");
    assert_eq!(format_number(-0.0, &s()), "0");
    assert_eq!(format_number(12.0, &s()), "12");
    let two = MathSettings {
        decimals: 2,
        ..MathSettings::default()
    };
    assert_eq!(format_number(1234.5, &two), "1234.5");
    assert_eq!(format_number(f64::NAN, &s()), "Undefined");
}

#[test]
fn solves_exactly_and_numerically() {
    let sol = solve("x^2 - 4 = 0", &s(), -100.0, 100.0).unwrap();
    assert_eq!(sol.variable, "x");
    assert!(sol.exact);
    assert_eq!(sol.values.len(), 2);
    assert!(close(sol.values[0], -2.0) && close(sol.values[1], 2.0));
    assert_eq!(sol.texts, ["-2", "2"]);

    let sol = solve("2x + 3 = 7", &s(), -100.0, 100.0).unwrap();
    assert!(sol.exact);
    assert_eq!(sol.values, [2.0]);

    let sol = solve("x^2 - 2x + 1 = 0", &s(), -100.0, 100.0).unwrap();
    assert_eq!(sol.values.len(), 1);
    assert!(close(sol.values[0], 1.0));

    let sol = solve("x^2 = 0", &s(), -100.0, 100.0).unwrap();
    assert_eq!(sol.values.len(), 1);
    assert!(sol.values[0].abs() < 1e-12);

    assert_eq!(
        solve("x^2 + 1 = 0", &s(), -100.0, 100.0),
        Err(MathError::NoSolution)
    );
    assert_eq!(
        solve("x = x", &s(), -100.0, 100.0),
        Err(MathError::AlwaysTrue)
    );
    assert_eq!(
        solve("2 + 2 = 4", &s(), -100.0, 100.0),
        Err(MathError::NoUnknown)
    );
    assert!(matches!(
        solve("x + y = 1", &s(), -100.0, 100.0),
        Err(MathError::TooManyUnknowns(_))
    ));

    let sol = solve("sin(x) = 0.5", &s(), 0.0, 7.0).unwrap();
    assert!(!sol.exact);
    let want = [PI / 6.0, 5.0 * PI / 6.0, 13.0 * PI / 6.0];
    assert_eq!(sol.values.len(), want.len(), "{:?}", sol.values);
    for (got, want) in sol.values.iter().zip(want) {
        assert!((got - want).abs() < 1e-9, "{got} {want}");
    }

    // A pole is not a solution.
    assert_eq!(
        solve("1/x = 0", &s(), -5.0, 5.0),
        Err(MathError::NoSolution)
    );
    // A zero that touches without crossing.
    let sol = solve("(x - 1)^2 \\cdot e^x = 0", &s(), -5.0, 5.0).unwrap();
    assert_eq!(sol.values.len(), 1);
    assert!((sol.values[0] - 1.0).abs() < 1e-6);
}

#[test]
fn writes_latex_and_text() {
    let latex = |src: &str| normalize_latex(src, &s()).unwrap();
    assert_eq!(latex("\\frac{3}{4}+2^5"), "\\frac{3}{4}+2^{5}");
    assert_eq!(latex("3/4 + 2^5"), "\\frac{3}{4}+2^{5}");
    assert_eq!(latex("2x^2 - 3x + 1"), "2x^{2}-3x+1");
    assert_eq!(latex("sqrt(x+1)"), "\\sqrt{x+1}");
    assert_eq!(latex("x^2 - 4 = 0"), "x^{2}-4=0");
    assert_eq!(latex("2 * 3"), "2 \\cdot 3");
    assert_eq!(latex("pi r^2"), "\\pi r^{2}");
    let text = |src: &str| display_text(src, &s()).unwrap();
    assert_eq!(text("x^2"), "x²");
    assert_eq!(text("sqrt(x+1)"), "√(x + 1)");
    assert_eq!(text("\\frac{3}{4}+2^5"), "3/4 + 2⁵");
    assert_eq!(text("x^2 - 4 = 0"), "x² − 4 = 0");
    let a = abilities("x^2 - 4 = 0", &s()).unwrap();
    assert!(a.solve && !a.evaluate);
    assert_eq!(a.unknowns, ["x"]);
    let a = abilities("3 + 4", &s()).unwrap();
    assert!(a.evaluate && !a.solve);
    assert!(abilities("y = 2x", &s()).unwrap().graph);
}

fn spec(exprs: &[&str]) -> GraphSpec {
    let mut g = GraphSpec::default();
    for e in exprs {
        g.add_series(e);
    }
    g.sync_params(&s());
    g
}

#[test]
fn parses_series() {
    let p = |src: &str| Series::parse(src, &s());
    assert!(matches!(p("y = a*x^2"), Ok(Series::Function(_))));
    assert_eq!(p("y = a*x^2").unwrap().parameters(), ["a"]);
    assert!(matches!(p("f(x) = x^2"), Ok(Series::Function(_))));
    assert!(matches!(p("x^3 - x"), Ok(Series::Function(_))));
    assert!(matches!(p("x = 3"), Ok(Series::Vertical(_))));
    match p("(cos(t), sin(t))") {
        Ok(Series::Parametric { t0, t1, .. }) => {
            assert_eq!(t0, 0.0);
            assert!(close(t1, 2.0 * PI));
        }
        other => panic!("{other:?}"),
    }
    match p("(1, 2), (3, 4)") {
        Ok(Series::Points(pts)) => assert_eq!(pts, [[1.0, 2.0], [3.0, 4.0]]),
        other => panic!("{other:?}"),
    }
    match p("1 2\n3 4\n5 6") {
        Ok(Series::Points(pts)) => assert_eq!(pts.len(), 3),
        other => panic!("{other:?}"),
    }
    assert!(p("x^2 + y^2 = 1").is_err());
    assert!(p("").is_err());
    assert!(p("y = (x").is_err());
}

#[test]
fn breaks_lines_at_asymptotes() {
    let g = spec(&["y = tan(x)"]);
    let plot = graph::plot(&g, 400, 300, &s());
    let h = plot.ymax - plot.ymin;
    let curve = &plot.curves[0];
    assert!(curve.error.is_none());
    // Six asymptotes between -10 and 10.
    assert!(curve.segments.len() >= 7, "{}", curve.segments.len());
    let mut total = 0;
    for seg in &curve.segments {
        total += seg.len();
        for w in seg.windows(2) {
            assert!(
                (w[1][1] - w[0][1]).abs() <= h,
                "a vertical line at x = {}",
                w[0][0]
            );
        }
    }
    assert!(total <= graph::MAX_POINTS + 2 * curve.segments.len());

    let plot = graph::plot(&spec(&["y = 1/x"]), 400, 300, &s());
    for seg in &plot.curves[0].segments {
        let left = seg.iter().any(|p| p[0] < 0.0);
        let right = seg.iter().any(|p| p[0] > 0.0);
        assert!(!(left && right), "1/x drawn across 0");
    }
}

#[test]
fn leaves_out_the_domain() {
    let plot = graph::plot(&spec(&["y = \\sqrt{x}"]), 400, 300, &s());
    let pts: Vec<[f64; 2]> = plot.curves[0].segments.iter().flatten().copied().collect();
    assert!(!pts.is_empty());
    assert!(pts.iter().all(|p| p[0] >= -1e-9));
    assert!(pts.iter().any(|p| p[0] < 0.01), "the curve starts at 0");
}

#[test]
fn views_params_and_ticks() {
    let mut g = spec(&["y = a*x^2"]);
    assert!(g.params.contains_key("a"));
    g.params.get_mut("a").unwrap().value = 2.0;
    assert_eq!(graph::trace(&g, 0, 3.0, 0.0, &s()), Some([3.0, 18.0]));
    let plot = graph::plot(&g, 400, 300, &s());
    assert!(plot.ymax >= 199.0 && plot.ymin <= 0.0);
    assert_eq!(plot.x_ticks.len(), 11);
    assert_eq!(plot.x_ticks[0], -10.0);

    let mut missing = GraphSpec::default();
    missing.add_series("y = b*x");
    let plot = graph::plot(&missing, 400, 300, &s());
    assert!(plot.curves[0].error.is_some());
    assert!(plot.curves[0].segments.is_empty());

    let mut eq = spec(&["y = x"]);
    eq.view.equal = true;
    let plot = graph::plot(&eq, 400, 200, &s());
    assert!(close(plot.ymax - plot.ymin, 10.0));

    assert!(close(graph::nice_step(20.0, 8.0), 2.0));
    assert!(close(graph::nice_step(0.3, 8.0), 0.05));
}

#[test]
fn marks_zeros_extrema_and_crossings() {
    let f = graph::features(&spec(&["y = x^2 - 4"]), &s());
    let zeros: Vec<f64> = f
        .iter()
        .filter(|f| f.kind == FeatureKind::Zero)
        .map(|f| f.x)
        .collect();
    assert_eq!(zeros.len(), 2, "{zeros:?}");
    assert!((zeros[0] + 2.0).abs() < 1e-6 && (zeros[1] - 2.0).abs() < 1e-6);
    let min: Vec<_> = f
        .iter()
        .filter(|f| f.kind == FeatureKind::Minimum)
        .collect();
    assert_eq!(min.len(), 1);
    assert!(min[0].x.abs() < 1e-6 && (min[0].y + 4.0).abs() < 1e-6);

    let f = graph::features(&spec(&["y = x", "y = x^2"]), &s());
    let mut crossings: Vec<f64> = f
        .iter()
        .filter(|f| f.kind == FeatureKind::Intersection)
        .map(|f| f.x)
        .collect();
    crossings.sort_by(f64::total_cmp);
    assert_eq!(crossings.len(), 2, "{crossings:?}");
    assert!(crossings[0].abs() < 1e-6 && (crossings[1] - 1.0).abs() < 1e-6);
}

#[test]
fn graph_objects_round_trip() {
    let json = r##"{ "type": "graph", "view": { "xmin": -5, "xmax": 5, "ymin": "auto", "ymax": "auto", "grid": true },
        "series": [ { "expr": "y = a*x^2", "color": "#1F6FEB", "style": "solid" } ],
        "params": { "a": { "value": 1, "min": -5, "max": 5 } } }"##;
    let g = GraphSpec::from_json(json).unwrap();
    assert_eq!(g.view.xmin, -5.0);
    assert_eq!(g.view.ymin, None);
    assert_eq!(g.series[0].expr, "y = a*x^2");
    assert_eq!(g.params["a"].max, 5.0);
    let again = GraphSpec::from_object(&g.to_fields());
    assert_eq!(again, g);
    let svg = graph::svg(&g, 80.0, 400.0, 440.0, 360.0, &s());
    assert!(svg.starts_with("<g class=\"graph\">"));
    assert!(svg.contains("<path d=\"M"));
    assert!(GraphSpec::from_json("[1]").is_err());
}

fn word(text: &str, alt: &[&str]) -> Word {
    Word {
        text: text.into(),
        alt: alt.iter().map(|a| (*a).to_owned()).collect(),
        conf: 0.9,
        bbox: [0.0, 0.0, 10.0, 10.0],
        line: 0,
        strokes: Vec::new(),
    }
}

fn text_file(words: Vec<Word>) -> TextFile {
    TextFile {
        format: "inkstead-text/1".into(),
        engine: "test".into(),
        engine_version: "1".into(),
        lang: vec!["en".into()],
        ink_hash: String::new(),
        words,
        fixes: Vec::new(),
    }
}

#[test]
fn reads_formulas_from_recognized_text() {
    let file = text_file(vec![
        word("x²", &[]),
        word("-4", &[]),
        word("=", &[]),
        word("0", &[]),
    ]);
    let c = candidates_from_text(&file, &s());
    assert_eq!(c[0].latex, "x^{2}-4=0");
    assert!(c[0].conf > 0.8);

    let file = text_file(vec![word("2", &[]), word("+", &[]), word("S", &["5"])]);
    let c = candidates_from_text(&file, &s());
    assert_eq!(c.len(), 2);
    assert_eq!(c[0].latex, "2+S");
    assert_eq!(c[1].latex, "2+5");

    // Unreadable: the best guess is still shown.
    let file = text_file(vec![word("hello", &[]), word("(", &[])]);
    let c = candidates_from_text(&file, &s());
    assert_eq!(c.len(), 1);
    assert_eq!(c[0].conf, 0.0);

    assert!(!recognize::math_engine_available());
    assert!(recognize_math(&[], None, None, &RecognizeOptions::default(), &s()).is_err());
}

#[test]
fn object_json_for_the_apps() {
    let exprs = ["y = a*x^2".to_owned(), " ".to_owned()];
    let json = graph::new_object_json(&exprs, 10.0, 20.0, &s());
    let v: serde_json::Value = serde_json::from_str(&json).unwrap();
    assert_eq!(v["type"], "graph");
    assert_eq!(v["x"], 10.0);
    assert_eq!(v["series"].as_array().unwrap().len(), 1);
    assert_eq!(v["params"]["a"]["value"], 1.0);
    let next = ["y = b*x".to_owned(), "y = x".to_owned()];
    let patch: serde_json::Value =
        serde_json::from_str(&graph::series_patch(&json, &next, &s())).unwrap();
    assert!(patch["params"]["a"].is_null());
    assert_eq!(patch["params"]["b"]["max"], 5.0);
    assert_eq!(patch["series"][0]["color"], graph::COLORS[0]);
    assert_eq!(patch["series"][1]["color"], graph::COLORS[1]);
    let strokes = ["s-1".to_owned()];
    let m: serde_json::Value =
        serde_json::from_str(&math_object_json("x^{2}", 1.0, 2.0, &strokes)).unwrap();
    assert_eq!(m["type"], "math");
    assert_eq!(m["fromStrokes"][0], "s-1");
    let both = ["y = a x + b".to_owned(), "(t, c t)".to_owned()];
    assert_eq!(graph::parameters(&both, &s()), ["a", "b", "c"]);
}

/// #171: a lone `x` with spaces on both sides between two operands is the
/// times sign written by hand (or by the text recognizer reading it), not
/// the variable x.
#[test]
fn a_spaced_x_between_operands_is_times() {
    let latex = |src: &str| normalize_latex(src, &s()).unwrap();
    assert_eq!(latex("a x b"), "a \\times b");
    assert_eq!(latex("3 x 4"), "3 \\times 4");
    assert!(close(value("3 x 4"), 12.0));
    assert_eq!(latex("2 x (a+1)"), "2 \\times \\left(a+1\\right)");
    // Still the variable: no spaces, next to an operator, at either end.
    assert_eq!(latex("2x + 1"), "2x+1");
    assert_eq!(latex("2 x + 1"), "2x+1");
    assert_eq!(latex("x + y"), "x+y");
    assert_eq!(latex("a + x"), "a+x");
    assert_eq!(latex("x^2 - 4 = 0"), "x^{2}-4=0");
    // Written together, "ax" stays a times x.
    assert_eq!(latex("ax b"), "ax \\cdot b");
    assert_eq!(latex("a \\times b"), "a \\times b");
    assert_eq!(latex("2 × 3"), "2 \\times 3");
}

/// #171: the text recognizer's words for a handwritten "a x b" (three
/// separate words) read as a times b.
#[test]
fn recognized_words_a_x_b_read_as_times() {
    let file = text_file(vec![word("a", &[]), word("x", &[]), word("b", &[])]);
    let c = candidates_from_text(&file, &s());
    assert_eq!(c[0].latex, "a \\times b");
}

/// #171: when the reader joins the a and the x ("ax b"), the best reading stays a·x·b and a × b is offered next.
#[test]
fn a_joined_ax_b_also_offers_a_times_b() {
    let file = text_file(vec![word("ax", &[]), word("b", &[])]);
    let c = candidates_from_text(&file, &s());
    assert_eq!(c[0].latex, "ax \\cdot b");
    assert!(c.iter().any(|c| c.latex == "a \\times b"));
    // A lone word has nothing to multiply: no split.
    let single = text_file(vec![word("ax", &[])]);
    assert!(
        candidates_from_text(&single, &s())
            .iter()
            .all(|c| c.latex != "a \\times")
    );
}

/// #172: an x right between two numbers is the times sign: "2x2".
#[test]
fn an_x_between_two_numbers_is_times() {
    let latex = |src: &str| normalize_latex(src, &s()).unwrap();
    assert_eq!(latex("2x2"), "2 \\times 2");
    assert!(close(value("2x2"), 4.0));
    assert!(close(value("12x3"), 36.0));
    assert_eq!(latex("2x"), "2x");
    assert_eq!(latex("2x^2"), "2x^{2}");
    assert_eq!(latex("2x+2"), "2x+2");
}
