// SPDX-License-Identifier: GPL-3.0-or-later

//! Audio in the page editor (M5): new strokes, shapes and objects get the
//! running recording's time (AUD-01).

use super::PageEditor;
use crate::audio::{Recorder, Stamp, clock_ms};
use crate::ids::NotebookId;
use crate::ink::{Stroke, fields};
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
    }

    pub(crate) fn stamp_object(&self, o: &mut ObjectJson) {
        if let Some(stamp) = self.stamp_now(0) {
            o.insert(fields::AUDIO.into(), stamp.to_value());
        }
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
}
