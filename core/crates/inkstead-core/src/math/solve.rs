// SPDX-License-Identifier: GPL-3.0-or-later

//! "Solve" (AUD-18) for one unknown. Linear and quadratic equations are
//! solved exactly; anything else numerically, by sampling the range for
//! sign changes and touching zeros, then bisection and a few Newton steps.

use super::{Equation, Expr, MathError, MathSettings, format_number, parse_equation};

/// The solutions of an equation.
#[derive(Clone, Debug, PartialEq)]
pub struct Solution {
    /// The unknown, for example `x`.
    pub variable: String,
    /// Sorted from small to large.
    pub values: Vec<f64>,
    /// As the app shows them.
    pub texts: Vec<String>,
    /// Found with the linear or quadratic formula rather than numerically.
    pub exact: bool,
}

/// Samples for the numeric search.
const SAMPLES: usize = 20_000;
/// At most this many solutions are listed.
const MAX_SOLUTIONS: usize = 100;

/// Solves `src` (`x^2 - 4 = 0`, or an expression meaning `= 0`) for its
/// one unknown. Numeric solving looks in `[lo, hi]`.
pub fn solve(src: &str, settings: &MathSettings, lo: f64, hi: f64) -> Result<Solution, MathError> {
    let eq = parse_equation(src, settings.decimal_comma())?;
    solve_equation(&eq, settings, lo, hi)
}

pub fn solve_equation(
    eq: &Equation,
    settings: &MathSettings,
    lo: f64,
    hi: f64,
) -> Result<Solution, MathError> {
    let f = match &eq.rhs {
        Some(r) => Expr::bin(Expr::Sub, eq.lhs.clone(), r.clone()),
        None => eq.lhs.clone(),
    };
    let vars: Vec<String> = f.variables().into_iter().collect();
    let variable = match vars.as_slice() {
        [] => return Err(MathError::NoUnknown),
        [v] => v.clone(),
        _ => return Err(MathError::TooManyUnknowns(vars)),
    };
    let degrees = settings.degrees;
    let at = |x: f64| -> f64 {
        f.eval(&|name: &str| (name == variable).then_some(x), degrees)
            .unwrap_or(f64::NAN)
    };
    let (mut values, exact) = match polynomial(&at) {
        Some(coeffs) => (exact_roots(coeffs)?, true),
        None => (numeric_roots(&at, lo.min(hi), lo.max(hi)), false),
    };
    values.sort_by(f64::total_cmp);
    values.dedup_by(|a, b| (*a - *b).abs() <= 1e-9 * a.abs().max(1.0));
    if values.is_empty() {
        return Err(MathError::NoSolution);
    }
    let texts = values.iter().map(|v| format_number(*v, settings)).collect();
    Ok(Solution {
        variable,
        values,
        texts,
        exact,
    })
}

/// `[a, b, c]` when `f(x) = a·x² + b·x + c` everywhere we look.
fn polynomial(f: &dyn Fn(f64) -> f64) -> Option<[f64; 3]> {
    let (f0, f1, fm) = (f(0.0), f(1.0), f(-1.0));
    if !(f0.is_finite() && f1.is_finite() && fm.is_finite()) {
        return None;
    }
    let c = f0;
    let a = (f1 + fm) / 2.0 - c;
    let b = (f1 - fm) / 2.0;
    for x in [2.0, -3.0, 0.5, 7.0, -11.25, 0.1] {
        let want = f(x);
        let got = a * x * x + b * x + c;
        if !want.is_finite() || (want - got).abs() > 1e-9 * want.abs().max(got.abs()).max(1.0) {
            return None;
        }
    }
    Some([a, b, c])
}

fn exact_roots([a, b, c]: [f64; 3]) -> Result<Vec<f64>, MathError> {
    let scale = a.abs().max(b.abs()).max(c.abs()).max(1.0);
    let zero = |v: f64| v.abs() <= 1e-12 * scale;
    if zero(a) {
        if zero(b) {
            return Err(if zero(c) {
                MathError::AlwaysTrue
            } else {
                MathError::NoSolution
            });
        }
        return Ok(vec![-c / b]);
    }
    let d = b * b - 4.0 * a * c;
    if d.abs() <= 1e-12 * (b * b).max((4.0 * a * c).abs()).max(1e-300) {
        return Ok(vec![-b / (2.0 * a)]);
    }
    if d < 0.0 {
        return Err(MathError::NoSolution);
    }
    // The stable form avoids cancellation when b² is much larger than 4ac.
    let sd = d.sqrt();
    let q = if b >= 0.0 {
        -0.5 * (b + sd)
    } else {
        -0.5 * (b - sd)
    };
    Ok(vec![q / a, c / q])
}

fn bisect(f: &dyn Fn(f64) -> f64, mut a: f64, mut b: f64) -> f64 {
    let mut fa = f(a);
    for _ in 0..200 {
        let m = 0.5 * (a + b);
        if m == a || m == b {
            break;
        }
        let fm = f(m);
        if fm == 0.0 {
            return m;
        }
        if (fm < 0.0) == (fa < 0.0) {
            a = m;
            fa = fm;
        } else {
            b = m;
        }
    }
    0.5 * (a + b)
}

/// Golden section search for the smallest `|f|` in `[a, b]`.
fn min_abs(f: &dyn Fn(f64) -> f64, mut a: f64, mut b: f64) -> f64 {
    let g = (5f64.sqrt() - 1.0) / 2.0;
    let mut c = b - g * (b - a);
    let mut d = a + g * (b - a);
    for _ in 0..120 {
        if f(c).abs() < f(d).abs() {
            b = d;
        } else {
            a = c;
        }
        c = b - g * (b - a);
        d = a + g * (b - a);
    }
    0.5 * (a + b)
}

/// A few Newton steps with a numeric derivative, kept only when they make
/// `|f|` smaller.
fn polish(f: &dyn Fn(f64) -> f64, mut x: f64) -> f64 {
    for _ in 0..8 {
        let fx = f(x);
        if fx == 0.0 || !fx.is_finite() {
            break;
        }
        let h = 1e-7 * x.abs().max(1.0);
        let d = (f(x + h) - f(x - h)) / (2.0 * h);
        if d == 0.0 || !d.is_finite() {
            break;
        }
        let next = x - fx / d;
        if !(next.is_finite() && f(next).abs() < fx.abs()) {
            break;
        }
        x = next;
    }
    x
}

fn numeric_roots(f: &dyn Fn(f64) -> f64, lo: f64, hi: f64) -> Vec<f64> {
    let mut out = Vec::new();
    if !(lo.is_finite() && hi.is_finite()) || hi <= lo {
        return out;
    }
    let step = (hi - lo) / SAMPLES as f64;
    let xs: Vec<f64> = (0..=SAMPLES).map(|i| lo + step * i as f64).collect();
    let ys: Vec<f64> = xs.iter().map(|x| f(*x)).collect();
    let finite: Vec<f64> = ys.iter().copied().filter(|y| y.is_finite()).collect();
    if finite.is_empty() {
        return out;
    }
    // What counts as zero, relative to the size of the function here.
    let mut mags: Vec<f64> = finite.iter().map(|y| y.abs()).collect();
    mags.sort_by(f64::total_cmp);
    let typical = mags[mags.len() / 2].max(1.0);
    let tol = 1e-7 * typical;
    for i in 0..SAMPLES {
        if out.len() >= MAX_SOLUTIONS {
            break;
        }
        let (x0, x1, y0, y1) = (xs[i], xs[i + 1], ys[i], ys[i + 1]);
        if !(y0.is_finite() && y1.is_finite()) {
            continue;
        }
        if y0 == 0.0 {
            out.push(x0);
            continue;
        }
        if (y0 < 0.0) != (y1 < 0.0) && y1 != 0.0 {
            let r = polish(f, bisect(f, x0, x1));
            // A sign change across a pole (1/x at 0) is no solution.
            if f(r).abs() <= tol.max(1e-9) {
                out.push(r);
            }
            continue;
        }
        // A zero that touches without crossing (x² at 0): |f| has a small
        // minimum between the neighbors.
        if i > 0 {
            let yp = ys[i - 1];
            if yp.is_finite()
                && y0.abs() < yp.abs()
                && y0.abs() <= y1.abs()
                && (yp < 0.0) == (y0 < 0.0)
                && (y1 < 0.0) == (y0 < 0.0)
            {
                let r = polish(f, min_abs(f, xs[i - 1], x1));
                if f(r).abs() <= tol {
                    out.push(r);
                }
            }
        }
    }
    if ys[SAMPLES] == 0.0 {
        out.push(xs[SAMPLES]);
    }
    out
}
