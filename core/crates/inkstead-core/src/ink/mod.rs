// SPDX-License-Identifier: GPL-3.0-or-later

//! Ink types: points, strokes and their style.
//!
//! Values are stored as integers in fixed units (see [`InkPoint`]), so a stroke
//! has exactly the same numbers on every device and every platform.

pub mod fill;
pub mod geometry;
pub mod grain;
pub mod inkj;
pub mod modifier;
pub mod points;
pub mod pressure;
pub mod svg;
pub mod watercolor;
pub mod wet;

use std::fmt;

use serde::{Deserialize, Serialize};
use serde_json::{Map, Value};

use crate::ids::{LayerId, StrokeId};

/// Marks an unknown pressure, altitude, azimuth or roll.
pub const UNKNOWN: i32 = -1;

/// One sampled point of a stroke.
///
/// Units, chosen so that every value is an integer:
///
/// | Field | Unit | Unknown |
/// |---|---|---|
/// | `x`, `y` | 1/100 pt from the page's top left corner | never unknown |
/// | `pressure` | 0 to 1000 (normalized, 1000 = the pen's maximum) | `-1` |
/// | `altitude` | 1/100 degree, 0 = pen flat on the glass, 9000 = upright | `-1` |
/// | `azimuth` | 1/100 degree, 0 to 35999, clockwise from the page's +x axis | `-1` |
/// | `t` | milliseconds since the first point of the stroke | never unknown |
/// | `roll` | 1/100 degree, 0 to 35999 (barrel roll, Apple Pencil Pro) | `-1` |
///
/// Tilt is stored as altitude: a tilt of 30 degrees from upright is an
/// altitude of 60 degrees.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct InkPoint {
    pub x: i32,
    pub y: i32,
    pub pressure: i32,
    pub altitude: i32,
    pub azimuth: i32,
    pub t: i32,
    pub roll: i32,
}

fn hundredths(value: f64) -> i32 {
    (value * 100.0).round() as i32
}

fn angle_hundredths(degrees: f64) -> i32 {
    hundredths(degrees.rem_euclid(360.0)).rem_euclid(36_000)
}

impl InkPoint {
    /// A point at `(x, y)` in pt, `t` ms after the stroke started, with every
    /// optional channel unknown.
    pub fn new(x_pt: f64, y_pt: f64, t_ms: u32) -> Self {
        InkPoint {
            x: hundredths(x_pt),
            y: hundredths(y_pt),
            pressure: UNKNOWN,
            altitude: UNKNOWN,
            azimuth: UNKNOWN,
            t: t_ms.min(i32::MAX as u32) as i32,
            roll: UNKNOWN,
        }
    }

    /// Sets the pressure from a normalized value in 0..=1 (clamped).
    pub fn with_pressure(mut self, pressure: f64) -> Self {
        self.pressure = (pressure.clamp(0.0, 1.0) * 1000.0).round() as i32;
        self
    }

    /// Sets the altitude in degrees, clamped to 0..=90.
    pub fn with_altitude(mut self, degrees: f64) -> Self {
        self.altitude = hundredths(degrees.clamp(0.0, 90.0));
        self
    }

    /// Sets the tilt in degrees from upright (0 = upright, 90 = flat).
    pub fn with_tilt(self, degrees: f64) -> Self {
        self.with_altitude(90.0 - degrees.clamp(0.0, 90.0))
    }

    /// Sets the azimuth in degrees; any value is wrapped into 0..360.
    pub fn with_azimuth(mut self, degrees: f64) -> Self {
        self.azimuth = angle_hundredths(degrees);
        self
    }

    /// Sets the barrel roll in degrees; any value is wrapped into 0..360.
    pub fn with_roll(mut self, degrees: f64) -> Self {
        self.roll = angle_hundredths(degrees);
        self
    }

    pub fn x_pt(&self) -> f64 {
        f64::from(self.x) / 100.0
    }

    pub fn y_pt(&self) -> f64 {
        f64::from(self.y) / 100.0
    }

    /// Pressure in 0..=1, or `None` when unknown.
    pub fn pressure_fraction(&self) -> Option<f64> {
        (self.pressure >= 0).then(|| f64::from(self.pressure) / 1000.0)
    }

    pub fn altitude_degrees(&self) -> Option<f64> {
        (self.altitude >= 0).then(|| f64::from(self.altitude) / 100.0)
    }

    pub fn tilt_degrees(&self) -> Option<f64> {
        self.altitude_degrees().map(|a| 90.0 - a)
    }

    pub fn azimuth_degrees(&self) -> Option<f64> {
        (self.azimuth >= 0).then(|| f64::from(self.azimuth) / 100.0)
    }

    pub fn roll_degrees(&self) -> Option<f64> {
        (self.roll >= 0).then(|| f64::from(self.roll) / 100.0)
    }
}

macro_rules! open_enum {
    ($(#[$meta:meta])* $name:ident { $($(#[$vmeta:meta])* $variant:ident => $text:literal),+ $(,)? }) => {
        $(#[$meta])*
        ///
        /// Values this version does not know are kept as `Other` and written
        /// back unchanged.
        #[derive(Clone, Debug, PartialEq, Eq, Hash, Serialize, Deserialize)]
        #[serde(from = "String", into = "String")]
        pub enum $name {
            $($(#[$vmeta])* $variant,)+
            Other(String),
        }

        impl $name {
            pub fn as_str(&self) -> &str {
                match self {
                    $($name::$variant => $text,)+
                    $name::Other(s) => s,
                }
            }
        }

        impl From<String> for $name {
            fn from(s: String) -> Self {
                match s.as_str() {
                    $($text => $name::$variant,)+
                    _ => $name::Other(s),
                }
            }
        }

        impl From<$name> for String {
            fn from(v: $name) -> String {
                v.as_str().to_owned()
            }
        }

        impl fmt::Display for $name {
            fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
                f.write_str(self.as_str())
            }
        }
    };
}

open_enum!(
    /// The pen type of a stroke.
    Tool {
        Ballpoint => "ballpoint",
        Fountain => "fountain",
        Pencil => "pencil",
        Highlighter => "highlighter",
        /// Flat nib at an angle (PEN-28), M4.
        Calligraphy => "calligraphy",
        /// Soft marker with feathered edges (PEN-28), M4.
        SoftPaint => "softpaint",
        /// Pressure and speed brush (PEN-28), M4.
        Brush => "brush",
        /// Masking tape (PEN-22), M4.
        Tape => "tape",
        /// Watercolor brush (PEN-34), M12.
        Watercolor => "watercolor",
    }
);

open_enum!(
    /// How a stroke's line is drawn.
    #[derive(Default)]
    LineStyle {
        #[default]
        Solid => "solid",
        Dashed => "dashed",
        Dotted => "dotted",
    }
);

/// An sRGB color with alpha, written as `#RRGGBBAA` (uppercase hex).
/// `#RRGGBB` is accepted on input and gets alpha `FF`.
#[derive(Clone, Debug, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(try_from = "String", into = "String")]
pub struct Color(String);

impl Color {
    pub fn rgba(r: u8, g: u8, b: u8, a: u8) -> Self {
        Color(format!("#{r:02X}{g:02X}{b:02X}{a:02X}"))
    }

    pub fn parse(s: &str) -> Result<Self, String> {
        let hex = s
            .strip_prefix('#')
            .ok_or_else(|| format!("color {s:?} does not start with '#'"))?;
        if !hex.bytes().all(|b| b.is_ascii_hexdigit()) {
            return Err(format!("color {s:?} is not hexadecimal"));
        }
        match hex.len() {
            8 => Ok(Color(format!("#{}", hex.to_ascii_uppercase()))),
            6 => Ok(Color(format!("#{}FF", hex.to_ascii_uppercase()))),
            _ => Err(format!("color {s:?} must be #RRGGBBAA or #RRGGBB")),
        }
    }

    pub fn as_str(&self) -> &str {
        &self.0
    }
}

impl TryFrom<String> for Color {
    type Error = String;

    fn try_from(s: String) -> Result<Self, Self::Error> {
        Color::parse(&s)
    }
}

impl From<Color> for String {
    fn from(c: Color) -> String {
        c.0
    }
}

/// Pen parameters. `formula` is the version of the pen geometry formula the
/// stroke was made with, so later improvements never change old strokes.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
pub struct Brush {
    #[serde(default = "Brush::default_formula")]
    pub formula: u32,
    /// Smoothing strength, 0 to 100.
    #[serde(default)]
    pub smoothing: u32,
    /// Tapered start and end.
    #[serde(default)]
    pub taper: bool,
    /// Fields this version does not know, kept as they are.
    #[serde(flatten)]
    pub extra: Map<String, Value>,
}

impl Brush {
    fn default_formula() -> u32 {
        1
    }

    /// Nib angle of the calligraphy pen in degrees (`nibAngle`, M4).
    /// Missing reads as 30.
    pub fn nib_angle(&self) -> f64 {
        self.extra
            .get("nibAngle")
            .and_then(Value::as_f64)
            .unwrap_or(30.0)
    }

    /// Thick to thin ratio of the calligraphy nib (`ratio`, M4). Missing
    /// reads as 6.
    pub fn ratio(&self) -> f64 {
        self.extra
            .get("ratio")
            .and_then(Value::as_f64)
            .filter(|r| r.is_finite() && *r >= 1.0)
            .unwrap_or(6.0)
    }
}

impl Default for Brush {
    fn default() -> Self {
        Brush {
            formula: 1,
            smoothing: 0,
            taper: false,
            extra: Map::new(),
        }
    }
}

/// The look of a stroke. These fields can change after the stroke is drawn
/// (recolor, change width), so they are stored together and replaced as one.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct StrokeStyle {
    pub tool: Tool,
    #[serde(default)]
    pub brush: Brush,
    pub color: Color,
    /// Display P3 color as `[r, g, b, a]` floats in 0..=1, when the stroke was
    /// drawn in a wide-gamut color. `color` is the sRGB fallback.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub color_p3: Option<[f64; 4]>,
    /// Stroke opacity in 0..=1 on top of the color's alpha. Absent means 1.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub opacity: Option<f64>,
    /// Base width in pt.
    pub width: f64,
    #[serde(default)]
    pub line_style: LineStyle,
}

impl StrokeStyle {
    pub fn new(tool: Tool, color: Color, width: f64) -> Self {
        StrokeStyle {
            tool,
            brush: Brush::default(),
            color,
            color_p3: None,
            opacity: None,
            width,
            line_style: LineStyle::Solid,
        }
    }

    /// The style for a new stroke drawn with a pen of the pen box: the
    /// current geometry formula, the pen's default smoothing (PEN-07) and
    /// tapered ends for the fountain pen.
    pub fn for_pen(tool: Tool, color: Color, width: f64) -> Self {
        let mut style = StrokeStyle::new(tool, color, width);
        style.brush = Brush {
            formula: geometry::FORMULA,
            smoothing: geometry::default_smoothing(&style.tool),
            taper: matches!(style.tool, Tool::Fountain),
            extra: Map::new(),
        };
        style
    }
}

/// Stroke fields added in M4. They live in [`Stroke::extra`], so older
/// cores keep them unchanged and the file layout of M1 strokes does not
/// move.
pub mod fields {
    /// Recognized or drawn shape (PEN-18, PEN-19): an object with `type`.
    pub const SHAPE: &str = "shape";
    /// Fill color of a closed shape, `#RRGGBBAA`.
    pub const FILL: &str = "fill";
    /// Arrowheads: `none`, `start`, `end` or `both`.
    pub const HEADS: &str = "heads";
    /// Tape pattern (PEN-22): `solid`, `stripes`, `dots`, `checks`, `washi`.
    pub const PATTERN: &str = "pattern";
    /// Id of the stroke a mirrored stroke copies (PEN-29).
    pub const MIRROR_OF: &str = "mirrorOf";
    /// Group id (`g-...`), shared with objects (PAG-19).
    pub const GROUP: &str = "group";
    /// Table cell a stroke is anchored to (PAG-16): `{ object, cell }`.
    pub const ANCHOR: &str = "anchor";
    /// Set on the pieces of a precise erase (PEN-10).
    pub const FROM: &str = "from";
    /// The stroke's time in a recording (M5, AUD-01):
    /// `{ "rec": "r_<ULID>", "at": ms }`. Objects have the same field.
    pub const AUDIO: &str = "audio";
}

impl Stroke {
    fn extra_str(&self, key: &str) -> Option<&str> {
        self.extra.get(key).and_then(Value::as_str)
    }

    /// The `shape` field, when the stroke is a shape.
    pub fn shape(&self) -> Option<&Map<String, Value>> {
        self.extra.get(fields::SHAPE).and_then(Value::as_object)
    }

    pub fn fill(&self) -> Option<&str> {
        self.extra_str(fields::FILL)
    }

    pub fn heads(&self) -> Option<&str> {
        self.extra_str(fields::HEADS)
    }

    pub fn pattern(&self) -> Option<&str> {
        self.extra_str(fields::PATTERN)
    }

    pub fn mirror_of(&self) -> Option<&str> {
        self.extra_str(fields::MIRROR_OF)
    }

    pub fn group(&self) -> Option<&str> {
        self.extra_str(fields::GROUP)
    }

    /// `(object id, cell key)` of the table cell the stroke is anchored to.
    pub fn anchor(&self) -> Option<(&str, &str)> {
        let a = self.extra.get(fields::ANCHOR)?.as_object()?;
        Some((a.get("object")?.as_str()?, a.get("cell")?.as_str()?))
    }

    /// The stroke's time in a recording, when it was drawn while
    /// recording.
    pub fn audio(&self) -> Option<crate::audio::Stamp> {
        crate::audio::Stamp::from_value(self.extra.get(fields::AUDIO)?)
    }

    pub fn set_audio(&mut self, stamp: Option<&crate::audio::Stamp>) {
        self.set_field(fields::AUDIO, stamp.map(crate::audio::Stamp::to_value));
    }

    /// Sets or removes one of the M4 fields.
    pub fn set_field(&mut self, key: &str, value: Option<Value>) {
        match value {
            Some(v) => {
                self.extra.insert(key.to_owned(), v);
            }
            None => {
                self.extra.remove(key);
            }
        }
    }
}

/// A committed stroke.
#[derive(Clone, Debug, PartialEq)]
pub struct Stroke {
    pub id: StrokeId,
    pub layer: LayerId,
    /// Order key within the layer (see [`crate::order`]).
    pub z: String,
    pub style: StrokeStyle,
    /// Creation time, Unix milliseconds.
    pub created: i64,
    /// Device (or person) that made the stroke.
    pub author: String,
    /// Optional affine transform `[a, b, c, d, e, f]` applied to the points:
    /// `x' = a*x + c*y + e`, `y' = b*x + d*y + f`, with `e` and `f` in pt.
    pub transform: Option<[f64; 6]>,
    pub points: Vec<InkPoint>,
    /// Fields this version does not know, kept as they are.
    pub extra: Map<String, Value>,
}

impl Stroke {
    /// Bounding box `[min_x, min_y, max_x, max_y]` in pt of the points, after
    /// the transform. This is the box of the sampled points; it does not
    /// include the stroke width.
    pub fn bbox(&self) -> Option<[f64; 4]> {
        let mut iter = self.points.iter().map(|p| {
            let (x, y) = (p.x_pt(), p.y_pt());
            match self.transform {
                Some([a, b, c, d, e, f]) => (a * x + c * y + e, b * x + d * y + f),
                None => (x, y),
            }
        });
        let (x0, y0) = iter.next()?;
        let mut bbox = [x0, y0, x0, y0];
        for (x, y) in iter {
            bbox[0] = bbox[0].min(x);
            bbox[1] = bbox[1].min(y);
            bbox[2] = bbox[2].max(x);
            bbox[3] = bbox[3].max(y);
        }
        // Round to 1/100 pt, the precision of the points.
        Some(bbox.map(|v| (v * 100.0).round() / 100.0))
    }
}

/// What the caller supplies to add a stroke; the page fills in the id, order,
/// time and author.
#[derive(Clone, Debug, PartialEq)]
pub struct NewStroke {
    /// Layer to draw on; `None` means `l-main`.
    pub layer: Option<LayerId>,
    pub style: StrokeStyle,
    pub points: Vec<InkPoint>,
}

/// Paper sizes known to the core, in pt (portrait).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum PaperSize {
    A4,
    A5,
    Letter,
}

impl PaperSize {
    pub fn as_str(&self) -> &'static str {
        match self {
            PaperSize::A4 => "A4",
            PaperSize::A5 => "A5",
            PaperSize::Letter => "Letter",
        }
    }

    pub fn from_name(name: &str) -> Option<Self> {
        match name {
            "A4" => Some(PaperSize::A4),
            "A5" => Some(PaperSize::A5),
            "Letter" => Some(PaperSize::Letter),
            _ => None,
        }
    }

    /// Width and height in pt for the given orientation.
    pub fn dimensions(&self, orientation: Orientation) -> (f64, f64) {
        let (w, h) = match self {
            PaperSize::A4 => (595.28, 841.89),
            PaperSize::A5 => (419.53, 595.28),
            PaperSize::Letter => (612.0, 792.0),
        };
        match orientation {
            Orientation::Portrait => (w, h),
            Orientation::Landscape => (h, w),
        }
    }
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Orientation {
    #[default]
    Portrait,
    Landscape,
}

impl Orientation {
    pub fn as_str(&self) -> &'static str {
        match self {
            Orientation::Portrait => "portrait",
            Orientation::Landscape => "landscape",
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn point_quantization() {
        let p = InkPoint::new(120.504, 304.0, 7)
            .with_pressure(0.4123)
            .with_tilt(38.0)
            .with_azimuth(-225.0);
        assert_eq!(p.x, 12050);
        assert_eq!(p.y, 30400);
        assert_eq!(p.pressure, 412);
        assert_eq!(p.altitude, 5200);
        assert_eq!(p.azimuth, 13500);
        assert_eq!(p.t, 7);
        assert_eq!(p.roll, UNKNOWN);
        assert_eq!(p.tilt_degrees(), Some(38.0));
        assert_eq!(p.roll_degrees(), None);
        assert_eq!(InkPoint::new(0.0, 0.0, 0).with_azimuth(359.999).azimuth, 0);
    }

    #[test]
    fn colors() {
        assert_eq!(Color::parse("#1a1a1a").unwrap().as_str(), "#1A1A1AFF");
        assert_eq!(Color::rgba(26, 26, 26, 255).as_str(), "#1A1A1AFF");
        assert!(Color::parse("1A1A1A").is_err());
        assert!(Color::parse("#12345").is_err());
    }

    #[test]
    fn unknown_tools_are_kept() {
        let t: Tool = serde_json::from_str("\"airbrush\"").unwrap();
        assert_eq!(t, Tool::Other("airbrush".into()));
        assert_eq!(serde_json::to_string(&t).unwrap(), "\"airbrush\"");
        let t: Tool = serde_json::from_str("\"calligraphy\"").unwrap();
        assert_eq!(t, Tool::Calligraphy);
    }
}
