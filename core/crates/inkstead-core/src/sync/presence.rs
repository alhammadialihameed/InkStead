// SPDX-License-Identifier: GPL-3.0-or-later

//! Presence: who has a note open, their cursor, their pen and the stroke
//! they are drawing (SYN-26, `docs/collaboration.md` 6).
//!
//! The app reports what it shows; [`Local`] keeps it and makes the next
//! message, with only the stroke points not sent yet. Messages from others
//! go into [`Remote`], one entry per device. Nothing here is stored.

use std::collections::HashMap;
use std::time::{Duration, Instant};

use serde::{Deserialize, Serialize};

use crate::util::now_ms;

/// The first bytes of a presence message of this version.
pub(crate) const MAGIC: &[u8; 4] = b"inkp";
const VERSION: u8 = 1;
/// Plaintexts are padded to a multiple of this.
const PAD: usize = 64;
/// At most this often while only the view, cursor or pen moves.
pub(crate) const GAP: Duration = Duration::from_millis(50);
/// At most this often while a stroke is drawn.
pub(crate) const STROKE_GAP: Duration = Duration::from_millis(33);
/// The last state again after this long without a change.
pub(crate) const REPEAT: Duration = Duration::from_secs(10);
/// Someone not heard from for this long has left.
pub(crate) const GONE_MS: i64 = 30_000;
/// Stroke points (x, y, pressure) in one message, at most; the rest go in
/// the next one.
const MAX_POINTS: usize = 400;

/// A stroke someone is drawing right now, in page coordinates.
#[derive(Clone, Debug, PartialEq)]
pub struct LiveStroke {
    /// ARGB.
    pub color: u32,
    pub width: f32,
    /// x, y, pressure, x, y, pressure, ...
    pub points: Vec<f32>,
}

/// A Markdown cursor and selection, in UTF-16 units.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct CursorRange {
    pub anchor: u32,
    pub head: u32,
}

/// Where a pen or finger is on a page, in page coordinates.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct PagePoint {
    pub x: f32,
    pub y: f32,
}

/// The part of a page someone sees, in page coordinates.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct PageRect {
    pub x: f32,
    pub y: f32,
    pub width: f32,
    pub height: f32,
}

/// Another person in this library right now.
#[derive(Clone, Debug, PartialEq)]
pub struct Peer {
    /// The person id, base64url.
    pub person_id: String,
    pub name: String,
    /// ARGB.
    pub color: u32,
    /// Library-relative path of the note or notebook they have open.
    pub item: Option<String>,
    /// The notebook page.
    pub page: Option<String>,
    pub cursor: Option<CursorRange>,
    pub pointer: Option<PagePoint>,
    /// `pen`, `highlighter`, `eraser`, `text`, ... as the app named it.
    pub tool: String,
    pub stroke: Option<LiveStroke>,
    /// The part of the notebook page on their screen.
    pub viewport: Option<PageRect>,
    /// The first visible place in a Markdown note, in UTF-16 units.
    pub top: Option<u32>,
    /// The person they follow, if any (base64url).
    pub following: Option<String>,
    pub last_seen_ms: i64,
}

#[derive(Clone, Debug, Default, Serialize, Deserialize, PartialEq)]
pub(crate) struct Wire {
    pub p: String,
    pub s: u64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub item: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub page: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cur: Option<[u32; 2]>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub ptr: Option<[f32; 2]>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub tool: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub stroke: Option<WireStroke>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub end: Option<String>,
    /// Viewport `[x, y, width, height]` in page coordinates.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub vp: Option<[f32; 4]>,
    /// First visible UTF-16 offset of a Markdown note.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub top: Option<u32>,
    /// The person this device follows.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub fol: Option<String>,
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub bye: bool,
}

#[derive(Clone, Debug, Default, Serialize, Deserialize, PartialEq)]
pub(crate) struct WireStroke {
    pub id: String,
    pub color: u32,
    pub width: f32,
    pub from: u32,
    pub pts: Vec<f32>,
}

/// The plaintext of a message: magic, version, flags, length, JSON, zero
/// padding.
pub(crate) fn encode(wire: &Wire) -> Vec<u8> {
    let json = serde_json::to_vec(wire).unwrap_or_default();
    let mut out = Vec::with_capacity(json.len() + 8 + PAD);
    out.extend_from_slice(MAGIC);
    out.push(VERSION);
    out.push(0);
    out.extend_from_slice(&(json.len().min(u16::MAX as usize) as u16).to_be_bytes());
    out.extend_from_slice(&json);
    let padded = out.len().div_ceil(PAD) * PAD;
    out.resize(padded, 0);
    out
}

pub(crate) fn decode(plain: &[u8]) -> Option<Wire> {
    let rest = plain.strip_prefix(MAGIC)?;
    let (&[version, _flags, a, b], rest) = rest.split_first_chunk::<4>()?;
    if version != VERSION {
        return None;
    }
    let len = u16::from_be_bytes([a, b]) as usize;
    serde_json::from_slice(rest.get(..len)?).ok()
}

struct LocalStroke {
    id: String,
    color: u32,
    width: f32,
    points: Vec<f32>,
    sent: usize,
}

/// What this device shows, as the app reported it.
#[derive(Default)]
pub(crate) struct Local {
    item: Option<String>,
    page: Option<String>,
    cur: Option<CursorRange>,
    ptr: Option<PagePoint>,
    tool: Option<String>,
    stroke: Option<LocalStroke>,
    ended: Option<String>,
    vp: Option<PageRect>,
    top: Option<u32>,
    following: Option<String>,
    bye: bool,
    /// "Show my presence" off: only a goodbye goes out.
    pub hidden: bool,
    seq: u64,
    changed: bool,
    pub last_sent: Option<Instant>,
}

impl Local {
    pub fn view(&mut self, item: Option<String>, page: Option<String>) {
        if self.item != item {
            self.cur = None;
            self.ptr = None;
            self.stroke = None;
            self.top = None;
        }
        if self.item != item || self.page != page {
            self.vp = None;
        }
        self.item = item;
        self.page = page;
        self.bye = false;
        self.changed = true;
    }

    pub fn cursor(&mut self, cur: Option<CursorRange>) {
        if self.cur != cur {
            self.cur = cur;
            self.changed = true;
        }
    }

    pub fn pointer(&mut self, ptr: Option<PagePoint>, tool: Option<String>) {
        if self.ptr != ptr || (tool.is_some() && self.tool != tool) {
            self.ptr = ptr;
            if tool.is_some() {
                self.tool = tool;
            }
            self.changed = true;
        }
    }

    pub fn viewport(&mut self, vp: Option<PageRect>) {
        if self.vp != vp {
            self.vp = vp;
            self.changed = true;
        }
    }

    pub fn scroll(&mut self, top: Option<u32>) {
        if self.top != top {
            self.top = top;
            self.changed = true;
        }
    }

    /// The person this device follows (base64url), told to the others so
    /// the leader sees who follows them.
    pub fn follow(&mut self, person: Option<String>) {
        if self.following != person {
            self.following = person;
            self.changed = true;
        }
    }

    pub fn stroke_begin(&mut self, color: u32, width: f32) {
        let id = crate::util::b64_encode(&super::crypto::random::<8>());
        self.stroke = Some(LocalStroke {
            id,
            color,
            width,
            points: Vec::new(),
            sent: 0,
        });
        self.changed = true;
    }

    pub fn stroke_points(&mut self, points: &[f32]) {
        let Some(stroke) = self.stroke.as_mut() else {
            return;
        };
        let whole = points.len() - points.len() % 3;
        stroke.points.extend_from_slice(&points[..whole]);
        if let [.., x, y, _] = points[..whole] {
            self.ptr = Some(PagePoint { x, y });
        }
        self.changed = true;
    }

    pub fn stroke_end(&mut self) {
        if let Some(stroke) = self.stroke.take() {
            self.ended = Some(stroke.id);
            self.changed = true;
        }
    }

    pub fn leave(&mut self) {
        *self = Local {
            hidden: self.hidden,
            seq: self.seq,
            following: self.following.clone(),
            last_sent: self.last_sent,
            bye: true,
            changed: true,
            ..Default::default()
        };
    }

    pub fn item(&self) -> Option<&str> {
        self.item.as_deref()
    }

    pub fn has_stroke(&self) -> bool {
        self.stroke.is_some()
    }

    /// True when something changed since the last message.
    pub fn changed(&self) -> bool {
        self.changed
    }

    /// How long until the next message may go, given what changed.
    pub fn wait(&self, now: Instant) -> Duration {
        let gap = if self.has_stroke() { STROKE_GAP } else { GAP };
        self.last_sent
            .map(|t| gap.saturating_sub(now.duration_since(t)))
            .unwrap_or_default()
    }

    /// True when there is nothing to tell anyone: never opened anything
    /// and never said goodbye.
    pub fn idle(&self) -> bool {
        self.item.is_none() && !self.bye && self.ended.is_none()
    }

    /// The next message. `private` leaves out where the cursor and pen are
    /// (an encrypted note, `docs/collaboration.md` 7).
    pub fn next(&mut self, person: &str, private: bool) -> Wire {
        self.seq += 1;
        self.changed = false;
        self.last_sent = Some(Instant::now());
        if self.hidden || self.bye {
            self.bye = false;
            return Wire {
                p: person.to_owned(),
                s: self.seq,
                bye: true,
                ..Default::default()
            };
        }
        let mut wire = Wire {
            p: person.to_owned(),
            s: self.seq,
            item: self.item.clone(),
            page: self.page.clone(),
            end: self.ended.take(),
            fol: self.following.clone(),
            ..Default::default()
        };
        if private {
            if let Some(stroke) = self.stroke.as_mut() {
                stroke.sent = stroke.points.len();
            }
            return wire;
        }
        wire.cur = self.cur.map(|c| [c.anchor, c.head]);
        wire.ptr = self.ptr.map(|p| [p.x, p.y]);
        wire.tool = self.tool.clone();
        wire.vp = self.vp.map(|r| [r.x, r.y, r.width, r.height]);
        wire.top = self.top;
        if let Some(stroke) = self.stroke.as_mut() {
            let from = stroke.sent;
            let to = (from + MAX_POINTS * 3).min(stroke.points.len());
            wire.stroke = Some(WireStroke {
                id: stroke.id.clone(),
                color: stroke.color,
                width: stroke.width,
                from: (from / 3) as u32,
                pts: stroke.points[from..to].to_vec(),
            });
            stroke.sent = to;
            if to < stroke.points.len() {
                // More points wait for the next message.
                self.changed = true;
            }
        }
        wire
    }
}

/// One other device's presence.
#[derive(Clone, Debug)]
pub(crate) struct RemoteState {
    pub person: Vec<u8>,
    seq: u64,
    item: Option<String>,
    page: Option<String>,
    cur: Option<CursorRange>,
    ptr: Option<PagePoint>,
    tool: String,
    stroke: Option<(String, LiveStroke)>,
    vp: Option<PageRect>,
    top: Option<u32>,
    fol: Option<String>,
    pub at_ms: i64,
}

/// Everyone else's presence, by device.
#[derive(Default)]
pub(crate) struct Remote {
    devices: HashMap<Vec<u8>, RemoteState>,
}

impl Remote {
    /// Takes in a message from `device` of `person`. True when what others
    /// see changed.
    pub fn apply(&mut self, device: &[u8], person: Vec<u8>, wire: Wire) -> bool {
        if wire.bye {
            return self.devices.remove(device).is_some();
        }
        let now = now_ms();
        let state = self
            .devices
            .entry(device.to_vec())
            .or_insert_with(|| RemoteState {
                person: person.clone(),
                seq: 0,
                item: None,
                page: None,
                cur: None,
                ptr: None,
                tool: String::new(),
                stroke: None,
                vp: None,
                top: None,
                fol: None,
                at_ms: now,
            });
        if wire.s <= state.seq && state.person == person {
            // An older message overtook by a newer one.
            return false;
        }
        state.person = person;
        state.seq = wire.s;
        state.at_ms = now;
        if state.item != wire.item {
            state.stroke = None;
        }
        state.item = wire.item;
        state.page = wire.page;
        state.cur = wire.cur.map(|[anchor, head]| CursorRange { anchor, head });
        state.ptr = wire.ptr.map(|[x, y]| PagePoint { x, y });
        state.vp = wire.vp.and_then(|[x, y, width, height]| {
            (width > 0.0 && height > 0.0 && [x, y, width, height].iter().all(|v| v.is_finite()))
                .then_some(PageRect {
                    x,
                    y,
                    width,
                    height,
                })
        });
        state.top = wire.top;
        state.fol = wire.fol;
        if let Some(tool) = wire.tool {
            state.tool = tool;
        }
        if let Some(end) = wire.end
            && state.stroke.as_ref().is_some_and(|(id, _)| *id == end)
        {
            state.stroke = None;
        }
        if let Some(s) = wire.stroke {
            let pts: Vec<f32> = s.pts[..s.pts.len() - s.pts.len() % 3].to_vec();
            match state.stroke.as_mut() {
                Some((id, live)) if *id == s.id => {
                    // Points that follow on: appended. After a lost message
                    // the line keeps what it has until the real stroke
                    // arrives through sync.
                    if live.points.len() / 3 == s.from as usize {
                        live.points.extend_from_slice(&pts);
                    }
                }
                _ => {
                    state.stroke = Some((
                        s.id,
                        LiveStroke {
                            color: s.color,
                            width: s.width,
                            points: pts,
                        },
                    ));
                }
            }
        }
        true
    }

    /// Drops devices not heard from for [`GONE_MS`]. True when any left.
    pub fn sweep(&mut self) -> bool {
        let cutoff = now_ms() - GONE_MS;
        let before = self.devices.len();
        self.devices.retain(|_, s| s.at_ms >= cutoff);
        self.devices.len() != before
    }

    /// Forgets every device but those in `keep` (still connected another
    /// way). True when any was forgotten.
    pub fn clear_except(&mut self, keep: &std::collections::HashSet<Vec<u8>>) -> bool {
        let before = self.devices.len();
        self.devices.retain(|d, _| keep.contains(d));
        self.devices.len() != before
    }

    /// Forgets one device. True when it was there.
    pub fn forget(&mut self, device: &[u8]) -> bool {
        self.devices.remove(device).is_some()
    }

    /// One entry per person other than `me`: their most recent device.
    /// `names` gives name and color of a person.
    pub fn peers(&self, me: &[u8], names: impl Fn(&[u8]) -> (String, u32)) -> Vec<Peer> {
        let cutoff = now_ms() - GONE_MS;
        let mut newest: HashMap<&[u8], &RemoteState> = HashMap::new();
        for state in self.devices.values() {
            if state.person == me || state.at_ms < cutoff {
                continue;
            }
            let slot = newest.entry(state.person.as_slice()).or_insert(state);
            if state.at_ms > slot.at_ms {
                *slot = state;
            }
        }
        let mut out: Vec<Peer> = newest
            .into_values()
            .map(|s| {
                let (name, color) = names(&s.person);
                Peer {
                    person_id: crate::util::b64_encode(&s.person),
                    name,
                    color,
                    item: s.item.clone(),
                    page: s.page.clone(),
                    cursor: s.cur,
                    pointer: s.ptr,
                    tool: s.tool.clone(),
                    stroke: s.stroke.as_ref().map(|(_, l)| l.clone()),
                    viewport: s.vp,
                    top: s.top,
                    following: s.fol.clone(),
                    last_seen_ms: s.at_ms,
                }
            })
            .collect();
        out.sort_by(|a, b| a.name.cmp(&b.name).then(a.person_id.cmp(&b.person_id)));
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn messages_round_trip_and_pad() {
        let wire = Wire {
            p: "abc".into(),
            s: 3,
            item: Some("Notes/Plan.md".into()),
            cur: Some([4, 9]),
            ..Default::default()
        };
        let plain = encode(&wire);
        assert_eq!(plain.len() % PAD, 0);
        assert_eq!(decode(&plain), Some(wire));
        assert_eq!(decode(b"presence\0\0\0"), None);
    }

    #[test]
    fn strokes_travel_as_deltas() {
        let mut local = Local::default();
        local.view(Some("Book.inkbook".into()), Some("p1".into()));
        local.stroke_begin(0xff00_00ff, 2.0);
        local.stroke_points(&[1.0, 1.0, 0.5, 2.0, 2.0, 0.5]);
        let first = local.next("me", false);
        local.stroke_points(&[3.0, 3.0, 0.5]);
        let second = local.next("me", false);
        assert_eq!(second.stroke.as_ref().unwrap().from, 2);
        assert_eq!(second.ptr, Some([3.0, 3.0]));
        local.stroke_end();
        let third = local.next("me", false);

        let mut remote = Remote::default();
        let person = b"person-b".to_vec();
        assert!(remote.apply(b"dev", person.clone(), first.clone()));
        // An old message again changes nothing.
        assert!(!remote.apply(b"dev", person.clone(), first));
        assert!(remote.apply(b"dev", person.clone(), second));
        let peers = remote.peers(b"me", |_| ("Sara".into(), 1));
        assert_eq!(
            peers[0].stroke.as_ref().unwrap().points,
            vec![1.0, 1.0, 0.5, 2.0, 2.0, 0.5, 3.0, 3.0, 0.5]
        );
        assert!(remote.apply(b"dev", person.clone(), third));
        assert_eq!(remote.peers(b"me", |_| ("Sara".into(), 1))[0].stroke, None);
        // Own devices don't show up.
        assert!(remote.peers(&person, |_| (String::new(), 0)).is_empty());
    }

    #[test]
    fn encrypted_items_hide_cursor_and_pen() {
        let mut local = Local::default();
        local.view(Some("Secret.md.age".into()), None);
        local.cursor(Some(CursorRange { anchor: 1, head: 2 }));
        let wire = local.next("me", true);
        assert_eq!(wire.item.as_deref(), Some("Secret.md.age"));
        assert_eq!(wire.cur, None);
        local.leave();
        assert!(local.next("me", false).bye);
    }
}
