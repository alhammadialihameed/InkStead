// SPDX-License-Identifier: GPL-3.0-or-later

//! ADTS-AAC streams, as the apps write them while recording: one 7-byte
//! (or 9-byte, with CRC) header in front of every AAC frame.

use crate::error::{Error, Result};

/// Sampling frequencies by ADTS index.
const RATES: [u32; 13] = [
    96_000, 88_200, 64_000, 48_000, 44_100, 32_000, 24_000, 22_050, 16_000, 12_000, 11_025, 8_000,
    7_350,
];

/// Samples per AAC-LC frame.
pub const FRAME_SAMPLES: u64 = 1024;

/// The decoder settings shared by every frame of a stream.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Config {
    pub rate: u32,
    /// ADTS sampling frequency index, as in the MP4 decoder config.
    pub rate_index: u8,
    pub channels: u16,
}

/// One frame: where its raw AAC data sits in the stream.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Frame {
    pub start: usize,
    pub len: usize,
}

/// The whole frames at the start of a stream.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Stream {
    pub config: Option<Config>,
    pub frames: Vec<Frame>,
    /// Bytes up to the end of the last whole frame. Anything after it is a
    /// frame cut off by a crash, or not ADTS.
    pub whole: usize,
}

impl Stream {
    /// Duration in ms (1024 samples per frame).
    pub fn duration_ms(&self) -> u64 {
        match self.config {
            Some(c) => self.frames.len() as u64 * FRAME_SAMPLES * 1000 / u64::from(c.rate),
            None => 0,
        }
    }
}

fn header(b: &[u8]) -> Option<(Config, usize, usize)> {
    if b.len() < 7 || b[0] != 0xFF || b[1] & 0xF6 != 0xF0 {
        return None;
    }
    // Profile 1 is AAC-LC (object type 2).
    if b[2] >> 6 != 1 {
        return None;
    }
    let rate_index = (b[2] >> 2) & 0x0F;
    let rate = *RATES.get(usize::from(rate_index))?;
    let channels = u16::from(((b[2] & 1) << 2) | (b[3] >> 6));
    let len = (usize::from(b[3] & 3) << 11) | (usize::from(b[4]) << 3) | usize::from(b[5] >> 5);
    let head = if b[1] & 1 == 1 { 7 } else { 9 };
    // One raw data block per frame; mono or stereo.
    if b[6] & 3 != 0 || !(1..=2).contains(&channels) || len <= head {
        return None;
    }
    Some((
        Config {
            rate,
            rate_index,
            channels,
        },
        head,
        len,
    ))
}

/// Reads the whole AAC-LC frames at the start of `bytes`. `strict` refuses
/// anything after them; otherwise reading stops at the first byte that is
/// not a whole frame (a crash cut the file there).
pub fn parse(bytes: &[u8], strict: bool) -> Result<Stream> {
    let mut out = Stream {
        config: None,
        frames: Vec::new(),
        whole: 0,
    };
    while out.whole < bytes.len() {
        let rest = &bytes[out.whole..];
        let found = header(rest)
            .filter(|&(c, _, len)| len <= rest.len() && out.config.is_none_or(|known| known == c));
        let Some((config, head, len)) = found else {
            if strict {
                return Err(Error::InvalidArgument(format!(
                    "no whole AAC-LC ADTS frame at byte {}",
                    out.whole
                )));
            }
            break;
        };
        out.config = Some(config);
        out.frames.push(Frame {
            start: out.whole + head,
            len: len - head,
        });
        out.whole += len;
    }
    Ok(out)
}

/// The 7-byte header (no CRC) for an AAC-LC frame of `payload` raw bytes,
/// for apps that wrap an encoder's output in ADTS. `None` for a rate ADTS
/// has no index for, more than two channels or a frame too long to describe.
pub fn header_for(rate: u32, channels: u16, payload: usize) -> Option<[u8; 7]> {
    let index = RATES.iter().position(|&r| r == rate)? as u8;
    let len = payload + 7;
    if !(1..=2).contains(&channels) || len >= 1 << 13 {
        return None;
    }
    let channels = channels as u8;
    Some([
        0xFF,
        0xF1,
        (1 << 6) | (index << 2) | (channels >> 2),
        ((channels & 3) << 6) | ((len >> 11) as u8 & 3),
        (len >> 3) as u8,
        ((len & 7) as u8) << 5 | 0x1F,
        0xFC,
    ])
}

/// True when `bytes` starts with an AAC-LC ADTS frame.
pub fn looks_like_adts(bytes: &[u8]) -> bool {
    header(bytes).is_some()
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;

    pub(crate) const TONE: &[u8] = include_bytes!("../../tests/fixtures/tone.aac");

    /// A synthetic frame of `payload` bytes (48 kHz mono AAC-LC).
    pub(crate) fn frame(payload: usize) -> Vec<u8> {
        let len = payload + 7;
        let mut b = vec![
            0xFF,
            0xF1,
            (1 << 6) | (3 << 2),
            (1 << 6) | ((len >> 11) as u8 & 3),
            (len >> 3) as u8,
            ((len & 7) as u8) << 5 | 0x1F,
            0xFC,
        ];
        b.extend((0..payload).map(|i| i as u8));
        b
    }

    #[test]
    fn written_headers_read_back() {
        let mut bytes = Vec::new();
        for payload in [3, 200, 700] {
            bytes.extend(header_for(44_100, 2, payload).unwrap());
            bytes.extend(std::iter::repeat_n(0u8, payload));
        }
        let s = parse(&bytes, true).unwrap();
        let c = s.config.unwrap();
        assert_eq!((c.rate, c.channels), (44_100, 2));
        assert_eq!(
            s.frames.iter().map(|f| f.len).collect::<Vec<_>>(),
            [3, 200, 700]
        );
        assert_eq!(
            header_for(48_000, 1, 10).unwrap().to_vec(),
            frame(10)[..7].to_vec()
        );
        assert_eq!(header_for(45_000, 1, 10), None);
        assert_eq!(header_for(48_000, 6, 10), None);
        assert_eq!(header_for(48_000, 1, 9000), None);
    }

    #[test]
    fn reads_the_fixture() {
        let s = parse(TONE, true).unwrap();
        let c = s.config.unwrap();
        assert_eq!((c.rate, c.channels, c.rate_index), (48_000, 1, 3));
        assert_eq!(s.whole, TONE.len());
        // Two seconds of audio, plus the encoder's priming frame.
        assert!(
            (2000..=2100).contains(&s.duration_ms()),
            "{}",
            s.duration_ms()
        );
    }

    #[test]
    fn stops_at_a_cut_frame() {
        let mut bytes = [frame(10), frame(20)].concat();
        let whole = bytes.len();
        bytes.extend_from_slice(&frame(30)[..12]);
        assert!(parse(&bytes, true).is_err());
        let s = parse(&bytes, false).unwrap();
        assert_eq!(s.frames.len(), 2);
        assert_eq!(s.whole, whole);
        assert_eq!(
            s.frames[1],
            Frame {
                start: 17 + 7,
                len: 20
            }
        );
    }

    #[test]
    fn refuses_other_streams() {
        assert!(!looks_like_adts(b"ID3\x04"));
        let mut he = frame(4);
        he[2] = (2 << 6) | (3 << 2);
        assert!(parse(&he, true).is_err());
        // A change of sample rate in the middle ends the stream.
        let mut other = frame(4);
        other[2] = (1 << 6) | (4 << 2);
        let s = parse(&[frame(4), other].concat(), false).unwrap();
        assert_eq!(s.frames.len(), 1);
        assert!(parse(&[], true).unwrap().frames.is_empty());
    }
}
