// SPDX-License-Identifier: GPL-3.0-or-later

//! The stack as raw frames, `#00 pc 0x1234 libinkstead_ffi.so (symbol+16)`:
//! each address relative to the binary it is in, which the report's images
//! ([`super::images`]) name with their debug ids, so a server with the kept
//! symbols turns them back. A release core is stripped, so the standard
//! backtrace of a panic would say `<unknown>` there.
//!
//! Writing goes into a fixed [`Buffer`] and calls only the unwinder and
//! `dladdr`, so the fatal-signal handler (`signals.rs`) can use it too.

use std::ffi::{c_char, c_int, c_void};

/// At most this many frames.
pub(crate) const MAX_FRAMES: usize = 64;

pub(crate) struct Buffer {
    pub(crate) bytes: [u8; 16 * 1024],
    pub(crate) len: usize,
}

impl Buffer {
    pub(crate) const fn new() -> Self {
        Buffer {
            bytes: [0; 16 * 1024],
            len: 0,
        }
    }

    pub(crate) fn push(&mut self, s: &[u8]) {
        let n = s.len().min(self.bytes.len() - self.len);
        self.bytes[self.len..self.len + n].copy_from_slice(&s[..n]);
        self.len += n;
    }

    pub(crate) fn push_decimal(&mut self, v: i64) {
        let mut digits = [0u8; 20];
        let mut i = digits.len();
        let mut v = v.unsigned_abs();
        loop {
            i -= 1;
            digits[i] = b'0' + (v % 10) as u8;
            v /= 10;
            if v == 0 {
                break;
            }
        }
        self.push(&digits[i..]);
    }

    pub(crate) fn push_hex(&mut self, v: usize) {
        let mut digits = [0u8; 16];
        let mut i = digits.len();
        let mut v = v;
        loop {
            i -= 1;
            digits[i] = b"0123456789abcdef"[v & 15];
            v >>= 4;
            if v == 0 {
                break;
            }
        }
        self.push(b"0x");
        self.push(&digits[i..]);
    }

    /// A C string, at most `max` bytes of it. (c_char is unsigned on
    /// Android's arm64 and signed elsewhere, hence the cast.)
    #[allow(clippy::unnecessary_cast)]
    pub(crate) fn push_c(&mut self, s: *const c_char, max: usize) {
        if s.is_null() {
            return;
        }
        let mut i = 0;
        // SAFETY: a NUL-terminated string from dladdr.
        while i < max && unsafe { *s.add(i) } != 0 {
            let b = unsafe { *s.add(i) } as u8;
            self.push(&[if b == b'\n' || b == b'\r' { b' ' } else { b }]);
            i += 1;
        }
    }
}

/// Writes the frames of this thread's stack into `out`, a line each.
/// Allocates nothing.
pub(crate) fn write_frames(out: &mut Buffer) {
    let mut frames = Frames { out, count: 0 };
    // SAFETY: the callback only reads the unwinder's context and writes
    // into `frames`, which outlives the call.
    unsafe { _Unwind_Backtrace(on_frame, (&raw mut frames).cast()) };
}

/// The frames of this thread's stack as lines, for the panic hook (which
/// may allocate).
pub(crate) fn frames() -> Vec<String> {
    let mut out = Box::new(Buffer::new());
    write_frames(&mut out);
    String::from_utf8_lossy(&out.bytes[..out.len])
        .lines()
        .filter(|l| !l.is_empty())
        .map(str::to_owned)
        .collect()
}

struct Frames<'a> {
    out: &'a mut Buffer,
    count: usize,
}

const URC_NO_REASON: c_int = 0;
const URC_END_OF_STACK: c_int = 5;

unsafe extern "C" {
    fn _Unwind_Backtrace(
        trace: extern "C" fn(*mut c_void, *mut c_void) -> c_int,
        arg: *mut c_void,
    ) -> c_int;
    fn _Unwind_GetIP(context: *mut c_void) -> usize;
}

extern "C" fn on_frame(context: *mut c_void, arg: *mut c_void) -> c_int {
    // SAFETY: arg is the Frames that write_frames passed.
    let frames = unsafe { &mut *(arg as *mut Frames) };
    if frames.count >= MAX_FRAMES {
        return URC_END_OF_STACK;
    }
    // SAFETY: the unwinder's own context.
    let pc = unsafe { _Unwind_GetIP(context) };
    if pc == 0 {
        return URC_NO_REASON;
    }
    let out = &mut *frames.out;
    out.push(b"#");
    if frames.count < 10 {
        out.push(b"0");
    }
    out.push_decimal(frames.count as i64);
    out.push(b" pc ");
    // SAFETY: dladdr fills `info` or returns 0.
    let mut info: libc::Dl_info = unsafe { std::mem::zeroed() };
    let found = unsafe { libc::dladdr(pc as *const c_void, &mut info) } != 0;
    if found && !info.dli_fbase.is_null() {
        out.push_hex(pc - info.dli_fbase as usize);
        out.push(b" ");
        out.push_c(file_name(info.dli_fname), 120);
        if !info.dli_sname.is_null() && !info.dli_saddr.is_null() {
            out.push(b" (");
            out.push_c(info.dli_sname, 200);
            out.push(b"+");
            out.push_decimal((pc - info.dli_saddr as usize) as i64);
            out.push(b")");
        }
    } else {
        out.push_hex(pc);
    }
    out.push(b"\n");
    frames.count += 1;
    URC_NO_REASON
}

/// The part after the last `/`: a library's name, never its folder.
pub(crate) fn file_name(path: *const c_char) -> *const c_char {
    if path.is_null() {
        return path;
    }
    let mut last = path;
    let mut i = 0;
    // SAFETY: a NUL-terminated string from dladdr.
    unsafe {
        while *path.add(i) != 0 {
            if *path.add(i) == b'/' as c_char {
                last = path.add(i + 1);
            }
            i += 1;
        }
    }
    last
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn numbers_are_written_without_allocating() {
        let mut b = Buffer::new();
        b.push_decimal(0);
        b.push(b" ");
        b.push_decimal(1_762_120_000_123);
        b.push(b" ");
        b.push_hex(0);
        b.push(b" ");
        b.push_hex(0x7f12_ab00);
        assert_eq!(&b.bytes[..b.len], b"0 1762120000123 0x0 0x7f12ab00");
        let path = c"/data/app/~~x/org.inkstead.app/lib/arm64/libinkstead_ffi.so";
        b.len = 0;
        b.push_c(file_name(path.as_ptr()), 120);
        assert_eq!(&b.bytes[..b.len], b"libinkstead_ffi.so");
    }

    #[test]
    fn the_stack_comes_as_relative_frames_with_binary_names() {
        let frames = frames();
        assert!(!frames.is_empty());
        assert!(frames[0].starts_with("#00 pc 0x"), "{frames:?}");
        assert!(frames.iter().all(|f| !f.contains('/')), "{frames:?}");
    }
}
