// SPDX-License-Identifier: GPL-3.0-or-later

//! Diagrams (PAG-21): connector anchors and routes, and "Copy as Mermaid".
//!
//! A connector is an object:
//!
//! ```json
//! { "type": "connector", "id": "o-...", "layer": "l-main", "z": "a7",
//!   "from": { "object": "s-...", "anchor": "right" },
//!   "to": { "point": [320, 140] },
//!   "route": "elbow", "radius": 6, "heads": "end", "waypoints": [],
//!   "label": "yes", "style": { "color": "#1A1A1AFF", "width": 1.42 } }
//! ```
//!
//! An end is attached to an object or shape stroke at an anchor, or loose
//! at a point. The route is computed from the ends whenever either side
//! moves, so a connector stays attached.

use serde_json::{Map, Value};

use crate::ink::LineStyle;
use crate::ink::geometry;
use crate::shapes::render::{Path, outline_of};

pub(crate) type P = (f64, f64);

/// Anchor names, in the order handles show them.
pub const ANCHORS: [&str; 9] = [
    "top",
    "right",
    "bottom",
    "left",
    "topLeft",
    "topRight",
    "bottomRight",
    "bottomLeft",
    "center",
];

fn mid(a: P, b: P) -> P {
    ((a.0 + b.0) / 2.0, (a.1 + b.1) / 2.0)
}

/// The anchors of a box given by its corners (clockwise from top left).
pub fn anchors(c: &[P; 4]) -> Vec<(String, P)> {
    let center = mid(c[0], c[2]);
    vec![
        ("top".into(), mid(c[0], c[1])),
        ("right".into(), mid(c[1], c[2])),
        ("bottom".into(), mid(c[2], c[3])),
        ("left".into(), mid(c[3], c[0])),
        ("topLeft".into(), c[0]),
        ("topRight".into(), c[1]),
        ("bottomRight".into(), c[2]),
        ("bottomLeft".into(), c[3]),
        ("center".into(), center),
    ]
}

/// The ids a connector is attached to, `[from, to]`.
pub fn ends(json: &Map<String, Value>) -> Vec<Option<String>> {
    ["from", "to"]
        .iter()
        .map(|k| {
            json.get(*k)
                .and_then(|e| e.get("object"))
                .and_then(Value::as_str)
                .map(str::to_owned)
        })
        .collect()
}

fn end_point(
    e: Option<&Value>,
    locate: &dyn Fn(&str, &str) -> Option<P>,
) -> Option<(P, Option<String>)> {
    let e = e?;
    if let Some(target) = e.get("object").and_then(Value::as_str) {
        let anchor = e.get("anchor").and_then(Value::as_str).unwrap_or("center");
        if let Some(p) = locate(target, anchor) {
            return Some((p, Some(anchor.to_owned())));
        }
    }
    let pt = e.get("point")?.as_array()?;
    Some(((pt.first()?.as_f64()?, pt.get(1)?.as_f64()?), None))
}

/// The direction a connector leaves an anchor in, if it has one.
fn out_dir(anchor: Option<&str>) -> Option<P> {
    Some(match anchor? {
        "top" => (0.0, -1.0),
        "right" => (1.0, 0.0),
        "bottom" => (0.0, 1.0),
        "left" => (-1.0, 0.0),
        "topLeft" => (
            -std::f64::consts::FRAC_1_SQRT_2,
            -std::f64::consts::FRAC_1_SQRT_2,
        ),
        "topRight" => (
            std::f64::consts::FRAC_1_SQRT_2,
            -std::f64::consts::FRAC_1_SQRT_2,
        ),
        "bottomRight" => (
            std::f64::consts::FRAC_1_SQRT_2,
            std::f64::consts::FRAC_1_SQRT_2,
        ),
        "bottomLeft" => (
            -std::f64::consts::FRAC_1_SQRT_2,
            std::f64::consts::FRAC_1_SQRT_2,
        ),
        _ => return None,
    })
}

/// A computed route: the centerline and the filled outline with heads.
#[derive(Clone, Debug, PartialEq)]
pub struct Route {
    pub centerline: Vec<P>,
    pub outline: Vec<f32>,
}

fn rounded(points: &[P], radius: f64) -> Vec<P> {
    if points.len() < 3 || radius <= 0.0 {
        return points.to_vec();
    }
    let mut out = vec![points[0]];
    for w in points.windows(3) {
        let (a, b, c) = (w[0], w[1], w[2]);
        let l1 = (b.0 - a.0).hypot(b.1 - a.1);
        let l2 = (c.0 - b.0).hypot(c.1 - b.1);
        let r = radius.min(l1 / 2.0).min(l2 / 2.0);
        if r < 0.5 {
            out.push(b);
            continue;
        }
        let p1 = (b.0 + (a.0 - b.0) * r / l1, b.1 + (a.1 - b.1) * r / l1);
        let p2 = (b.0 + (c.0 - b.0) * r / l2, b.1 + (c.1 - b.1) * r / l2);
        for i in 0..=6 {
            let t = f64::from(i) / 6.0;
            let u = 1.0 - t;
            out.push((
                u * u * p1.0 + 2.0 * u * t * b.0 + t * t * p2.0,
                u * u * p1.1 + 2.0 * u * t * b.1 + t * t * p2.1,
            ));
        }
    }
    out.push(points[points.len() - 1]);
    out
}

/// The route of a connector. `locate` finds an anchor of an attached item;
/// an end whose item is gone falls back to its stored point, if any.
pub fn route(json: &Map<String, Value>, locate: &dyn Fn(&str, &str) -> Option<P>) -> Option<Route> {
    let (a, a_anchor) = end_point(json.get("from"), locate)?;
    let (b, b_anchor) = end_point(json.get("to"), locate)?;
    let kind = json
        .get("route")
        .and_then(Value::as_str)
        .unwrap_or("straight");
    let waypoints: Vec<P> = json
        .get("waypoints")
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(|p| Some((p.get(0)?.as_f64()?, p.get(1)?.as_f64()?)))
                .collect()
        })
        .unwrap_or_default();
    let radius = json.get("radius").and_then(Value::as_f64).unwrap_or(6.0);
    let da = out_dir(a_anchor.as_deref());
    let db = out_dir(b_anchor.as_deref());
    let centerline = match kind {
        "elbow" => {
            let mut pts = vec![a];
            let mut stops = waypoints.clone();
            stops.push(b);
            let mut cur = a;
            let mut horizontal_first = match da {
                Some(d) => d.0.abs() >= d.1.abs(),
                None => (b.0 - a.0).abs() >= (b.1 - a.1).abs(),
            };
            for (i, s) in stops.iter().enumerate() {
                let last = i == stops.len() - 1;
                if last && let Some(d) = db {
                    // Arrive along the end anchor's direction.
                    let arrive_horizontal = d.0.abs() >= d.1.abs();
                    if arrive_horizontal == horizontal_first {
                        let m = if horizontal_first {
                            let mx = (cur.0 + s.0) / 2.0;
                            vec![(mx, cur.1), (mx, s.1)]
                        } else {
                            let my = (cur.1 + s.1) / 2.0;
                            vec![(cur.0, my), (s.0, my)]
                        };
                        pts.extend(m);
                    } else if horizontal_first {
                        pts.push((s.0, cur.1));
                    } else {
                        pts.push((cur.0, s.1));
                    }
                } else if horizontal_first {
                    pts.push((s.0, cur.1));
                } else {
                    pts.push((cur.0, s.1));
                }
                pts.push(*s);
                cur = *s;
                horizontal_first = !horizontal_first;
            }
            pts.dedup_by(|p, q| (p.0 - q.0).abs() < 1e-6 && (p.1 - q.1).abs() < 1e-6);
            rounded(&pts, radius)
        }
        "curved" => {
            let d = (b.0 - a.0).hypot(b.1 - a.1);
            let k = d * 0.4;
            let c1 = match da {
                Some(v) => (a.0 + v.0 * k, a.1 + v.1 * k),
                None => (a.0 + (b.0 - a.0) / 3.0, a.1 + (b.1 - a.1) / 3.0),
            };
            let c2 = match db {
                Some(v) => (b.0 + v.0 * k, b.1 + v.1 * k),
                None => (b.0 - (b.0 - a.0) / 3.0, b.1 - (b.1 - a.1) / 3.0),
            };
            let n = ((d / 4.0).ceil() as usize).clamp(12, 96);
            (0..=n)
                .map(|i| {
                    let t = i as f64 / n as f64;
                    let u = 1.0 - t;
                    (
                        u * u * u * a.0
                            + 3.0 * u * u * t * c1.0
                            + 3.0 * u * t * t * c2.0
                            + t * t * t * b.0,
                        u * u * u * a.1
                            + 3.0 * u * u * t * c1.1
                            + 3.0 * u * t * t * c2.1
                            + t * t * t * b.1,
                    )
                })
                .collect()
        }
        _ => {
            let mut pts = vec![a];
            pts.extend(waypoints);
            pts.push(b);
            pts
        }
    };
    let style = json.get("style");
    let width = style
        .and_then(|s| s.get("width"))
        .and_then(Value::as_f64)
        .unwrap_or(1.42);
    let line_style = match style
        .and_then(|s| s.get("lineStyle"))
        .and_then(Value::as_str)
    {
        Some("dashed") => LineStyle::Dashed,
        Some("dotted") => LineStyle::Dotted,
        _ => LineStyle::Solid,
    };
    let heads = json.get("heads").and_then(Value::as_str).unwrap_or("end");
    let (outline, _) = outline_of(
        &[Path {
            points: centerline.clone(),
            closed: false,
        }],
        width,
        &line_style,
        heads,
        &geometry::IDENTITY,
    );
    Some(Route {
        centerline,
        outline,
    })
}

/// A node for Mermaid export.
#[derive(Clone, Debug, PartialEq)]
pub struct MermaidNode {
    pub id: String,
    /// Shape type (`rectangle`, `diamond`, `circle`, ...).
    pub kind: String,
    pub label: String,
    pub bbox: [f64; 4],
}

fn mermaid_text(s: &str) -> String {
    let one_line = s.split_whitespace().collect::<Vec<_>>().join(" ");
    one_line
        .replace('"', "#quot;")
        .replace('<', "#lt;")
        .replace('>', "#gt;")
}

fn node_text(id: &str, kind: &str, label: &str) -> String {
    let l = format!("\"{}\"", mermaid_text(label));
    match kind {
        "roundedRectangle" => format!("{id}({l})"),
        "circle" | "ellipse" => format!("{id}(({l}))"),
        "diamond" => format!("{id}{{{l}}}"),
        "hexagon" => format!("{id}{{{{{l}}}}}"),
        "parallelogram" => format!("{id}[/{l}/]"),
        "trapezoid" => format!("{id}[/{l}\\]"),
        "cylinder" => format!("{id}[({l})]"),
        _ => format!("{id}[{l}]"),
    }
}

/// A Mermaid `flowchart` of the nodes and the connectors between them.
/// Connectors with a loose end or an end outside the nodes are left out.
pub fn mermaid(nodes: &[MermaidNode], edges: &[Map<String, Value>]) -> String {
    let mut nodes: Vec<&MermaidNode> = nodes.iter().collect();
    nodes.sort_by(|a, b| {
        a.bbox[1]
            .total_cmp(&b.bbox[1])
            .then(a.bbox[0].total_cmp(&b.bbox[0]))
            .then(a.id.cmp(&b.id))
    });
    let (mut w, mut h) = (0.0f64, 0.0f64);
    if let (Some(first), Some(_)) = (nodes.first(), nodes.last()) {
        let mut b = first.bbox;
        for n in &nodes {
            b[0] = b[0].min(n.bbox[0]);
            b[1] = b[1].min(n.bbox[1]);
            b[2] = b[2].max(n.bbox[2]);
            b[3] = b[3].max(n.bbox[3]);
        }
        w = b[2] - b[0];
        h = b[3] - b[1];
    }
    let dir = if w > h * 1.2 { "LR" } else { "TD" };
    let mut out = format!("flowchart {dir}\n");
    let name = |id: &str| -> Option<String> {
        nodes
            .iter()
            .position(|n| n.id == id)
            .map(|i| format!("n{}", i + 1))
    };
    for (i, n) in nodes.iter().enumerate() {
        out.push_str("    ");
        out.push_str(&node_text(&format!("n{}", i + 1), &n.kind, &n.label));
        out.push('\n');
    }
    let mut lines = Vec::new();
    for e in edges {
        let ids = ends(e);
        let (Some(Some(a)), Some(Some(b))) = (ids.first(), ids.get(1)) else {
            continue;
        };
        let (Some(na), Some(nb)) = (name(a), name(b)) else {
            continue;
        };
        let heads = e.get("heads").and_then(Value::as_str).unwrap_or("end");
        let which = heads.split(':').next().unwrap_or("end");
        let (from, to, arrow) = match which {
            "both" => (na, nb, "<-->"),
            "start" => (nb, na, "-->"),
            "none" => (na, nb, "---"),
            _ => (na, nb, "-->"),
        };
        let label = e
            .get("label")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|l| !l.is_empty());
        lines.push(match label {
            Some(l) => format!("    {from} {arrow}|\"{}\"| {to}\n", mermaid_text(l)),
            None => format!("    {from} {arrow} {to}\n"),
        });
    }
    lines.sort();
    for l in lines {
        out.push_str(&l);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn map(v: Value) -> Map<String, Value> {
        match v {
            Value::Object(m) => m,
            _ => unreachable!(),
        }
    }

    #[test]
    fn routes_follow_anchors() {
        let boxes = |id: &str, anchor: &str| -> Option<P> {
            let c = match id {
                "a" => [(0.0, 0.0), (100.0, 0.0), (100.0, 50.0), (0.0, 50.0)],
                "b" => [
                    (300.0, 200.0),
                    (400.0, 200.0),
                    (400.0, 250.0),
                    (300.0, 250.0),
                ],
                _ => return None,
            };
            anchors(&c)
                .into_iter()
                .find(|(n, _)| n == anchor)
                .map(|(_, p)| p)
        };
        let c = map(json!({
            "type": "connector", "from": {"object": "a", "anchor": "right"},
            "to": {"object": "b", "anchor": "left"}, "route": "elbow", "radius": 0,
            "heads": "end", "waypoints": []
        }));
        let r = route(&c, &boxes).unwrap();
        assert_eq!(r.centerline.first(), Some(&(100.0, 25.0)));
        assert_eq!(r.centerline.last(), Some(&(300.0, 225.0)));
        // Every segment is horizontal or vertical.
        for w in r.centerline.windows(2) {
            assert!(w[0].0 == w[1].0 || w[0].1 == w[1].1, "{:?}", r.centerline);
        }
        assert!(r.outline.len() > 8);
        for kind in ["straight", "curved"] {
            let mut c2 = c.clone();
            c2.insert("route".into(), json!(kind));
            let r = route(&c2, &boxes).unwrap();
            assert_eq!(r.centerline.last(), Some(&(300.0, 225.0)));
        }
    }

    /// A small check of the flowchart syntax the export writes.
    pub(crate) fn mermaid_is_valid(text: &str) -> bool {
        let mut lines = text.lines();
        let Some(first) = lines.next() else {
            return false;
        };
        if !(first == "flowchart TD" || first == "flowchart LR") {
            return false;
        }
        lines.all(|l| {
            let l = l.trim();
            let node = l.starts_with('n')
                && l.chars().nth(1).is_some_and(|c| c.is_ascii_digit())
                && l.matches('"').count() == 2;
            let edge = ["-->", "---", "<-->"]
                .iter()
                .any(|a| l.contains(&format!(" {a} ")) || l.contains(&format!(" {a}|")));
            node || edge
        })
    }

    #[test]
    fn mermaid_export() {
        let nodes = vec![
            MermaidNode {
                id: "s1".into(),
                kind: "rectangle".into(),
                label: "Start \"here\"".into(),
                bbox: [0.0, 0.0, 100.0, 40.0],
            },
            MermaidNode {
                id: "s2".into(),
                kind: "diamond".into(),
                label: "OK?".into(),
                bbox: [0.0, 100.0, 100.0, 160.0],
            },
        ];
        let edge = map(json!({
            "type": "connector", "from": {"object": "s1"}, "to": {"object": "s2"},
            "heads": "end", "label": "next"
        }));
        let text = mermaid(&nodes, &[edge]);
        assert_eq!(
            text,
            "flowchart TD\n    n1[\"Start #quot;here#quot;\"]\n    n2{\"OK?\"}\n    n1 -->|\"next\"| n2\n"
        );
        assert!(mermaid_is_valid(&text));
    }
}
