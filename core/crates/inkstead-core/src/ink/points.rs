// SPDX-License-Identifier: GPL-3.0-or-later

//! Point encodings.
//!
//! Two encodings share one idea: points are a sequence of integer channels,
//! and with delta encoding each point after the first stores the difference
//! from the previous point.
//!
//! - In `.inkj` files the points are a flat JSON array of integers, described
//!   by `layout` (the channel names) and `encoding` (`delta` or `absolute`).
//! - In the CRDT the points are one binary block, see [`encode_binary`].

use super::{InkPoint, UNKNOWN};

/// A point channel, in the order the core writes them.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Channel {
    X,
    Y,
    Pressure,
    Altitude,
    Azimuth,
    Time,
    Roll,
}

impl Channel {
    pub const ALL: [Channel; 7] = [
        Channel::X,
        Channel::Y,
        Channel::Pressure,
        Channel::Altitude,
        Channel::Azimuth,
        Channel::Time,
        Channel::Roll,
    ];

    /// Name used in an `.inkj` `layout`.
    pub fn name(self) -> &'static str {
        match self {
            Channel::X => "x",
            Channel::Y => "y",
            Channel::Pressure => "p",
            Channel::Altitude => "alt",
            Channel::Azimuth => "azi",
            Channel::Time => "t",
            Channel::Roll => "roll",
        }
    }

    pub fn from_name(name: &str) -> Option<Channel> {
        Channel::ALL.into_iter().find(|c| c.name() == name)
    }

    fn bit(self) -> u8 {
        1 << (self as u8)
    }

    fn get(self, p: &InkPoint) -> i32 {
        match self {
            Channel::X => p.x,
            Channel::Y => p.y,
            Channel::Pressure => p.pressure,
            Channel::Altitude => p.altitude,
            Channel::Azimuth => p.azimuth,
            Channel::Time => p.t,
            Channel::Roll => p.roll,
        }
    }

    fn set(self, p: &mut InkPoint, value: i32) {
        match self {
            Channel::X => p.x = value,
            Channel::Y => p.y = value,
            Channel::Pressure => p.pressure = value,
            Channel::Altitude => p.altitude = value,
            Channel::Azimuth => p.azimuth = value,
            Channel::Time => p.t = value,
            Channel::Roll => p.roll = value,
        }
    }
}

fn blank_point() -> InkPoint {
    InkPoint {
        x: 0,
        y: 0,
        pressure: UNKNOWN,
        altitude: UNKNOWN,
        azimuth: UNKNOWN,
        t: 0,
        roll: UNKNOWN,
    }
}

/// The channels the core writes for these points: always `x y p alt azi t`,
/// plus `roll` when any point has a known roll.
pub fn channels_for(points: &[InkPoint]) -> Vec<Channel> {
    let mut channels = Channel::ALL[..6].to_vec();
    if points.iter().any(|p| p.roll != UNKNOWN) {
        channels.push(Channel::Roll);
    }
    channels
}

/// Flattens points into delta-encoded integers in the given channel order.
pub fn encode_delta(points: &[InkPoint], channels: &[Channel]) -> Vec<i64> {
    let mut out = Vec::with_capacity(points.len() * channels.len());
    let mut prev = [0i64; 7];
    for p in points {
        for &c in channels {
            let v = i64::from(c.get(p));
            out.push(v - prev[c as usize]);
            prev[c as usize] = v;
        }
    }
    out
}

/// Reads flat integers back into points. `layout` entries this version does
/// not know are skipped. Channels missing from `layout` get their unknown
/// value (`-1`; `0` for `t`). `x` and `y` are required.
pub fn decode_flat(
    layout: &[String],
    values: &[i64],
    delta: bool,
) -> Result<Vec<InkPoint>, String> {
    if layout.is_empty() {
        return Err("layout is empty".into());
    }
    let channels: Vec<Option<Channel>> = layout.iter().map(|n| Channel::from_name(n)).collect();
    if !channels.contains(&Some(Channel::X)) || !channels.contains(&Some(Channel::Y)) {
        return Err("layout must contain \"x\" and \"y\"".into());
    }
    if !values.len().is_multiple_of(layout.len()) {
        return Err(format!(
            "pts has {} values, which is not a multiple of the layout size {}",
            values.len(),
            layout.len()
        ));
    }
    let mut points = Vec::with_capacity(values.len() / layout.len());
    let mut acc = vec![0i64; layout.len()];
    for chunk in values.chunks(layout.len()) {
        let mut p = blank_point();
        for (i, (&v, channel)) in chunk.iter().zip(&channels).enumerate() {
            acc[i] = if delta { acc[i] + v } else { v };
            if let Some(c) = channel {
                let value = i32::try_from(acc[i]).map_err(|_| {
                    format!("value {} of channel {} is out of range", acc[i], c.name())
                })?;
                c.set(&mut p, value);
            }
        }
        points.push(p);
    }
    Ok(points)
}

/// Version byte of the binary point block.
pub const BINARY_VERSION: u8 = 1;

/// Encodes points as the binary block stored in the CRDT (stroke key `d`):
///
/// ```text
/// byte 0      version, 1
/// byte 1      channel mask: bit 0 x, 1 y, 2 p, 3 alt, 4 azi, 5 t, 6 roll
/// varint      number of points
/// then        for each point, for each channel in the mask (low bit first):
///             zigzag LEB128 varint of the difference from the previous
///             point's value (the first point is relative to 0)
/// ```
pub fn encode_binary(points: &[InkPoint]) -> Vec<u8> {
    let channels = channels_for(points);
    let mask = channels.iter().fold(0u8, |m, c| m | c.bit());
    let mut out = Vec::with_capacity(4 + points.len() * channels.len() * 2);
    out.push(BINARY_VERSION);
    out.push(mask);
    write_varint(&mut out, points.len() as u64);
    for v in encode_delta(points, &channels) {
        write_varint(&mut out, zigzag(v));
    }
    out
}

/// Decodes a block made by [`encode_binary`].
pub fn decode_binary(bytes: &[u8]) -> Result<Vec<InkPoint>, String> {
    let [version, mask, rest @ ..] = bytes else {
        return Err("point block is too short".into());
    };
    if *version != BINARY_VERSION {
        return Err(format!("unknown point block version {version}"));
    }
    let channels: Vec<Channel> = Channel::ALL
        .into_iter()
        .filter(|c| mask & c.bit() != 0)
        .collect();
    if mask & !0x7f != 0 || !channels.contains(&Channel::X) || !channels.contains(&Channel::Y) {
        return Err(format!("invalid channel mask {mask:#04x}"));
    }
    let mut pos = 0;
    let count = read_varint(rest, &mut pos)?;
    let mut points = Vec::with_capacity(count.min(1 << 20) as usize);
    let mut prev = [0i64; 7];
    for _ in 0..count {
        let mut p = blank_point();
        for &c in &channels {
            let v = prev[c as usize] + unzigzag(read_varint(rest, &mut pos)?);
            prev[c as usize] = v;
            c.set(
                &mut p,
                i32::try_from(v).map_err(|_| "point value out of range".to_string())?,
            );
        }
        points.push(p);
    }
    if pos != rest.len() {
        return Err("trailing bytes after the points".into());
    }
    Ok(points)
}

fn zigzag(v: i64) -> u64 {
    ((v << 1) ^ (v >> 63)) as u64
}

fn unzigzag(v: u64) -> i64 {
    ((v >> 1) as i64) ^ -((v & 1) as i64)
}

fn write_varint(out: &mut Vec<u8>, mut v: u64) {
    while v >= 0x80 {
        out.push((v as u8) | 0x80);
        v >>= 7;
    }
    out.push(v as u8);
}

fn read_varint(bytes: &[u8], pos: &mut usize) -> Result<u64, String> {
    let mut value = 0u64;
    for shift in (0..64).step_by(7) {
        let Some(&b) = bytes.get(*pos) else {
            return Err("point block ends inside a number".into());
        };
        *pos += 1;
        value |= u64::from(b & 0x7f) << shift;
        if b & 0x80 == 0 {
            return Ok(value);
        }
    }
    Err("varint is too long".into())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sample() -> Vec<InkPoint> {
        vec![
            InkPoint::new(120.5, 304.0, 0)
                .with_pressure(0.412)
                .with_altitude(52.0)
                .with_azimuth(135.0),
            InkPoint::new(120.85, 304.12, 4)
                .with_pressure(0.432)
                .with_altitude(52.0)
                .with_azimuth(134.9),
            InkPoint::new(121.26, 304.27, 8)
                .with_pressure(0.45)
                .with_altitude(51.95)
                .with_azimuth(134.82),
        ]
    }

    #[test]
    fn delta_matches_the_spec_example() {
        let flat = encode_delta(&sample(), &channels_for(&sample()));
        assert_eq!(
            flat,
            vec![
                12050, 30400, 412, 5200, 13500, 0, 35, 12, 20, 0, -10, 4, 41, 15, 18, -5, -8, 4
            ]
        );
        let layout: Vec<String> = channels_for(&sample())
            .iter()
            .map(|c| c.name().into())
            .collect();
        assert_eq!(decode_flat(&layout, &flat, true).unwrap(), sample());
    }

    #[test]
    fn flat_layout_may_be_partial_or_absolute() {
        let layout = vec!["y".to_string(), "x".to_string(), "future".to_string()];
        let points = decode_flat(&layout, &[10, 20, 99, 11, 21, 98], false).unwrap();
        assert_eq!(points[1].x, 21);
        assert_eq!(points[1].y, 11);
        assert_eq!(points[1].pressure, UNKNOWN);
        assert_eq!(points[1].t, 0);
        assert!(decode_flat(&["x".into()], &[1], true).is_err());
        assert!(decode_flat(&["x".into(), "y".into()], &[1, 2, 3], true).is_err());
    }

    #[test]
    fn binary_round_trip() {
        let mut points = sample();
        points[2] = points[2].with_roll(270.0);
        let bytes = encode_binary(&points);
        assert_eq!(bytes[0], 1);
        assert_eq!(bytes[1], 0x7f);
        assert_eq!(decode_binary(&bytes).unwrap(), points);
        assert_eq!(decode_binary(&encode_binary(&sample())).unwrap(), sample());
        assert_eq!(decode_binary(&encode_binary(&[])).unwrap(), vec![]);
        assert!(decode_binary(&bytes[..bytes.len() - 1]).is_err());
        assert!(decode_binary(&[2, 0x3f, 0]).is_err());
    }

    #[test]
    fn zigzag_round_trip() {
        for v in [0, 1, -1, 63, -64, i64::from(i32::MAX), i64::from(i32::MIN)] {
            assert_eq!(unzigzag(zigzag(v)), v);
        }
    }
}
