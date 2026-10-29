// SPDX-License-Identifier: GPL-3.0-or-later

//! Tap a stroke to hear that moment (AUD-02): an R-tree per page over the
//! stamped items, so a tap is answered in well under 5 ms.

use std::collections::HashMap;

use rstar::{AABB, RTree, RTreeObject};

use super::Stamp;

/// How far from a stroke a tap still counts, pt.
pub const HIT_RADIUS: f64 = 12.0;

type P = (f64, f64);

/// What a tap can hit.
#[derive(Clone, Debug, PartialEq)]
pub enum HitShape {
    /// A stroke's centerline in page coordinates, and half its width.
    Line(Vec<P>, f64),
    /// An object's box `[x0, y0, x1, y1]`.
    Rect([f64; 4]),
}

/// One stamped item on a page.
#[derive(Clone, Debug, PartialEq)]
pub struct HitItem {
    pub id: String,
    pub stamp: Stamp,
    pub group: Option<String>,
    pub shape: HitShape,
}

/// The item a tap found and where playback starts.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct AudioHit {
    /// The stroke or object id.
    pub id: String,
    pub rec: String,
    /// The item's time; for a grouped item, the group's earliest.
    pub at_ms: u64,
    /// `at_ms` minus the lead-in.
    pub play_from_ms: u64,
}

struct Node {
    item: usize,
    envelope: AABB<[f64; 2]>,
}

impl RTreeObject for Node {
    type Envelope = AABB<[f64; 2]>;
    fn envelope(&self) -> Self::Envelope {
        self.envelope
    }
}

/// The spatial index of a page's stamped items.
pub struct HitIndex {
    items: Vec<HitItem>,
    tree: RTree<Node>,
    /// Earliest time per (group, recording).
    groups: HashMap<(String, String), u64>,
}

fn segment_distance(p: P, a: P, b: P) -> f64 {
    let (dx, dy) = (b.0 - a.0, b.1 - a.1);
    let len = dx * dx + dy * dy;
    let t = if len > 0.0 {
        (((p.0 - a.0) * dx + (p.1 - a.1) * dy) / len).clamp(0.0, 1.0)
    } else {
        0.0
    };
    (p.0 - a.0 - t * dx).hypot(p.1 - a.1 - t * dy)
}

fn distance(shape: &HitShape, p: P) -> f64 {
    match shape {
        HitShape::Line(points, half) => {
            let d = match points.as_slice() {
                [] => f64::INFINITY,
                [only] => (p.0 - only.0).hypot(p.1 - only.1),
                _ => points
                    .windows(2)
                    .map(|w| segment_distance(p, w[0], w[1]))
                    .fold(f64::INFINITY, f64::min),
            };
            (d - half).max(0.0)
        }
        HitShape::Rect([x0, y0, x1, y1]) => {
            let dx = (x0 - p.0).max(p.0 - x1).max(0.0);
            let dy = (y0 - p.1).max(p.1 - y1).max(0.0);
            dx.hypot(dy)
        }
    }
}

fn bounds(shape: &HitShape) -> Option<[f64; 4]> {
    let b = match shape {
        HitShape::Line(points, half) => {
            let (first, rest) = points.split_first()?;
            let mut b = [first.0, first.1, first.0, first.1];
            for p in rest {
                b = [b[0].min(p.0), b[1].min(p.1), b[2].max(p.0), b[3].max(p.1)];
            }
            [b[0] - half, b[1] - half, b[2] + half, b[3] + half]
        }
        HitShape::Rect(r) => *r,
    };
    b.iter().all(|v| v.is_finite()).then_some(b)
}

impl HitIndex {
    pub fn new(items: Vec<HitItem>) -> Self {
        let mut groups: HashMap<(String, String), u64> = HashMap::new();
        for item in &items {
            if let Some(g) = &item.group {
                let at = groups
                    .entry((g.clone(), item.stamp.rec.clone()))
                    .or_insert(u64::MAX);
                *at = (*at).min(item.stamp.at);
            }
        }
        let nodes = items
            .iter()
            .enumerate()
            .filter_map(|(i, item)| {
                let b = bounds(&item.shape)?;
                Some(Node {
                    item: i,
                    envelope: AABB::from_corners([b[0], b[1]], [b[2], b[3]]),
                })
            })
            .collect();
        HitIndex {
            items,
            tree: RTree::bulk_load(nodes),
            groups,
        }
    }

    pub fn is_empty(&self) -> bool {
        self.items.is_empty()
    }

    /// The stamped item within [`HIT_RADIUS`] of `(x, y)`: the closest, and
    /// on a tie the earliest. Playback starts `lead_ms` before its time.
    pub fn hit(&self, x: f64, y: f64, lead_ms: u64) -> Option<AudioHit> {
        if !x.is_finite() || !y.is_finite() {
            return None;
        }
        let r = HIT_RADIUS;
        let area = AABB::from_corners([x - r, y - r], [x + r, y + r]);
        let (_, item) = self
            .tree
            .locate_in_envelope_intersecting(area)
            .map(|n| &self.items[n.item])
            .map(|item| (distance(&item.shape, (x, y)), item))
            .filter(|(d, _)| *d <= r)
            .min_by(|(da, a), (db, b)| {
                da.total_cmp(db)
                    .then(a.stamp.at.cmp(&b.stamp.at))
                    .then_with(|| a.id.cmp(&b.id))
            })?;
        let at = match &item.group {
            Some(g) => self.groups[&(g.clone(), item.stamp.rec.clone())],
            None => item.stamp.at,
        };
        Some(AudioHit {
            id: item.id.clone(),
            rec: item.stamp.rec.clone(),
            at_ms: at,
            play_from_ms: at.saturating_sub(lead_ms),
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn stamp(at: u64) -> Stamp {
        Stamp {
            rec: "r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E".into(),
            at,
        }
    }

    fn line(id: &str, at: u64, y: f64) -> HitItem {
        HitItem {
            id: id.into(),
            stamp: stamp(at),
            group: None,
            shape: HitShape::Line(vec![(0.0, y), (100.0, y)], 1.0),
        }
    }

    #[test]
    fn closest_then_earliest_with_lead_in() {
        let index = HitIndex::new(vec![line("a", 5_000, 0.0), line("b", 9_000, 10.0)]);
        let hit = index.hit(50.0, 3.0, 2_000).unwrap();
        assert_eq!(
            (hit.id.as_str(), hit.at_ms, hit.play_from_ms),
            ("a", 5_000, 3_000)
        );
        assert_eq!(index.hit(50.0, 8.0, 0).unwrap().id, "b");
        // Halfway: equally close, the earlier one wins.
        assert_eq!(index.hit(50.0, 5.0, 0).unwrap().id, "a");
        // 12 pt from the edge of the ink still counts, 12.5 pt does not.
        assert_eq!(index.hit(50.0, 23.0, 0).unwrap().id, "b");
        assert!(index.hit(50.0, 23.5, 0).is_none());
        assert!(index.hit(f64::NAN, 0.0, 0).is_none());
        // Lead-in before the start plays from 0.
        assert_eq!(index.hit(0.0, 0.0, 10_000).unwrap().play_from_ms, 0);
    }

    #[test]
    fn groups_play_from_their_earliest_item() {
        let mut a = line("a", 8_000, 0.0);
        a.group = Some("g-1".into());
        let mut b = line("b", 3_000, 100.0);
        b.group = Some("g-1".into());
        let box_item = HitItem {
            id: "o-1".into(),
            stamp: stamp(1_000),
            group: None,
            shape: HitShape::Rect([200.0, 0.0, 300.0, 50.0]),
        };
        let index = HitIndex::new(vec![a, b, box_item]);
        let hit = index.hit(50.0, 0.0, 0).unwrap();
        assert_eq!((hit.id.as_str(), hit.at_ms), ("a", 3_000));
        assert_eq!(index.hit(250.0, 25.0, 0).unwrap().id, "o-1");
        assert_eq!(index.hit(310.0, 25.0, 0).unwrap().id, "o-1");
    }

    #[test]
    fn many_strokes_answer_quickly() {
        let items: Vec<HitItem> = (0..5_000)
            .map(|i| {
                let (x, y) = (f64::from(i % 50) * 12.0, f64::from(i / 50) * 8.0);
                HitItem {
                    id: format!("s{i}"),
                    stamp: stamp(u64::from(i as u32) * 100),
                    group: None,
                    shape: HitShape::Line(
                        (0..40)
                            .map(|k| (x + f64::from(k) * 0.25, y + 2.0))
                            .collect(),
                        0.7,
                    ),
                }
            })
            .collect();
        let index = HitIndex::new(items);
        let start = std::time::Instant::now();
        for i in 0..100 {
            assert!(
                index
                    .hit(f64::from(i) * 6.0, f64::from(i) * 7.0, 2_000)
                    .is_some()
            );
        }
        assert!(start.elapsed().as_millis() < 100, "{:?}", start.elapsed());
    }
}
