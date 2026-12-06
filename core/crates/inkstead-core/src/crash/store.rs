// SPDX-License-Identifier: GPL-3.0-or-later

//! The crash folder in the app cache: up to five reports, the log of this
//! run and the last one, and the launch counter for safe mode.
//!
//! ```text
//! crash-reports/
//!   <created ms>-<n>.json   one report each (format inkstead-crash/1)
//!   log.txt                 this run's log lines
//!   log.prev.txt            the last run's, for a crash found on launch
//!   launch.json             {"startedMs", "settled", "earlyCrashes"}
//! ```

use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};

use serde::{Deserialize, Serialize};

use super::images::DebugImage;
use super::scrub::{event_name, scrub};
use super::send::CrashEmail;
use super::{
    CrashContext, CrashSetting, EARLY_MS, Endpoint, LOG_LINES, LaunchAction, MAX_BYTES,
    MAX_REPORTS, SAFE_MODE_AFTER, codes_in,
};
use crate::error::{Error, IoContext, Result};

/// The most stack frames a report keeps.
const MAX_FRAMES: usize = 120;
const FORMAT: &str = "inkstead-crash/1";

/// One crash, as stored on the device. Every text in it is already clean.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct CrashReport {
    pub format: String,
    /// The Sentry event id: random, new for each report, so it links
    /// nothing to the person or the device.
    pub event_id: String,
    pub created_ms: i64,
    /// Where it came from: `rust-panic`, `swift-exception`, `signal`,
    /// `metrickit`, `kotlin-exception`, `exit-info`, `anr` (Android 10's
    /// watchdog), `arkts-error`, `app-crash`, `app-freeze`.
    pub kind: String,
    /// The exception type (`panic`, `SIGSEGV`, `java.lang.IllegalStateException`).
    #[serde(rename = "type")]
    pub error_type: String,
    pub message: String,
    /// Newest frame first.
    pub frames: Vec<String>,
    pub log: Vec<String>,
    pub codes: Vec<String>,
    pub app_version: String,
    pub channel: String,
    pub os_name: String,
    pub os_version: String,
    pub device_model: String,
    pub memory_mb: u64,
    /// Within 10 seconds of launch.
    pub early: bool,
    /// The person has seen the prompt for it.
    #[serde(default)]
    pub offered: bool,
    /// The binaries the frames point into, for `debug_meta`; taken out of
    /// the frames as they came (see [`super::images`]).
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub images: Vec<DebugImage>,
}

impl CrashReport {
    /// A report with every text cleaned. Image lines among `frames` become
    /// its images.
    #[allow(clippy::too_many_arguments)]
    pub fn new(
        kind: &str,
        error_type: &str,
        message: &str,
        frames: &[String],
        log: Vec<String>,
        context: &CrashContext,
        created_ms: i64,
        early: bool,
    ) -> Self {
        let context = context.cleaned();
        let (frames, images) = super::images::split(frames);
        let log: Vec<String> = log
            .iter()
            .rev()
            .take(LOG_LINES)
            .rev()
            .map(|l| scrub(l))
            .collect();
        CrashReport {
            format: FORMAT.to_owned(),
            event_id: crate::util::hex(&ulid::Ulid::generate().to_bytes()),
            created_ms,
            kind: event_name(kind),
            error_type: scrub(error_type).chars().take(120).collect(),
            message: scrub(message),
            frames: frames.iter().take(MAX_FRAMES).map(|f| scrub(f)).collect(),
            codes: codes_in(&log),
            log,
            app_version: context.app_version,
            channel: context.channel,
            os_name: context.os_name,
            os_version: context.os_version,
            device_model: context.device_model,
            memory_mb: context.memory_mb,
            early,
            offered: false,
            images,
        }
    }

    /// The first line for a list: type and message.
    pub fn title(&self) -> String {
        if self.message.is_empty() {
            self.error_type.clone()
        } else {
            format!("{}: {}", self.error_type, self.message)
                .chars()
                .take(120)
                .collect()
        }
    }
}

/// A report in the list.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ReportSummary {
    /// The file name without `.json`; local only, never sent.
    pub id: String,
    pub created_ms: i64,
    pub kind: String,
    pub title: String,
    pub early: bool,
    pub offered: bool,
}

/// What [`CrashStore::launch_begin`] decided for this launch.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct LaunchState {
    /// Start without tab restore, AI, plug-ins and sync.
    pub safe_mode: bool,
    /// Launches in a row that didn't live 10 seconds, this one not counted.
    pub early_crashes: u32,
}

#[derive(Default, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
struct Launch {
    started_ms: i64,
    settled: bool,
    early_crashes: u32,
}

/// The crash folder.
#[derive(Clone, Debug)]
pub struct CrashStore {
    dir: PathBuf,
}

impl CrashStore {
    pub fn open(dir: &Path) -> Result<Self> {
        fs::create_dir_all(dir).at(dir)?;
        Ok(CrashStore {
            dir: dir.to_owned(),
        })
    }

    pub fn dir(&self) -> &Path {
        &self.dir
    }

    // --- reports ---

    /// Saves a report and drops the oldest ones beyond five reports or
    /// 5 MB. Returns its id.
    pub fn save(&self, report: &CrashReport) -> Result<String> {
        let bytes = serde_json::to_vec(report).map_err(|e| Error::Json {
            path: self.dir.clone(),
            source: e,
        })?;
        let mut n = 0;
        let (id, path) = loop {
            let id = format!("{:013}-{n}", report.created_ms.max(0));
            let path = self.report_path(&id);
            if !path.exists() {
                break (id, path);
            }
            n += 1;
        };
        crate::util::write_atomic_raw(&path, &bytes)?;
        self.trim(&id);
        Ok(id)
    }

    /// Records a crash the app caught (Swift, Kotlin, ArkTS, a signal, a
    /// system diagnostic). `previous_run`: it happened in the last run, so
    /// the last run's log goes with it. Every text is cleaned here.
    #[allow(clippy::too_many_arguments)]
    pub fn record(
        &self,
        kind: &str,
        error_type: &str,
        message: &str,
        frames: &[String],
        context: &CrashContext,
        created_ms: i64,
        previous_run: bool,
        early: bool,
    ) -> Result<String> {
        let log = if previous_run {
            self.previous_log()
        } else {
            self.current_log()
        };
        let report = CrashReport::new(
            kind, error_type, message, frames, log, context, created_ms, early,
        );
        self.save(&report)
    }

    /// The reports, newest first. Damaged files are skipped.
    pub fn reports(&self) -> Vec<ReportSummary> {
        let mut out: Vec<ReportSummary> = self
            .ids()
            .into_iter()
            .filter_map(|id| {
                let r = self.report(&id).ok()?;
                Some(ReportSummary {
                    id,
                    created_ms: r.created_ms,
                    kind: r.kind.clone(),
                    title: r.title(),
                    early: r.early,
                    offered: r.offered,
                })
            })
            .collect();
        out.sort_by(|a, b| b.id.cmp(&a.id));
        out
    }

    pub fn report(&self, id: &str) -> Result<CrashReport> {
        let path = self.report_path(&check_id(id)?);
        let bytes = fs::read(&path).at(&path)?;
        let report: CrashReport =
            serde_json::from_slice(&bytes).map_err(|e| Error::Json { path, source: e })?;
        Ok(report)
    }

    /// Exactly what would be sent, as text (the Sentry event JSON).
    pub fn view(&self, id: &str) -> Result<String> {
        let report = self.report(id)?;
        Ok(serde_json::to_string_pretty(&super::send::event(&report)).unwrap_or_default())
    }

    /// Sends one report to the crash server and deletes it once the server
    /// took it. Only after a tap on Send, or with "always".
    pub fn send(&self, id: &str, endpoint: &Endpoint) -> Result<()> {
        let report = self.report(id)?;
        let dsn = match endpoint.dsn() {
            Some(dsn) => dsn?,
            None => {
                return Err(Error::InvalidArgument(
                    "no crash server is set up; send by email instead".to_owned(),
                ));
            }
        };
        super::send::post(&dsn, &report)?;
        self.delete(id)
    }

    /// Sends every waiting report (the "always" setting); stops at the
    /// first failure, so the rest waits for a connection. Returns how many
    /// went.
    pub fn send_all(&self, endpoint: &Endpoint) -> Result<u32> {
        let mut sent = 0;
        for id in self.ids() {
            self.send(&id, endpoint)?;
            sent += 1;
        }
        Ok(sent)
    }

    /// A report as an email for the mail composer. Returns an error when
    /// neither `endpoint` nor `INKSTEAD_CRASH_EMAIL` provides a recipient.
    /// The report stays until the app deletes it (it can't know whether the
    /// mail went).
    pub fn email(&self, id: &str, endpoint: &Endpoint) -> Result<CrashEmail> {
        let report = self.report(id)?;
        let to = super::email_for_built_in(endpoint, super::BUILT_IN_EMAIL).ok_or_else(|| {
            Error::InvalidArgument(
                "no crash email address is set up; enter one in Settings".to_owned(),
            )
        })?;
        Ok(super::send::email(&to, &report))
    }

    pub fn delete(&self, id: &str) -> Result<()> {
        let path = self.report_path(&check_id(id)?);
        match fs::remove_file(&path) {
            Err(e) if e.kind() != std::io::ErrorKind::NotFound => {
                Err(Error::Io { path, source: e })
            }
            _ => Ok(()),
        }
    }

    pub fn delete_all(&self) -> Result<()> {
        for id in self.ids() {
            self.delete(&id)?;
        }
        Ok(())
    }

    /// Marks every waiting report as shown in the prompt, so "Not now"
    /// doesn't ask again for the same crash.
    pub fn mark_offered(&self) -> Result<()> {
        for id in self.ids() {
            let Ok(mut r) = self.report(&id) else {
                continue;
            };
            if !r.offered {
                r.offered = true;
                let bytes = serde_json::to_vec(&r).unwrap_or_default();
                crate::util::write_atomic_raw(&self.report_path(&id), &bytes)?;
            }
        }
        Ok(())
    }

    /// What to do on launch: with "ask", the prompt shows for reports not
    /// shown yet; with "always", every waiting report is sent; with
    /// "never", nothing happens (the reports stay viewable in Settings).
    pub fn launch_action(&self, setting: CrashSetting) -> LaunchAction {
        let reports = self.reports();
        match setting {
            CrashSetting::Never => LaunchAction::Nothing,
            CrashSetting::Ask if reports.iter().any(|r| !r.offered) => LaunchAction::Ask,
            CrashSetting::Always if !reports.is_empty() => LaunchAction::Send,
            _ => LaunchAction::Nothing,
        }
    }

    fn ids(&self) -> Vec<String> {
        let Ok(entries) = fs::read_dir(&self.dir) else {
            return Vec::new();
        };
        let mut ids: Vec<String> = entries
            .filter_map(|e| {
                let name = e.ok()?.file_name().into_string().ok()?;
                let id = name.strip_suffix(".json")?;
                check_id(id).ok()
            })
            .collect();
        ids.sort();
        ids
    }

    fn report_path(&self, id: &str) -> PathBuf {
        self.dir.join(format!("{id}.json"))
    }

    /// Drops the oldest reports beyond [`MAX_REPORTS`] and [`MAX_BYTES`];
    /// `keep` (the newest) stays.
    fn trim(&self, keep: &str) {
        let mut ids = self.ids();
        while ids.len() > MAX_REPORTS {
            let id = ids.remove(0);
            let _ = self.delete(&id);
        }
        let size = |ids: &[String]| -> u64 {
            let reports: u64 = ids
                .iter()
                .filter_map(|id| fs::metadata(self.report_path(id)).ok())
                .map(|m| m.len())
                .sum();
            let logs: u64 = ["log.txt", "log.prev.txt", "launch.json"]
                .iter()
                .filter_map(|n| fs::metadata(self.dir.join(n)).ok())
                .map(|m| m.len())
                .sum();
            reports + logs
        };
        while size(&ids) > MAX_BYTES && ids.first().is_some_and(|id| id != keep) {
            let id = ids.remove(0);
            let _ = self.delete(&id);
        }
    }

    // --- the log ---

    pub(crate) fn rotate_log(&self) {
        let now = self.dir.join("log.txt");
        let prev = self.dir.join("log.prev.txt");
        if now.exists() {
            let _ = fs::rename(&now, &prev);
        }
    }

    /// Appends a line, keeping the file short (twice [`LOG_LINES`]).
    pub(crate) fn append_log(&self, line: &str) {
        let path = self.dir.join("log.txt");
        if fs::metadata(&path).is_ok_and(|m| m.len() > 16 * 1024) {
            let keep = read_lines(&path);
            let _ = fs::write(&path, keep.join("\n") + "\n");
        }
        if let Ok(mut f) = fs::OpenOptions::new().create(true).append(true).open(&path) {
            let _ = writeln!(f, "{line}");
        }
    }

    /// The last 50 lines of the last run's log.
    pub fn previous_log(&self) -> Vec<String> {
        read_lines(&self.dir.join("log.prev.txt"))
    }

    /// The last 50 lines of this run's log.
    pub fn current_log(&self) -> Vec<String> {
        read_lines(&self.dir.join("log.txt"))
    }

    // --- safe mode ---

    /// Call first thing on launch (after recording crashes found from the
    /// last run). A last launch that never settled counts as an early
    /// crash; two in a row start this one in safe mode.
    pub fn launch_begin(&self, now_ms: i64) -> LaunchState {
        let path = self.dir.join("launch.json");
        let last: Option<Launch> = fs::read(&path)
            .ok()
            .and_then(|b| serde_json::from_slice(&b).ok());
        let early = match last {
            Some(l) if !l.settled => l.early_crashes + 1,
            _ => 0,
        };
        let next = Launch {
            started_ms: now_ms,
            settled: false,
            early_crashes: early,
        };
        let _ =
            crate::util::write_atomic_raw(&path, &serde_json::to_vec(&next).unwrap_or_default());
        LaunchState {
            safe_mode: early >= SAFE_MODE_AFTER,
            early_crashes: early,
        }
    }

    /// Call when the app has lived [`EARLY_MS`] (10 seconds), or when it
    /// leaves the screen sooner: the launch went well, the counter resets.
    pub fn launch_settled(&self) {
        let path = self.dir.join("launch.json");
        let mut launch: Launch = fs::read(&path)
            .ok()
            .and_then(|b| serde_json::from_slice(&b).ok())
            .unwrap_or_default();
        launch.settled = true;
        launch.early_crashes = 0;
        let _ =
            crate::util::write_atomic_raw(&path, &serde_json::to_vec(&launch).unwrap_or_default());
    }

    /// Whether a crash at `at_ms` is early in the launch that is running.
    pub fn is_early(&self, at_ms: i64) -> bool {
        let launch: Option<Launch> = fs::read(self.dir.join("launch.json"))
            .ok()
            .and_then(|b| serde_json::from_slice(&b).ok());
        launch.is_some_and(|l| at_ms >= l.started_ms && at_ms - l.started_ms < EARLY_MS)
    }
}

fn read_lines(path: &Path) -> Vec<String> {
    let text = fs::read_to_string(path).unwrap_or_default();
    let lines: Vec<&str> = text.lines().filter(|l| !l.is_empty()).collect();
    lines[lines.len().saturating_sub(LOG_LINES)..]
        .iter()
        .map(|l| (*l).to_owned())
        .collect()
}

/// A report id is `<digits>-<digits>`; nothing else names a file here.
fn check_id(id: &str) -> Result<String> {
    let ok = id.split_once('-').is_some_and(|(a, b)| {
        !a.is_empty()
            && !b.is_empty()
            && a.bytes().all(|c| c.is_ascii_digit())
            && b.bytes().all(|c| c.is_ascii_digit())
    });
    if ok {
        Ok(id.to_owned())
    } else {
        Err(Error::NotFound(format!("crash report {id}")))
    }
}
