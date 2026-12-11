// SPDX-License-Identifier: GPL-3.0-or-later

//! Crash reporting without tracking (PLT-14, M9).
//!
//! A crash writes a report into the app cache: a panic in the core through
//! the hook from [`install`], a crash in Swift, Kotlin or ArkTS through the
//! app, which hands it over with [`CrashStore::record`] (on the next launch
//! when the process couldn't). On the next launch the app asks the person
//! (`privacy.crashReports`, default "ask each time"); nothing is sent
//! without a tap on Send, unless they chose "always".
//!
//! A report holds the app version, channel, OS, device model, memory, the
//! stack trace, the last 50 log lines (event names and error codes only)
//! and the error codes. Free text goes through [`scrub`] first, so there is
//! no note content, no file name, no user id and no device id in it. The
//! report is sent as a Sentry-protocol event (GlitchTip) to the endpoint in
//! `privacy.crashReports.endpoint`, or by email. No SDK: the envelope is
//! built here. View shows the same JSON that is sent.
//!
//! The same folder keeps the launch counter for safe mode: two launches in
//! a row that didn't live 10 seconds start the next one in safe mode (no
//! tab restore, no AI or plug-ins, sync paused).

pub mod images;
pub mod scrub;
mod send;
// Only Android uses it; the tests run it on any Unix host.
#[cfg(all(unix, any(target_os = "android", test)))]
mod signals;
mod store;
#[cfg(unix)]
mod unwind;

#[cfg(test)]
mod tests;

use std::collections::VecDeque;
use std::path::{Path, PathBuf};
use std::sync::{Mutex, OnceLock};
use std::time::Instant;

pub use images::DebugImage;
pub use send::{CrashEmail, Dsn};
pub use store::{CrashReport, CrashStore, LaunchState, ReportSummary};

use crate::Result;

/// The key of the choice in the apps' local storage.
pub const SETTING_KEY: &str = "privacy.crashReports";
/// The key of the destination in the apps' local storage.
pub const ENDPOINT_KEY: &str = "privacy.crashReports.endpoint";

/// How many log lines a report carries.
pub const LOG_LINES: usize = 50;
/// How many reports wait on the device; the oldest goes first.
pub const MAX_REPORTS: usize = 5;
/// Everything in the folder together stays below this.
pub const MAX_BYTES: u64 = 5 * 1024 * 1024;
/// A crash this soon after launch counts towards safe mode.
pub const EARLY_MS: i64 = 10_000;
/// This many early crashes in a row start safe mode.
pub const SAFE_MODE_AFTER: u32 = 2;

/// The Inkstead crash server, set when a release is built
/// (`INKSTEAD_CRASH_DSN`); empty in development builds, which then have
/// nowhere to send to unless a custom address is set.
pub const BUILT_IN_DSN: &str = match option_env!("INKSTEAD_CRASH_DSN") {
    Some(d) => d,
    None => "",
};
/// The address for "send by email", set when a release is built
/// (`INKSTEAD_CRASH_EMAIL`); empty unless configured at build time, so an
/// unconfigured build never addresses a draft to a third party.
pub const BUILT_IN_EMAIL: &str = match option_env!("INKSTEAD_CRASH_EMAIL") {
    Some(e) => e,
    None => "",
};

pub(crate) fn resolve_email(configured: &str, built_in: &str) -> Option<String> {
    let configured = configured.trim();
    if !configured.is_empty() {
        return Some(configured.to_owned());
    }
    let built_in = built_in.trim();
    if !built_in.is_empty() {
        return Some(built_in.to_owned());
    }
    None
}

pub(crate) fn email_for_built_in(endpoint: &Endpoint, built_in: &str) -> Option<String> {
    match endpoint {
        Endpoint::Email(a) => resolve_email(a, built_in),
        Endpoint::Inkstead | Endpoint::Custom(_) => resolve_email("", built_in),
    }
}

/// `privacy.crashReports`: whether a report is sent.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum CrashSetting {
    Never,
    /// Ask on the next launch (the default).
    #[default]
    Ask,
    Always,
}

impl CrashSetting {
    /// Reads the stored value; anything unknown is "ask", so a damaged
    /// value never sends on its own.
    pub fn parse(value: Option<&str>) -> Self {
        match value.map(str::trim) {
            Some("never") => CrashSetting::Never,
            Some("always") => CrashSetting::Always,
            _ => CrashSetting::Ask,
        }
    }

    pub fn as_str(self) -> &'static str {
        match self {
            CrashSetting::Never => "never",
            CrashSetting::Ask => "ask",
            CrashSetting::Always => "always",
        }
    }
}

/// `privacy.crashReports.endpoint`: where a report goes.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub enum Endpoint {
    /// The Inkstead crash server ([`BUILT_IN_DSN`]).
    #[default]
    Inkstead,
    /// By email, to this address ([`BUILT_IN_EMAIL`] when empty, if set at build time).
    Email(String),
    /// A self-hosted GlitchTip or Sentry server: its DSN.
    Custom(String),
}

impl Endpoint {
    /// Stored as `inkstead`, `mailto:<address>` or the DSN. Empty or
    /// unknown is the Inkstead server.
    pub fn parse(value: Option<&str>) -> Self {
        let v = value.map(str::trim).unwrap_or("");
        if let Some(addr) = v.strip_prefix("mailto:") {
            Endpoint::Email(addr.trim().to_owned())
        } else if v == "email" {
            Endpoint::Email(String::new())
        } else if v.starts_with("https://") || v.starts_with("http://") {
            Endpoint::Custom(v.to_owned())
        } else {
            Endpoint::Inkstead
        }
    }

    pub fn to_value(&self) -> String {
        match self {
            Endpoint::Inkstead => "inkstead".to_owned(),
            Endpoint::Email(a) => format!("mailto:{a}"),
            Endpoint::Custom(dsn) => dsn.clone(),
        }
    }

    /// The email address, for [`Endpoint::Email`]. `None` for other
    /// endpoints, or when empty and no [`BUILT_IN_EMAIL`] was set at build
    /// time.
    pub fn email(&self) -> Option<String> {
        match self {
            Endpoint::Email(a) => resolve_email(a, BUILT_IN_EMAIL),
            _ => None,
        }
    }

    /// The server DSN, for the Inkstead server or a custom one. `None` by
    /// email, and for the Inkstead server in a development build.
    pub fn dsn(&self) -> Option<Result<Dsn>> {
        match self {
            Endpoint::Inkstead if BUILT_IN_DSN.is_empty() => None,
            Endpoint::Inkstead => Some(Dsn::parse(BUILT_IN_DSN)),
            Endpoint::Custom(d) => Some(Dsn::parse(d)),
            Endpoint::Email(_) => None,
        }
    }
}

/// What the app does on launch about waiting reports.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum LaunchAction {
    /// Nothing waits, or the setting is "never".
    Nothing,
    /// Show the prompt ("Inkstead quit unexpectedly last time…").
    Ask,
    /// The setting is "always": send the waiting reports.
    Send,
}

/// What the app tells the core about itself. Device model and memory are
/// coarse (`iPad14,1`, `SM-X910`; whole megabytes).
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct CrashContext {
    pub app_version: String,
    /// `appstore`, `testflight`, `play`, `fdroid`, `github`, `appgallery`, `dev`.
    pub channel: String,
    /// `iPadOS`, `Android`, `HarmonyOS`.
    pub os_name: String,
    pub os_version: String,
    pub device_model: String,
    pub memory_mb: u64,
}

impl CrashContext {
    /// The same values, cleaned: short, and only the characters a version
    /// or a model name has.
    pub(crate) fn cleaned(&self) -> CrashContext {
        CrashContext {
            app_version: scrub::plain(&self.app_version),
            channel: scrub::event_name(&self.channel),
            os_name: scrub::plain(&self.os_name),
            os_version: scrub::plain(&self.os_version),
            device_model: scrub::plain(&self.device_model),
            memory_mb: self.memory_mb,
        }
    }
}

/// The log of this run: the last [`LOG_LINES`] lines, each `+12.345s
/// event CODE`. Kept in memory for the panic hook and in `log.txt`, so the
/// next launch can attach it to a crash the process couldn't report.
struct Hook {
    store: CrashStore,
    context: CrashContext,
    started: Instant,
    launched_ms: i64,
    log: VecDeque<String>,
}

fn hook() -> &'static Mutex<Option<Hook>> {
    static HOOK: OnceLock<Mutex<Option<Hook>>> = OnceLock::new();
    HOOK.get_or_init(|| Mutex::new(None))
}

/// Starts crash reporting for this run: reports go into `dir` (in the app
/// cache), the log of the last run moves aside for [`CrashStore::record`],
/// and a panic in the core writes a report before the default hook runs.
/// Calling it again changes the folder and the context.
pub fn install(dir: &Path, context: CrashContext, now_ms: i64) -> Result<CrashStore> {
    let store = CrashStore::open(dir)?;
    store.rotate_log();
    let mut guard = hook().lock().unwrap_or_else(|e| e.into_inner());
    let first = guard.is_none();
    *guard = Some(Hook {
        store: store.clone(),
        context: context.cleaned(),
        started: Instant::now(),
        launched_ms: now_ms,
        log: VecDeque::with_capacity(LOG_LINES),
    });
    drop(guard);
    if first {
        let previous = std::panic::take_hook();
        std::panic::set_hook(Box::new(move |info| {
            on_panic(info);
            previous(info);
        }));
        // Android 10 keeps no exit reasons for the app to read on the next
        // launch, so the core catches native crashes there itself.
        #[cfg(target_os = "android")]
        if signals::android_api_level() < 30 {
            signals::install(dir, now_ms);
        }
    }
    Ok(store)
}

/// The context [`install`] got, for reports the app records itself.
pub fn context() -> Option<CrashContext> {
    let guard = hook().lock().unwrap_or_else(|e| e.into_inner());
    guard.as_ref().map(|h| h.context.clone())
}

/// Adds a line to the log of this run: an event name such as
/// `sync.started` and, if there is one, an error code (UI-17). No other
/// text can go in.
pub fn log_event(event: &str, code: Option<&str>) {
    let mut guard = hook().lock().unwrap_or_else(|e| e.into_inner());
    let Some(h) = guard.as_mut() else {
        return;
    };
    let elapsed = h.started.elapsed();
    let mut line = format!(
        "+{}.{:03}s {}",
        elapsed.as_secs(),
        elapsed.subsec_millis(),
        scrub::event_name(event)
    );
    if let Some(code) = code.and_then(scrub::error_code) {
        line.push(' ');
        line.push_str(&code);
    }
    if h.log.len() == LOG_LINES {
        h.log.pop_front();
    }
    h.store.append_log(&line);
    h.log.push_back(line);
}

/// The error codes in log lines, each once, oldest first.
pub(crate) fn codes_in(log: &[String]) -> Vec<String> {
    let mut codes: Vec<String> = Vec::new();
    for line in log {
        if let Some(code) = line.rsplit(' ').next().and_then(scrub::error_code)
            && !codes.contains(&code)
        {
            codes.push(code);
        }
    }
    codes
}

fn on_panic(info: &std::panic::PanicHookInfo<'_>) {
    // Never block or panic in here: a held lock means no report.
    let Ok(guard) = hook().try_lock() else {
        return;
    };
    let Some(h) = guard.as_ref() else {
        return;
    };
    let payload = info.payload();
    let message = payload
        .downcast_ref::<&str>()
        .map(|s| (*s).to_owned())
        .or_else(|| payload.downcast_ref::<String>().cloned())
        .unwrap_or_default();
    let mut frames: Vec<String> = Vec::new();
    if let Some(loc) = info.location() {
        frames.push(format!(
            "panicked at {}:{}:{}",
            loc.file(),
            loc.line(),
            loc.column()
        ));
    }
    let backtrace: Vec<String> = std::backtrace::Backtrace::force_capture()
        .to_string()
        .lines()
        .map(str::trim)
        .filter(|l| !l.is_empty())
        .map(str::to_owned)
        .collect();
    // A stripped release core names no function: then the raw frames,
    // which the images below let the server turn back.
    #[cfg(unix)]
    let backtrace = if resolves(&backtrace) {
        backtrace
    } else {
        unwind::frames()
    };
    frames.extend(backtrace);
    frames.extend(images::loaded().iter().map(DebugImage::to_line));
    let now = h.launched_ms + i64::try_from(h.started.elapsed().as_millis()).unwrap_or(0);
    let log: Vec<String> = h.log.iter().cloned().collect();
    let report = CrashReport::new(
        "rust-panic",
        "panic",
        &message,
        &frames,
        log,
        &h.context,
        now,
        now - h.launched_ms < EARLY_MS,
    );
    let _ = h.store.save(&report);
}

/// Whether a standard backtrace names any function (`N: <unknown>` is all
/// a stripped binary gives).
#[cfg(unix)]
fn resolves(backtrace: &[String]) -> bool {
    backtrace.iter().any(|l| {
        l.split_once(": ")
            .is_some_and(|(n, f)| n.bytes().all(|b| b.is_ascii_digit()) && f != "<unknown>")
    })
}

/// Where the app keeps the folder: `<cache>/crash-reports`.
pub fn folder_in(cache: &Path) -> PathBuf {
    cache.join("crash-reports")
}
