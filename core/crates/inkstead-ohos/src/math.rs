// SPDX-License-Identifier: GPL-3.0-or-later

//! Math (AUD-18) and graphs (AUD-19), the same calls as the UniFFI
//! bindings. Failures come back in an `error` field instead of a thrown
//! error, so the input line can show them. A handwritten formula is read
//! with Core Vision Kit through `prepareSelection` and `finish`, then
//! `mathFromWords` turns the words into LaTeX.

// The free functions are called only from ArkTS.
#![cfg_attr(test, allow(dead_code))]

use inkstead_core::math::{self, graph, recognize as mrec};
use std::sync::Arc;

use inkstead_core::recognize as rec;
use napi_derive_ohos::napi;
use napi_ohos::bindgen_prelude::AsyncTask;
use napi_ohos::{Env, Task};

use crate::ink::InkPage;
use crate::{InkLibrary, to_js_error};

#[napi(object)]
pub struct MathSettings {
    /// Decimal places shown (4 by default).
    pub decimals: u32,
    pub degrees: bool,
    /// `.`, `,` or `٫`.
    pub separator: String,
}

impl MathSettings {
    pub(crate) fn core(&self) -> math::MathSettings {
        math::MathSettings {
            decimals: self.decimals,
            degrees: self.degrees,
            separator: self.separator.chars().next().unwrap_or('.'),
        }
    }
}

/// `code`: `syntax`, `unsupported`, `unknowns`, `too-many-unknowns`,
/// `no-unknown`, `undefined`, `no-solution`, `always-true`.
#[napi(object)]
pub struct MathFailure {
    pub code: String,
    pub detail: String,
}

fn failure(e: &math::MathError) -> Option<MathFailure> {
    Some(MathFailure {
        code: e.code().to_owned(),
        detail: e.to_string(),
    })
}

#[napi(object)]
pub struct MathAnswer {
    pub value: f64,
    pub text: String,
    pub latex: String,
    pub error: Option<MathFailure>,
}

#[napi(object)]
pub struct MathSolution {
    pub variable: String,
    pub values: Vec<f64>,
    pub texts: Vec<String>,
    pub exact: bool,
    pub error: Option<MathFailure>,
}

#[napi(object)]
pub struct MathText {
    pub text: String,
    pub error: Option<MathFailure>,
}

#[napi(object)]
pub struct MathAbilities {
    pub evaluate: bool,
    pub solve: bool,
    pub graph: bool,
    pub unknowns: Vec<String>,
    pub error: Option<MathFailure>,
}

#[napi]
pub fn math_evaluate(formula: String, settings: MathSettings) -> MathAnswer {
    match math::evaluate(&formula, &settings.core()) {
        Ok(a) => MathAnswer {
            value: a.value,
            text: a.text,
            latex: a.latex,
            error: None,
        },
        Err(e) => MathAnswer {
            value: f64::NAN,
            text: String::new(),
            latex: String::new(),
            error: failure(&e),
        },
    }
}

#[napi]
pub fn math_solve(formula: String, settings: MathSettings, from: f64, to: f64) -> MathSolution {
    match math::solve(&formula, &settings.core(), from, to) {
        Ok(s) => MathSolution {
            variable: s.variable,
            values: s.values,
            texts: s.texts,
            exact: s.exact,
            error: None,
        },
        Err(e) => MathSolution {
            variable: String::new(),
            values: Vec::new(),
            texts: Vec::new(),
            exact: false,
            error: failure(&e),
        },
    }
}

fn text_result(r: Result<String, math::MathError>) -> MathText {
    match r {
        Ok(text) => MathText { text, error: None },
        Err(e) => MathText {
            text: String::new(),
            error: failure(&e),
        },
    }
}

#[napi]
pub fn math_latex(formula: String, settings: MathSettings) -> MathText {
    text_result(math::normalize_latex(&formula, &settings.core()))
}

#[napi]
pub fn math_display_text(formula: String, settings: MathSettings) -> MathText {
    text_result(math::display_text(&formula, &settings.core()))
}

#[napi]
pub fn math_abilities(formula: String, settings: MathSettings) -> MathAbilities {
    match math::abilities(&formula, &settings.core()) {
        Ok(a) => MathAbilities {
            evaluate: a.evaluate,
            solve: a.solve,
            graph: a.graph,
            unknowns: a.unknowns,
            error: None,
        },
        Err(e) => MathAbilities {
            evaluate: false,
            solve: false,
            graph: false,
            unknowns: Vec::new(),
            error: failure(&e),
        },
    }
}

#[napi]
pub fn math_format_number(value: f64, settings: MathSettings) -> String {
    math::format_number(value, &settings.core())
}

#[napi]
pub fn math_engine_available() -> bool {
    mrec::math_engine_available()
}

#[napi]
pub fn math_object_json(latex: String, x: f64, y: f64, from_strokes: Vec<String>) -> String {
    math::math_object_json(&latex, x, y, &from_strokes)
}

/// A recognized word, from `TextRecognition.finish`.
#[napi(object)]
pub struct MathWord {
    pub text: String,
    pub alt: Vec<String>,
    pub conf: f64,
}

#[napi(object)]
pub struct MathCandidate {
    pub latex: String,
    pub conf: f64,
}

#[napi(object)]
pub struct MathRecognition {
    pub candidates: Vec<MathCandidate>,
    pub engine: String,
    pub from_text: bool,
}

/// Readings of a handwritten formula from the words the text recognizer
/// found in it (best first, up to three).
#[napi]
pub fn math_from_words(
    words: Vec<MathWord>,
    engine: String,
    settings: MathSettings,
) -> MathRecognition {
    let file = rec::TextFile {
        format: rec::files::TEXT_FORMAT.to_owned(),
        engine: engine.clone(),
        engine_version: String::new(),
        lang: Vec::new(),
        ink_hash: String::new(),
        words: words
            .into_iter()
            .map(|w| rec::Word {
                text: w.text,
                alt: w.alt,
                conf: w.conf,
                bbox: [0.0; 4],
                line: 0,
                strokes: Vec::new(),
            })
            .collect(),
        fixes: Vec::new(),
    };
    MathRecognition {
        candidates: mrec::candidates_from_text(&file, &settings.core())
            .into_iter()
            .map(|c| MathCandidate {
                latex: c.latex,
                conf: c.conf,
            })
            .collect(),
        engine,
        from_text: true,
    }
}

#[napi(object)]
pub struct GraphPoint {
    pub x: f64,
    pub y: f64,
}

/// Polylines `[x0, y0, x1, y1, …]` in graph coordinates; draw each one on
/// its own.
#[napi(object)]
pub struct GraphCurve {
    pub segments: Vec<Vec<f64>>,
    pub points: Vec<f64>,
    pub color: String,
    pub style: String,
    pub error: Option<String>,
    pub label: String,
}

#[napi(object)]
pub struct GraphPlot {
    pub xmin: f64,
    pub xmax: f64,
    pub ymin: f64,
    pub ymax: f64,
    pub x_ticks: Vec<f64>,
    pub y_ticks: Vec<f64>,
    pub curves: Vec<GraphCurve>,
}

/// `kind`: `zero`, `minimum`, `maximum`, `intersection`.
#[napi(object)]
pub struct GraphFeature {
    pub kind: String,
    pub x: f64,
    pub y: f64,
    pub series: u32,
    pub other: Option<u32>,
}

fn spec_of(object_json: &str) -> graph::GraphSpec {
    graph::GraphSpec::from_json(object_json).unwrap_or_default()
}

fn flat(points: &[[f64; 2]]) -> Vec<f64> {
    points.iter().flat_map(|p| [p[0], p[1]]).collect()
}

#[napi]
pub fn graph_plot(
    object_json: String,
    width_px: u32,
    height_px: u32,
    settings: MathSettings,
) -> GraphPlot {
    let p = graph::plot(
        &spec_of(&object_json),
        width_px,
        height_px,
        &settings.core(),
    );
    GraphPlot {
        xmin: p.xmin,
        xmax: p.xmax,
        ymin: p.ymin,
        ymax: p.ymax,
        x_ticks: p.x_ticks,
        y_ticks: p.y_ticks,
        curves: p
            .curves
            .into_iter()
            .map(|c| GraphCurve {
                segments: c.segments.iter().map(|s| flat(s.as_slice())).collect(),
                points: flat(&c.points),
                color: c.color,
                style: c.style,
                error: c.error,
                label: c.label,
            })
            .collect(),
    }
}

#[napi]
pub fn graph_features(object_json: String, settings: MathSettings) -> Vec<GraphFeature> {
    graph::features(&spec_of(&object_json), &settings.core())
        .into_iter()
        .map(|f| GraphFeature {
            kind: match f.kind {
                graph::FeatureKind::Zero => "zero",
                graph::FeatureKind::Minimum => "minimum",
                graph::FeatureKind::Maximum => "maximum",
                graph::FeatureKind::Intersection => "intersection",
            }
            .to_owned(),
            x: f.x,
            y: f.y,
            series: f.series,
            other: f.other,
        })
        .collect()
}

#[napi]
pub fn graph_trace(
    object_json: String,
    series: u32,
    x: f64,
    y: f64,
    settings: MathSettings,
) -> Option<GraphPoint> {
    graph::trace(
        &spec_of(&object_json),
        series as usize,
        x,
        y,
        &settings.core(),
    )
    .map(|p| GraphPoint { x: p[0], y: p[1] })
}

#[napi]
pub fn graph_object_json(exprs: Vec<String>, x: f64, y: f64, settings: MathSettings) -> String {
    graph::new_object_json(&exprs, x, y, &settings.core())
}

#[napi]
pub fn graph_series_patch(
    object_json: String,
    exprs: Vec<String>,
    settings: MathSettings,
) -> String {
    graph::series_patch(&object_json, &exprs, &settings.core())
}

#[napi]
pub fn graph_parameters(exprs: Vec<String>, settings: MathSettings) -> Vec<String> {
    graph::parameters(&exprs, &settings.core())
}

/// The math model (AUD-18) for the recognition settings.
#[napi(object)]
pub struct MathModelInfo {
    pub id: String,
    pub available: bool,
    pub installed: bool,
    pub download_bytes: i64,
    pub version: Option<String>,
    pub newer_version: Option<String>,
    pub license: String,
}

impl From<math::model::MathModelState> for MathModelInfo {
    fn from(m: math::model::MathModelState) -> Self {
        MathModelInfo {
            id: m.id,
            available: m.manifest.is_some(),
            installed: m.installed.is_some(),
            download_bytes: i64::try_from(m.manifest.as_ref().map_or(0, |x| x.size))
                .unwrap_or(i64::MAX),
            version: m.installed.as_ref().map(|i| i.version.clone()),
            newer_version: m.newer_version,
            license: m.manifest.map(|x| x.license).unwrap_or_default(),
        }
    }
}

#[napi]
pub fn default_math_model() -> String {
    math::model::DEFAULT_MATH_MODEL.to_owned()
}

/// Downloads a math model on a worker thread; resolves to its size.
pub struct MathFetchTask(Option<Box<dyn FnOnce() -> inkstead_core::Result<u64> + Send>>);

impl Task for MathFetchTask {
    type Output = u64;
    type JsValue = i64;

    fn compute(&mut self) -> napi_ohos::Result<Self::Output> {
        let run = self
            .0
            .take()
            .ok_or_else(|| napi_ohos::Error::from_reason("already run"))?;
        run().map_err(to_js_error)
    }

    fn resolve(&mut self, _env: Env, output: Self::Output) -> napi_ohos::Result<Self::JsValue> {
        Ok(i64::try_from(output).unwrap_or(i64::MAX))
    }
}

#[napi]
impl InkLibrary {
    #[napi]
    pub fn math_models(&self) -> Vec<MathModelInfo> {
        self.with(|lib| lib.math_models())
            .into_iter()
            .map(Into::into)
            .collect()
    }

    /// Resolves to the model's size in bytes once it is installed.
    #[napi(ts_return_type = "Promise<number>")]
    pub fn download_math_model(
        &self,
        id: String,
        base_url: Option<String>,
    ) -> AsyncTask<MathFetchTask> {
        let lib = Arc::clone(&self.inner);
        AsyncTask::new(MathFetchTask(Some(Box::new(move || {
            lib.download_math_model(&id, base_url.as_deref())
                .map(|i| i.size)
        }))))
    }

    #[napi]
    pub fn delete_math_model(&self, id: String) -> napi_ohos::Result<()> {
        self.with(|lib| lib.delete_math_model(&id))
            .map_err(to_js_error)
    }

    #[napi]
    pub fn math_model_installed(&self) -> bool {
        self.with(|lib| lib.math_model_installed())
    }
}

/// Reads strokes with the math model on a worker thread.
pub struct MathModelTask {
    strokes: Vec<inkstead_core::ink::Stroke>,
    settings: math::MathSettings,
}

impl Task for MathModelTask {
    type Output = Option<mrec::MathRecognition>;
    type JsValue = Option<MathRecognition>;

    fn compute(&mut self) -> napi_ohos::Result<Self::Output> {
        if !mrec::math_engine_available() {
            return Ok(None);
        }
        mrec::recognize_math(
            &self.strokes,
            None,
            None,
            &rec::RecognizeOptions::default(),
            &self.settings,
        )
        .map(Some)
        .map_err(to_js_error)
    }

    fn resolve(&mut self, _env: Env, output: Self::Output) -> napi_ohos::Result<Self::JsValue> {
        Ok(output.map(|r| MathRecognition {
            candidates: r
                .candidates
                .into_iter()
                .map(|c| MathCandidate {
                    latex: c.latex,
                    conf: c.conf,
                })
                .collect(),
            engine: r.engine,
            from_text: r.from_text,
        }))
    }
}

#[napi]
impl InkPage {
    /// "Math" with the downloaded math model: resolves to `null` when no
    /// model is installed, so the caller falls back to Core Vision Kit and
    /// `mathFromWords`.
    #[napi(ts_return_type = "Promise<MathRecognition | null>")]
    pub fn recognize_math_with_model(
        &self,
        ids: Vec<String>,
        settings: MathSettings,
    ) -> AsyncTask<MathModelTask> {
        let wanted: std::collections::BTreeSet<String> = ids.into_iter().collect();
        let strokes = self
            .editor()
            .page()
            .strokes()
            .into_iter()
            .filter(|s| wanted.contains(s.id.as_str()))
            .collect();
        AsyncTask::new(MathModelTask {
            strokes,
            settings: settings.core(),
        })
    }
}
