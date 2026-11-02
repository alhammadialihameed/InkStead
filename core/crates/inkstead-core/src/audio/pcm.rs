// SPDX-License-Identifier: GPL-3.0-or-later

//! Decoded audio in the forms the apps need, for platforms whose system
//! decoder hands over interleaved samples as they come (HarmonyOS): mono
//! 16-bit PCM at the rate the transcription core reads, and bar heights for
//! a waveform. iPad and Android have converters of their own for this.

/// Length of the stretch read for one waveform bar of a long recording.
pub const PEAK_WINDOW_US: i64 = 120_000;

/// Interleaved samples of any rate and channel count to mono signed 16-bit
/// at `out_rate`, chunk by chunk. Channels are averaged; a lower rate is
/// the mean of the samples each output sample covers, a higher one is
/// interpolated between neighbours. Each chunk holds whole frames, as a
/// decoder's output buffers do.
#[derive(Clone, Debug)]
pub struct ToMono16 {
    in_rate: u64,
    channels: usize,
    out_rate: u64,
    /// Mono frames still to drop from the start.
    skip: u64,
    /// Mono frames kept so far.
    kept: u64,
    // Lower rate: the output sample being summed.
    bucket: u64,
    sum: f64,
    count: u32,
    // Higher rate: the next output position in input frames, and the frame before.
    at: f64,
    prev: Option<f32>,
}

impl ToMono16 {
    /// `skip` mono frames at the start are dropped (decoding began before
    /// the wanted position).
    pub fn new(in_rate: u32, channels: u16, out_rate: u32, skip: u64) -> Self {
        Self {
            in_rate: u64::from(in_rate.max(1)),
            channels: usize::from(channels.max(1)),
            out_rate: u64::from(out_rate.max(1)),
            skip,
            kept: 0,
            bucket: 0,
            sum: 0.0,
            count: 0,
            at: 0.0,
            prev: None,
        }
    }

    pub fn push_i16(&mut self, interleaved: &[i16], out: &mut Vec<i16>) {
        let c = self.channels;
        for frame in interleaved.chunks_exact(c) {
            let s: f32 = frame.iter().map(|&v| f32::from(v) / 32768.0).sum::<f32>() / c as f32;
            self.push_mono(s, out);
        }
    }

    pub fn push_f32(&mut self, interleaved: &[f32], out: &mut Vec<i16>) {
        let c = self.channels;
        for frame in interleaved.chunks_exact(c) {
            let s = frame.iter().sum::<f32>() / c as f32;
            self.push_mono(s, out);
        }
    }

    /// Writes the last output sample of a lower rate, which waits for more
    /// input otherwise.
    pub fn finish(&mut self, out: &mut Vec<i16>) {
        if self.count > 0 {
            out.push(to_i16(self.sum / f64::from(self.count)));
            self.count = 0;
            self.sum = 0.0;
        }
    }

    fn push_mono(&mut self, s: f32, out: &mut Vec<i16>) {
        if self.skip > 0 {
            self.skip -= 1;
            return;
        }
        let r = self.kept;
        self.kept += 1;
        if self.in_rate >= self.out_rate {
            let bucket = r * self.out_rate / self.in_rate;
            if bucket != self.bucket && self.count > 0 {
                out.push(to_i16(self.sum / f64::from(self.count)));
                self.sum = 0.0;
                self.count = 0;
            }
            self.bucket = bucket;
            self.sum += f64::from(s);
            self.count += 1;
            return;
        }
        let step = self.in_rate as f64 / self.out_rate as f64;
        let here = r as f64;
        match self.prev {
            None => {
                while self.at <= here {
                    out.push(to_i16(f64::from(s)));
                    self.at += step;
                }
            }
            Some(p) => {
                while self.at <= here {
                    let f = self.at - (here - 1.0);
                    out.push(to_i16(f64::from(p) + f64::from(s - p) * f));
                    self.at += step;
                }
            }
        }
        self.prev = Some(s);
    }
}

fn to_i16(v: f64) -> i16 {
    (v * 32767.0).round().clamp(-32768.0, 32767.0) as i16
}

/// Raw sample bytes in one of the system's sample formats (the
/// `OH_BitsPerSample` codes: 0 U8, 1 S16LE, 2 S24LE, 3 S32LE, 4 F32LE, and
/// 6 and 9 for planar S16 and F32) as interleaved signed 16-bit samples.
/// `None` for a format not listed.
pub fn interleaved_i16(bytes: &[u8], format: i32, channels: u16) -> Option<Vec<i16>> {
    let c = usize::from(channels.max(1));
    let out = match format {
        0 => bytes.iter().map(|&b| (i16::from(b) - 128) << 8).collect(),
        1 => bytes
            .chunks_exact(2)
            .map(|b| i16::from_le_bytes([b[0], b[1]]))
            .collect(),
        2 => bytes
            .chunks_exact(3)
            .map(|b| i16::from_le_bytes([b[1], b[2]]))
            .collect(),
        3 => bytes
            .chunks_exact(4)
            .map(|b| i16::from_le_bytes([b[2], b[3]]))
            .collect(),
        4 => bytes
            .chunks_exact(4)
            .map(|b| to_i16(f64::from(f32::from_le_bytes([b[0], b[1], b[2], b[3]]))))
            .collect(),
        6 | 9 => {
            let flat = interleaved_i16(bytes, if format == 6 { 1 } else { 4 }, 1)?;
            let n = flat.len() / c;
            let mut out = Vec::with_capacity(n * c);
            for i in 0..n {
                for ch in 0..c {
                    out.push(flat[ch * n + i]);
                }
            }
            out
        }
        _ => return None,
    };
    Some(out)
}

/// Bar heights for a waveform from stretches of decoded audio. Each
/// stretch is added with its time; [`Peaks::bars`] spreads them over the
/// bars by time, so a long recording can be read at a few points only
/// (see [`Peaks::wanted`]).
#[derive(Clone, Debug, Default)]
pub struct Peaks {
    /// (time in µs, sum of squares, samples)
    parts: Vec<(i64, f64, u64)>,
}

impl Peaks {
    pub fn new() -> Self {
        Self::default()
    }

    /// Whether audio at `at_us` is worth decoding for `bars` bars over a
    /// recording of `duration_us`: the start of each bar's stretch. All of
    /// it is when the length is unknown or short.
    pub fn wanted(at_us: i64, duration_us: i64, bars: usize) -> bool {
        if duration_us <= 0 || bars == 0 || duration_us <= PEAK_WINDOW_US * bars as i64 {
            return true;
        }
        let i = (at_us.max(0) as i128 * bars as i128 / duration_us as i128) as i64;
        let start = (i as i128 * duration_us as i128 / bars as i128) as i64;
        at_us - start < PEAK_WINDOW_US
    }

    /// Adds mono samples (−1 to 1) that start at `at_us`.
    pub fn add(&mut self, at_us: i64, samples: &[f32]) {
        if samples.is_empty() {
            return;
        }
        let sum = samples.iter().map(|&s| f64::from(s) * f64::from(s)).sum();
        self.parts.push((at_us, sum, samples.len() as u64));
    }

    /// Mono samples from interleaved signed 16-bit ones.
    pub fn add_i16(&mut self, at_us: i64, interleaved: &[i16], channels: u16) {
        let c = usize::from(channels.max(1));
        let mono: Vec<f32> = interleaved
            .chunks_exact(c)
            .map(|f| f.iter().map(|&v| f32::from(v) / 32768.0).sum::<f32>() / c as f32)
            .collect();
        self.add(at_us, &mono);
    }

    /// `count` heights from 0.12 to 1, relative to the loudest bar, as the
    /// iPad draws them. `duration_us` 0 takes the length from the stretches.
    pub fn bars(&self, count: usize, duration_us: i64) -> Vec<f32> {
        if count == 0 {
            return Vec::new();
        }
        let end = if duration_us > 0 {
            duration_us
        } else {
            self.parts.iter().map(|p| p.0).max().unwrap_or(0) + 1
        };
        let mut sums = vec![0.0f64; count];
        let mut counts = vec![0u64; count];
        for &(at, sum, n) in &self.parts {
            let i = (at.clamp(0, end - 1) as i128 * count as i128 / end as i128) as usize;
            let i = i.min(count - 1);
            sums[i] += sum;
            counts[i] += n;
        }
        let rms: Vec<f64> = sums
            .iter()
            .zip(&counts)
            .map(|(&s, &n)| if n > 0 { (s / n as f64).sqrt() } else { 0.0 })
            .collect();
        let top = rms.iter().copied().fold(0.0001, f64::max);
        rms.iter()
            .map(|&v| (v / top).clamp(0.12, 1.0) as f32)
            .collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn run_i16(c: &mut ToMono16, input: &[i16], chunk: usize) -> Vec<i16> {
        let mut out = Vec::new();
        for part in input.chunks(chunk) {
            c.push_i16(part, &mut out);
        }
        c.finish(&mut out);
        out
    }

    #[test]
    fn same_rate_mono_is_unchanged() {
        let input: Vec<i16> = (0..100).map(|i| (i * 300 - 15_000) as i16).collect();
        let out = run_i16(&mut ToMono16::new(16_000, 1, 16_000, 0), &input, 7);
        assert_eq!(out.len(), input.len());
        for (a, b) in out.iter().zip(&input) {
            assert!((i32::from(*a) - i32::from(*b)).abs() <= 1, "{a} {b}");
        }
    }

    #[test]
    fn stereo_48k_to_16k_averages() {
        // Left 3000, right 1000: the mono mean is 2000 at a third of the length.
        let input: Vec<i16> = (0..4800).flat_map(|_| [3000i16, 1000]).collect();
        let out = run_i16(&mut ToMono16::new(48_000, 2, 16_000, 0), &input, 334);
        assert_eq!(out.len(), 1600);
        assert!(out.iter().all(|&v| (i32::from(v) - 2000).abs() <= 1));
    }

    #[test]
    fn odd_rates_keep_the_length() {
        // One second of 44.1 kHz is one second of 16 kHz, give or take one sample.
        let input = vec![500i16; 44_100];
        let out = run_i16(&mut ToMono16::new(44_100, 1, 16_000, 0), &input, 1024);
        assert!((out.len() as i64 - 16_000).abs() <= 1, "{}", out.len());
        let up = run_i16(
            &mut ToMono16::new(8_000, 1, 16_000, 0),
            &vec![500i16; 8_000],
            100,
        );
        assert!((up.len() as i64 - 16_000).abs() <= 2, "{}", up.len());
    }

    #[test]
    fn upsampling_interpolates() {
        let mut c = ToMono16::new(8_000, 1, 16_000, 0);
        let mut out = Vec::new();
        c.push_f32(&[0.0, 0.5, 1.0], &mut out);
        let want = [0, 8192, 16384, 24575, 32767];
        assert_eq!(out.len(), want.len());
        for (a, b) in out.iter().zip(want) {
            assert!((i32::from(*a) - b).abs() <= 2, "{out:?}");
        }
    }

    #[test]
    fn skipped_frames_are_dropped() {
        let mut input = vec![0i16; 480];
        input.extend(vec![10_000i16; 480]);
        let out = run_i16(&mut ToMono16::new(48_000, 1, 16_000, 480), &input, 64);
        assert_eq!(out.len(), 160);
        assert!(out.iter().all(|&v| (i32::from(v) - 10_000).abs() <= 1));
    }

    #[test]
    fn float_samples_are_clamped() {
        let mut out = Vec::new();
        let mut c = ToMono16::new(16_000, 1, 16_000, 0);
        c.push_f32(&[2.0, -2.0], &mut out);
        c.finish(&mut out);
        assert_eq!(out, [32767, -32768]);
    }

    #[test]
    fn sample_formats_read_as_i16() {
        assert_eq!(
            interleaved_i16(&[0, 128, 255], 0, 1).unwrap(),
            [-32768, 0, 32512]
        );
        assert_eq!(
            interleaved_i16(&[0x34, 0x12, 0xFF, 0xFF], 1, 1).unwrap(),
            [0x1234, -1]
        );
        assert_eq!(
            interleaved_i16(&[0xAA, 0x34, 0x12], 2, 1).unwrap(),
            [0x1234]
        );
        assert_eq!(
            interleaved_i16(&[0, 0, 0x34, 0x12], 3, 1).unwrap(),
            [0x1234]
        );
        let f: Vec<u8> = [0.5f32, -1.0]
            .iter()
            .flat_map(|v| v.to_le_bytes())
            .collect();
        assert_eq!(interleaved_i16(&f, 4, 1).unwrap(), [16384, -32767]);
        // Planar: all of the left channel, then all of the right.
        let planar: Vec<u8> = [1i16, 2, 3, 10, 20, 30]
            .iter()
            .flat_map(|v| v.to_le_bytes())
            .collect();
        assert_eq!(
            interleaved_i16(&planar, 6, 2).unwrap(),
            [1, 10, 2, 20, 3, 30]
        );
        assert_eq!(interleaved_i16(&[0; 4], 7, 1), None);
    }

    #[test]
    fn peaks_follow_loudness() {
        let mut p = Peaks::new();
        // Four seconds: loud, quiet, silent, half.
        for (i, level) in [1.0f32, 0.25, 0.0, 0.5].iter().enumerate() {
            p.add(i as i64 * 1_000_000, &vec![*level; 1000]);
        }
        let bars = p.bars(4, 4_000_000);
        assert_eq!(bars, [1.0, 0.25, 0.12, 0.5]);
        // Without a length the stretches set it.
        assert_eq!(p.bars(4, 0).len(), 4);
        assert!(Peaks::new().bars(3, 1_000).iter().all(|&b| b == 0.12));
    }

    #[test]
    fn long_recordings_are_read_at_points() {
        let hour = 3_600_000_000;
        assert!(Peaks::wanted(0, hour, 64));
        assert!(Peaks::wanted(PEAK_WINDOW_US - 1, hour, 64));
        assert!(!Peaks::wanted(PEAK_WINDOW_US, hour, 64));
        let second = hour / 64;
        assert!(Peaks::wanted(second + 1000, hour, 64));
        assert!(!Peaks::wanted(second - 1000, hour, 64));
        // Short or unknown length: everything.
        assert!(Peaks::wanted(4_000_000, 5_000_000, 64));
        assert!(Peaks::wanted(123, 0, 64));
    }

    #[test]
    fn interleaved_peaks_average_channels() {
        let mut p = Peaks::new();
        p.add_i16(0, &[16384, -16384, 16384, -16384], 2);
        p.add_i16(500_000, &[16384, 16384], 2);
        assert_eq!(p.bars(2, 1_000_000), [0.12, 1.0]);
    }
}
