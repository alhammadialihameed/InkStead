// SPDX-License-Identifier: GPL-3.0-or-later

//! One-line sync diagnostics in the platform log, so live sync can be
//! timed on devices: when a local change was sealed and sent, and when a
//! change from another device arrived and was applied. See
//! `docs/formats/sync-client.md` (Diagnostics).
//!
//! - Android: logcat, tag `InksteadSync`, level INFO.
//! - iOS: the unified log through `syslog` (level "Default"), process
//!   `Inkstead`, every line starting with `InksteadSync`.
//! - HarmonyOS: hilog, domain 0x4953, tag `InksteadSync`, level INFO.
//! - Elsewhere (tests, desktop): standard error, only when the environment
//!   variable `INKSTEAD_SYNC_LOG` is set.
//!
//! Lines hold no content and no names: document ids, message ids (the
//! sending device's first key bytes and its `client_msg_id`, the same on
//! both devices) and Unix times in ms.

use std::collections::BTreeMap;
use std::fmt::Display;
use std::io::Write as _;
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, Ordering};

use crate::ids::DeviceId;
use crate::util::now_ms;

/// The tag (Android, HarmonyOS) and line prefix (iOS, stderr).
pub(crate) const TAG: &str = "InksteadSync";

#[derive(Default)]
struct Capture {
    lines: Vec<String>,
    triggers: BTreeMap<DeviceId, Vec<&'static str>>,
}

static CAPTURE: Mutex<Option<Capture>> = Mutex::new(None);
static CAPTURING: AtomicBool = AtomicBool::new(false);

/// A buffered sync trace. Flush to stderr on the integration test's thread.
#[doc(hidden)]
pub struct SyncTraceCapture {
    _private: (),
}

#[doc(hidden)]
pub fn capture_trace_for_test() -> Option<SyncTraceCapture> {
    if std::env::var_os("INKSTEAD_SYNC_LOG").is_none_or(|v| v == "0") {
        return None;
    }
    let mut slot = CAPTURE.lock().unwrap_or_else(|e| e.into_inner());
    assert!(slot.is_none(), "only one test can capture sync at a time");
    *slot = Some(Capture::default());
    CAPTURING.store(true, Ordering::Relaxed);
    Some(SyncTraceCapture { _private: () })
}

impl SyncTraceCapture {
    pub fn event(&self, name: &str, fields: impl Display) {
        captured_event(name, fields);
    }
}

impl Drop for SyncTraceCapture {
    fn drop(&mut self) {
        let capture = {
            let mut slot = CAPTURE.lock().unwrap_or_else(|e| e.into_inner());
            CAPTURING.store(false, Ordering::Relaxed);
            slot.take()
        };
        if let Some(capture) = capture {
            // Write directly so libtest shows the trace even when the test succeeds.
            let mut stderr = std::io::stderr().lock();
            for line in capture.lines {
                let _ = writeln!(stderr, "{TAG} {line}");
            }
        }
    }
}

pub(crate) fn capturing() -> bool {
    CAPTURING.load(Ordering::Relaxed)
}

pub(crate) fn captured_event(name: &str, fields: impl Display) {
    record_transition(
        || {},
        |trace, _| trace.lines.push(format!("{name} t={} {fields}", now_ms())),
    );
}

/// Record each scheduling transition in the same order as the atomic change.
/// The lock is used only while the notebook asset test is capturing a trace.
fn record_transition<T>(change: impl FnOnce() -> T, record: impl FnOnce(&mut Capture, &T)) -> T {
    if !capturing() {
        return change();
    }
    let mut slot = CAPTURE.lock().unwrap_or_else(|e| e.into_inner());
    let result = change();
    if let Some(trace) = slot.as_mut() {
        record(trace, &result);
    }
    result
}

pub(crate) fn blob_request(
    device: &DeviceId,
    trigger: &'static str,
    request: impl FnOnce() -> u8,
) -> u8 {
    record_transition(request, |trace, state| {
        trace
            .triggers
            .entry(device.clone())
            .or_default()
            .push(trigger);
        trace.lines.push(format!(
            "blob_request t={} device={device} trigger={trigger} prior={state}",
            now_ms()
        ));
    })
}

pub(crate) fn blob_pass_start(device: &DeviceId, start: impl FnOnce()) {
    record_transition(start, |trace, _| {
        let triggers = trace.triggers.remove(device).unwrap_or_default();
        trace.lines.push(format!(
            "blob_pass_start t={} device={device} triggers={triggers:?}",
            now_ms()
        ));
    });
}

pub(crate) fn blob_pass_reset(device: &DeviceId, reason: &str, reset: impl FnOnce()) {
    record_transition(reset, |trace, _| {
        trace.triggers.remove(device);
        trace.lines.push(format!(
            "blob_pass_reset t={} device={device} reason={reason}",
            now_ms()
        ));
    });
}

/// A message id as both devices print it: `<sender>:<client_msg_id>`.
pub(crate) fn msg_id(sender: &[u8], msg: u64) -> String {
    format!("{}:{msg}", short(sender))
}

/// The first 4 bytes of a device key, hex.
pub(crate) fn short(device_pk: &[u8]) -> String {
    crate::util::hex(&device_pk[..device_pk.len().min(4)])
}

/// Writes `<event> t=<now ms> <fields>` to the platform log.
pub(crate) fn event(event: &str, fields: impl Display) {
    if !enabled() {
        return;
    }
    let line = format!("{event} t={} {fields}", now_ms());
    if capturing()
        && let Some(trace) = CAPTURE.lock().unwrap_or_else(|e| e.into_inner()).as_mut()
    {
        trace.lines.push(line);
        return;
    }
    write(&line);
}

#[cfg(any(target_os = "android", target_os = "ios", target_env = "ohos"))]
fn enabled() -> bool {
    true
}

#[cfg(not(any(target_os = "android", target_os = "ios", target_env = "ohos")))]
fn enabled() -> bool {
    use std::sync::OnceLock;
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| std::env::var_os("INKSTEAD_SYNC_LOG").is_some_and(|v| v != "0"))
}

#[cfg(any(target_os = "android", target_os = "ios", target_env = "ohos"))]
fn c_string(text: &str) -> std::ffi::CString {
    std::ffi::CString::new(text.replace('\0', " ")).unwrap_or_default()
}

#[cfg(target_os = "android")]
fn write(line: &str) {
    use std::os::raw::{c_char, c_int};
    #[link(name = "log")]
    unsafe extern "C" {
        fn __android_log_write(prio: c_int, tag: *const c_char, text: *const c_char) -> c_int;
    }
    const ANDROID_LOG_INFO: c_int = 4;
    let tag = c_string(TAG);
    let text = c_string(line);
    // SAFETY: both are valid NUL-terminated strings that outlive the call.
    unsafe {
        __android_log_write(ANDROID_LOG_INFO, tag.as_ptr(), text.as_ptr());
    }
}

#[cfg(target_os = "ios")]
fn write(line: &str) {
    use std::os::raw::{c_char, c_int};
    unsafe extern "C" {
        fn syslog(priority: c_int, format: *const c_char, ...);
    }
    // LOG_NOTICE: shown in Console without "Include Info Messages".
    const LOG_NOTICE: c_int = 5;
    let text = c_string(&format!("{TAG} {line}"));
    // SAFETY: a constant format with one string argument that outlives the
    // call.
    unsafe {
        syslog(LOG_NOTICE, c"%s".as_ptr(), text.as_ptr());
    }
}

#[cfg(target_env = "ohos")]
fn write(line: &str) {
    use std::os::raw::{c_char, c_int, c_uint};
    #[link(name = "hilog_ndk.z")]
    unsafe extern "C" {
        fn OH_LOG_Print(
            kind: c_int,
            level: c_int,
            domain: c_uint,
            tag: *const c_char,
            fmt: *const c_char,
            ...
        ) -> c_int;
    }
    const LOG_APP: c_int = 0;
    const LOG_INFO: c_int = 4;
    const DOMAIN: c_uint = 0x4953;
    let tag = c_string(TAG);
    let text = c_string(line);
    // SAFETY: a constant format with one string argument; all outlive the
    // call.
    unsafe {
        OH_LOG_Print(
            LOG_APP,
            LOG_INFO,
            DOMAIN,
            tag.as_ptr(),
            c"%{public}s".as_ptr(),
            text.as_ptr(),
        );
    }
}

#[cfg(not(any(target_os = "android", target_os = "ios", target_env = "ohos")))]
fn write(line: &str) {
    eprintln!("{TAG} {line}");
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ids_are_short_and_shared() {
        assert_eq!(msg_id(&[0xab, 0xcd, 0xef, 0x01, 0x23], 42), "abcdef01:42");
        assert_eq!(short(&[1, 2]), "0102");
        // Writing never panics, with or without the variable.
        event("test", format_args!("doc={}", "md:i-x"));
    }
}
