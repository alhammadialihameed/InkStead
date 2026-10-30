// SPDX-License-Identifier: GPL-3.0-or-later

//! Graphs (AUD-19). The core parses each series, samples it adaptively
//! for the view and hands the apps line segments in graph coordinates, so
//! a graph looks the same on every platform; the apps only draw.
//!
//! A series is `y = f(x)` (or just `f(x)`), `x = c`, a parametric curve
//! `(x(t), y(t))`, or points from a small table (`(1, 2), (3, 5)` or one
//! `x y` pair per line). Other letters are parameters with a slider.
//!
//! The graph object in `p-<ULID>.inkj` (see `docs/formats/ink-format.md`):
//!
//! ```json
//! { "type": "graph", "id": "o-…", "x": 80, "y": 400, "w": 440, "h": 360,
//!   "view": { "xmin": -10, "xmax": 10, "ymin": "auto", "ymax": "auto", "grid": true },
//!   "series": [ { "expr": "y = a*x^2", "color": "#1F6FEB", "style": "solid" } ],
//!   "params": { "a": { "value": 1, "min": -5, "max": 5 } } }
//! ```

use std::collections::{BTreeMap, BTreeSet};
use std::f64::consts::PI;

use serde_json::{Map, Value, json};

use super::{Expr, MathError, MathSettings, parse_equation, parse_expression};

/// At most this many sample points per curve per view.
pub const MAX_POINTS: usize = 4000;
/// Uniform samples before refining.
const BASE_SAMPLES: usize = 600;
/// Halvings of a sample interval while refining.
const MAX_DEPTH: u32 = 10;
/// Values beyond this are treated as undefined.
const HUGE: f64 = 1e12;

/// Line colors for new series, in order.
pub const COLORS: &[&str] = &[
    "#1F6FEB", "#D1453B", "#1E8E3E", "#8A3FFC", "#E37400", "#00687A",
];
/// Line styles for e-ink, in order.
pub const STYLES: &[&str] = &["solid", "dashed", "dotted"];

/// One parsed series.
#[derive(Clone, Debug, PartialEq)]
pub enum Series {
    /// `y = f(x)`.
    Function(Expr),
    /// `x = c`.
    Vertical(Expr),
    /// `(x(t), y(t))` for `t` from `t0` to `t1`.
    Parametric { x: Expr, y: Expr, t0: f64, t1: f64 },
    /// Points from a table.
    Points(Vec<[f64; 2]>),
}

fn syntax(msg: &str) -> MathError {
    MathError::Syntax(msg.into())
}

/// Splits `(a, b), (c, d)` into tuples of their parts. `None` when the
/// text is not a list of parenthesized tuples.
fn tuples(text: &str) -> Option<Vec<Vec<String>>> {
    let mut out = Vec::new();
    let mut depth = 0i32;
    let mut current: Option<Vec<String>> = None;
    let mut part = String::new();
    for c in text.chars() {
        match c {
            '(' | '[' if depth == 0 => {
                if current.is_some() {
                    return None;
                }
                current = Some(Vec::new());
                part.clear();
                depth = 1;
            }
            '(' | '[' | '{' => {
                depth += 1;
                part.push(c);
            }
            ')' | ']' if depth == 1 => {
                let mut tuple = current.take()?;
                tuple.push(part.trim().to_owned());
                part.clear();
                out.push(tuple);
                depth = 0;
            }
            ')' | ']' | '}' => {
                depth -= 1;
                if depth < 1 {
                    return None;
                }
                part.push(c);
            }
            ',' | ';' if depth == 1 => {
                current.as_mut()?.push(part.trim().to_owned());
                part.clear();
            }
            _ if depth == 0 => {
                if !(c.is_whitespace() || c == ',' || c == ';') {
                    return None;
                }
            }
            _ => part.push(c),
        }
    }
    (depth == 0 && !out.is_empty()).then_some(out)
}

fn number(text: &str, settings: &MathSettings) -> Option<f64> {
    let e = parse_expression(text, settings.decimal_comma()).ok()?;
    e.eval_const(settings.degrees)
        .ok()
        .filter(|v| v.is_finite())
}

/// A table: one `x y` pair per line, separated by spaces, a tab, `;` or
/// (without decimal commas) `,`.
fn table(text: &str, settings: &MathSettings) -> Option<Vec<[f64; 2]>> {
    let mut out = Vec::new();
    for line in text.lines().map(str::trim).filter(|l| !l.is_empty()) {
        let line = line
            .trim_start_matches(['(', '['])
            .trim_end_matches([')', ']']);
        let parts: Vec<&str> = line
            .split(|c: char| {
                c.is_whitespace()
                    || c == ';'
                    || c == '\t'
                    || (c == ',' && !settings.decimal_comma())
            })
            .filter(|p| !p.is_empty())
            .collect();
        let [a, b] = parts.as_slice() else {
            return None;
        };
        out.push([number(a, settings)?, number(b, settings)?]);
    }
    (!out.is_empty()).then_some(out)
}

/// Whether `lhs` is a function name applied to x: `f(x)`, `g (x)`.
fn is_function_head(lhs: &str) -> bool {
    let Some(open) = lhs.find('(') else {
        return false;
    };
    let name = lhs[..open].trim();
    let arg = lhs[open..].trim();
    !name.is_empty()
        && name.chars().all(|c| c.is_alphabetic())
        && name.chars().count() <= 3
        && arg.replace(' ', "") == "(x)"
}

impl Series {
    /// Reads one series as typed or recognized.
    pub fn parse(src: &str, settings: &MathSettings) -> Result<Series, MathError> {
        Self::parse_with_range(src, settings, None)
    }

    /// As [`Series::parse`], with the `t` range of a parametric curve.
    pub fn parse_with_range(
        src: &str,
        settings: &MathSettings,
        t_range: Option<(f64, f64)>,
    ) -> Result<Series, MathError> {
        let text = src.trim();
        if text.is_empty() {
            return Err(syntax("Write a function, like y = x^2"));
        }
        if text.contains('\n')
            && let Some(points) = table(text, settings)
        {
            return Ok(Series::Points(points));
        }
        if let Some(list) = tuples(text)
            && list.iter().all(|t| t.len() == 2)
        {
            let exprs: Vec<(Expr, Expr)> = list
                .iter()
                .map(|t| {
                    Ok((
                        parse_expression(&t[0], settings.decimal_comma())?,
                        parse_expression(&t[1], settings.decimal_comma())?,
                    ))
                })
                .collect::<Result<_, MathError>>()?;
            let uses_t = exprs
                .iter()
                .any(|(a, b)| a.variables().contains("t") || b.variables().contains("t"));
            if uses_t {
                let [(x, y)] = exprs.as_slice() else {
                    return Err(syntax("Write one curve (x(t), y(t)) per line"));
                };
                let (t0, t1) = t_range.unwrap_or(if x.uses_trig() || y.uses_trig() {
                    (0.0, 2.0 * PI)
                } else {
                    (-10.0, 10.0)
                });
                return Ok(Series::Parametric {
                    x: x.clone(),
                    y: y.clone(),
                    t0,
                    t1,
                });
            }
            let mut points = Vec::new();
            for (a, b) in &exprs {
                let (Ok(px), Ok(py)) = (
                    a.eval_const(settings.degrees),
                    b.eval_const(settings.degrees),
                ) else {
                    return Err(syntax("A point needs two numbers"));
                };
                points.push([px, py]);
            }
            return Ok(Series::Points(points));
        }
        if let Some((lhs, rhs)) = text.split_once('=') {
            let (l, r) = (lhs.trim(), rhs.trim());
            if r.contains('=') {
                return Err(syntax("Only one = in a series"));
            }
            let single = |s: &str, name: &str| s.replace(' ', "") == name;
            let expr = if single(l, "y") || is_function_head(l) {
                parse_expression(r, settings.decimal_comma())?
            } else if single(r, "y") {
                parse_expression(l, settings.decimal_comma())?
            } else if single(l, "x") {
                let c = parse_expression(r, settings.decimal_comma())?;
                let vars = c.variables();
                if vars.contains("x") || vars.contains("y") {
                    return Err(syntax("Write it as y = …"));
                }
                return Ok(Series::Vertical(c));
            } else {
                // A full equation such as x^2 + y^2 = 1 is not a function.
                parse_equation(text, settings.decimal_comma())?;
                return Err(syntax("Write it as y = …"));
            };
            if expr.variables().contains("y") {
                return Err(syntax("Write it as y = …"));
            }
            return Ok(Series::Function(expr));
        }
        let expr = parse_expression(text, settings.decimal_comma())?;
        if expr.variables().contains("y") {
            return Err(syntax("Write it as y = …"));
        }
        Ok(Series::Function(expr))
    }

    /// The letters that are parameters (slider values), sorted.
    pub fn parameters(&self) -> Vec<String> {
        let (vars, own): (BTreeSet<String>, &str) = match self {
            Series::Function(e) => (e.variables(), "x"),
            Series::Vertical(e) => (e.variables(), ""),
            Series::Parametric { x, y, .. } => {
                let mut v = x.variables();
                v.extend(y.variables());
                (v, "t")
            }
            Series::Points(_) => (BTreeSet::new(), ""),
        };
        vars.into_iter().filter(|v| v != own).collect()
    }
}

/// The graph's window; `None` for an automatic y range.
#[derive(Clone, Debug, PartialEq)]
pub struct GraphView {
    pub xmin: f64,
    pub xmax: f64,
    pub ymin: Option<f64>,
    pub ymax: Option<f64>,
    pub grid: bool,
    /// Equal x and y scale.
    pub equal: bool,
}

impl Default for GraphView {
    fn default() -> Self {
        GraphView {
            xmin: -10.0,
            xmax: 10.0,
            ymin: None,
            ymax: None,
            grid: true,
            equal: false,
        }
    }
}

#[derive(Clone, Debug, PartialEq)]
pub struct SeriesSpec {
    pub expr: String,
    pub color: String,
    /// `solid`, `dashed` or `dotted`.
    pub style: String,
    pub tmin: Option<f64>,
    pub tmax: Option<f64>,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Param {
    pub value: f64,
    pub min: f64,
    pub max: f64,
}

impl Default for Param {
    fn default() -> Self {
        Param {
            value: 1.0,
            min: -5.0,
            max: 5.0,
        }
    }
}

/// What a graph object stores.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct GraphSpec {
    pub view: GraphView,
    pub series: Vec<SeriesSpec>,
    pub params: BTreeMap<String, Param>,
}

fn f64_of(v: Option<&Value>) -> Option<f64> {
    v.and_then(Value::as_f64).filter(|v| v.is_finite())
}

impl GraphSpec {
    /// Reads the fields of a graph object; missing or broken fields get
    /// their defaults.
    pub fn from_object(obj: &Map<String, Value>) -> GraphSpec {
        let mut spec = GraphSpec::default();
        if let Some(view) = obj.get("view").and_then(Value::as_object) {
            let d = GraphView::default();
            let xmin = f64_of(view.get("xmin")).unwrap_or(d.xmin);
            let xmax = f64_of(view.get("xmax")).unwrap_or(d.xmax);
            let (xmin, xmax) = if xmax > xmin {
                (xmin, xmax)
            } else {
                (d.xmin, d.xmax)
            };
            let mut ymin = f64_of(view.get("ymin"));
            let mut ymax = f64_of(view.get("ymax"));
            if let (Some(a), Some(b)) = (ymin, ymax)
                && b <= a
            {
                ymin = None;
                ymax = None;
            }
            spec.view = GraphView {
                xmin,
                xmax,
                ymin,
                ymax,
                grid: view.get("grid").and_then(Value::as_bool).unwrap_or(true),
                equal: view.get("equal").and_then(Value::as_bool).unwrap_or(false),
            };
        }
        if let Some(list) = obj.get("series").and_then(Value::as_array) {
            for (i, s) in list.iter().enumerate() {
                let Some(s) = s.as_object() else { continue };
                spec.series.push(SeriesSpec {
                    expr: s
                        .get("expr")
                        .and_then(Value::as_str)
                        .unwrap_or("")
                        .to_owned(),
                    color: s
                        .get("color")
                        .and_then(Value::as_str)
                        .unwrap_or(COLORS[i % COLORS.len()])
                        .to_owned(),
                    style: s
                        .get("style")
                        .and_then(Value::as_str)
                        .filter(|st| STYLES.contains(st))
                        .unwrap_or("solid")
                        .to_owned(),
                    tmin: f64_of(s.get("tmin")),
                    tmax: f64_of(s.get("tmax")),
                });
            }
        }
        if let Some(params) = obj.get("params").and_then(Value::as_object) {
            for (name, p) in params {
                let d = Param::default();
                let value = f64_of(p.get("value")).unwrap_or(d.value);
                let min = f64_of(p.get("min")).unwrap_or(value.min(d.min));
                let max = f64_of(p.get("max")).unwrap_or(value.max(d.max));
                spec.params.insert(name.clone(), Param { value, min, max });
            }
        }
        spec
    }

    /// Reads a graph object's JSON.
    pub fn from_json(json: &str) -> Result<GraphSpec, MathError> {
        match serde_json::from_str::<Value>(json) {
            Ok(Value::Object(obj)) => Ok(GraphSpec::from_object(&obj)),
            _ => Err(syntax("A graph is a JSON object")),
        }
    }

    /// The `view`, `series` and `params` fields to merge into the object.
    pub fn to_fields(&self) -> Map<String, Value> {
        let auto = |v: Option<f64>| v.map_or(json!("auto"), |v| json!(v));
        let mut view = Map::new();
        view.insert("xmin".into(), json!(self.view.xmin));
        view.insert("xmax".into(), json!(self.view.xmax));
        view.insert("ymin".into(), auto(self.view.ymin));
        view.insert("ymax".into(), auto(self.view.ymax));
        view.insert("grid".into(), json!(self.view.grid));
        if self.view.equal {
            view.insert("equal".into(), json!(true));
        }
        let series: Vec<Value> = self
            .series
            .iter()
            .map(|s| {
                let mut m = Map::new();
                m.insert("expr".into(), json!(s.expr));
                m.insert("color".into(), json!(s.color));
                m.insert("style".into(), json!(s.style));
                if let Some(t) = s.tmin {
                    m.insert("tmin".into(), json!(t));
                }
                if let Some(t) = s.tmax {
                    m.insert("tmax".into(), json!(t));
                }
                Value::Object(m)
            })
            .collect();
        let params: Map<String, Value> = self
            .params
            .iter()
            .map(|(k, p)| {
                (
                    k.clone(),
                    json!({ "value": p.value, "min": p.min, "max": p.max }),
                )
            })
            .collect();
        let mut out = Map::new();
        out.insert("view".into(), Value::Object(view));
        out.insert("series".into(), Value::Array(series));
        out.insert("params".into(), Value::Object(params));
        out
    }

    /// Adds a series with the next color and style.
    pub fn add_series(&mut self, expr: &str) {
        let i = self.series.len();
        self.series.push(SeriesSpec {
            expr: expr.to_owned(),
            color: COLORS[i % COLORS.len()].to_owned(),
            style: STYLES[i % STYLES.len()].to_owned(),
            tmin: None,
            tmax: None,
        });
    }

    /// Gives every parameter the series use a slider (value 1, from -5 to
    /// 5) and drops sliders no series uses any more.
    pub fn sync_params(&mut self, settings: &MathSettings) {
        let mut used = BTreeSet::new();
        for s in &self.series {
            if let Ok(series) = parse_spec(s, settings) {
                used.extend(series.parameters());
            }
        }
        self.params.retain(|k, _| used.contains(k));
        for name in used {
            self.params.entry(name).or_default();
        }
    }
}

fn parse_spec(s: &SeriesSpec, settings: &MathSettings) -> Result<Series, MathError> {
    let range = match (s.tmin, s.tmax) {
        (Some(a), Some(b)) if b > a => Some((a, b)),
        _ => None,
    };
    Series::parse_with_range(&s.expr, settings, range)
}

/// One drawn series.
#[derive(Clone, Debug, PartialEq)]
pub struct PlotCurve {
    /// Polylines in graph coordinates; a gap between two means the curve
    /// is broken there (a jump, an asymptote, outside the domain).
    pub segments: Vec<Vec<[f64; 2]>>,
    /// Single points, for a table.
    pub points: Vec<[f64; 2]>,
    pub color: String,
    pub style: String,
    /// Why the series is empty, for the input line.
    pub error: Option<String>,
    /// The series as one line of text.
    pub label: String,
}

/// A graph ready to draw.
#[derive(Clone, Debug, PartialEq)]
pub struct Plot {
    pub xmin: f64,
    pub xmax: f64,
    pub ymin: f64,
    pub ymax: f64,
    /// Grid lines (empty when the grid is off), in graph coordinates.
    pub x_ticks: Vec<f64>,
    pub y_ticks: Vec<f64>,
    pub curves: Vec<PlotCurve>,
}

fn lookup(params: &BTreeMap<String, Param>) -> impl Fn(&str) -> Option<f64> + '_ {
    move |name: &str| params.get(name).map(|p| p.value)
}

/// A function of one variable from an expression, with the parameters
/// filled in. Undefined values are NaN.
fn function<'a>(
    e: &'a Expr,
    var: &'a str,
    params: &'a BTreeMap<String, Param>,
    degrees: bool,
) -> impl Fn(f64) -> f64 + 'a {
    move |v: f64| {
        let get = |name: &str| {
            if name == var {
                Some(v)
            } else {
                params.get(name).map(|p| p.value)
            }
        };
        match e.eval(&get, degrees) {
            Ok(y) if y.is_finite() && y.abs() < HUGE => y,
            _ => f64::NAN,
        }
    }
}

fn check_params(series: &Series, params: &BTreeMap<String, Param>) -> Result<(), MathError> {
    let missing: Vec<String> = series
        .parameters()
        .into_iter()
        .filter(|p| !params.contains_key(p))
        .collect();
    if missing.is_empty() {
        Ok(())
    } else {
        Err(MathError::Unknowns(missing))
    }
}

/// Uniform samples of `f` over `[a, b]`.
fn uniform(f: &dyn Fn(f64) -> f64, a: f64, b: f64, n: usize) -> Vec<[f64; 2]> {
    (0..=n)
        .map(|i| {
            let x = a + (b - a) * i as f64 / n as f64;
            [x, f(x)]
        })
        .collect()
}

struct Refiner<'a> {
    f: &'a dyn Fn(f64) -> f64,
    /// Height of the view, for the jump test.
    h: f64,
    /// Allowed distance between the curve and a straight line, in y.
    tol: f64,
    budget: usize,
    out: Vec<Option<[f64; 2]>>,
}

impl Refiner<'_> {
    /// Adds the points between `a` and `b` (not `a`, not `b`) and gaps.
    fn between(&mut self, a: [f64; 2], b: [f64; 2], depth: u32) {
        let fa = a[1].is_finite();
        let fb = b[1].is_finite();
        if !fa && !fb {
            return;
        }
        let xm = 0.5 * (a[0] + b[0]);
        if depth >= MAX_DEPTH || self.budget == 0 || xm == a[0] || xm == b[0] {
            // Nothing more to learn here: a big step is a jump.
            if !(fa && fb) || (b[1] - a[1]).abs() > self.h {
                self.out.push(None);
            }
            return;
        }
        let m = [xm, (self.f)(xm)];
        self.budget -= 1;
        let smooth = fa
            && fb
            && m[1].is_finite()
            && (m[1] - 0.5 * (a[1] + b[1])).abs() <= self.tol
            && (b[1] - a[1]).abs() <= self.h;
        if smooth {
            self.out.push(Some(m));
            return;
        }
        self.between(a, m, depth + 1);
        if m[1].is_finite() {
            self.out.push(Some(m));
        } else {
            self.out.push(None);
        }
        self.between(m, b, depth + 1);
    }
}

/// Turns points with gaps into polylines.
fn polylines(points: Vec<Option<[f64; 2]>>) -> Vec<Vec<[f64; 2]>> {
    let mut out: Vec<Vec<[f64; 2]>> = Vec::new();
    let mut current: Vec<[f64; 2]> = Vec::new();
    for p in points {
        match p {
            Some(p) if p[0].is_finite() && p[1].is_finite() => current.push(p),
            _ => {
                if current.len() > 1 {
                    out.push(std::mem::take(&mut current));
                } else {
                    current.clear();
                }
            }
        }
    }
    if current.len() > 1 {
        out.push(current);
    }
    out
}

/// Clips polylines to a rectangle `[x0, x1] × [y0, y1]`, so the apps never
/// draw coordinates far outside the view.
fn clip(lines: Vec<Vec<[f64; 2]>>, x0: f64, x1: f64, y0: f64, y1: f64) -> Vec<Vec<[f64; 2]>> {
    let mut out = Vec::new();
    for line in lines {
        let mut current: Vec<[f64; 2]> = Vec::new();
        for w in line.windows(2) {
            let Some((p, q)) = clip_segment(w[0], w[1], x0, x1, y0, y1) else {
                if current.len() > 1 {
                    out.push(std::mem::take(&mut current));
                } else {
                    current.clear();
                }
                continue;
            };
            let continues = current.last() == Some(&p);
            if !continues {
                if current.len() > 1 {
                    out.push(std::mem::take(&mut current));
                } else {
                    current.clear();
                }
                current.push(p);
            }
            current.push(q);
            if q != w[1] {
                // Left the rectangle.
                out.push(std::mem::take(&mut current));
            }
        }
        if current.len() > 1 {
            out.push(current);
        }
    }
    out
}

/// The polylines cut to the plot's window, for drawing without a clip
/// region.
pub fn clip_to_view(segments: &[Vec<[f64; 2]>], plot: &Plot) -> Vec<Vec<[f64; 2]>> {
    clip(
        segments.to_vec(),
        plot.xmin,
        plot.xmax,
        plot.ymin,
        plot.ymax,
    )
}

/// Liang–Barsky.
fn clip_segment(
    p: [f64; 2],
    q: [f64; 2],
    x0: f64,
    x1: f64,
    y0: f64,
    y1: f64,
) -> Option<([f64; 2], [f64; 2])> {
    let (dx, dy) = (q[0] - p[0], q[1] - p[1]);
    let mut t0 = 0.0f64;
    let mut t1 = 1.0f64;
    for (pk, qk) in [
        (-dx, p[0] - x0),
        (dx, x1 - p[0]),
        (-dy, p[1] - y0),
        (dy, y1 - p[1]),
    ] {
        if pk == 0.0 {
            if qk < 0.0 {
                return None;
            }
        } else {
            let r = qk / pk;
            if pk < 0.0 {
                t0 = t0.max(r);
            } else {
                t1 = t1.min(r);
            }
        }
    }
    if t0 > t1 {
        return None;
    }
    let at = |t: f64| {
        if t == 0.0 {
            p
        } else if t == 1.0 {
            q
        } else {
            [p[0] + t * dx, p[1] + t * dy]
        }
    };
    Some((at(t0), at(t1)))
}

/// Samples `y = f(x)` over the view: uniform samples, then halving where
/// the curve bends or jumps, at most [`MAX_POINTS`] points, broken at jumps
/// and outside the domain.
fn sample_function(
    f: &dyn Fn(f64) -> f64,
    xmin: f64,
    xmax: f64,
    ymin: f64,
    ymax: f64,
) -> Vec<Vec<[f64; 2]>> {
    let h = (ymax - ymin).abs().max(1e-12);
    let base = uniform(f, xmin, xmax, BASE_SAMPLES);
    let mut r = Refiner {
        f,
        h,
        tol: h * 1e-3,
        budget: MAX_POINTS - base.len(),
        out: Vec::with_capacity(MAX_POINTS),
    };
    for (i, w) in base.windows(2).enumerate() {
        if i == 0 {
            r.out.push(w[0][1].is_finite().then_some(w[0]));
        }
        r.between(w[0], w[1], 0);
        r.out.push(w[1][1].is_finite().then_some(w[1]));
    }
    polylines(r.out)
}

/// A pleasant grid step for `span` with about `target` lines.
pub fn nice_step(span: f64, target: f64) -> f64 {
    if !(span.is_finite() && span > 0.0) {
        return 1.0;
    }
    let raw = span / target.max(1.0);
    let mag = 10f64.powf(raw.log10().floor());
    let norm = raw / mag;
    let k = if norm < 1.5 {
        1.0
    } else if norm < 3.5 {
        2.0
    } else if norm < 7.5 {
        5.0
    } else {
        10.0
    };
    k * mag
}

fn ticks(min: f64, max: f64, target: f64) -> Vec<f64> {
    let step = nice_step(max - min, target);
    let first = (min / step).ceil() as i64;
    let last = (max / step).floor() as i64;
    if last < first || last - first > 200 {
        return Vec::new();
    }
    (first..=last)
        .map(|i| {
            let v = i as f64 * step;
            if v.abs() < step * 1e-9 { 0.0 } else { v }
        })
        .collect()
}

/// An automatic y range from sampled values: all of them, unless a few
/// run off (asymptotes), then the middle 96 percent. With a margin.
fn auto_range(mut ys: Vec<f64>) -> (f64, f64) {
    ys.retain(|y| y.is_finite());
    if ys.is_empty() {
        return (-10.0, 10.0);
    }
    ys.sort_by(f64::total_cmp);
    let n = ys.len();
    let (lo, hi) = (ys[0], ys[n - 1]);
    let (qlo, qhi) = (ys[n * 2 / 100], ys[(n * 98 / 100).min(n - 1)]);
    let (lo, hi) = if qhi > qlo && hi - lo > 8.0 * (qhi - qlo) {
        (qlo, qhi)
    } else {
        (lo, hi)
    };
    if hi - lo < 1e-9 * lo.abs().max(1.0) {
        return (lo - 1.0, hi + 1.0);
    }
    let pad = (hi - lo) * 0.08;
    (lo - pad, hi + pad)
}

fn label(series: &Series, src: &str) -> String {
    match series {
        Series::Function(e) => format!("y = {}", super::to_display(e)),
        Series::Vertical(e) => format!("x = {}", super::to_display(e)),
        Series::Parametric { x, y, .. } => {
            format!("({}, {})", super::to_display(x), super::to_display(y))
        }
        Series::Points(p) => {
            let n = p.len();
            if n == 1 {
                src.trim().to_owned()
            } else {
                format!("{n} points")
            }
        }
    }
}

/// Samples every series of `spec` for a view `width_px` by `height_px`
/// pixels on screen (used for equal scale).
pub fn plot(spec: &GraphSpec, width_px: u32, height_px: u32, settings: &MathSettings) -> Plot {
    let (xmin, xmax) = (spec.view.xmin, spec.view.xmax);
    let degrees = settings.degrees;
    let parsed: Vec<Result<Series, MathError>> = spec
        .series
        .iter()
        .map(|s| {
            let series = parse_spec(s, settings)?;
            check_params(&series, &spec.params)?;
            Ok(series)
        })
        .collect();
    // The y range: given, or from a first look at the curves.
    let (ymin, ymax) = match (spec.view.ymin, spec.view.ymax) {
        (Some(a), Some(b)) => (a, b),
        (given_lo, given_hi) => {
            let mut ys = Vec::new();
            for s in parsed.iter().flatten() {
                match s {
                    Series::Function(e) => {
                        let f = function(e, "x", &spec.params, degrees);
                        ys.extend(
                            uniform(&f, xmin, xmax, BASE_SAMPLES)
                                .into_iter()
                                .map(|p| p[1]),
                        );
                    }
                    Series::Parametric { x, y, t0, t1 } => {
                        let fx = function(x, "t", &spec.params, degrees);
                        let fy = function(y, "t", &spec.params, degrees);
                        for i in 0..=BASE_SAMPLES {
                            let t = t0 + (t1 - t0) * i as f64 / BASE_SAMPLES as f64;
                            let px = fx(t);
                            if (xmin..=xmax).contains(&px) {
                                ys.push(fy(t));
                            }
                        }
                    }
                    Series::Points(points) => {
                        ys.extend(
                            points
                                .iter()
                                .filter(|p| (xmin..=xmax).contains(&p[0]))
                                .map(|p| p[1]),
                        );
                    }
                    Series::Vertical(_) => {}
                }
            }
            let (lo, hi) = auto_range(ys);
            let lo = given_lo.unwrap_or(lo);
            let hi = given_hi.unwrap_or(hi);
            if hi > lo {
                (lo, hi)
            } else {
                (lo, lo + (xmax - xmin))
            }
        }
    };
    let (ymin, ymax) = if spec.view.equal && width_px > 0 && height_px > 0 {
        let span = (xmax - xmin) * f64::from(height_px) / f64::from(width_px);
        let mid = 0.5 * (ymin + ymax);
        (mid - span / 2.0, mid + span / 2.0)
    } else {
        (ymin, ymax)
    };
    let (w, h) = (xmax - xmin, ymax - ymin);
    let (cx0, cx1, cy0, cy1) = (xmin - w, xmax + w, ymin - h, ymax + h);
    let curves = spec
        .series
        .iter()
        .zip(parsed)
        .map(|(s, parsed)| {
            let mut curve = PlotCurve {
                segments: Vec::new(),
                points: Vec::new(),
                color: s.color.clone(),
                style: s.style.clone(),
                error: None,
                label: s.expr.clone(),
            };
            let series = match parsed {
                Ok(series) => series,
                Err(e) => {
                    curve.error = Some(e.to_string());
                    return curve;
                }
            };
            curve.label = label(&series, &s.expr);
            match &series {
                Series::Function(e) => {
                    let f = function(e, "x", &spec.params, degrees);
                    curve.segments = clip(
                        sample_function(&f, xmin, xmax, ymin, ymax),
                        cx0,
                        cx1,
                        cy0,
                        cy1,
                    );
                }
                Series::Vertical(e) => match e.eval(&lookup(&spec.params), degrees) {
                    Ok(c) if c.is_finite() => {
                        curve.segments = vec![vec![[c, ymin], [c, ymax]]];
                    }
                    _ => curve.error = Some(MathError::Undefined.to_string()),
                },
                Series::Parametric { x, y, t0, t1 } => {
                    let fx = function(x, "t", &spec.params, degrees);
                    let fy = function(y, "t", &spec.params, degrees);
                    let n = 2000;
                    let mut pts: Vec<Option<[f64; 2]>> = Vec::with_capacity(n + 1);
                    let mut prev: Option<[f64; 2]> = None;
                    for i in 0..=n {
                        let t = t0 + (t1 - t0) * i as f64 / n as f64;
                        let p = [fx(t), fy(t)];
                        let ok = p[0].is_finite() && p[1].is_finite();
                        if let (true, Some(q)) = (ok, prev)
                            && ((p[0] - q[0]).abs() > w || (p[1] - q[1]).abs() > h)
                        {
                            pts.push(None);
                        }
                        pts.push(ok.then_some(p));
                        prev = ok.then_some(p);
                    }
                    curve.segments = clip(polylines(pts), cx0, cx1, cy0, cy1);
                }
                Series::Points(points) => curve.points = points.clone(),
            }
            curve
        })
        .collect();
    let target = 8.0;
    let (x_ticks, y_ticks) = if spec.view.grid {
        (ticks(xmin, xmax, target), ticks(ymin, ymax, target))
    } else {
        (Vec::new(), Vec::new())
    };
    Plot {
        xmin,
        xmax,
        ymin,
        ymax,
        x_ticks,
        y_ticks,
        curves,
    }
}

/// A marked point on a curve.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum FeatureKind {
    Zero,
    Minimum,
    Maximum,
    Intersection,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Feature {
    pub kind: FeatureKind,
    pub x: f64,
    pub y: f64,
    /// The series, by index.
    pub series: u32,
    /// For an intersection, the other series.
    pub other: Option<u32>,
}

/// At most this many features of one kind per series.
const MAX_FEATURES: usize = 32;

fn refine_zero(f: &dyn Fn(f64) -> f64, mut a: f64, mut b: f64) -> f64 {
    let mut fa = f(a);
    for _ in 0..100 {
        let m = 0.5 * (a + b);
        if m == a || m == b {
            break;
        }
        let fm = f(m);
        if fm == 0.0 {
            return m;
        }
        if (fm < 0.0) == (fa < 0.0) {
            a = m;
            fa = fm;
        } else {
            b = m;
        }
    }
    0.5 * (a + b)
}

/// Zeros of `f` in the samples: exact zeros and sign changes without a
/// jump.
fn zeros(f: &dyn Fn(f64) -> f64, s: &[[f64; 2]], h: f64) -> Vec<f64> {
    let mut out = Vec::new();
    for (i, w) in s.windows(2).enumerate() {
        let ([x0, y0], [x1, y1]) = (w[0], w[1]);
        if !(y0.is_finite() && y1.is_finite()) || out.len() >= MAX_FEATURES {
            continue;
        }
        if y0 == 0.0 {
            if i == 0 || s[i - 1][1] != 0.0 {
                out.push(x0);
            }
        } else if y1 != 0.0 && (y0 < 0.0) != (y1 < 0.0) && (y1 - y0).abs() < h {
            let r = refine_zero(f, x0, x1);
            if f(r).abs() < h * 1e-6 {
                out.push(r);
            }
        }
    }
    out
}

fn extremum(f: &dyn Fn(f64) -> f64, mut a: f64, mut b: f64, max: bool) -> f64 {
    let g = (5f64.sqrt() - 1.0) / 2.0;
    let val = |x: f64| if max { -f(x) } else { f(x) };
    for _ in 0..100 {
        let c = b - g * (b - a);
        let d = a + g * (b - a);
        if val(c) < val(d) {
            b = d;
        } else {
            a = c;
        }
    }
    0.5 * (a + b)
}

/// Zeros, minima and maxima of each function series in the view, and
/// where two function series cross.
pub fn features(spec: &GraphSpec, settings: &MathSettings) -> Vec<Feature> {
    let plot = plot(spec, 0, 0, settings);
    let h = plot.ymax - plot.ymin;
    let degrees = settings.degrees;
    let parsed: Vec<Option<Series>> = spec
        .series
        .iter()
        .map(|s| {
            parse_spec(s, settings)
                .ok()
                .filter(|series| check_params(series, &spec.params).is_ok())
        })
        .collect();
    let n = 2000;
    let mut out = Vec::new();
    let exprs: Vec<(u32, &Expr)> = parsed
        .iter()
        .enumerate()
        .filter_map(|(i, s)| match s {
            Some(Series::Function(e)) => Some((i as u32, e)),
            _ => None,
        })
        .collect();
    for &(i, e) in &exprs {
        let f = function(e, "x", &spec.params, degrees);
        let s = uniform(&f, plot.xmin, plot.xmax, n);
        for x in zeros(&f, &s, h) {
            out.push(Feature {
                kind: FeatureKind::Zero,
                x,
                y: 0.0,
                series: i,
                other: None,
            });
        }
        let mut count = 0;
        for k in 1..s.len() - 1 {
            if count >= MAX_FEATURES {
                break;
            }
            let (a, b, c) = (s[k - 1][1], s[k][1], s[k + 1][1]);
            if !(a.is_finite() && b.is_finite() && c.is_finite()) {
                continue;
            }
            let kind = if b > a && b >= c {
                FeatureKind::Maximum
            } else if b < a && b <= c {
                FeatureKind::Minimum
            } else {
                continue;
            };
            // A peak at a jump is no extremum.
            if (b - a).abs() > h || (c - b).abs() > h {
                continue;
            }
            let x = extremum(&f, s[k - 1][0], s[k + 1][0], kind == FeatureKind::Maximum);
            let y = f(x);
            if y.is_finite() {
                out.push(Feature {
                    kind,
                    x,
                    y,
                    series: i,
                    other: None,
                });
                count += 1;
            }
        }
    }
    for (ai, &(i, ei)) in exprs.iter().enumerate() {
        for &(j, ej) in &exprs[ai + 1..] {
            let fi = function(ei, "x", &spec.params, degrees);
            let fj = function(ej, "x", &spec.params, degrees);
            let d = |x: f64| fi(x) - fj(x);
            let s = uniform(&d, plot.xmin, plot.xmax, n);
            for x in zeros(&d, &s, h) {
                let y = fi(x);
                if y.is_finite() {
                    out.push(Feature {
                        kind: FeatureKind::Intersection,
                        x,
                        y,
                        series: i,
                        other: Some(j),
                    });
                }
            }
        }
    }
    out
}

/// The point of series `index` nearest to `(x, y)` (graph coordinates):
/// straight above or below for `y = f(x)`, the nearest sample otherwise.
pub fn trace(
    spec: &GraphSpec,
    index: usize,
    x: f64,
    y: f64,
    settings: &MathSettings,
) -> Option<[f64; 2]> {
    let s = spec.series.get(index)?;
    let series = parse_spec(s, settings).ok()?;
    check_params(&series, &spec.params).ok()?;
    match &series {
        Series::Function(e) => {
            let fy = function(e, "x", &spec.params, settings.degrees)(x);
            fy.is_finite().then_some([x, fy])
        }
        Series::Vertical(e) => {
            let c = e.eval(&lookup(&spec.params), settings.degrees).ok()?;
            c.is_finite().then_some([c, y])
        }
        _ => {
            let plot = plot(spec, 0, 0, settings);
            let curve = plot.curves.get(index)?;
            let (w, h) = (plot.xmax - plot.xmin, plot.ymax - plot.ymin);
            curve
                .segments
                .iter()
                .flatten()
                .chain(curve.points.iter())
                .min_by(|a, b| {
                    let da = ((a[0] - x) / w).powi(2) + ((a[1] - y) / h).powi(2);
                    let db = ((b[0] - x) / w).powi(2) + ((b[1] - y) / h).powi(2);
                    da.total_cmp(&db)
                })
                .copied()
        }
    }
}

/// The JSON of a new graph object for `add_object`: the series `exprs`,
/// sliders for their parameters and the default window, at `x`, `y` (pt).
pub fn new_object_json(exprs: &[String], x: f64, y: f64, settings: &MathSettings) -> String {
    let mut spec = GraphSpec::default();
    for e in exprs.iter().filter(|e| !e.trim().is_empty()) {
        spec.add_series(e);
    }
    spec.sync_params(settings);
    let mut o = spec.to_fields();
    o.insert("type".into(), json!("graph"));
    o.insert("x".into(), json!(x));
    o.insert("y".into(), json!(y));
    Value::Object(o).to_string()
}

/// A merge patch for `update_object` that sets the series of the graph
/// object `object_json` to `exprs`, keeping the color and style of the
/// ones at the same place, and its sliders to the parameters they use
/// (sliders no series uses are removed).
pub fn series_patch(object_json: &str, exprs: &[String], settings: &MathSettings) -> String {
    let old = GraphSpec::from_json(object_json).unwrap_or_default();
    let mut spec = GraphSpec {
        view: old.view.clone(),
        series: Vec::new(),
        params: old.params.clone(),
    };
    for (i, e) in exprs.iter().enumerate() {
        match old.series.get(i) {
            Some(s) => spec.series.push(SeriesSpec {
                expr: e.clone(),
                ..s.clone()
            }),
            None => spec.add_series(e),
        }
    }
    spec.sync_params(settings);
    let fields = spec.to_fields();
    let mut params = fields
        .get("params")
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    for name in old.params.keys() {
        if !spec.params.contains_key(name) {
            params.insert(name.clone(), Value::Null);
        }
    }
    let mut patch = Map::new();
    patch.insert(
        "series".into(),
        fields
            .get("series")
            .cloned()
            .unwrap_or(Value::Array(Vec::new())),
    );
    patch.insert("params".into(), Value::Object(params));
    Value::Object(patch).to_string()
}

/// The parameters (sliders) the series in `exprs` need, sorted.
pub fn parameters(exprs: &[String], settings: &MathSettings) -> Vec<String> {
    let mut out = BTreeSet::new();
    for e in exprs {
        if let Ok(s) = Series::parse(e, settings) {
            out.extend(s.parameters());
        }
    }
    out.into_iter().collect()
}

/// The graph as SVG for the page preview (`p-<ULID>.svg`), in page
/// coordinates: frame, grid, axes and curves as paths.
pub fn svg(spec: &GraphSpec, x: f64, y: f64, w: f64, h: f64, settings: &MathSettings) -> String {
    use std::fmt::Write as _;
    let plot = plot(spec, w.max(1.0) as u32, h.max(1.0) as u32, settings);
    let sx = |gx: f64| x + (gx - plot.xmin) / (plot.xmax - plot.xmin) * w;
    let sy = |gy: f64| y + h - (gy - plot.ymin) / (plot.ymax - plot.ymin) * h;
    let n = |v: f64| {
        let s = format!("{v:.2}");
        s.trim_end_matches('0').trim_end_matches('.').to_owned()
    };
    let mut out = String::new();
    let _ = write!(
        out,
        "<g class=\"graph\"><rect x=\"{}\" y=\"{}\" width=\"{}\" height=\"{}\" fill=\"#FFFFFF\" stroke=\"#C8C8C8\" stroke-width=\"0.75\"/>",
        n(x),
        n(y),
        n(w),
        n(h)
    );
    for t in &plot.x_ticks {
        let _ = write!(
            out,
            "<line x1=\"{0}\" y1=\"{1}\" x2=\"{0}\" y2=\"{2}\" stroke=\"#E3E9E9\" stroke-width=\"0.5\"/>",
            n(sx(*t)),
            n(y),
            n(y + h)
        );
    }
    for t in &plot.y_ticks {
        let _ = write!(
            out,
            "<line x1=\"{1}\" y1=\"{0}\" x2=\"{2}\" y2=\"{0}\" stroke=\"#E3E9E9\" stroke-width=\"0.5\"/>",
            n(sy(*t)),
            n(x),
            n(x + w)
        );
    }
    if plot.xmin <= 0.0 && plot.xmax >= 0.0 {
        let _ = write!(
            out,
            "<line x1=\"{0}\" y1=\"{1}\" x2=\"{0}\" y2=\"{2}\" stroke=\"#4B5B5D\" stroke-width=\"0.75\"/>",
            n(sx(0.0)),
            n(y),
            n(y + h)
        );
    }
    if plot.ymin <= 0.0 && plot.ymax >= 0.0 {
        let _ = write!(
            out,
            "<line x1=\"{1}\" y1=\"{0}\" x2=\"{2}\" y2=\"{0}\" stroke=\"#4B5B5D\" stroke-width=\"0.75\"/>",
            n(sy(0.0)),
            n(x),
            n(x + w)
        );
    }
    for c in &plot.curves {
        let color = c.color.get(..7).unwrap_or("#1F6FEB");
        let dash = match c.style.as_str() {
            "dashed" => " stroke-dasharray=\"4 3\"",
            "dotted" => " stroke-dasharray=\"1 2\"",
            _ => "",
        };
        for seg in clip_to_view(&c.segments, &plot) {
            let mut d = String::new();
            for (i, p) in seg.iter().enumerate() {
                let _ = write!(
                    d,
                    "{}{} {}",
                    if i == 0 { "M" } else { " L" },
                    n(sx(p[0])),
                    n(sy(p[1]))
                );
            }
            let _ = write!(
                out,
                "<path d=\"{d}\" fill=\"none\" stroke=\"{color}\" stroke-width=\"1.5\"{dash}/>"
            );
        }
        for p in &c.points {
            if !(plot.xmin..=plot.xmax).contains(&p[0]) || !(plot.ymin..=plot.ymax).contains(&p[1])
            {
                continue;
            }
            let _ = write!(
                out,
                "<circle cx=\"{}\" cy=\"{}\" r=\"2.5\" fill=\"{color}\"/>",
                n(sx(p[0])),
                n(sy(p[1]))
            );
        }
    }
    out.push_str("</g>");
    out
}
