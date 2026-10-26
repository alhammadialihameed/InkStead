// SPDX-License-Identifier: GPL-3.0-or-later

//! Hybrid logical clock (SYN-01, SYN-05).
//!
//! A timestamp that always moves forward, even when the wall clock of a
//! device is wrong or goes back. The core uses it for metadata times in the
//! manifest, where a deterministic order across devices matters: the move
//! that closes a folder cycle is the one with the highest timestamp.
//!
//! Timestamps are strings that sort in time order:
//! `<wall ms, 13 digits>-<counter, 4 hex digits>-<device id>`.

use std::sync::Mutex;

use crate::util::now_ms;

/// A hybrid logical clock for one device.
pub struct Hlc {
    device: String,
    state: Mutex<(i64, u32)>,
}

impl Hlc {
    pub fn new(device: &str) -> Self {
        Hlc {
            device: device.to_owned(),
            state: Mutex::new((0, 0)),
        }
    }

    /// A new timestamp, later than every timestamp this clock has made or
    /// seen.
    pub fn now(&self) -> String {
        self.tick(now_ms())
    }

    fn tick(&self, wall: i64) -> String {
        let mut state = self.state.lock().unwrap_or_else(|e| e.into_inner());
        if wall > state.0 {
            *state = (wall, 0);
        } else {
            state.1 += 1;
        }
        format_hlc(state.0, state.1, &self.device)
    }

    /// Moves the clock past a timestamp from another device.
    pub fn observe(&self, stamp: &str) {
        let Some((wall, counter)) = parse_hlc(stamp) else {
            return;
        };
        let mut state = self.state.lock().unwrap_or_else(|e| e.into_inner());
        if (wall, counter) > *state {
            *state = (wall, counter);
        }
    }
}

fn format_hlc(wall: i64, counter: u32, device: &str) -> String {
    format!("{wall:013}-{counter:04x}-{device}")
}

/// The wall time and counter of a timestamp.
pub fn parse_hlc(stamp: &str) -> Option<(i64, u32)> {
    let mut parts = stamp.splitn(3, '-');
    let wall = parts.next()?.parse().ok()?;
    let counter = u32::from_str_radix(parts.next()?, 16).ok()?;
    Some((wall, counter))
}

/// The wall time of a timestamp in Unix milliseconds, 0 when it is not one.
pub fn hlc_ms(stamp: &str) -> i64 {
    parse_hlc(stamp).map_or(0, |(wall, _)| wall)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn moves_forward_and_sorts() {
        let clock = Hlc::new("d-a");
        let a = clock.tick(1000);
        let b = clock.tick(1000);
        let c = clock.tick(900);
        let d = clock.tick(2000);
        assert!(a < b && b < c && c < d);
        assert_eq!(a, "0000000001000-0000-d-a");
        assert_eq!(parse_hlc(&c), Some((1000, 2)));
        clock.observe("0000000005000-0003-d-b");
        let e = clock.tick(2500);
        assert_eq!(parse_hlc(&e), Some((5000, 4)));
        assert_eq!(hlc_ms(&e), 5000);
        assert_eq!(hlc_ms("junk"), 0);
    }
}
