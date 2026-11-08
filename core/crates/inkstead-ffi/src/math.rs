// SPDX-License-Identifier: GPL-3.0-or-later

//! Math (AUD-18) and graphs (AUD-19): evaluating, solving and writing
//! formulas, reading a handwritten formula, and sampling graph objects
//! for the apps to draw.

use std::collections::BTreeSet;

use inkstead_core::math::{self, graph, recognize as mrec};

use crate::ink::InkPage;
use crate::recognize::{Adapter, RecognizeSettings, TextRecognizerAdapter, engine};
use crate::{InkLibrary, InksteadError, core};

/// The AUD-18 settings.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct MathSettings {
    /// Decimal places shown (4 by default).
    pub decimals: u32,
    /// Angles in degrees instead of radians.
    pub degrees: bool,
    /// The decimal separator to write and read: `.`, `,` or `٫`.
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

/// Why a formula could not be evaluated or solved. `code` is one of
/// `syntax`, `unsupported`, `unknowns`, `too-many-unknowns`, `no-unknown`,
/// `undefined`, `no-solution`, `always-true`; `detail` is English.
#[derive(Debug, thiserror::Error, uniffi::Error)]
pub enum MathError {
    #[error("{detail}")]
    Failed { code: String, detail: String },
}

impl From<math::MathError> for MathError {
    fn from(e: math::MathError) -> Self {
        MathError::Failed {
            code: e.code().to_owned(),
            detail: e.to_string(),
        }
    }
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct MathAnswer {
    pub value: f64,
    /// As the app shows it.
    pub text: String,
    /// What was evaluated, as LaTeX.
    pub latex: String,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct MathSolution {
    pub variable: String,
    /// Small to large.
    pub values: Vec<f64>,
    pub texts: Vec<String>,
    /// Solved with the linear or quadratic formula.
    pub exact: bool,
}

/// Which buttons to offer for a formula.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct MathAbilities {
    pub evaluate: bool,
    pub solve: bool,
    pub graph: bool,
    pub unknowns: Vec<String>,
}

/// "Evaluate": the value of an expression without unknowns (a trailing
/// `=` is fine).
#[uniffi::export]
pub fn math_evaluate(formula: String, settings: MathSettings) -> Result<MathAnswer, MathError> {
    let a = math::evaluate(&formula, &settings.core())?;
    Ok(MathAnswer {
        value: a.value,
        text: a.text,
        latex: a.latex,
    })
}

/// "Solve" for the one unknown; numeric solutions are looked for between
/// `from` and `to`.
#[uniffi::export]
pub fn math_solve(
    formula: String,
    settings: MathSettings,
    from: f64,
    to: f64,
) -> Result<MathSolution, MathError> {
    let s = math::solve(&formula, &settings.core(), from, to)?;
    Ok(MathSolution {
        variable: s.variable,
        values: s.values,
        texts: s.texts,
        exact: s.exact,
    })
}

/// The formula (typed or LaTeX) as clean LaTeX, for "Insert as formula"
/// and "Copy LaTeX".
#[uniffi::export]
pub fn math_latex(formula: String, settings: MathSettings) -> Result<String, MathError> {
    Ok(math::normalize_latex(&formula, &settings.core())?)
}

/// The formula as one line of plain text (`3/4 + 2⁵`), as a formula object
/// shows it on the page.
#[uniffi::export]
pub fn math_display_text(formula: String, settings: MathSettings) -> Result<String, MathError> {
    Ok(math::display_text(&formula, &settings.core())?)
}

#[uniffi::export]
pub fn math_abilities(formula: String, settings: MathSettings) -> Result<MathAbilities, MathError> {
    let a = math::abilities(&formula, &settings.core())?;
    Ok(MathAbilities {
        evaluate: a.evaluate,
        solve: a.solve,
        graph: a.graph,
        unknowns: a.unknowns,
    })
}

/// A number as the app shows it.
#[uniffi::export]
pub fn math_format_number(value: f64, settings: MathSettings) -> String {
    math::format_number(value, &settings.core())
}

/// Whether a math engine reads handwritten formulas: a math model is
/// installed (see `InkLibrary.math_models`). Otherwise
/// `InkPage.recognize_math` goes through the text recognizer.
#[uniffi::export]
pub fn math_engine_available() -> bool {
    mrec::math_engine_available()
}

/// The JSON for `add_object` of a formula object at `x`, `y` (pt).
/// `from_strokes` are the handwritten strokes it came from.
#[uniffi::export]
pub fn math_object_json(latex: String, x: f64, y: f64, from_strokes: Vec<String>) -> String {
    math::math_object_json(&latex, x, y, &from_strokes)
}

/// The math model (AUD-18) for the recognition settings.
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct MathModelInfo {
    pub id: String,
    /// In the verified model list, so it can be downloaded.
    pub available: bool,
    pub installed: bool,
    /// Exact size from the model list, 0 when not known.
    pub download_bytes: u64,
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
            download_bytes: m.manifest.as_ref().map_or(0, |x| x.size),
            version: m.installed.as_ref().map(|i| i.version.clone()),
            newer_version: m.newer_version,
            license: m.manifest.map(|x| x.license).unwrap_or_default(),
        }
    }
}

/// The id of the math model the settings offer.
#[uniffi::export]
pub fn default_math_model() -> String {
    math::model::DEFAULT_MATH_MODEL.to_owned()
}

#[uniffi::export]
impl InkLibrary {
    /// Math models in the signed model list and the ones installed.
    pub fn math_models(&self) -> Vec<MathModelInfo> {
        self.with(|lib| lib.math_models())
            .into_iter()
            .map(Into::into)
            .collect()
    }

    /// Downloads a math model (blocking; progress through
    /// `speech_model_download` with the model's id).
    pub fn download_math_model(
        &self,
        id: String,
        base_url: Option<String>,
    ) -> Result<(), InksteadError> {
        self.with(|lib| lib.download_math_model(&id, base_url.as_deref()))?;
        Ok(())
    }

    pub fn delete_math_model(&self, id: String) -> Result<(), InksteadError> {
        Ok(self.with(|lib| lib.delete_math_model(&id))?)
    }

    /// A math model is installed, so "Math" reads handwriting itself.
    pub fn math_model_installed(&self) -> bool {
        self.with(|lib| lib.math_model_installed())
    }
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct MathCandidate {
    pub latex: String,
    pub conf: f64,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct MathRecognition {
    /// Best guess first, then up to two alternatives.
    pub candidates: Vec<MathCandidate>,
    pub engine: String,
    /// Read through the text recognizer (no math engine available).
    pub from_text: bool,
}

#[uniffi::export]
impl InkPage {
    /// "Math" with the downloaded math model alone (AUD-18): `None` when no
    /// model is installed. For a build without a platform recognizer (the
    /// F-Droid one). Call off the main thread.
    pub fn recognize_math_with_model(
        &self,
        ids: Vec<String>,
        math_settings: MathSettings,
    ) -> Result<Option<MathRecognition>, InksteadError> {
        if !mrec::math_engine_available() {
            return Ok(None);
        }
        let wanted: BTreeSet<String> = ids.into_iter().collect();
        let strokes: Vec<core::ink::Stroke> = self
            .editor()
            .page()
            .strokes()
            .into_iter()
            .filter(|s| wanted.contains(s.id.as_str()))
            .collect();
        let r = mrec::recognize_math(
            &strokes,
            None,
            None,
            &inkstead_core::recognize::RecognizeOptions::default(),
            &math_settings.core(),
        )?;
        Ok(Some(MathRecognition {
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

    /// "Math" on a lasso selection (AUD-18): reads the strokes `ids` as a
    /// formula. Without a math engine the platform's text recognizer reads
    /// them and the core turns the words into LaTeX. Call off the main
    /// thread.
    pub fn recognize_math(
        &self,
        ids: Vec<String>,
        platform: Box<dyn TextRecognizerAdapter>,
        settings: RecognizeSettings,
        math_settings: MathSettings,
    ) -> Result<MathRecognition, InksteadError> {
        let wanted: BTreeSet<String> = ids.into_iter().collect();
        let strokes: Vec<core::ink::Stroke> = self
            .editor()
            .page()
            .strokes()
            .into_iter()
            .filter(|s| wanted.contains(s.id.as_str()))
            .collect();
        let platform = Adapter(platform);
        let text = engine(&platform, &settings)?;
        let r = mrec::recognize_math(
            &strokes,
            None,
            Some(text),
            &settings.options(),
            &math_settings.core(),
        )?;
        Ok(MathRecognition {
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
        })
    }
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct GraphPoint {
    pub x: f64,
    pub y: f64,
}

/// One series ready to draw.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct GraphCurve {
    /// Polylines, each `[x0, y0, x1, y1, …]` in graph coordinates; draw
    /// each one separately (the gaps are jumps and asymptotes).
    pub segments: Vec<Vec<f64>>,
    /// Table points, `[x0, y0, x1, y1, …]`.
    pub points: Vec<f64>,
    /// `#RRGGBB`.
    pub color: String,
    /// `solid`, `dashed` or `dotted` (e-ink uses the style, not the color).
    pub style: String,
    /// Why the series is empty, for its input line.
    pub error: Option<String>,
    /// The series as one line of text.
    pub label: String,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct GraphPlot {
    pub xmin: f64,
    pub xmax: f64,
    pub ymin: f64,
    pub ymax: f64,
    /// Grid lines, empty when the grid is off.
    pub x_ticks: Vec<f64>,
    pub y_ticks: Vec<f64>,
    pub curves: Vec<GraphCurve>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum GraphFeatureKind {
    Zero,
    Minimum,
    Maximum,
    Intersection,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct GraphFeature {
    pub kind: GraphFeatureKind,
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

/// Samples the graph object (its JSON as the canvas has it) for a view of
/// `width_px` by `height_px` on screen.
#[uniffi::export]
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

/// Zeros, minima, maxima and crossings in the view, for one-tap marks.
#[uniffi::export]
pub fn graph_features(object_json: String, settings: MathSettings) -> Vec<GraphFeature> {
    graph::features(&spec_of(&object_json), &settings.core())
        .into_iter()
        .map(|f| GraphFeature {
            kind: match f.kind {
                graph::FeatureKind::Zero => GraphFeatureKind::Zero,
                graph::FeatureKind::Minimum => GraphFeatureKind::Minimum,
                graph::FeatureKind::Maximum => GraphFeatureKind::Maximum,
                graph::FeatureKind::Intersection => GraphFeatureKind::Intersection,
            },
            x: f.x,
            y: f.y,
            series: f.series,
            other: f.other,
        })
        .collect()
}

/// The point of series `series` nearest to a tap at `x`, `y` (graph
/// coordinates), for "tap a curve to see its coordinates".
#[uniffi::export]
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

/// The JSON for `add_object` of a graph with the series `exprs` at `x`, `y`
/// (pt), sliders for its parameters and the default window.
#[uniffi::export]
pub fn graph_object_json(exprs: Vec<String>, x: f64, y: f64, settings: MathSettings) -> String {
    graph::new_object_json(&exprs, x, y, &settings.core())
}

/// A merge patch for `update_object` that sets the series of the graph
/// `object_json` to `exprs` (keeping the colors of the ones that stay) and
/// its sliders to what they use.
#[uniffi::export]
pub fn graph_series_patch(
    object_json: String,
    exprs: Vec<String>,
    settings: MathSettings,
) -> String {
    graph::series_patch(&object_json, &exprs, &settings.core())
}

/// The parameters (sliders) the series need, sorted.
#[uniffi::export]
pub fn graph_parameters(exprs: Vec<String>, settings: MathSettings) -> Vec<String> {
    graph::parameters(&exprs, &settings.core())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn s() -> MathSettings {
        MathSettings {
            decimals: 4,
            degrees: false,
            separator: ".".into(),
        }
    }

    #[test]
    fn evaluates_solves_and_graphs() {
        assert_eq!(
            math_evaluate("\\frac{3}{4}+2^5".into(), s()).unwrap().text,
            "32.75"
        );
        match math_evaluate("1/0".into(), s()) {
            Err(MathError::Failed { code, .. }) => assert_eq!(code, "undefined"),
            other => panic!("{other:?}"),
        }
        assert_eq!(
            math_solve("x^2 = 9".into(), s(), -10.0, 10.0)
                .unwrap()
                .texts,
            ["-3", "3"]
        );
        let json = graph_object_json(vec!["y = a*x^2".into()], 10.0, 20.0, s());
        let plot = graph_plot(json.clone(), 400, 300, s());
        assert_eq!(plot.curves.len(), 1);
        assert!(!plot.curves[0].segments.is_empty());
        assert_eq!(plot.curves[0].segments[0].len() % 2, 0);
        assert_eq!(
            graph_trace(json.clone(), 0, 2.0, 0.0, s()),
            Some(GraphPoint { x: 2.0, y: 4.0 })
        );
        let patch = graph_series_patch(json, vec!["y = b*x".into()], s());
        assert!(patch.contains("\"a\":null"), "{patch}");
        assert!(math_object_json("x^{2}".into(), 1.0, 2.0, vec![]).contains("\"type\":\"math\""));
        assert!(!math_engine_available());
    }
}
