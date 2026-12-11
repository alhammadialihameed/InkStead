// SPDX-License-Identifier: GPL-3.0-or-later

//! Crash reporting without tracking (PLT-14, M9). The app calls
//! `install_crash_reporting` first thing on launch, records the crashes it
//! found from the last run, then asks `launch_begin` for safe mode and
//! `launch_action` for the prompt. Sending happens only in `send` and
//! `send_all`, after a tap on Send or with the "always" setting.

use std::path::Path;
use std::sync::Arc;

use inkstead_core::crash;

use crate::InksteadError;

/// What the app tells the core about itself.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct CrashContext {
    pub app_version: String,
    /// `appstore`, `testflight`, `play`, `fdroid`, `github`, `appgallery`, `dev`.
    pub channel: String,
    pub os_name: String,
    pub os_version: String,
    pub device_model: String,
    pub memory_mb: u64,
}

impl CrashContext {
    fn core(&self) -> crash::CrashContext {
        crash::CrashContext {
            app_version: self.app_version.clone(),
            channel: self.channel.clone(),
            os_name: self.os_name.clone(),
            os_version: self.os_version.clone(),
            device_model: self.device_model.clone(),
            memory_mb: self.memory_mb,
        }
    }
}

/// `privacy.crashReports`.
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum CrashSetting {
    Never,
    /// The default.
    Ask,
    Always,
}

impl From<crash::CrashSetting> for CrashSetting {
    fn from(s: crash::CrashSetting) -> Self {
        match s {
            crash::CrashSetting::Never => CrashSetting::Never,
            crash::CrashSetting::Ask => CrashSetting::Ask,
            crash::CrashSetting::Always => CrashSetting::Always,
        }
    }
}

impl CrashSetting {
    fn core(self) -> crash::CrashSetting {
        match self {
            CrashSetting::Never => crash::CrashSetting::Never,
            CrashSetting::Ask => crash::CrashSetting::Ask,
            CrashSetting::Always => crash::CrashSetting::Always,
        }
    }
}

/// Where reports go (`privacy.crashReports.endpoint`).
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum CrashEndpointKind {
    /// The Inkstead crash server.
    Inkstead,
    Email,
    /// A self-hosted GlitchTip or Sentry server.
    Custom,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct CrashEndpoint {
    pub kind: CrashEndpointKind,
    /// The email address or the DSN; empty for the Inkstead server, or for
    /// email using the build's `INKSTEAD_CRASH_EMAIL` when set.
    pub address: String,
}

impl From<crash::Endpoint> for CrashEndpoint {
    fn from(e: crash::Endpoint) -> Self {
        match e {
            crash::Endpoint::Inkstead => CrashEndpoint {
                kind: CrashEndpointKind::Inkstead,
                address: String::new(),
            },
            crash::Endpoint::Email(a) => CrashEndpoint {
                kind: CrashEndpointKind::Email,
                address: a,
            },
            crash::Endpoint::Custom(d) => CrashEndpoint {
                kind: CrashEndpointKind::Custom,
                address: d,
            },
        }
    }
}

impl CrashEndpoint {
    fn core(&self) -> crash::Endpoint {
        match self.kind {
            CrashEndpointKind::Inkstead => crash::Endpoint::Inkstead,
            CrashEndpointKind::Email => crash::Endpoint::Email(self.address.trim().to_owned()),
            CrashEndpointKind::Custom => crash::Endpoint::Custom(self.address.trim().to_owned()),
        }
    }
}

/// What to do on launch about waiting reports.
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum CrashLaunchAction {
    Nothing,
    /// Show the prompt.
    Ask,
    /// "Always": send them.
    Send,
}

/// Safe mode for this launch.
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Record)]
pub struct CrashLaunch {
    /// No tab restore, no AI or plug-ins, sync paused.
    pub safe_mode: bool,
    pub early_crashes: u32,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct CrashReportSummary {
    /// Local only, never sent.
    pub id: String,
    pub created_ms: i64,
    pub kind: String,
    pub title: String,
    pub early: bool,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct CrashEmail {
    pub to: String,
    pub subject: String,
    pub body: String,
    /// `mailto:` with subject and body, for apps without a mail composer.
    pub mailto_url: String,
}

#[uniffi::export]
pub fn crash_setting_key() -> String {
    crash::SETTING_KEY.to_owned()
}

#[uniffi::export]
pub fn crash_endpoint_key() -> String {
    crash::ENDPOINT_KEY.to_owned()
}

/// Missing or unknown values are "ask".
#[uniffi::export]
pub fn crash_setting_parse(value: Option<String>) -> CrashSetting {
    crash::CrashSetting::parse(value.as_deref()).into()
}

#[uniffi::export]
pub fn crash_setting_value(setting: CrashSetting) -> String {
    setting.core().as_str().to_owned()
}

/// Missing or unknown values are the Inkstead server.
#[uniffi::export]
pub fn crash_endpoint_parse(value: Option<String>) -> CrashEndpoint {
    crash::Endpoint::parse(value.as_deref()).into()
}

#[uniffi::export]
pub fn crash_endpoint_value(endpoint: CrashEndpoint) -> String {
    endpoint.core().to_value()
}

/// Whether this build has the Inkstead crash server built in (release
/// builds); without it, Send needs email or a custom address.
#[uniffi::export]
pub fn crash_has_built_in_server() -> bool {
    !crash::BUILT_IN_DSN.is_empty()
}

/// Whether the endpoint has a valid destination (a valid DSN for a custom
/// server, or a configured email address containing `@`).
#[uniffi::export]
pub fn crash_endpoint_valid(endpoint: CrashEndpoint) -> bool {
    match endpoint.core() {
        crash::Endpoint::Custom(d) => crash::Dsn::parse(&d).is_ok(),
        e @ crash::Endpoint::Email(_) => e.email().is_some_and(|a| a.contains('@')),
        crash::Endpoint::Inkstead => true,
    }
}

/// Adds a line to this run's crash log: an event name and maybe an error
/// code. No other text goes in.
#[uniffi::export]
pub fn crash_log(event: String, code: Option<String>) {
    crash::log_event(&event, code.as_deref());
}

/// Starts crash reporting for this run; `dir` is `<cache>/crash-reports`.
#[uniffi::export]
pub fn install_crash_reporting(
    dir: String,
    context: CrashContext,
    now_ms: i64,
) -> Result<Arc<CrashReports>, InksteadError> {
    let store = crash::install(Path::new(&dir), context.core(), now_ms)?;
    Ok(Arc::new(CrashReports {
        store,
        context: context.core(),
    }))
}

/// A deliberate panic in the core, for the "test a crash" developer row.
#[uniffi::export]
pub fn crash_test_panic() {
    crash::log_event("crash.test", None);
    panic!("deliberate test crash");
}

/// The crash folder.
#[derive(uniffi::Object)]
pub struct CrashReports {
    store: crash::CrashStore,
    context: crash::CrashContext,
}

#[uniffi::export]
impl CrashReports {
    /// Records a crash the app caught or found. `previous_run`: it happened
    /// in the last run (the last run's log goes with it). Every text is
    /// cleaned in the core.
    #[allow(clippy::too_many_arguments)]
    pub fn record(
        &self,
        kind: String,
        error_type: String,
        message: String,
        frames: Vec<String>,
        created_ms: i64,
        previous_run: bool,
        early: bool,
    ) -> Result<String, InksteadError> {
        Ok(self.store.record(
            &kind,
            &error_type,
            &message,
            &frames,
            &self.context,
            created_ms,
            previous_run,
            early,
        )?)
    }

    /// Whether a crash at `at_ms` is within 10 seconds of this launch.
    pub fn is_early(&self, at_ms: i64) -> bool {
        self.store.is_early(at_ms)
    }

    /// Newest first.
    pub fn reports(&self) -> Vec<CrashReportSummary> {
        self.store
            .reports()
            .into_iter()
            .map(|r| CrashReportSummary {
                id: r.id,
                created_ms: r.created_ms,
                kind: r.kind,
                title: r.title,
                early: r.early,
            })
            .collect()
    }

    /// Exactly what would be sent.
    pub fn view(&self, id: String) -> Result<String, InksteadError> {
        Ok(self.store.view(&id)?)
    }

    pub fn delete(&self, id: String) -> Result<(), InksteadError> {
        Ok(self.store.delete(&id)?)
    }

    pub fn delete_all(&self) -> Result<(), InksteadError> {
        Ok(self.store.delete_all()?)
    }

    /// After the prompt was shown, so it doesn't come back for the same crash.
    pub fn mark_offered(&self) -> Result<(), InksteadError> {
        Ok(self.store.mark_offered()?)
    }

    pub fn launch_action(&self, setting: CrashSetting) -> CrashLaunchAction {
        match self.store.launch_action(setting.core()) {
            crash::LaunchAction::Nothing => CrashLaunchAction::Nothing,
            crash::LaunchAction::Ask => CrashLaunchAction::Ask,
            crash::LaunchAction::Send => CrashLaunchAction::Send,
        }
    }

    /// Network: call off the main thread. The report is deleted once sent.
    pub fn send(&self, id: String, endpoint: CrashEndpoint) -> Result<(), InksteadError> {
        Ok(self.store.send(&id, &endpoint.core())?)
    }

    /// Network: call off the main thread. Returns how many went.
    pub fn send_all(&self, endpoint: CrashEndpoint) -> Result<u32, InksteadError> {
        Ok(self.store.send_all(&endpoint.core())?)
    }

    pub fn email(&self, id: String, endpoint: CrashEndpoint) -> Result<CrashEmail, InksteadError> {
        let mail = self.store.email(&id, &endpoint.core())?;
        Ok(CrashEmail {
            mailto_url: mail.mailto_url(),
            to: mail.to,
            subject: mail.subject,
            body: mail.body,
        })
    }

    /// Call right after recording last run's crashes.
    pub fn launch_begin(&self, now_ms: i64) -> CrashLaunch {
        let s = self.store.launch_begin(now_ms);
        CrashLaunch {
            safe_mode: s.safe_mode,
            early_crashes: s.early_crashes,
        }
    }

    /// After 10 seconds, or when the app leaves the screen sooner.
    pub fn launch_settled(&self) {
        self.store.launch_settled();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn context() -> CrashContext {
        CrashContext {
            app_version: "1.0".into(),
            channel: "dev".into(),
            os_name: "Android".into(),
            os_version: "15".into(),
            device_model: "Pixel Tablet".into(),
            memory_mb: 8000,
        }
    }

    #[test]
    fn the_settings_round_trip_and_reports_flow() {
        assert_eq!(crash_setting_parse(None), CrashSetting::Ask);
        assert_eq!(
            crash_setting_parse(Some(crash_setting_value(CrashSetting::Always))),
            CrashSetting::Always
        );
        let e = CrashEndpoint {
            kind: CrashEndpointKind::Email,
            address: "me@example.org".into(),
        };
        assert_eq!(
            crash_endpoint_parse(Some(crash_endpoint_value(e.clone()))),
            e
        );
        assert_eq!(crash_endpoint_parse(None).kind, CrashEndpointKind::Inkstead);
        assert!(!crash_endpoint_valid(CrashEndpoint {
            kind: CrashEndpointKind::Custom,
            address: "nope".into()
        }));
        assert!(crash_endpoint_valid(e.clone()));
        assert!(!crash_endpoint_valid(CrashEndpoint {
            kind: CrashEndpointKind::Email,
            address: "nobody".into()
        }));
        assert_eq!(
            crash_endpoint_valid(CrashEndpoint {
                kind: CrashEndpointKind::Email,
                address: String::new(),
            }),
            crash::BUILT_IN_EMAIL.trim().contains('@')
        );
        assert_eq!(crash_setting_key(), "privacy.crashReports");

        let dir = tempfile::tempdir().unwrap();
        let reports = CrashReports {
            store: crash::CrashStore::open(dir.path()).unwrap(),
            context: context().core(),
        };
        assert_eq!(
            reports.launch_action(CrashSetting::Ask),
            CrashLaunchAction::Nothing
        );
        let id = reports
            .record(
                "kotlin-exception".into(),
                "java.lang.NullPointerException".into(),
                "x".into(),
                vec![],
                1,
                true,
                false,
            )
            .unwrap();
        assert_eq!(
            reports.launch_action(CrashSetting::Ask),
            CrashLaunchAction::Ask
        );
        assert!(
            reports
                .view(id.clone())
                .unwrap()
                .contains("NullPointerException")
        );
        if crash::BUILT_IN_EMAIL.trim().is_empty() {
            assert!(
                reports
                    .email(
                        id.clone(),
                        CrashEndpoint {
                            kind: CrashEndpointKind::Email,
                            address: String::new(),
                        },
                    )
                    .is_err()
            );
            assert!(
                reports
                    .email(
                        id.clone(),
                        CrashEndpoint {
                            kind: CrashEndpointKind::Inkstead,
                            address: String::new(),
                        },
                    )
                    .is_err()
            );
        }
        assert!(
            reports
                .email(id.clone(), e)
                .unwrap()
                .mailto_url
                .starts_with("mailto:me@example.org")
        );
        reports.mark_offered().unwrap();
        assert_eq!(
            reports.launch_action(CrashSetting::Ask),
            CrashLaunchAction::Nothing
        );
        assert!(!reports.launch_begin(0).safe_mode);
        reports.delete(id).unwrap();
        assert!(reports.reports().is_empty());
    }
}
