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

use std::fmt::Display;

use crate::util::now_ms;

/// The tag (Android, HarmonyOS) and line prefix (iOS, stderr).
pub(crate) const TAG: &str = "InksteadSync";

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
    write(&format!("{event} t={} {fields}", now_ms()));
}

#[cfg(any(target_os = "android", target_os = "ios", target_env = "ohos"))]
pub(crate) fn enabled() -> bool {
    true
}

#[cfg(not(any(target_os = "android", target_os = "ios", target_env = "ohos")))]
pub(crate) fn enabled() -> bool {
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
