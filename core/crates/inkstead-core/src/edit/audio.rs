// SPDX-License-Identifier: GPL-3.0-or-later

//! Audio in the page editor (M5): new strokes, shapes and objects get the
//! running recording's time (AUD-01), stamped items answer taps (AUD-02)
//! and replay (AUD-03).

use serde_json::Value;

use super::PageEditor;
use crate::audio::hit::{HitIndex, HitItem, HitShape};
use crate::audio::replay::{self, ItemReplay, ReplayItem, ReplaySettings};
use crate::audio::{AudioHit, Recorder, Stamp, clock_ms};
use crate::ids::{NotebookId, StrokeId};
use crate::ink::{Stroke, Tool, fields};
use crate::objects::ObjectJson;

/// A stamped stroke or object on the page.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct StampedItem {
    pub id: String,
    pub stamp: Stamp,
}

fn object_stamp(o: &ObjectJson) -> Option<Stamp> {
    Stamp::from_value(o.get(fields::AUDIO)?)
}

impl PageEditor {
    /// Lets new items in this page take their time from `recorder` while
    /// it records into `notebook`.
    pub(crate) fn set_audio_source(&mut self, recorder: Recorder, notebook: NotebookId) {
        self.audio_source = Some((recorder, notebook));
    }

    fn stamp_now(&self, duration_ms: u64) -> Option<Stamp> {
        let (recorder, notebook) = self.audio_source.as_ref()?;
        recorder.stamp(notebook, duration_ms, clock_ms())
    }

    /// Stamps a stroke being committed now. Its first point was as long
    /// ago as its last point's time.
    pub(crate) fn stamp_stroke(&self, s: &mut Stroke) {
        let duration = s
            .points
            .iter()
            .map(|p| p.t.max(0) as u64)
            .max()
            .unwrap_or(0);
        if let Some(stamp) = self.stamp_now(duration) {
            s.set_audio(Some(&stamp));
        }
        // Ink written while a video plays is tied to its time (PAG-27).
        if let Some(clock) = &self.video_clock {
            let t = clock.time_of_stroke(clock_ms(), duration);
            s.set_field(crate::objects::video::FIELD, Some(t.to_value()));
        }
    }

    /// A video started playing at `at_ms` of its length, or moved there
    /// while playing (PAG-27): ink written from now on is tied to its time.
    /// `None` when it paused or stopped.
    pub fn set_video_playing(&mut self, media: Option<&str>, at_ms: u64) {
        self.video_clock =
            media
                .filter(|m| !m.is_empty())
                .map(|m| crate::objects::video::VideoClock {
                    media: m.to_owned(),
                    at_ms,
                    clock_ms: clock_ms(),
                });
    }

    /// The video time of the ink at a tap (pt), within `r`: the video and
    /// where to play it from (PAG-27). `None` when the ink there has none.
    pub fn video_time_at(
        &self,
        x: f64,
        y: f64,
        r: f64,
    ) -> Option<crate::objects::video::VideoTime> {
        let hit = self.hit(x, y, r);
        hit.strokes
            .iter()
            .filter_map(|id| self.entries.get(id))
            .find_map(|e| {
                e.stroke
                    .extra
                    .get(crate::objects::video::FIELD)
                    .and_then(crate::objects::video::VideoTime::from_value)
            })
            .filter(|t| self.objects.contains_key(&t.media))
    }

    pub(crate) fn stamp_object(&self, o: &mut ObjectJson) {
        if let Some(stamp) = self.stamp_now(0) {
            o.insert(fields::AUDIO.into(), stamp.to_value());
        }
    }

    /// When the items `ids` were written in recording `rec`: from the
    /// earliest stamp to the end of the last stroke (AUD-11, a lasso on
    /// strokes highlights what was said meanwhile). `None` when none of
    /// them has a stamp in `rec`.
    pub fn audio_span(&self, ids: &[String], rec: &str) -> Option<(u64, u64)> {
        let mut span: Option<(u64, u64)> = None;
        for id in ids {
            let found = match StrokeId::parse(id).ok().and_then(|s| self.entries.get(&s)) {
                Some(e) => e.stroke.audio().map(|stamp| {
                    let len = e
                        .stroke
                        .points
                        .iter()
                        .map(|p| p.t.max(0) as u64)
                        .max()
                        .unwrap_or(0);
                    (stamp, len)
                }),
                None => self
                    .objects
                    .get(id)
                    .and_then(|o| object_stamp(&o.json))
                    .map(|stamp| (stamp, 0)),
            };
            let Some((stamp, len)) = found.filter(|(s, _)| s.rec == rec) else {
                continue;
            };
            let (from, to) = (stamp.at, stamp.at + len);
            span = Some(match span {
                None => (from, to),
                Some((a, b)) => (a.min(from), b.max(to)),
            });
        }
        span
    }

    /// Every stamped item, for marking tappable ink (AUD-02).
    pub fn stamped_items(&self) -> Vec<StampedItem> {
        let mut out: Vec<StampedItem> = self
            .entries
            .values()
            .filter_map(|e| {
                Some(StampedItem {
                    id: e.stroke.id.to_string(),
                    stamp: e.stroke.audio()?,
                })
            })
            .chain(self.objects.iter().filter_map(|(id, o)| {
                Some(StampedItem {
                    id: id.clone(),
                    stamp: object_stamp(&o.json)?,
                })
            }))
            .collect();
        out.sort_by(|a, b| a.stamp.at.cmp(&b.stamp.at).then_with(|| a.id.cmp(&b.id)));
        out
    }

    /// Removes the stamps of recording `rec` from this page as one undo
    /// step, and hands the change out with the next remote changes so an
    /// open canvas redraws. Returns how many items changed.
    pub fn clear_audio(&mut self, rec: &str) -> u32 {
        let mut before = Vec::new();
        let mut after = Vec::new();
        for e in self.entries.values() {
            if e.stroke.audio().is_some_and(|s| s.rec == rec) {
                let mut s = e.stroke.clone();
                s.set_audio(None);
                before.push(e.stroke.clone());
                after.push(s);
            }
        }
        let mut obj_before = Vec::new();
        let mut obj_after = Vec::new();
        for o in self.objects.values() {
            if object_stamp(&o.json).is_some_and(|s| s.rec == rec) {
                let mut j = o.json.clone();
                j.remove(fields::AUDIO);
                obj_before.push(o.json.clone());
                obj_after.push(j);
            }
        }
        let n = (after.len() + obj_after.len()) as u32;
        if n > 0 {
            let change = self.commit_all(before, after, obj_before, obj_after);
            self.external.merge(change);
        }
        n
    }

    fn visible_layer(&self, layer: &crate::ids::LayerId) -> bool {
        let l = self.layer_state(layer);
        l.visible && !l.deleted
    }

    /// The stamped item at a finger tap (AUD-02): within 12 pt, the
    /// closest, on a tie the earliest. Playback starts `lead_ms` before
    /// its time. Hidden layers and a folded note's ink do not count.
    pub fn audio_hit(&mut self, x: f64, y: f64, lead_ms: u64) -> Option<AudioHit> {
        if self.audio_index.is_none() {
            let mut items: Vec<HitItem> = Vec::new();
            for e in self.entries.values() {
                let Some(stamp) = e.stroke.audio() else {
                    continue;
                };
                // Hidden layers, and a folded sticky note's ink, which is not
                // on the page while it is folded (PAG-26).
                if e.hidden || !self.visible_layer(&e.stroke.layer) {
                    continue;
                }
                items.push(HitItem {
                    id: e.stroke.id.to_string(),
                    stamp,
                    group: e.stroke.group().map(str::to_owned),
                    shape: HitShape::Line(e.centerline.clone(), e.half_width),
                });
            }
            for (id, o) in &self.objects {
                let Some(stamp) = object_stamp(&o.json) else {
                    continue;
                };
                if !self.visible_layer(&self.object_layer(&o.view)) {
                    continue;
                }
                items.push(HitItem {
                    id: id.clone(),
                    stamp,
                    group: o
                        .json
                        .get(fields::GROUP)
                        .and_then(Value::as_str)
                        .map(str::to_owned),
                    shape: HitShape::Rect(super::view_bbox(&o.view)),
                });
            }
            self.audio_index = Some(HitIndex::new(items));
        }
        self.audio_index.as_ref()?.hit(x, y, lead_ms)
    }

    /// How each visible stroke and object looks at time `t_ms` of `rec`
    /// (AUD-03): strokes in drawing order, then objects by `z`.
    pub fn audio_replay(&self, rec: &str, t_ms: u64, settings: &ReplaySettings) -> Vec<ItemReplay> {
        let strokes: Vec<&super::Entry> = self
            .sorted()
            .into_iter()
            .filter(|e| self.visible_layer(&e.stroke.layer))
            .collect();
        let ids: Vec<String> = strokes.iter().map(|e| e.stroke.id.to_string()).collect();
        let stamps: Vec<Option<Stamp>> = strokes.iter().map(|e| e.stroke.audio()).collect();
        let times: Vec<Vec<u32>> = strokes
            .iter()
            .map(|e| e.stroke.points.iter().map(|p| p.t.max(0) as u32).collect())
            .collect();
        let mut objects: Vec<(&String, &super::ObjEntry)> = self
            .objects
            .iter()
            .filter(|(_, o)| self.visible_layer(&self.object_layer(&o.view)))
            .collect();
        objects.sort_by(|a, b| a.1.view.z.cmp(&b.1.view.z).then_with(|| a.0.cmp(b.0)));
        let obj_stamps: Vec<Option<Stamp>> =
            objects.iter().map(|(_, o)| object_stamp(&o.json)).collect();
        let mut items: Vec<ReplayItem> = strokes
            .iter()
            .enumerate()
            .map(|(i, e)| ReplayItem {
                id: &ids[i],
                stamp: stamps[i].as_ref(),
                times: &times[i],
                highlighter: e.stroke.style.tool == Tool::Highlighter,
            })
            .collect();
        items.extend(objects.iter().enumerate().map(|(i, (id, _))| ReplayItem {
            id: id.as_str(),
            stamp: obj_stamps[i].as_ref(),
            times: &[],
            highlighter: false,
        }));
        replay::replay(&items, rec, t_ms, settings)
    }
}
