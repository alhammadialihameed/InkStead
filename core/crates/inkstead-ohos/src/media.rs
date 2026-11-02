// SPDX-License-Identifier: GPL-3.0-or-later

//! Audio decoding with the system codecs for ArkTS, which has no decoder of
//! its own: AVSource and AVDemuxer read the container, AudioCodec decodes
//! (and, for imports, encodes AAC-LC). What the iPad does with
//! AVAudioFile and Android with MediaExtractor and MediaCodec:
//!
//! ```ts
//! core.decodeAudio(audioFile, fromMs, sampleRate, pcmFile): Promise<number>
//! core.audioPeaks(audioFile, count): Promise<number[]>
//! core.convertAudioToAac(input, output, bitrate): Promise<number>
//! ```
//!
//! Each call runs on a worker thread. The sample work (mono, the rate,
//! bar heights, ADTS headers) is in `inkstead_core::audio::pcm`; this file
//! only drives the codecs. On other targets the calls fail, so the crate
//! still builds on a desktop host.

// The free functions are called only from ArkTS.
#![cfg_attr(test, allow(dead_code))]

use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::bindgen_prelude::AsyncTask;

use crate::backup::BackupTask;

/// Writes the audio of `audio_file` from `from_ms` to `pcm_file` as mono
/// signed 16-bit little-endian PCM at `sample_rate`, the form the speech
/// core reads (`speechJobInput`). Resolves to the ms written.
#[napi]
pub fn decode_audio(
    audio_file: String,
    from_ms: i64,
    sample_rate: u32,
    pcm_file: String,
) -> AsyncTask<BackupTask<i64>> {
    BackupTask::new(move || imp::decode_to_pcm(&audio_file, from_ms.max(0), sample_rate, &pcm_file))
}

/// `count` bar heights from 0.12 to 1 for a waveform. A long recording is
/// read at `count` points, not whole.
#[napi]
pub fn audio_peaks(audio_file: String, count: u32) -> AsyncTask<BackupTask<Vec<f64>>> {
    BackupTask::new(move || imp::peaks(&audio_file, count.clamp(1, 512) as usize))
}

/// Decodes `input` (any format the system reads: MP3, WAV, FLAC, Ogg,
/// Opus, AMR, AAC…) and writes it to `output` as mono 48 kHz AAC-LC with
/// ADTS headers at `bitrate` bit/s, which `importRecording` takes.
/// Resolves to the duration in ms.
#[napi]
pub fn convert_audio_to_aac(
    input: String,
    output: String,
    bitrate: u32,
) -> AsyncTask<BackupTask<i64>> {
    BackupTask::new(move || imp::convert(&input, &output, bitrate))
}

fn unreadable(path: &str, message: impl Into<String>) -> core::Error {
    core::Error::Format {
        path: path.into(),
        message: message.into(),
    }
}

#[cfg(not(target_env = "ohos"))]
mod imp {
    use super::{core, unreadable};

    const NONE: &str = "no system audio codecs on this platform";

    pub fn decode_to_pcm(path: &str, _: i64, _: u32, _: &str) -> core::Result<i64> {
        Err(unreadable(path, NONE))
    }

    pub fn peaks(path: &str, _: usize) -> core::Result<Vec<f64>> {
        Err(unreadable(path, NONE))
    }

    pub fn convert(path: &str, _: &str, _: u32) -> core::Result<i64> {
        Err(unreadable(path, NONE))
    }
}

#[cfg(target_env = "ohos")]
mod imp {
    use std::collections::VecDeque;
    use std::ffi::{CStr, CString, c_char, c_void};
    use std::fs::File;
    use std::io::{BufWriter, Write};
    use std::os::fd::AsRawFd;
    use std::ptr;
    use std::sync::{Arc, Condvar, Mutex};
    use std::time::Duration;

    use inkstead_core::audio::{adts, pcm};

    use super::{core, unreadable};

    #[allow(non_camel_case_types)]
    mod ffi {
        use std::ffi::{c_char, c_void};

        pub type OH_AVCodec = c_void;
        pub type OH_AVFormat = c_void;
        pub type OH_AVBuffer = c_void;
        pub type OH_AVSource = c_void;
        pub type OH_AVDemuxer = c_void;

        pub const AV_ERR_OK: i32 = 0;
        pub const FLAG_EOS: u32 = 1 << 0;
        pub const FLAG_CODEC_DATA: u32 = 1 << 3;
        pub const MEDIA_TYPE_AUD: i32 = 0;
        pub const SEEK_MODE_PREVIOUS_SYNC: i32 = 1;
        pub const SAMPLE_S16LE: i32 = 1;
        pub const SAMPLE_F32LE: i32 = 4;
        pub const CH_LAYOUT_MONO: i64 = 1 << 2;

        #[repr(C)]
        #[derive(Clone, Copy, Default)]
        pub struct OH_AVCodecBufferAttr {
            pub pts: i64,
            pub size: i32,
            pub offset: i32,
            pub flags: u32,
        }

        #[repr(C)]
        pub struct OH_AVCodecCallback {
            pub on_error: extern "C" fn(*mut OH_AVCodec, i32, *mut c_void),
            pub on_stream_changed: extern "C" fn(*mut OH_AVCodec, *mut OH_AVFormat, *mut c_void),
            pub on_need_input: extern "C" fn(*mut OH_AVCodec, u32, *mut OH_AVBuffer, *mut c_void),
            pub on_new_output: extern "C" fn(*mut OH_AVCodec, u32, *mut OH_AVBuffer, *mut c_void),
        }

        #[link(name = "native_media_codecbase")]
        unsafe extern "C" {
            pub static OH_AVCODEC_MIMETYPE_AUDIO_AAC: *const c_char;
            pub static OH_AVCODEC_MIMETYPE_AUDIO_RAW: *const c_char;
            pub static OH_MD_KEY_TRACK_COUNT: *const c_char;
            pub static OH_MD_KEY_TRACK_TYPE: *const c_char;
            pub static OH_MD_KEY_CODEC_MIME: *const c_char;
            pub static OH_MD_KEY_DURATION: *const c_char;
            pub static OH_MD_KEY_BITRATE: *const c_char;
            pub static OH_MD_KEY_AUD_SAMPLE_RATE: *const c_char;
            pub static OH_MD_KEY_AUD_CHANNEL_COUNT: *const c_char;
            pub static OH_MD_KEY_AUDIO_SAMPLE_FORMAT: *const c_char;
            pub static OH_MD_KEY_CHANNEL_LAYOUT: *const c_char;
            pub static OH_MD_KEY_MAX_INPUT_SIZE: *const c_char;
        }

        #[link(name = "native_media_core")]
        unsafe extern "C" {
            pub fn OH_AVFormat_Create() -> *mut OH_AVFormat;
            pub fn OH_AVFormat_Destroy(format: *mut OH_AVFormat);
            pub fn OH_AVFormat_GetIntValue(
                f: *mut OH_AVFormat,
                key: *const c_char,
                out: *mut i32,
            ) -> bool;
            pub fn OH_AVFormat_GetLongValue(
                f: *mut OH_AVFormat,
                key: *const c_char,
                out: *mut i64,
            ) -> bool;
            pub fn OH_AVFormat_GetStringValue(
                f: *mut OH_AVFormat,
                key: *const c_char,
                out: *mut *const c_char,
            ) -> bool;
            pub fn OH_AVFormat_SetIntValue(f: *mut OH_AVFormat, key: *const c_char, v: i32)
            -> bool;
            pub fn OH_AVFormat_SetLongValue(
                f: *mut OH_AVFormat,
                key: *const c_char,
                v: i64,
            ) -> bool;
            pub fn OH_AVBuffer_Create(capacity: i32) -> *mut OH_AVBuffer;
            pub fn OH_AVBuffer_Destroy(buffer: *mut OH_AVBuffer) -> i32;
            pub fn OH_AVBuffer_GetAddr(buffer: *mut OH_AVBuffer) -> *mut u8;
            pub fn OH_AVBuffer_GetCapacity(buffer: *mut OH_AVBuffer) -> i32;
            pub fn OH_AVBuffer_GetBufferAttr(
                buffer: *mut OH_AVBuffer,
                attr: *mut OH_AVCodecBufferAttr,
            ) -> i32;
            pub fn OH_AVBuffer_SetBufferAttr(
                buffer: *mut OH_AVBuffer,
                attr: *const OH_AVCodecBufferAttr,
            ) -> i32;
        }

        #[link(name = "native_media_acodec")]
        unsafe extern "C" {
            pub fn OH_AudioCodec_CreateByMime(
                mime: *const c_char,
                encoder: bool,
            ) -> *mut OH_AVCodec;
            pub fn OH_AudioCodec_Destroy(codec: *mut OH_AVCodec) -> i32;
            pub fn OH_AudioCodec_RegisterCallback(
                codec: *mut OH_AVCodec,
                callback: OH_AVCodecCallback,
                user: *mut c_void,
            ) -> i32;
            pub fn OH_AudioCodec_Configure(
                codec: *mut OH_AVCodec,
                format: *const OH_AVFormat,
            ) -> i32;
            pub fn OH_AudioCodec_Prepare(codec: *mut OH_AVCodec) -> i32;
            pub fn OH_AudioCodec_Start(codec: *mut OH_AVCodec) -> i32;
            pub fn OH_AudioCodec_Stop(codec: *mut OH_AVCodec) -> i32;
            pub fn OH_AudioCodec_PushInputBuffer(codec: *mut OH_AVCodec, index: u32) -> i32;
            pub fn OH_AudioCodec_FreeOutputBuffer(codec: *mut OH_AVCodec, index: u32) -> i32;
            pub fn OH_AudioCodec_GetOutputDescription(codec: *mut OH_AVCodec) -> *mut OH_AVFormat;
        }

        #[link(name = "native_media_avsource")]
        unsafe extern "C" {
            pub fn OH_AVSource_CreateWithFD(fd: i32, offset: i64, size: i64) -> *mut OH_AVSource;
            pub fn OH_AVSource_Destroy(source: *mut OH_AVSource) -> i32;
            pub fn OH_AVSource_GetSourceFormat(source: *mut OH_AVSource) -> *mut OH_AVFormat;
            pub fn OH_AVSource_GetTrackFormat(
                source: *mut OH_AVSource,
                track: u32,
            ) -> *mut OH_AVFormat;
        }

        #[link(name = "native_media_avdemuxer")]
        unsafe extern "C" {
            pub fn OH_AVDemuxer_CreateWithSource(source: *mut OH_AVSource) -> *mut OH_AVDemuxer;
            pub fn OH_AVDemuxer_Destroy(demuxer: *mut OH_AVDemuxer) -> i32;
            pub fn OH_AVDemuxer_SelectTrackByID(demuxer: *mut OH_AVDemuxer, track: u32) -> i32;
            pub fn OH_AVDemuxer_ReadSampleBuffer(
                demuxer: *mut OH_AVDemuxer,
                track: u32,
                sample: *mut OH_AVBuffer,
            ) -> i32;
            pub fn OH_AVDemuxer_SeekToTime(demuxer: *mut OH_AVDemuxer, ms: i64, mode: i32) -> i32;
        }
    }

    /// How long a codec may stay silent before the call gives up.
    const STALL: Duration = Duration::from_secs(10);
    /// The rate and channels of imported audio, as the recorder writes it.
    const IMPORT_RATE: u32 = 48_000;
    /// Samples per AAC-LC frame, the size of each encoder input.
    const AAC_FRAME: usize = 1024;

    type Res<T> = std::result::Result<T, String>;

    /// An `OH_AVFormat` this side owns.
    struct Format(*mut ffi::OH_AVFormat);

    impl Format {
        fn new() -> Res<Self> {
            Self::owned(unsafe { ffi::OH_AVFormat_Create() }).ok_or_else(|| "no format".into())
        }

        fn owned(raw: *mut ffi::OH_AVFormat) -> Option<Self> {
            (!raw.is_null()).then_some(Self(raw))
        }

        fn int(&self, k: *const c_char) -> Option<i32> {
            let mut v = 0;
            unsafe { ffi::OH_AVFormat_GetIntValue(self.0, k, &mut v) }.then_some(v)
        }

        fn long(&self, k: *const c_char) -> Option<i64> {
            let mut v = 0;
            unsafe { ffi::OH_AVFormat_GetLongValue(self.0, k, &mut v) }.then_some(v)
        }

        fn string(&self, k: *const c_char) -> Option<String> {
            let mut v: *const c_char = ptr::null();
            if !unsafe { ffi::OH_AVFormat_GetStringValue(self.0, k, &mut v) } || v.is_null() {
                return None;
            }
            Some(unsafe { CStr::from_ptr(v) }.to_string_lossy().into_owned())
        }

        fn set_int(&self, k: *const c_char, v: i32) {
            unsafe { ffi::OH_AVFormat_SetIntValue(self.0, k, v) };
        }

        fn set_long(&self, k: *const c_char, v: i64) {
            unsafe { ffi::OH_AVFormat_SetLongValue(self.0, k, v) };
        }
    }

    impl Drop for Format {
        fn drop(&mut self) {
            unsafe { ffi::OH_AVFormat_Destroy(self.0) };
        }
    }

    fn check(code: i32, what: &str) -> Res<()> {
        if code == ffi::AV_ERR_OK {
            Ok(())
        } else {
            Err(format!("{what} failed ({code})"))
        }
    }

    fn attr_of(buffer: *mut ffi::OH_AVBuffer) -> ffi::OH_AVCodecBufferAttr {
        let mut a = ffi::OH_AVCodecBufferAttr::default();
        unsafe { ffi::OH_AVBuffer_GetBufferAttr(buffer, &mut a) };
        a
    }

    fn bytes_of(buffer: *mut ffi::OH_AVBuffer, a: &ffi::OH_AVCodecBufferAttr) -> &[u8] {
        let addr = unsafe { ffi::OH_AVBuffer_GetAddr(buffer) };
        if addr.is_null() || a.size <= 0 {
            return &[];
        }
        unsafe { std::slice::from_raw_parts(addr.add(a.offset.max(0) as usize), a.size as usize) }
    }

    // A codec's buffers arrive on its own threads; the caller's thread
    // waits for them here.

    struct Slot(u32, *mut ffi::OH_AVBuffer);

    // The buffer belongs to the codec until it is pushed or freed, which
    // only the waiting thread does.
    unsafe impl Send for Slot {}

    #[derive(Default)]
    struct Slots {
        inputs: VecDeque<Slot>,
        outputs: VecDeque<Slot>,
        error: Option<i32>,
    }

    #[derive(Default)]
    struct Hub {
        slots: Mutex<Slots>,
        ready: Condvar,
    }

    impl Hub {
        fn with(user: *mut c_void, f: impl FnOnce(&mut Slots)) {
            // `user` is the Arc<Hub> the codec holds until it is destroyed.
            let hub = unsafe { &*(user as *const Hub) };
            if let Ok(mut s) = hub.slots.lock() {
                f(&mut s);
            }
            hub.ready.notify_all();
        }

        /// Waits until `wanted` holds or the codec failed.
        fn wait(
            &self,
            mut wanted: impl FnMut(&Slots) -> bool,
        ) -> Res<std::sync::MutexGuard<'_, Slots>> {
            let guard = self.slots.lock().map_err(|_| "codec state lost")?;
            let (guard, timeout) = self
                .ready
                .wait_timeout_while(guard, STALL, |s| s.error.is_none() && !wanted(s))
                .map_err(|_| "codec state lost")?;
            if let Some(code) = guard.error {
                return Err(format!("the system codec failed ({code})"));
            }
            if timeout.timed_out() {
                return Err("the system codec stopped answering".into());
            }
            Ok(guard)
        }
    }

    extern "C" fn on_error(_: *mut ffi::OH_AVCodec, code: i32, user: *mut c_void) {
        Hub::with(user, |s| s.error = Some(code));
    }

    extern "C" fn on_stream_changed(
        _: *mut ffi::OH_AVCodec,
        _: *mut ffi::OH_AVFormat,
        _: *mut c_void,
    ) {
        // The output description is read with each output buffer.
    }

    extern "C" fn on_need_input(
        _: *mut ffi::OH_AVCodec,
        i: u32,
        b: *mut ffi::OH_AVBuffer,
        user: *mut c_void,
    ) {
        Hub::with(user, |s| s.inputs.push_back(Slot(i, b)));
    }

    extern "C" fn on_new_output(
        _: *mut ffi::OH_AVCodec,
        i: u32,
        b: *mut ffi::OH_AVBuffer,
        user: *mut c_void,
    ) {
        Hub::with(user, |s| s.outputs.push_back(Slot(i, b)));
    }

    /// A started decoder or encoder, stopped and destroyed on drop.
    struct Codec {
        raw: *mut ffi::OH_AVCodec,
        hub: Arc<Hub>,
    }

    impl Codec {
        fn start(mime: &str, encoder: bool, format: &Format) -> Res<Self> {
            let name = CString::new(mime).map_err(|_| "bad mime type")?;
            let raw = unsafe { ffi::OH_AudioCodec_CreateByMime(name.as_ptr(), encoder) };
            if raw.is_null() {
                return Err(format!(
                    "no system {} for {mime}",
                    if encoder { "encoder" } else { "decoder" }
                ));
            }
            let codec = Self {
                raw,
                hub: Arc::new(Hub::default()),
            };
            let callback = ffi::OH_AVCodecCallback {
                on_error,
                on_stream_changed,
                on_need_input,
                on_new_output,
            };
            let user = Arc::as_ptr(&codec.hub) as *mut c_void;
            check(
                unsafe { ffi::OH_AudioCodec_RegisterCallback(raw, callback, user) },
                "codec callback",
            )?;
            check(
                unsafe { ffi::OH_AudioCodec_Configure(raw, format.0) },
                "codec configure",
            )?;
            check(unsafe { ffi::OH_AudioCodec_Prepare(raw) }, "codec prepare")?;
            check(unsafe { ffi::OH_AudioCodec_Start(raw) }, "codec start")?;
            Ok(codec)
        }

        fn push(&self, slot: &Slot, a: &ffi::OH_AVCodecBufferAttr) -> Res<()> {
            unsafe { ffi::OH_AVBuffer_SetBufferAttr(slot.1, a) };
            check(
                unsafe { ffi::OH_AudioCodec_PushInputBuffer(self.raw, slot.0) },
                "codec input",
            )
        }

        fn free(&self, slot: &Slot) {
            unsafe { ffi::OH_AudioCodec_FreeOutputBuffer(self.raw, slot.0) };
        }

        /// Sample rate, channels and sample format of the output.
        fn output(&self) -> (u32, u16, i32) {
            let f = Format::owned(unsafe { ffi::OH_AudioCodec_GetOutputDescription(self.raw) });
            let get = |k| f.as_ref().and_then(|f| f.int(k));
            unsafe {
                (
                    get(ffi::OH_MD_KEY_AUD_SAMPLE_RATE).unwrap_or(0).max(0) as u32,
                    get(ffi::OH_MD_KEY_AUD_CHANNEL_COUNT)
                        .unwrap_or(1)
                        .clamp(1, 16) as u16,
                    get(ffi::OH_MD_KEY_AUDIO_SAMPLE_FORMAT).unwrap_or(ffi::SAMPLE_S16LE),
                )
            }
        }
    }

    impl Drop for Codec {
        fn drop(&mut self) {
            unsafe {
                ffi::OH_AudioCodec_Stop(self.raw);
                ffi::OH_AudioCodec_Destroy(self.raw);
            }
        }
    }

    /// The first audio track of a file, ready to read from.
    struct Track {
        _file: File,
        source: *mut ffi::OH_AVSource,
        demuxer: *mut ffi::OH_AVDemuxer,
        index: u32,
        format: Format,
        mime: String,
        duration_us: i64,
    }

    impl Track {
        fn open(path: &str, from_ms: i64) -> Res<Self> {
            let file = File::open(path).map_err(|e| e.to_string())?;
            let size = file.metadata().map_err(|e| e.to_string())?.len() as i64;
            let source = unsafe { ffi::OH_AVSource_CreateWithFD(file.as_raw_fd(), 0, size) };
            if source.is_null() {
                return Err("not a container the system reads".into());
            }
            // From here `Drop` cleans up.
            let mut track = Self {
                _file: file,
                source,
                demuxer: ptr::null_mut(),
                index: 0,
                format: Format::new()?,
                mime: String::new(),
                duration_us: 0,
            };
            let whole = Format::owned(unsafe { ffi::OH_AVSource_GetSourceFormat(source) })
                .ok_or("no source format")?;
            let count = unsafe { whole.int(ffi::OH_MD_KEY_TRACK_COUNT) }
                .unwrap_or(0)
                .max(0) as u32;
            track.duration_us = unsafe { whole.long(ffi::OH_MD_KEY_DURATION) }.unwrap_or(0);
            let mut found = None;
            for i in 0..count {
                let Some(f) = Format::owned(unsafe { ffi::OH_AVSource_GetTrackFormat(source, i) })
                else {
                    continue;
                };
                if unsafe { f.int(ffi::OH_MD_KEY_TRACK_TYPE) } == Some(ffi::MEDIA_TYPE_AUD) {
                    found = Some((i, f));
                    break;
                }
            }
            let (index, format) = found.ok_or("no audio track")?;
            track.mime =
                unsafe { format.string(ffi::OH_MD_KEY_CODEC_MIME) }.ok_or("no codec type")?;
            track.index = index;
            track.format = format;
            track.demuxer = unsafe { ffi::OH_AVDemuxer_CreateWithSource(source) };
            if track.demuxer.is_null() {
                return Err("no demuxer".into());
            }
            check(
                unsafe { ffi::OH_AVDemuxer_SelectTrackByID(track.demuxer, index) },
                "select track",
            )?;
            if from_ms > 0 {
                check(
                    unsafe {
                        ffi::OH_AVDemuxer_SeekToTime(
                            track.demuxer,
                            from_ms,
                            ffi::SEEK_MODE_PREVIOUS_SYNC,
                        )
                    },
                    "seek",
                )?;
            }
            Ok(track)
        }

        fn is_raw(&self) -> bool {
            let raw = unsafe { CStr::from_ptr(ffi::OH_AVCODEC_MIMETYPE_AUDIO_RAW) };
            self.mime.as_bytes() == raw.to_bytes()
        }

        /// Reads the next sample into `buffer`; false at the end.
        fn read(&self, buffer: *mut ffi::OH_AVBuffer) -> Res<(bool, ffi::OH_AVCodecBufferAttr)> {
            check(
                unsafe { ffi::OH_AVDemuxer_ReadSampleBuffer(self.demuxer, self.index, buffer) },
                "read sample",
            )?;
            let a = attr_of(buffer);
            Ok((a.flags & ffi::FLAG_EOS == 0, a))
        }
    }

    impl Drop for Track {
        fn drop(&mut self) {
            unsafe {
                if !self.demuxer.is_null() {
                    ffi::OH_AVDemuxer_Destroy(self.demuxer);
                }
                ffi::OH_AVSource_Destroy(self.source);
            }
        }
    }

    /// Decoded audio as it comes: its time, interleaved samples, rate and channels.
    type Sink<'a> = dyn FnMut(i64, &[i16], u32, u16) -> Res<()> + 'a;

    /// Decodes the audio track of `path` from `from_ms`. Only samples for
    /// which `wanted(pts)` holds go to the decoder.
    fn decode_each(
        path: &str,
        from_ms: i64,
        wanted: &dyn Fn(i64, i64) -> bool,
        sink: &mut Sink<'_>,
    ) -> Res<i64> {
        let track = Track::open(path, from_ms)?;
        if track.is_raw() {
            read_raw(&track, wanted, sink)?;
            return Ok(track.duration_us);
        }
        unsafe {
            track
                .format
                .set_int(ffi::OH_MD_KEY_AUDIO_SAMPLE_FORMAT, ffi::SAMPLE_S16LE)
        };
        let codec = Codec::start(&track.mime, false, &track.format)?;
        let mut input_done = false;
        loop {
            let (inputs, outputs) = {
                let mut s = codec
                    .hub
                    .wait(|s| !s.outputs.is_empty() || (!input_done && !s.inputs.is_empty()))?;
                let inputs: Vec<Slot> = if input_done {
                    Vec::new()
                } else {
                    s.inputs.drain(..).collect()
                };
                (inputs, s.outputs.drain(..).collect::<Vec<Slot>>())
            };
            for slot in &outputs {
                let a = attr_of(slot.1);
                let result = if a.size > 0 {
                    let (rate, channels, format) = codec.output();
                    match pcm::interleaved_i16(bytes_of(slot.1, &a), format, channels) {
                        Some(samples) => sink(a.pts, &samples, rate, channels),
                        None => Err(format!("sample format {format}")),
                    }
                } else {
                    Ok(())
                };
                codec.free(slot);
                result?;
                if a.flags & ffi::FLAG_EOS != 0 {
                    return Ok(track.duration_us);
                }
            }
            for slot in &inputs {
                // Skip what is not wanted; the codec buffer is read into again.
                let (more, mut a) = loop {
                    let (more, a) = track.read(slot.1)?;
                    if !more || wanted(a.pts, track.duration_us) {
                        break (more, a);
                    }
                };
                if !more {
                    a = ffi::OH_AVCodecBufferAttr {
                        pts: a.pts,
                        size: 0,
                        offset: 0,
                        flags: ffi::FLAG_EOS,
                    };
                    input_done = true;
                }
                codec.push(slot, &a)?;
                if input_done {
                    break;
                }
            }
        }
    }

    /// PCM tracks (WAV) need no decoder: the samples are read as they are.
    fn read_raw(track: &Track, wanted: &dyn Fn(i64, i64) -> bool, sink: &mut Sink<'_>) -> Res<()> {
        let f = &track.format;
        let rate = unsafe { f.int(ffi::OH_MD_KEY_AUD_SAMPLE_RATE) }
            .unwrap_or(0)
            .max(0) as u32;
        let channels = unsafe { f.int(ffi::OH_MD_KEY_AUD_CHANNEL_COUNT) }
            .unwrap_or(1)
            .clamp(1, 16) as u16;
        let format =
            unsafe { f.int(ffi::OH_MD_KEY_AUDIO_SAMPLE_FORMAT) }.unwrap_or(ffi::SAMPLE_S16LE);
        let capacity = unsafe { f.int(ffi::OH_MD_KEY_MAX_INPUT_SIZE) }
            .unwrap_or(0)
            .max(1 << 20);
        let buffer = unsafe { ffi::OH_AVBuffer_Create(capacity) };
        if buffer.is_null() {
            return Err("no buffer".into());
        }
        let result = (|| {
            loop {
                let (more, a) = track.read(buffer)?;
                if !more {
                    break;
                }
                if !wanted(a.pts, track.duration_us) {
                    continue;
                }
                let samples = pcm::interleaved_i16(bytes_of(buffer, &a), format, channels)
                    .ok_or_else(|| format!("sample format {format}"))?;
                sink(a.pts, &samples, rate, channels)?;
            }
            Ok(())
        })();
        unsafe { ffi::OH_AVBuffer_Destroy(buffer) };
        result
    }

    fn all(_: i64, _: i64) -> bool {
        true
    }

    /// Mono at `rate`, starting at `from_us`, from decoded chunks.
    struct Mono {
        rate: u32,
        from_us: i64,
        convert: Option<pcm::ToMono16>,
        out: Vec<i16>,
    }

    impl Mono {
        fn new(rate: u32, from_us: i64) -> Self {
            Self {
                rate,
                from_us,
                convert: None,
                out: Vec::new(),
            }
        }

        /// Converts a chunk; the result is in `self.out`.
        fn push(&mut self, pts: i64, samples: &[i16], rate: u32, channels: u16) -> Res<()> {
            if rate == 0 {
                return Err("no sample rate".into());
            }
            let (from_us, to) = (self.from_us, self.rate);
            let c = self.convert.get_or_insert_with(|| {
                // Decoding starts at the sync sample before the wanted time.
                let skip = (from_us - pts).max(0) as u128 * u128::from(rate) / 1_000_000;
                pcm::ToMono16::new(rate, channels, to, skip as u64)
            });
            self.out.clear();
            c.push_i16(samples, &mut self.out);
            Ok(())
        }

        fn finish(&mut self) {
            self.out.clear();
            if let Some(c) = self.convert.as_mut() {
                c.finish(&mut self.out);
            }
        }
    }

    fn write_i16(w: &mut impl Write, samples: &[i16]) -> Res<()> {
        let bytes: Vec<u8> = samples.iter().flat_map(|s| s.to_le_bytes()).collect();
        w.write_all(&bytes).map_err(|e| e.to_string())
    }

    pub fn decode_to_pcm(path: &str, from_ms: i64, rate: u32, pcm_file: &str) -> core::Result<i64> {
        let rate = if rate == 0 { 16_000 } else { rate };
        let run = || -> Res<i64> {
            let mut out = BufWriter::new(File::create(pcm_file).map_err(|e| e.to_string())?);
            let mut mono = Mono::new(rate, from_ms * 1000);
            let mut written: u64 = 0;
            decode_each(path, from_ms, &all, &mut |pts, samples, r, c| {
                mono.push(pts, samples, r, c)?;
                written += mono.out.len() as u64;
                write_i16(&mut out, &mono.out)
            })?;
            mono.finish();
            written += mono.out.len() as u64;
            write_i16(&mut out, &mono.out)?;
            out.flush().map_err(|e| e.to_string())?;
            Ok((written * 1000 / u64::from(rate)) as i64)
        };
        run().map_err(|m| unreadable(path, m))
    }

    pub fn peaks(path: &str, count: usize) -> core::Result<Vec<f64>> {
        let mut peaks = pcm::Peaks::new();
        let wanted = move |pts: i64, duration: i64| pcm::Peaks::wanted(pts, duration, count);
        let duration = decode_each(path, 0, &wanted, &mut |pts, samples, _, c| {
            peaks.add_i16(pts, samples, c);
            Ok(())
        })
        .map_err(|m| unreadable(path, m))?;
        Ok(peaks
            .bars(count, duration)
            .into_iter()
            .map(f64::from)
            .collect())
    }

    /// The AAC-LC encoder and the ADTS file it writes.
    struct Encoder {
        codec: Codec,
        out: BufWriter<File>,
        pending: Vec<f32>,
        samples: u64,
        input_done: bool,
    }

    impl Encoder {
        fn new(output: &str, bitrate: u32) -> Res<Self> {
            let format = Format::new()?;
            unsafe {
                format.set_int(ffi::OH_MD_KEY_AUD_SAMPLE_RATE, IMPORT_RATE as i32);
                format.set_int(ffi::OH_MD_KEY_AUD_CHANNEL_COUNT, 1);
                format.set_int(ffi::OH_MD_KEY_AUDIO_SAMPLE_FORMAT, ffi::SAMPLE_F32LE);
                format.set_long(ffi::OH_MD_KEY_CHANNEL_LAYOUT, ffi::CH_LAYOUT_MONO);
                format.set_long(
                    ffi::OH_MD_KEY_BITRATE,
                    i64::from(bitrate.clamp(16_000, 320_000)),
                );
            }
            let mime = unsafe { CStr::from_ptr(ffi::OH_AVCODEC_MIMETYPE_AUDIO_AAC) }
                .to_string_lossy()
                .into_owned();
            Ok(Self {
                codec: Codec::start(&mime, true, &format)?,
                out: BufWriter::new(File::create(output).map_err(|e| e.to_string())?),
                pending: Vec::new(),
                samples: 0,
                input_done: false,
            })
        }

        fn feed(&mut self, samples: &[i16]) -> Res<()> {
            self.pending
                .extend(samples.iter().map(|&s| f32::from(s) / 32768.0));
            while self.pending.len() >= AAC_FRAME {
                self.put(false)?;
            }
            Ok(())
        }

        /// Writes what the encoder has, then gives it one frame (or the end).
        fn put(&mut self, end: bool) -> Res<()> {
            loop {
                let (input, outputs) = {
                    let mut s = self
                        .codec
                        .hub
                        .wait(|s| !s.outputs.is_empty() || !s.inputs.is_empty())?;
                    (
                        s.inputs.pop_front(),
                        s.outputs.drain(..).collect::<Vec<Slot>>(),
                    )
                };
                let finished = self.write(&outputs)?;
                let Some(slot) = input else {
                    if finished {
                        return Ok(());
                    }
                    continue;
                };
                let n = self.pending.len().min(AAC_FRAME);
                let mut a = ffi::OH_AVCodecBufferAttr {
                    pts: (self.samples * 1_000_000 / u64::from(IMPORT_RATE)) as i64,
                    ..Default::default()
                };
                if end && n == 0 {
                    a.flags = ffi::FLAG_EOS;
                } else {
                    let addr = unsafe { ffi::OH_AVBuffer_GetAddr(slot.1) };
                    let cap = unsafe { ffi::OH_AVBuffer_GetCapacity(slot.1) }.max(0) as usize;
                    let bytes = AAC_FRAME * 4;
                    if addr.is_null() || cap < bytes {
                        return Err("encoder input too small".into());
                    }
                    // A short last frame is filled with silence.
                    let mut frame = [0f32; AAC_FRAME];
                    frame[..n].copy_from_slice(&self.pending[..n]);
                    let raw: Vec<u8> = frame.iter().flat_map(|v| v.to_le_bytes()).collect();
                    unsafe { ptr::copy_nonoverlapping(raw.as_ptr(), addr, bytes) };
                    a.size = bytes as i32;
                    self.pending.drain(..n);
                    self.samples += n as u64;
                }
                self.codec.push(&slot, &a)?;
                if a.flags & ffi::FLAG_EOS != 0 {
                    self.input_done = true;
                }
                return Ok(());
            }
        }

        /// Writes encoded frames with ADTS headers; true after the last one.
        fn write(&mut self, outputs: &[Slot]) -> Res<bool> {
            let mut finished = false;
            for slot in outputs {
                let a = attr_of(slot.1);
                let frame = bytes_of(slot.1, &a);
                let result = if a.flags & ffi::FLAG_CODEC_DATA != 0 || frame.is_empty() {
                    Ok(())
                } else if adts::looks_like_adts(frame) {
                    self.out.write_all(frame).map_err(|e| e.to_string())
                } else {
                    match adts::header_for(IMPORT_RATE, 1, frame.len()) {
                        Some(h) => self
                            .out
                            .write_all(&h)
                            .and_then(|_| self.out.write_all(frame))
                            .map_err(|e| e.to_string()),
                        None => Err("AAC frame too long".into()),
                    }
                };
                self.codec.free(slot);
                result?;
                finished |= a.flags & ffi::FLAG_EOS != 0;
            }
            Ok(finished)
        }

        fn finish(mut self) -> Res<u64> {
            while !self.pending.is_empty() {
                self.put(true)?;
            }
            if !self.input_done {
                self.put(true)?;
            }
            loop {
                let outputs = {
                    let mut s = self.codec.hub.wait(|s| !s.outputs.is_empty())?;
                    s.outputs.drain(..).collect::<Vec<Slot>>()
                };
                if self.write(&outputs)? {
                    break;
                }
            }
            self.out.flush().map_err(|e| e.to_string())?;
            Ok(self.samples * 1000 / u64::from(IMPORT_RATE))
        }
    }

    pub fn convert(input: &str, output: &str, bitrate: u32) -> core::Result<i64> {
        let run = || -> Res<i64> {
            let mut encoder = Encoder::new(output, bitrate)?;
            let mut mono = Mono::new(IMPORT_RATE, 0);
            decode_each(input, 0, &all, &mut |pts, samples, r, c| {
                mono.push(pts, samples, r, c)?;
                encoder.feed(&mono.out)
            })?;
            mono.finish();
            encoder.feed(&mono.out)?;
            Ok(encoder.finish()? as i64)
        };
        run().map_err(|m| {
            let _ = std::fs::remove_file(output);
            unreadable(input, m)
        })
    }
}
