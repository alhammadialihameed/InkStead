// SPDX-License-Identifier: GPL-3.0-or-later

//! A small MP4 (M4A) writer for one AAC-LC track, and a reader for the few
//! fields an import needs. The AAC frames are copied as they are; nothing
//! is decoded or encoded.
//!
//! The `moov` box goes before `mdat`, so a player can start before the
//! whole file has arrived (AUD-02: playback starts with the first 4 MB).

use super::adts::{Config, FRAME_SAMPLES};
use crate::error::{Error, Result};

fn atom(tag: &[u8; 4], body: &[u8]) -> Vec<u8> {
    let mut b = Vec::with_capacity(body.len() + 8);
    b.extend_from_slice(&((body.len() + 8) as u32).to_be_bytes());
    b.extend_from_slice(tag);
    b.extend_from_slice(body);
    b
}

/// A full box: version 0 and `flags`.
fn full(tag: &[u8; 4], flags: u32, body: &[u8]) -> Vec<u8> {
    let mut b = flags.to_be_bytes().to_vec();
    b.extend_from_slice(body);
    atom(tag, &b)
}

fn words(v: &[u32]) -> Vec<u8> {
    v.iter().flat_map(|n| n.to_be_bytes()).collect()
}

/// An MPEG-4 descriptor; every one written here is shorter than 128 bytes.
fn descriptor(tag: u8, body: &[u8]) -> Vec<u8> {
    let mut b = vec![tag, body.len() as u8];
    b.extend_from_slice(body);
    b
}

const MATRIX: [u32; 9] = [0x10000, 0, 0, 0, 0x10000, 0, 0, 0, 0x4000_0000];

fn moov(config: &Config, bitrate: u32, sizes: &[u32], offset: u32) -> Vec<u8> {
    let count = sizes.len() as u32;
    let duration = (u64::from(count) * FRAME_SAMPLES).min(u64::from(u32::MAX)) as u32;
    let rate = config.rate;
    let channels = config.channels;

    let mut mvhd = words(&[0, 0, rate, duration, 0x10000]);
    // Volume 1.0, then 10 reserved bytes.
    mvhd.extend_from_slice(&[1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
    mvhd.extend(words(&MATRIX));
    mvhd.extend_from_slice(&[0; 24]);
    mvhd.extend(words(&[2]));
    let mvhd = full(b"mvhd", 0, &mvhd);

    let mut tkhd = words(&[0, 0, 1, 0, duration, 0, 0]);
    // Layer, alternate group, volume 1.0, reserved.
    tkhd.extend_from_slice(&[0, 0, 0, 0, 1, 0, 0, 0]);
    tkhd.extend(words(&MATRIX));
    tkhd.extend(words(&[0, 0]));
    // Enabled, in movie, in preview.
    let tkhd = full(b"tkhd", 7, &tkhd);

    let mut mdhd = words(&[0, 0, rate, duration]);
    // Language "und".
    mdhd.extend_from_slice(&[0x55, 0xC4, 0, 0]);
    let mdhd = full(b"mdhd", 0, &mdhd);

    let mut hdlr = vec![0; 4];
    hdlr.extend_from_slice(b"soun");
    hdlr.extend_from_slice(&[0; 12]);
    hdlr.extend_from_slice(b"SoundHandler\0");
    let hdlr = full(b"hdlr", 0, &hdlr);

    // AudioSpecificConfig: object type 2 (AAC-LC), frequency index,
    // channel configuration.
    let asc = (2u16 << 11) | (u16::from(config.rate_index) << 7) | (channels << 3);
    let mut dec = vec![0x40, 0x15, 0, 0, 0];
    dec.extend(words(&[bitrate, bitrate]));
    dec.extend(descriptor(5, &asc.to_be_bytes()));
    let mut es = vec![0, 1, 0];
    es.extend(descriptor(4, &dec));
    es.extend(descriptor(6, &[2]));
    let esds = full(b"esds", 0, &descriptor(3, &es));

    let mut mp4a = vec![0, 0, 0, 0, 0, 0, 0, 1];
    mp4a.extend_from_slice(&[0; 8]);
    mp4a.extend_from_slice(&channels.to_be_bytes());
    mp4a.extend_from_slice(&[0, 16, 0, 0, 0, 0]);
    // 16.16 fixed point; rates above 65535 Hz do not fit and are left to
    // the decoder config.
    let fixed = if rate <= 0xFFFF { rate << 16 } else { 0 };
    mp4a.extend(words(&[fixed]));
    mp4a.extend(esds);
    let stsd = full(b"stsd", 0, &[words(&[1]), atom(b"mp4a", &mp4a)].concat());

    let stts = full(b"stts", 0, &words(&[1, count, FRAME_SAMPLES as u32]));
    let stsc = full(b"stsc", 0, &words(&[1, 1, count, 1]));
    let mut stsz = words(&[0, count]);
    stsz.extend(words(sizes));
    let stsz = full(b"stsz", 0, &stsz);
    let stco = full(b"stco", 0, &words(&[1, offset]));
    let stbl = atom(b"stbl", &[stsd, stts, stsc, stsz, stco].concat());

    let dref = full(b"dref", 0, &[words(&[1]), full(b"url ", 1, &[])].concat());
    let minf = atom(
        b"minf",
        &[full(b"smhd", 0, &[0; 4]), atom(b"dinf", &dref), stbl].concat(),
    );
    let mdia = atom(b"mdia", &[mdhd, hdlr, minf].concat());
    let trak = atom(b"trak", &[tkhd, mdia].concat());
    atom(b"moov", &[mvhd, trak].concat())
}

/// Everything in front of the frames: `ftyp`, `moov` and the `mdat`
/// header. `sizes` are the frame sizes in order; the frames follow the
/// header back to back.
pub fn header(config: &Config, bitrate: u32, sizes: &[u32]) -> Result<Vec<u8>> {
    if sizes.is_empty() {
        return Err(Error::InvalidArgument(
            "the recording holds no audio".into(),
        ));
    }
    let payload: u64 = sizes.iter().map(|s| u64::from(*s)).sum();
    let ftyp = atom(b"ftyp", b"M4A \0\0\0\0M4A isommp42");
    let probe = moov(config, bitrate, sizes, 0);
    let offset = ftyp.len() + probe.len() + 8;
    let total = offset as u64 + payload;
    if total > u64::from(u32::MAX) {
        return Err(Error::InvalidArgument("the recording is too large".into()));
    }
    let moov = moov(config, bitrate, sizes, offset as u32);
    let mut out = ftyp;
    out.extend(moov);
    out.extend_from_slice(&((payload + 8) as u32).to_be_bytes());
    out.extend_from_slice(b"mdat");
    Ok(out)
}

/// A whole M4A file from the frames of one ADTS stream.
pub fn mux(bytes: &[u8], bitrate: u32) -> Result<Vec<u8>> {
    let stream = super::adts::parse(bytes, true)?;
    let config = stream
        .config
        .ok_or_else(|| Error::InvalidArgument("the recording holds no audio".into()))?;
    let sizes: Vec<u32> = stream.frames.iter().map(|f| f.len as u32).collect();
    let mut out = header(&config, bitrate, &sizes)?;
    for f in &stream.frames {
        out.extend_from_slice(&bytes[f.start..f.start + f.len]);
    }
    Ok(out)
}

/// What an import needs to know about an M4A file.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Info {
    pub rate: u32,
    pub channels: u16,
    pub duration_ms: u64,
    /// MPEG-4 audio object type: 2 is AAC-LC.
    pub object_type: u8,
}

/// The boxes inside `data`: tag and body.
fn children(data: &[u8]) -> Vec<(&[u8], &[u8])> {
    let mut out = Vec::new();
    let mut at = 0usize;
    while data.len() - at >= 8 {
        let size = u32::from_be_bytes(data[at..at + 4].try_into().unwrap_or_default()) as u64;
        let tag = &data[at + 4..at + 8];
        let (head, size) = match size {
            0 => (8, (data.len() - at) as u64),
            1 if data.len() - at >= 16 => (
                16,
                u64::from_be_bytes(data[at + 8..at + 16].try_into().unwrap_or_default()),
            ),
            _ => (8, size),
        };
        if size < head as u64 || size > (data.len() - at) as u64 {
            break;
        }
        let size = size as usize;
        out.push((tag, &data[at + head..at + size]));
        at += size;
    }
    out
}

fn child<'a>(data: &'a [u8], tag: &[u8; 4]) -> Option<&'a [u8]> {
    children(data)
        .into_iter()
        .find(|(t, _)| *t == tag)
        .map(|(_, b)| b)
}

fn be32(b: &[u8], at: usize) -> Option<u32> {
    Some(u32::from_be_bytes(b.get(at..at + 4)?.try_into().ok()?))
}

fn be64(b: &[u8], at: usize) -> Option<u64> {
    Some(u64::from_be_bytes(b.get(at..at + 8)?.try_into().ok()?))
}

/// Reads an MPEG-4 descriptor: tag, body.
fn read_descriptor(b: &[u8]) -> Option<(u8, &[u8], usize)> {
    let tag = *b.first()?;
    let mut len = 0usize;
    let mut at = 1;
    loop {
        let byte = *b.get(at)?;
        at += 1;
        len = (len << 7) | usize::from(byte & 0x7F);
        if byte & 0x80 == 0 || at > 4 {
            break;
        }
    }
    let body = b.get(at..at + len)?;
    Some((tag, body, at + len))
}

/// The audio object type from an `esds` box body.
fn object_type(esds: &[u8]) -> Option<u8> {
    let (tag, es, _) = read_descriptor(esds.get(4..)?)?;
    if tag != 3 {
        return None;
    }
    let flags = *es.get(2)?;
    let mut at = 3;
    if flags & 0x80 != 0 {
        at += 2;
    }
    if flags & 0x40 != 0 {
        at += 1 + usize::from(*es.get(at)?);
    }
    if flags & 0x20 != 0 {
        at += 2;
    }
    let (tag, dec, _) = read_descriptor(es.get(at..)?)?;
    if tag != 4 || *dec.first()? != 0x40 {
        return None;
    }
    let (tag, asc, _) = read_descriptor(dec.get(13..)?)?;
    if tag != 5 {
        return None;
    }
    Some(asc.first()? >> 3)
}

/// Reads the first sound track of an M4A file. Refuses files that are not
/// MP4, have no AAC track or are encrypted (DRM).
pub fn probe(data: &[u8]) -> Result<Info> {
    let bad = |m: &str| Error::InvalidArgument(m.to_owned());
    let top = children(data);
    if top.first().is_none_or(|(t, _)| *t != b"ftyp") {
        return Err(bad("not an M4A file"));
    }
    let moov = child(data, b"moov").ok_or_else(|| bad("the M4A file has no movie box"))?;
    for (tag, trak) in children(moov) {
        if tag != b"trak" {
            continue;
        }
        let Some(mdia) = child(trak, b"mdia") else {
            continue;
        };
        if child(mdia, b"hdlr").and_then(|h| h.get(8..12)) != Some(b"soun") {
            continue;
        }
        let mdhd = child(mdia, b"mdhd").ok_or_else(|| bad("the sound track has no header"))?;
        let (scale, duration) = if mdhd.first() == Some(&1) {
            (be32(mdhd, 20), be64(mdhd, 24))
        } else {
            (be32(mdhd, 12), be32(mdhd, 16).map(u64::from))
        };
        let (Some(scale), Some(duration)) = (scale, duration) else {
            return Err(bad("the sound track header is cut off"));
        };
        if scale == 0 {
            return Err(bad("the sound track has no time scale"));
        }
        let stsd = child(mdia, b"minf")
            .and_then(|m| child(m, b"stbl"))
            .and_then(|s| child(s, b"stsd"))
            .ok_or_else(|| bad("the sound track has no sample description"))?;
        let entries = children(stsd.get(8..).unwrap_or_default());
        let Some((kind, entry)) = entries.first() else {
            return Err(bad("the sound track has no sample description"));
        };
        if *kind == b"enca" || *kind == b"drms" {
            return Err(bad("the file is protected (DRM)"));
        }
        if *kind != b"mp4a" || entry.len() < 28 {
            return Err(bad("the file holds no AAC audio"));
        }
        let version = u16::from_be_bytes([entry[8], entry[9]]);
        let channels = u16::from_be_bytes([entry[16], entry[17]]);
        let rate = be32(entry, 24).unwrap_or(0) >> 16;
        let skip = match version {
            1 => 16,
            2 => 36,
            _ => 0,
        };
        let object = entry
            .get(28 + skip..)
            .and_then(|b| child(b, b"esds"))
            .and_then(object_type)
            .ok_or_else(|| bad("the file holds no AAC audio"))?;
        return Ok(Info {
            rate,
            channels,
            duration_ms: duration.saturating_mul(1000) / u64::from(scale),
            object_type: object,
        });
    }
    Err(bad("the file has no sound track"))
}

#[cfg(test)]
mod tests {
    use super::super::adts::tests::{TONE, frame};
    use super::*;

    #[test]
    fn mux_round_trips_through_probe() {
        let m4a = mux(TONE, 48_000).unwrap();
        let info = probe(&m4a).unwrap();
        let stream = super::super::adts::parse(TONE, true).unwrap();
        assert_eq!(info.rate, 48_000);
        assert_eq!(info.channels, 1);
        assert_eq!(info.object_type, 2);
        assert_eq!(info.duration_ms, stream.duration_ms());
        // moov comes before mdat, and the frames are copied unchanged.
        let tags: Vec<&[u8]> = children(&m4a).into_iter().map(|(t, _)| t).collect();
        assert_eq!(tags, [b"ftyp".as_slice(), b"moov", b"mdat"]);
        let mdat = child(&m4a, b"mdat").unwrap();
        let first = stream.frames[0];
        assert_eq!(
            &mdat[..first.len],
            &TONE[first.start..first.start + first.len]
        );
        assert_eq!(
            mdat.len(),
            stream.frames.iter().map(|f| f.len).sum::<usize>()
        );
    }

    #[test]
    fn probe_refuses_other_files() {
        assert!(probe(b"").is_err());
        assert!(probe(TONE).is_err());
        let mut m4a = mux(&[frame(10), frame(12)].concat(), 64_000).unwrap();
        let at = m4a.windows(4).position(|w| w == b"mp4a").unwrap();
        m4a[at..at + 4].copy_from_slice(b"enca");
        assert!(probe(&m4a).unwrap_err().to_string().contains("DRM"));
        assert!(mux(&[], 64_000).is_err());
    }

    /// The muxed file is accepted by the system's own tools, when the
    /// machine has them (`afinfo` on macOS, `ffprobe` from FFmpeg).
    #[test]
    fn players_accept_the_file() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("tone.m4a");
        std::fs::write(&path, mux(TONE, 48_000).unwrap()).unwrap();
        let run = |cmd: &str, args: &[&str]| {
            std::process::Command::new(cmd)
                .args(args)
                .arg(&path)
                .output()
                .ok()
        };
        if let Some(out) = run("afinfo", &[]) {
            let text = String::from_utf8_lossy(&out.stdout);
            assert!(out.status.success(), "{text}");
            assert!(text.contains("aac"), "{text}");
            assert!(text.contains("1 ch,  48000 Hz"), "{text}");
            assert!(text.contains("audio packets: 95"), "{text}");
        }
        if let Some(out) = run(
            "ffprobe",
            &[
                "-v",
                "error",
                "-show_entries",
                "stream=codec_name,sample_rate,channels",
            ],
        ) {
            let text = String::from_utf8_lossy(&out.stdout);
            assert!(
                out.status.success(),
                "{}",
                String::from_utf8_lossy(&out.stderr)
            );
            assert!(text.contains("codec_name=aac"), "{text}");
            assert!(text.contains("sample_rate=48000"), "{text}");
            assert!(text.contains("channels=1"), "{text}");
            assert!(
                out.stderr.is_empty(),
                "{}",
                String::from_utf8_lossy(&out.stderr)
            );
        }
    }
}
