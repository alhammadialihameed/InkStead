// SPDX-License-Identifier: GPL-3.0-or-later

//! The pressure curve (PEN-03): how hard you press maps to the pressure the
//! core stores.
//!
//! The curve is a device setting, because every pen feels different. It is
//! applied when a sample comes in and the result is what the file keeps, so a
//! stroke looks the same on every device whatever their curve. Changing the
//! curve changes new strokes only.
//!
//! - Light: `sqrt(p)`; a light touch already gives a full line.
//! - Default: `p`, the pen as it measures.
//! - Firm: `p²`; you have to press for a thick line.
//! - Custom: a cubic bezier from (0, 0) to (1, 1) through two handles.
//!
//! Stored as a short string: `light`, `default`, `firm` or
//! `custom:x1,y1,x2,y2` (each 0 to 1). Anything else reads as Default, and
//! the prototype's older names `soft` and `normal` read as Light and Default.

use std::fmt;

/// The settings key every app stores the curve under (this device only).
pub const PRESSURE_CURVE_KEY: &str = "pen.pressureCurve";

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub enum PressureCurve {
    Light,
    #[default]
    Default,
    Firm,
    /// Handles of a cubic bezier from (0, 0) to (1, 1), each value 0 to 1.
    Custom {
        x1: f64,
        y1: f64,
        x2: f64,
        y2: f64,
    },
}

fn unit(v: f64) -> f64 {
    if v.is_finite() {
        v.clamp(0.0, 1.0)
    } else {
        0.0
    }
}

/// Rounded to 1/1000, the resolution pressure is stored in.
fn thousandths(v: f64) -> f64 {
    (unit(v) * 1000.0).round() / 1000.0
}

impl PressureCurve {
    /// The three choices of the settings screen, in their order.
    pub const PRESETS: [PressureCurve; 3] = [
        PressureCurve::Light,
        PressureCurve::Default,
        PressureCurve::Firm,
    ];

    /// A custom curve; handles are clamped to 0..=1 and rounded to 1/1000.
    pub fn custom(x1: f64, y1: f64, x2: f64, y2: f64) -> Self {
        PressureCurve::Custom {
            x1: thousandths(x1),
            y1: thousandths(y1),
            x2: thousandths(x2),
            y2: thousandths(y2),
        }
    }

    /// Reads a stored value; anything unknown is Default.
    pub fn parse(stored: Option<&str>) -> Self {
        let Some(s) = stored.map(str::trim) else {
            return Self::Default;
        };
        match s.to_ascii_lowercase().as_str() {
            "light" | "soft" => return Self::Light,
            "default" | "normal" | "" => return Self::Default,
            "firm" => return Self::Firm,
            _ => {}
        }
        let Some(rest) = s.strip_prefix("custom:") else {
            return Self::Default;
        };
        let values: Vec<f64> = rest
            .split(',')
            .filter_map(|v| v.trim().parse::<f64>().ok())
            .collect();
        match values.as_slice() {
            [x1, y1, x2, y2] if values.iter().all(|v| v.is_finite()) => {
                Self::custom(*x1, *y1, *x2, *y2)
            }
            _ => Self::Default,
        }
    }

    /// The short name the apps store and show as the chosen card.
    pub fn name(&self) -> &'static str {
        match self {
            Self::Light => "light",
            Self::Default => "default",
            Self::Firm => "firm",
            Self::Custom { .. } => "custom",
        }
    }

    /// The stored string; `parse(to_stored())` gives the same curve back.
    pub fn to_stored(&self) -> String {
        match self {
            Self::Custom { x1, y1, x2, y2 } => format!("custom:{x1},{y1},{x2},{y2}"),
            other => other.name().to_owned(),
        }
    }

    /// The pressure to store for a measured pressure `p` in 0..=1. Values
    /// outside 0..=1 are clamped; NaN gives NaN back, so unknown stays unknown.
    pub fn apply(&self, p: f64) -> f64 {
        if p.is_nan() {
            return p;
        }
        let p = p.clamp(0.0, 1.0);
        match *self {
            Self::Light => p.sqrt(),
            Self::Default => p,
            Self::Firm => p * p,
            Self::Custom { x1, y1, x2, y2 } => bezier_y_at_x(x1, y1, x2, y2, p),
        }
    }

    /// `n` points (x, y) along the curve from 0 to 1, for drawing it.
    pub fn samples(&self, n: usize) -> Vec<(f64, f64)> {
        let n = n.max(2);
        (0..n)
            .map(|i| {
                let x = i as f64 / (n - 1) as f64;
                (x, self.apply(x))
            })
            .collect()
    }
}

impl fmt::Display for PressureCurve {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(&self.to_stored())
    }
}

fn cubic(a: f64, b: f64, t: f64) -> f64 {
    // Bezier from 0 to 1 with handles a and b.
    let u = 1.0 - t;
    3.0 * u * u * t * a + 3.0 * u * t * t * b + t * t * t
}

/// y at x on the bezier (0,0) (x1,y1) (x2,y2) (1,1). With both handles'
/// x in 0..=1, x(t) never decreases, so a bisection on t finds the one y.
fn bezier_y_at_x(x1: f64, y1: f64, x2: f64, y2: f64, x: f64) -> f64 {
    if x <= 0.0 || x >= 1.0 {
        return x.clamp(0.0, 1.0);
    }
    let (mut lo, mut hi) = (0.0_f64, 1.0_f64);
    for _ in 0..40 {
        let mid = 0.5 * (lo + hi);
        if cubic(x1, x2, mid) < x {
            lo = mid
        } else {
            hi = mid
        }
    }
    cubic(y1, y2, 0.5 * (lo + hi)).clamp(0.0, 1.0)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn presets_follow_the_prototype() {
        assert_eq!(PressureCurve::Default.apply(0.25), 0.25);
        assert!((PressureCurve::Light.apply(0.25) - 0.5).abs() < 1e-12);
        assert!((PressureCurve::Firm.apply(0.5) - 0.25).abs() < 1e-12);
        for c in PressureCurve::PRESETS {
            assert_eq!(c.apply(0.0), 0.0);
            assert_eq!(c.apply(1.0), 1.0);
        }
    }

    #[test]
    fn light_is_above_default_and_firm_below() {
        for i in 1..10 {
            let p = f64::from(i) / 10.0;
            assert!(PressureCurve::Light.apply(p) > p);
            assert!(PressureCurve::Firm.apply(p) < p);
        }
    }

    #[test]
    fn out_of_range_is_clamped_and_unknown_stays_unknown() {
        assert_eq!(PressureCurve::Firm.apply(1.7), 1.0);
        assert_eq!(PressureCurve::Light.apply(-0.3), 0.0);
        assert!(PressureCurve::Light.apply(f64::NAN).is_nan());
    }

    #[test]
    fn parse_round_trips_and_falls_back() {
        for c in [
            PressureCurve::Light,
            PressureCurve::Default,
            PressureCurve::Firm,
            PressureCurve::custom(0.1, 0.6, 0.4, 0.95),
        ] {
            assert_eq!(PressureCurve::parse(Some(&c.to_stored())), c);
        }
        assert_eq!(PressureCurve::parse(Some("soft")), PressureCurve::Light);
        assert_eq!(PressureCurve::parse(Some("Normal")), PressureCurve::Default);
        assert_eq!(PressureCurve::parse(Some("FIRM")), PressureCurve::Firm);
        assert_eq!(PressureCurve::parse(None), PressureCurve::Default);
        assert_eq!(PressureCurve::parse(Some("bouncy")), PressureCurve::Default);
        assert_eq!(
            PressureCurve::parse(Some("custom:1,2")),
            PressureCurve::Default
        );
        assert_eq!(
            PressureCurve::parse(Some("custom:0.2,NaN,0.5,1")),
            PressureCurve::Default
        );
        assert_eq!(
            PressureCurve::parse(Some("custom:-1,2,0.5,1")),
            PressureCurve::custom(0.0, 1.0, 0.5, 1.0)
        );
    }

    #[test]
    fn custom_bezier_matches_its_handles() {
        // Handles on the diagonal give a straight line.
        let line = PressureCurve::custom(1.0 / 3.0, 1.0 / 3.0, 2.0 / 3.0, 2.0 / 3.0);
        for i in 0..=10 {
            let p = f64::from(i) / 10.0;
            assert!((line.apply(p) - p).abs() < 2e-3, "{p}");
        }
        // Handles up and left make a light curve that only goes up.
        let light = PressureCurve::custom(0.0, 0.6, 0.4, 1.0);
        let mut last = 0.0;
        for (x, y) in light.samples(21) {
            assert!(y >= last - 1e-12);
            assert!(y >= x - 1e-9);
            last = y;
        }
        assert_eq!(light.apply(0.0), 0.0);
        assert!((light.apply(1.0) - 1.0).abs() < 1e-9);
    }

    #[test]
    fn samples_cover_zero_to_one() {
        let s = PressureCurve::Firm.samples(5);
        assert_eq!(s.len(), 5);
        assert_eq!(s[0], (0.0, 0.0));
        assert_eq!(s[4], (1.0, 1.0));
        assert_eq!(s[2], (0.5, 0.25));
    }
}
