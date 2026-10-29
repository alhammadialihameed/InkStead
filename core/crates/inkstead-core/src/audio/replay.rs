// SPDX-License-Identifier: GPL-3.0-or-later

//! Stroke replay during playback (AUD-03). The core decides, for a time
//! and a mode, how each item looks; the renderers only apply it. So the
//! same recording appears the same way on every platform.

use serde::{Deserialize, Serialize};

use super::Stamp;

/// Above this many items, Build up shows whole strokes instead of point
/// by point.
pub const POINT_REPLAY_LIMIT: usize = 20_000;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum ReplayMode {
    /// All ink visible; what was just written lights up, then fades.
    #[default]
    Follow,
    /// Ink not written yet is faint.
    DimFuture,
    /// Only ink written up to now, point by point.
    BuildUp,
    /// No link between ink and sound.
    Off,
}

/// `audioReplay` in `book.json`.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct ReplaySettings {
    pub mode: ReplayMode,
    /// Turn to the page of the current moment.
    pub follow_page: bool,
    /// Opacity of future ink in Dim future, 0.1 to 0.5.
    pub future_opacity: f64,
    /// How long ink stays lit in Follow, 1 to 10 s.
    pub highlight_ms: u64,
    /// Show ink without a stamp in Build up.
    pub show_untimestamped: bool,
}

impl Default for ReplaySettings {
    fn default() -> Self {
        ReplaySettings {
            mode: ReplayMode::Follow,
            follow_page: true,
            future_opacity: 0.2,
            highlight_ms: 3000,
            show_untimestamped: true,
        }
    }
}

impl ReplaySettings {
    /// The settings with every number in its range.
    pub fn clamped(mut self) -> Self {
        self.future_opacity = if self.future_opacity.is_finite() {
            (self.future_opacity * 100.0).round().clamp(10.0, 50.0) / 100.0
        } else {
            0.2
        };
        self.highlight_ms = self.highlight_ms.clamp(1000, 10_000);
        self
    }
}

/// One stroke or object as replay sees it.
#[derive(Clone, Copy, Debug)]
pub struct ReplayItem<'a> {
    pub id: &'a str,
    pub stamp: Option<&'a Stamp>,
    /// Point times in ms from the stroke's start; empty for objects.
    pub times: &'a [u32],
    pub highlighter: bool,
}

/// How one item looks at the current time.
#[derive(Clone, Debug, PartialEq)]
pub struct ItemReplay {
    pub id: String,
    pub visible: bool,
    /// Multiplies the item's own opacity.
    pub opacity: f32,
    /// 0 to 1: how strongly to draw it in the accent color.
    pub highlight: f32,
    /// Draw the highlight as an outline, not a fill (highlighter strokes,
    /// so the text under them stays readable).
    pub outline: bool,
    /// Draw only the first this many points; `None` for all.
    pub points: Option<u32>,
}

impl ItemReplay {
    fn plain(id: &str) -> Self {
        ItemReplay {
            id: id.to_owned(),
            visible: true,
            opacity: 1.0,
            highlight: 0.0,
            outline: false,
            points: None,
        }
    }
}

/// How each item looks at time `t` (ms) of recording `rec`. Items stamped
/// in another recording count as unstamped. The result follows the input
/// order. Hidden layers are left out by the caller.
pub fn replay(
    items: &[ReplayItem],
    rec: &str,
    t: u64,
    settings: &ReplaySettings,
) -> Vec<ItemReplay> {
    let s = settings.clone().clamped();
    let per_point = items.len() <= POINT_REPLAY_LIMIT;
    items
        .iter()
        .map(|item| {
            let mut out = ItemReplay::plain(item.id);
            let Some(stamp) = item.stamp.filter(|s| s.rec == rec) else {
                if s.mode == ReplayMode::BuildUp {
                    out.visible = s.show_untimestamped;
                }
                return out;
            };
            let at = stamp.at;
            let end = at + u64::from(item.times.iter().copied().max().unwrap_or(0));
            match s.mode {
                ReplayMode::Off => {}
                ReplayMode::Follow => {
                    if t >= at {
                        let since = t.saturating_sub(end);
                        if since < s.highlight_ms {
                            out.highlight = 1.0 - since as f32 / s.highlight_ms as f32;
                            out.outline = item.highlighter;
                        }
                    }
                }
                ReplayMode::DimFuture => {
                    if t < at {
                        out.opacity = s.future_opacity as f32;
                    }
                }
                ReplayMode::BuildUp => {
                    if t < at {
                        out.visible = false;
                        out.points = Some(0);
                    } else if per_point && t < end {
                        let shown = item
                            .times
                            .iter()
                            .filter(|p| u64::from(**p) <= t - at)
                            .count()
                            .max(1);
                        out.points = Some(shown as u32);
                    }
                }
            }
            out
        })
        .collect()
}

/// The order in which items of `rec` appear: by time, then id. This is
/// what every platform draws in Build up.
pub fn appearance_order(items: &[ReplayItem], rec: &str) -> Vec<String> {
    let mut stamped: Vec<(u64, &str)> = items
        .iter()
        .filter_map(|i| i.stamp.filter(|s| s.rec == rec).map(|s| (s.at, i.id)))
        .collect();
    stamped.sort();
    stamped.into_iter().map(|(_, id)| id.to_owned()).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    const REC: &str = "r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E";

    fn stamp(at: u64) -> Stamp {
        Stamp {
            rec: REC.into(),
            at,
        }
    }

    fn settings(mode: ReplayMode) -> ReplaySettings {
        ReplaySettings {
            mode,
            ..ReplaySettings::default()
        }
    }

    #[test]
    fn modes() {
        let (a, b, other) = (
            stamp(10_000),
            stamp(20_000),
            Stamp {
                rec: "r_01JB9W6Q3K7Z8X9Y0A1B2C3D4F".into(),
                at: 0,
            },
        );
        let times = [0, 100, 200, 300, 400];
        let items = [
            ReplayItem {
                id: "a",
                stamp: Some(&a),
                times: &times,
                highlighter: true,
            },
            ReplayItem {
                id: "b",
                stamp: Some(&b),
                times: &times,
                highlighter: false,
            },
            ReplayItem {
                id: "plain",
                stamp: None,
                times: &times,
                highlighter: false,
            },
            ReplayItem {
                id: "other",
                stamp: Some(&other),
                times: &[],
                highlighter: false,
            },
        ];
        let t = 11_400;

        let follow = replay(&items, REC, t, &settings(ReplayMode::Follow));
        // Written from 10.0 to 10.4 s; 1 s of the 3 s fade has gone.
        assert!((follow[0].highlight - 2.0 / 3.0).abs() < 1e-6);
        assert!(follow[0].outline);
        assert_eq!(follow[1].highlight, 0.0);
        assert!(follow.iter().all(|r| r.visible && r.opacity == 1.0));
        let while_writing = replay(&items, REC, 10_200, &settings(ReplayMode::Follow));
        assert_eq!(while_writing[0].highlight, 1.0);

        let dim = replay(&items, REC, t, &settings(ReplayMode::DimFuture));
        assert_eq!(dim[0].opacity, 1.0);
        assert!((dim[1].opacity - 0.2).abs() < 1e-6);
        assert_eq!(dim[2].opacity, 1.0);
        assert_eq!(dim[3].opacity, 1.0);

        let build = replay(&items, REC, 20_250, &settings(ReplayMode::BuildUp));
        assert_eq!(build[0].points, None);
        assert_eq!(build[1].points, Some(3));
        assert!(build[2].visible);
        let early = replay(&items, REC, 5_000, &settings(ReplayMode::BuildUp));
        assert!(!early[0].visible && !early[1].visible);
        let hide = ReplaySettings {
            show_untimestamped: false,
            ..settings(ReplayMode::BuildUp)
        };
        let hidden = replay(&items, REC, 5_000, &hide);
        assert!(!hidden[2].visible && !hidden[3].visible);

        let off = replay(&items, REC, t, &settings(ReplayMode::Off));
        assert!(off.iter().all(|r| *r == ItemReplay::plain(&r.id)));
    }

    #[test]
    fn same_input_same_output() {
        let stamps: Vec<Stamp> = (0..500).map(|i| stamp((i * 7919) % 60_000)).collect();
        let ids: Vec<String> = (0..500).map(|i| format!("s-{i:04}")).collect();
        let times: Vec<u32> = (0..30).map(|i| i * 16).collect();
        let items: Vec<ReplayItem> = ids
            .iter()
            .zip(&stamps)
            .map(|(id, s)| ReplayItem {
                id,
                stamp: Some(s),
                times: &times,
                highlighter: false,
            })
            .collect();
        for mode in [
            ReplayMode::Follow,
            ReplayMode::DimFuture,
            ReplayMode::BuildUp,
        ] {
            for t in [0, 1, 29_999, 30_000, 59_999] {
                assert_eq!(
                    replay(&items, REC, t, &settings(mode)),
                    replay(&items, REC, t, &settings(mode))
                );
            }
        }
        let order = appearance_order(&items, REC);
        assert_eq!(order.len(), 500);
        let at = |id: &str| stamps[ids.iter().position(|i| i == id).unwrap()].at;
        assert!(
            order
                .windows(2)
                .all(|w| (at(&w[0]), &w[0]) <= (at(&w[1]), &w[1]))
        );
    }

    #[test]
    fn settings_stay_in_range() {
        let s = ReplaySettings {
            future_opacity: 0.9,
            highlight_ms: 50,
            ..ReplaySettings::default()
        }
        .clamped();
        assert_eq!((s.future_opacity, s.highlight_ms), (0.5, 1000));
        let json = serde_json::to_value(ReplaySettings::default()).unwrap();
        assert_eq!(json["mode"], "follow");
        assert_eq!(json["followPage"], true);
        let read: ReplaySettings =
            serde_json::from_str(r#"{"mode":"dimFuture","followPage":false}"#).unwrap();
        assert_eq!(read.mode, ReplayMode::DimFuture);
        assert_eq!(read.highlight_ms, 3000);
    }
}
