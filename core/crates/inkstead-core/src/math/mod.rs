// SPDX-License-Identifier: GPL-3.0-or-later

//! Math (AUD-18) and graphs (AUD-19): our own expression parser,
//! evaluator and small solver, shared by both.
//!
//! The parser reads typed input (`3/4 + 2^5`, `a*x^2`, `sin x`, `√2`) as
//! well as the LaTeX a recognizer writes (`\frac{3}{4}+2^{5}`,
//! `\sqrt[3]{x}`, `\left|x\right|`). Evaluation covers numbers, + − × ÷,
//! fractions, powers, roots, parentheses, sin, cos, tan, log, ln, π, e and
//! absolute value. Sums and integrals are recognized and rendered, but not
//! evaluated. Solving handles one unknown: linear and quadratic equations
//! exactly, anything else numerically (Q-AUD-8).
//!
//! Handwritten formulas reach this module as LaTeX through a
//! [`recognize::MathRecognizer`]. No on-device image-to-LaTeX model ships
//! yet, so the core engine is a stub and the apps go through the text
//! recognizer instead (see [`recognize`]).

pub mod graph;
pub mod live;
pub mod model;
mod parse;
pub mod recognize;
mod solve;

#[cfg(test)]
mod tests;
#[cfg(test)]
mod tests_ink;

use std::collections::BTreeSet;
use std::f64::consts::{E, PI};
use std::fmt;

pub use parse::{Equation, parse_equation, parse_expression};
pub use solve::{Solution, solve, solve_equation};

/// A function the evaluator knows.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Func {
    Sin,
    Cos,
    Tan,
    Cot,
    Sec,
    Csc,
    Asin,
    Acos,
    Atan,
    Sinh,
    Cosh,
    Tanh,
    Sqrt,
    Cbrt,
    /// `\sqrt[n]{x}`: arguments index, radicand.
    Root,
    Ln,
    /// One argument: base 10. Two: base, value (`\log_{b} x`).
    Log,
    Exp,
    Abs,
    Floor,
    Ceil,
    Round,
    Sign,
    Min,
    Max,
}

impl Func {
    /// The typed names, longest first within a prefix so `sinh` wins over
    /// `sin`.
    pub(crate) const NAMES: &'static [(&'static str, Func)] = &[
        ("arcsin", Func::Asin),
        ("arccos", Func::Acos),
        ("arctan", Func::Atan),
        ("asin", Func::Asin),
        ("acos", Func::Acos),
        ("atan", Func::Atan),
        ("sinh", Func::Sinh),
        ("cosh", Func::Cosh),
        ("tanh", Func::Tanh),
        ("sqrt", Func::Sqrt),
        ("cbrt", Func::Cbrt),
        ("floor", Func::Floor),
        ("ceil", Func::Ceil),
        ("round", Func::Round),
        ("sign", Func::Sign),
        ("sin", Func::Sin),
        ("cos", Func::Cos),
        ("tan", Func::Tan),
        ("cot", Func::Cot),
        ("sec", Func::Sec),
        ("csc", Func::Csc),
        ("log", Func::Log),
        ("exp", Func::Exp),
        ("abs", Func::Abs),
        ("min", Func::Min),
        ("max", Func::Max),
        ("ln", Func::Ln),
    ];

    pub fn name(self) -> &'static str {
        match self {
            Func::Sin => "sin",
            Func::Cos => "cos",
            Func::Tan => "tan",
            Func::Cot => "cot",
            Func::Sec => "sec",
            Func::Csc => "csc",
            Func::Asin => "arcsin",
            Func::Acos => "arccos",
            Func::Atan => "arctan",
            Func::Sinh => "sinh",
            Func::Cosh => "cosh",
            Func::Tanh => "tanh",
            Func::Sqrt => "sqrt",
            Func::Cbrt => "cbrt",
            Func::Root => "root",
            Func::Ln => "ln",
            Func::Log => "log",
            Func::Exp => "exp",
            Func::Abs => "abs",
            Func::Floor => "floor",
            Func::Ceil => "ceil",
            Func::Round => "round",
            Func::Sign => "sign",
            Func::Min => "min",
            Func::Max => "max",
        }
    }

    fn is_trig(self) -> bool {
        matches!(
            self,
            Func::Sin | Func::Cos | Func::Tan | Func::Cot | Func::Sec | Func::Csc
        )
    }

    fn is_inverse_trig(self) -> bool {
        matches!(self, Func::Asin | Func::Acos | Func::Atan)
    }
}

/// A named constant.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Constant {
    Pi,
    E,
}

/// A parsed expression.
#[derive(Clone, Debug, PartialEq)]
pub enum Expr {
    Num(f64),
    /// A variable: one letter, a Greek letter name (`theta`) or a letter
    /// with a subscript (`x_1`).
    Var(String),
    Const(Constant),
    Neg(Box<Expr>),
    Add(Box<Expr>, Box<Expr>),
    Sub(Box<Expr>, Box<Expr>),
    Mul(Box<Expr>, Box<Expr>),
    /// A product written with a times sign (`×`, a handwritten `x`): the
    /// same value as `Mul`, and the sign stays in LaTeX (#171).
    Times(Box<Expr>, Box<Expr>),
    Div(Box<Expr>, Box<Expr>),
    Pow(Box<Expr>, Box<Expr>),
    Func(Func, Vec<Expr>),
}

/// Why a formula could not be evaluated or solved.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum MathError {
    /// The input does not read as a formula; the message says where.
    Syntax(String),
    /// Recognized and rendered, but not evaluated in 1.0 (sums, integrals,
    /// inequalities).
    Unsupported(String),
    /// Unknowns where a number is needed ("Evaluate" on `x + 1`).
    Unknowns(Vec<String>),
    /// More than one unknown to solve for.
    TooManyUnknowns(Vec<String>),
    /// Nothing to solve for.
    NoUnknown,
    /// Division by zero, or outside the domain.
    Undefined,
    /// The equation has no (real) solution in the range.
    NoSolution,
    /// The equation holds for every value.
    AlwaysTrue,
}

impl fmt::Display for MathError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            MathError::Syntax(m) => write!(f, "{m}"),
            MathError::Unsupported(what) => write!(f, "{what} can be shown, not evaluated"),
            MathError::Unknowns(v) => write!(f, "Unknown values: {}", v.join(", ")),
            MathError::TooManyUnknowns(v) => {
                write!(f, "Only one unknown can be solved for: {}", v.join(", "))
            }
            MathError::NoUnknown => write!(f, "There is nothing to solve for"),
            MathError::Undefined => write!(f, "Undefined"),
            MathError::NoSolution => write!(f, "No solution found"),
            MathError::AlwaysTrue => write!(f, "True for every value"),
        }
    }
}

impl std::error::Error for MathError {}

impl MathError {
    /// A short stable code for the apps: `syntax`, `unsupported`,
    /// `unknowns`, `too-many-unknowns`, `no-unknown`, `undefined`,
    /// `no-solution`, `always-true`.
    pub fn code(&self) -> &'static str {
        match self {
            MathError::Syntax(_) => "syntax",
            MathError::Unsupported(_) => "unsupported",
            MathError::Unknowns(_) => "unknowns",
            MathError::TooManyUnknowns(_) => "too-many-unknowns",
            MathError::NoUnknown => "no-unknown",
            MathError::Undefined => "undefined",
            MathError::NoSolution => "no-solution",
            MathError::AlwaysTrue => "always-true",
        }
    }
}

/// The AUD-18 settings.
#[derive(Clone, Debug, PartialEq)]
pub struct MathSettings {
    /// Decimal places shown (default 4).
    pub decimals: u32,
    /// Angles in degrees instead of radians.
    pub degrees: bool,
    /// The decimal separator to write: `.`, `,` or the Arabic `٫`.
    pub separator: char,
}

impl Default for MathSettings {
    fn default() -> Self {
        MathSettings {
            decimals: 4,
            degrees: false,
            separator: '.',
        }
    }
}

impl MathSettings {
    /// Whether a comma between digits is read as a decimal comma.
    pub(crate) fn decimal_comma(&self) -> bool {
        self.separator == ','
    }
}

impl Expr {
    pub(crate) fn bin(op: fn(Box<Expr>, Box<Expr>) -> Expr, a: Expr, b: Expr) -> Expr {
        op(Box::new(a), Box::new(b))
    }

    /// The variables in the expression, sorted.
    pub fn variables(&self) -> BTreeSet<String> {
        let mut out = BTreeSet::new();
        self.collect_vars(&mut out);
        out
    }

    fn collect_vars(&self, out: &mut BTreeSet<String>) {
        match self {
            Expr::Var(v) => {
                out.insert(v.clone());
            }
            Expr::Num(_) | Expr::Const(_) => {}
            Expr::Neg(a) => a.collect_vars(out),
            Expr::Add(a, b)
            | Expr::Sub(a, b)
            | Expr::Mul(a, b)
            | Expr::Times(a, b)
            | Expr::Div(a, b)
            | Expr::Pow(a, b) => {
                a.collect_vars(out);
                b.collect_vars(out);
            }
            Expr::Func(_, args) => {
                for a in args {
                    a.collect_vars(out);
                }
            }
        }
    }

    /// Whether the expression uses a trigonometric function, so a graph
    /// of a parametric curve can default to one turn.
    pub fn uses_trig(&self) -> bool {
        match self {
            Expr::Func(f, args) => {
                f.is_trig() || f.is_inverse_trig() || args.iter().any(Expr::uses_trig)
            }
            Expr::Neg(a) => a.uses_trig(),
            Expr::Add(a, b)
            | Expr::Sub(a, b)
            | Expr::Mul(a, b)
            | Expr::Times(a, b)
            | Expr::Div(a, b)
            | Expr::Pow(a, b) => a.uses_trig() || b.uses_trig(),
            _ => false,
        }
    }

    /// The value with the variables from `lookup`. Undefined results
    /// (division by zero, outside the domain) are NaN or infinite; a
    /// variable `lookup` does not know is an error.
    pub fn eval(
        &self,
        lookup: &dyn Fn(&str) -> Option<f64>,
        degrees: bool,
    ) -> Result<f64, MathError> {
        Ok(match self {
            Expr::Num(v) => *v,
            Expr::Var(name) => match lookup(name.as_str()) {
                Some(v) => v,
                None => return Err(MathError::Unknowns(vec![name.clone()])),
            },
            Expr::Const(Constant::Pi) => PI,
            Expr::Const(Constant::E) => E,
            Expr::Neg(a) => -a.eval(lookup, degrees)?,
            Expr::Add(a, b) => a.eval(lookup, degrees)? + b.eval(lookup, degrees)?,
            Expr::Sub(a, b) => a.eval(lookup, degrees)? - b.eval(lookup, degrees)?,
            Expr::Mul(a, b) | Expr::Times(a, b) => {
                a.eval(lookup, degrees)? * b.eval(lookup, degrees)?
            }
            Expr::Div(a, b) => {
                let d = b.eval(lookup, degrees)?;
                let n = a.eval(lookup, degrees)?;
                if d == 0.0 { f64::NAN } else { n / d }
            }
            Expr::Pow(a, b) => power(a.eval(lookup, degrees)?, b.eval(lookup, degrees)?),
            Expr::Func(f, args) => {
                let mut vals = Vec::with_capacity(args.len());
                for a in args {
                    vals.push(a.eval(lookup, degrees)?);
                }
                apply(*f, &vals, degrees)
            }
        })
    }

    /// The value without any variables.
    pub fn eval_const(&self, degrees: bool) -> Result<f64, MathError> {
        let vars = self.variables();
        if !vars.is_empty() {
            return Err(MathError::Unknowns(vars.into_iter().collect()));
        }
        self.eval(&|_| None, degrees)
    }
}

/// `a^b`, with real odd roots of negative numbers (`(-8)^(1/3)` is -2).
fn power(a: f64, b: f64) -> f64 {
    if a < 0.0 && b.fract() != 0.0 {
        let inv = 1.0 / b;
        let n = inv.round();
        if (inv - n).abs() < 1e-9 && (n as i64) % 2 != 0 {
            return -(-a).powf(b);
        }
        return f64::NAN;
    }
    a.powf(b)
}

/// Exact values of sine and cosine at whole multiples of 90 degrees, so
/// `cos 90°` is 0 and `tan 90°` undefined.
fn quarter_turns(deg: f64) -> Option<i64> {
    let q = deg / 90.0;
    (q.fract() == 0.0 && q.abs() < 1e15).then(|| (q as i64).rem_euclid(4))
}

fn apply(f: Func, v: &[f64], degrees: bool) -> f64 {
    let x = v.first().copied().unwrap_or(f64::NAN);
    let to_rad = |a: f64| if degrees { a.to_radians() } else { a };
    let from_rad = |a: f64| if degrees { a.to_degrees() } else { a };
    let sin_cos = |a: f64| -> (f64, f64) {
        if degrees && let Some(q) = quarter_turns(a) {
            return match q {
                0 => (0.0, 1.0),
                1 => (1.0, 0.0),
                2 => (0.0, -1.0),
                _ => (-1.0, 0.0),
            };
        }
        to_rad(a).sin_cos()
    };
    let div = |n: f64, d: f64| if d == 0.0 { f64::NAN } else { n / d };
    match f {
        Func::Sin => sin_cos(x).0,
        Func::Cos => sin_cos(x).1,
        Func::Tan => {
            let (s, c) = sin_cos(x);
            div(s, c)
        }
        Func::Cot => {
            let (s, c) = sin_cos(x);
            div(c, s)
        }
        Func::Sec => div(1.0, sin_cos(x).1),
        Func::Csc => div(1.0, sin_cos(x).0),
        Func::Asin => from_rad(x.asin()),
        Func::Acos => from_rad(x.acos()),
        Func::Atan => from_rad(x.atan()),
        Func::Sinh => x.sinh(),
        Func::Cosh => x.cosh(),
        Func::Tanh => x.tanh(),
        Func::Sqrt => {
            if x < 0.0 {
                f64::NAN
            } else {
                x.sqrt()
            }
        }
        Func::Cbrt => x.cbrt(),
        Func::Root => {
            let r = v.get(1).copied().unwrap_or(f64::NAN);
            if x == 0.0 {
                f64::NAN
            } else if r < 0.0 && x.fract() == 0.0 && (x as i64) % 2 != 0 {
                -(-r).powf(1.0 / x)
            } else if r < 0.0 {
                f64::NAN
            } else {
                r.powf(1.0 / x)
            }
        }
        Func::Ln => {
            if x <= 0.0 {
                f64::NAN
            } else {
                x.ln()
            }
        }
        Func::Log => {
            let (base, value) = match v {
                [b, value] => (*b, *value),
                _ => (10.0, x),
            };
            if value <= 0.0 || base <= 0.0 || base == 1.0 {
                f64::NAN
            } else if base == 10.0 {
                value.log10()
            } else {
                value.ln() / base.ln()
            }
        }
        Func::Exp => x.exp(),
        Func::Abs => x.abs(),
        Func::Floor => x.floor(),
        Func::Ceil => x.ceil(),
        Func::Round => x.round(),
        Func::Sign => {
            if x == 0.0 {
                0.0
            } else {
                x.signum()
            }
        }
        Func::Min => v.iter().copied().fold(f64::INFINITY, f64::min),
        Func::Max => v.iter().copied().fold(f64::NEG_INFINITY, f64::max),
    }
}

/// A number as the app shows it: at most `decimals` places, trailing
/// zeros dropped, the separator from the settings. Very large and very
/// small numbers use an exponent (`1.5e-7`).
pub fn format_number(v: f64, settings: &MathSettings) -> String {
    if v.is_nan() {
        return "Undefined".into();
    }
    if v.is_infinite() {
        return if v > 0.0 { "∞".into() } else { "-∞".into() };
    }
    let decimals = settings.decimals.min(15) as usize;
    let abs = v.abs();
    let tiny = 0.5 * 10f64.powi(-(decimals as i32));
    let text = if abs != 0.0 && (abs >= 1e15 || abs < tiny) {
        let s = format!("{v:.decimals$e}");
        match s.split_once('e') {
            Some((m, e)) => format!("{}e{e}", trim_zeros(m)),
            None => s,
        }
    } else {
        trim_zeros(&format!("{v:.decimals$}"))
    };
    let text = if text == "-0" { "0".to_owned() } else { text };
    if settings.separator == '.' {
        text
    } else {
        text.replace('.', &settings.separator.to_string())
    }
}

fn trim_zeros(s: &str) -> String {
    if !s.contains('.') {
        return s.to_owned();
    }
    s.trim_end_matches('0').trim_end_matches('.').to_owned()
}

/// A number in LaTeX or plain text: the shortest form that reads back
/// the same, whole numbers without a fraction.
fn plain_number(v: f64) -> String {
    if v.fract() == 0.0 && v.abs() < 1e15 {
        format!("{}", v as i64)
    } else {
        format!("{v}")
    }
}

const GREEK: &[(&str, char)] = &[
    ("alpha", 'α'),
    ("beta", 'β'),
    ("gamma", 'γ'),
    ("delta", 'δ'),
    ("epsilon", 'ε'),
    ("varepsilon", 'ε'),
    ("zeta", 'ζ'),
    ("eta", 'η'),
    ("theta", 'θ'),
    ("vartheta", 'θ'),
    ("iota", 'ι'),
    ("kappa", 'κ'),
    ("lambda", 'λ'),
    ("mu", 'μ'),
    ("nu", 'ν'),
    ("xi", 'ξ'),
    ("rho", 'ρ'),
    ("sigma", 'σ'),
    ("tau", 'τ'),
    ("upsilon", 'υ'),
    ("phi", 'φ'),
    ("varphi", 'φ'),
    ("chi", 'χ'),
    ("psi", 'ψ'),
    ("omega", 'ω'),
];

/// The Greek name of a letter (`θ` gives `theta`).
pub(crate) fn greek_name(c: char) -> Option<&'static str> {
    GREEK.iter().find(|(_, g)| *g == c).map(|(n, _)| *n)
}

pub(crate) fn is_greek_name(name: &str) -> bool {
    GREEK.iter().any(|(n, _)| *n == name)
}

fn var_latex(name: &str) -> String {
    let (base, sub) = match name.split_once('_') {
        Some((b, s)) => (b, Some(s)),
        None => (name, None),
    };
    let base = if is_greek_name(base) {
        format!("\\{base}")
    } else {
        base.to_owned()
    };
    match sub {
        Some(s) => format!("{base}_{{{s}}}"),
        None => base,
    }
}

fn var_plain(name: &str) -> String {
    let (base, sub) = match name.split_once('_') {
        Some((b, s)) => (b, Some(s)),
        None => (name, None),
    };
    let base = GREEK
        .iter()
        .find(|(n, _)| *n == base)
        .map(|(_, c)| c.to_string())
        .unwrap_or_else(|| base.to_owned());
    match sub {
        Some(s) => format!("{base}_{s}"),
        None => base,
    }
}

/// Binding strength, for parentheses.
fn prec(e: &Expr) -> u8 {
    match e {
        Expr::Add(..) | Expr::Sub(..) => 1,
        Expr::Mul(..) | Expr::Times(..) | Expr::Div(..) => 2,
        Expr::Neg(..) => 3,
        Expr::Pow(..) => 4,
        Expr::Num(v) if *v < 0.0 => 3,
        _ => 5,
    }
}

/// Whether `a b` reads as a product without a sign: a number or a
/// letter before a letter, a function or a parenthesis.
fn implicit_ok(a: &Expr, b: &Expr) -> bool {
    let left = matches!(a, Expr::Num(v) if *v >= 0.0)
        || matches!(a, Expr::Var(_) | Expr::Const(_))
        || matches!(a, Expr::Pow(base, _) if matches!(**base, Expr::Var(_)));
    let right = match b {
        Expr::Var(_) | Expr::Const(_) | Expr::Func(..) => true,
        Expr::Pow(base, _) => matches!(**base, Expr::Var(_) | Expr::Const(_)),
        _ => false,
    };
    left && right
}

/// `a b` without a sign; a space keeps a command such as `\\pi` apart
/// from a following letter.
fn join_latex(a: &str, b: &str) -> String {
    let tail = a.trim_end_matches(|c: char| c.is_ascii_alphabetic());
    let ends_in_command = tail.len() < a.len() && tail.ends_with('\\');
    if ends_in_command && b.starts_with(|c: char| c.is_ascii_alphabetic()) {
        format!("{a} {b}")
    } else {
        format!("{a}{b}")
    }
}

/// The expression as LaTeX, for the rendered formula and "Copy LaTeX".
pub fn to_latex(e: &Expr) -> String {
    let wrap = |inner: &Expr, min: u8| -> String {
        let s = to_latex(inner);
        if prec(inner) < min {
            format!("\\left({s}\\right)")
        } else {
            s
        }
    };
    match e {
        Expr::Num(v) => plain_number(*v),
        Expr::Var(v) => var_latex(v),
        Expr::Const(Constant::Pi) => "\\pi".into(),
        Expr::Const(Constant::E) => "e".into(),
        Expr::Neg(a) => format!("-{}", wrap(a, 3)),
        Expr::Add(a, b) => {
            let right = to_latex(b);
            if right.starts_with('-') {
                format!("{}+\\left({right}\\right)", to_latex(a))
            } else {
                format!("{}+{right}", to_latex(a))
            }
        }
        Expr::Sub(a, b) => format!("{}-{}", to_latex(a), wrap(b, 2)),
        Expr::Mul(a, b) => {
            if implicit_ok(a, b) {
                join_latex(&wrap(a, 2), &wrap(b, 2))
            } else {
                format!("{} \\cdot {}", wrap(a, 2), wrap(b, 3))
            }
        }
        Expr::Times(a, b) => format!("{} \\times {}", wrap(a, 2), wrap(b, 3)),
        Expr::Div(a, b) => format!("\\frac{{{}}}{{{}}}", to_latex(a), to_latex(b)),
        Expr::Pow(a, b) => format!("{}^{{{}}}", wrap(a, 5), to_latex(b)),
        Expr::Func(f, args) => {
            let arg = |i: usize| args.get(i).map(to_latex).unwrap_or_default();
            match f {
                Func::Sqrt => format!("\\sqrt{{{}}}", arg(0)),
                Func::Root => format!("\\sqrt[{}]{{{}}}", arg(0), arg(1)),
                Func::Abs => format!("\\left|{}\\right|", arg(0)),
                Func::Floor => format!("\\left\\lfloor {}\\right\\rfloor", arg(0)),
                Func::Ceil => format!("\\left\\lceil {}\\right\\rceil", arg(0)),
                Func::Log if args.len() == 2 => {
                    format!("\\log_{{{}}}\\left({}\\right)", arg(0), arg(1))
                }
                Func::Cbrt => format!("\\sqrt[3]{{{}}}", arg(0)),
                Func::Sin
                | Func::Cos
                | Func::Tan
                | Func::Cot
                | Func::Sec
                | Func::Csc
                | Func::Sinh
                | Func::Cosh
                | Func::Tanh
                | Func::Ln
                | Func::Log
                | Func::Exp
                | Func::Min
                | Func::Max => {
                    let all: Vec<String> = args.iter().map(to_latex).collect();
                    format!("\\{}\\left({}\\right)", f.name(), all.join(", "))
                }
                Func::Asin | Func::Acos | Func::Atan => {
                    format!("\\{}\\left({}\\right)", f.name(), arg(0))
                }
                Func::Round | Func::Sign => {
                    format!("\\operatorname{{{}}}\\left({}\\right)", f.name(), arg(0))
                }
            }
        }
    }
}

const SUPERSCRIPT: &[(char, char)] = &[
    ('0', '⁰'),
    ('1', '¹'),
    ('2', '²'),
    ('3', '³'),
    ('4', '⁴'),
    ('5', '⁵'),
    ('6', '⁶'),
    ('7', '⁷'),
    ('8', '⁸'),
    ('9', '⁹'),
    ('-', '⁻'),
];

fn superscript(s: &str) -> Option<String> {
    s.chars()
        .map(|c| SUPERSCRIPT.iter().find(|(a, _)| *a == c).map(|(_, b)| *b))
        .collect()
}

/// The expression as plain Unicode text on one line (`3/4 + 2⁵`,
/// `√(x + 1)`, `π`), for a formula object on the page and for screen
/// readers.
pub fn to_display(e: &Expr) -> String {
    let wrap = |inner: &Expr, min: u8| -> String {
        let s = to_display(inner);
        if prec(inner) < min {
            format!("({s})")
        } else {
            s
        }
    };
    match e {
        Expr::Num(v) => plain_number(*v),
        Expr::Var(v) => var_plain(v),
        Expr::Const(Constant::Pi) => "π".into(),
        Expr::Const(Constant::E) => "e".into(),
        Expr::Neg(a) => format!("−{}", wrap(a, 3)),
        Expr::Add(a, b) => format!("{} + {}", to_display(a), wrap(b, 2)),
        Expr::Sub(a, b) => format!("{} − {}", to_display(a), wrap(b, 2)),
        Expr::Mul(a, b) => {
            if implicit_ok(a, b) {
                format!("{}{}", wrap(a, 2), wrap(b, 2))
            } else {
                format!("{} × {}", wrap(a, 2), wrap(b, 3))
            }
        }
        Expr::Times(a, b) => format!("{} × {}", wrap(a, 2), wrap(b, 3)),
        Expr::Div(a, b) => format!("{}/{}", wrap(a, 4), wrap(b, 4)),
        Expr::Pow(a, b) => {
            let exp = to_display(b);
            match superscript(&exp) {
                Some(s) if matches!(**b, Expr::Num(_)) => format!("{}{s}", wrap(a, 5)),
                _ => format!("{}^{}", wrap(a, 5), wrap(b, 5)),
            }
        }
        Expr::Func(f, args) => {
            let arg = |i: usize| args.get(i).map(to_display).unwrap_or_default();
            let group = |i: usize| match args.get(i) {
                Some(a) if prec(a) == 5 => to_display(a),
                Some(a) => format!("({})", to_display(a)),
                None => String::new(),
            };
            match f {
                Func::Sqrt => format!("√{}", group(0)),
                Func::Cbrt => format!("∛{}", group(0)),
                Func::Root => {
                    let index = superscript(&arg(0)).unwrap_or_else(|| format!("({})", arg(0)));
                    format!("{index}√{}", group(1))
                }
                Func::Abs => format!("|{}|", arg(0)),
                Func::Log if args.len() == 2 => format!("log_{}({})", arg(0), arg(1)),
                _ => {
                    let all: Vec<String> = args.iter().map(to_display).collect();
                    format!("{}({})", f.name(), all.join(", "))
                }
            }
        }
    }
}

/// The result of "Evaluate".
#[derive(Clone, Debug, PartialEq)]
pub struct Answer {
    pub value: f64,
    /// The value as the app shows it (see [`format_number`]).
    pub text: String,
    /// The expression that was evaluated, as LaTeX.
    pub latex: String,
}

/// "Evaluate" (AUD-18): the value of an expression without unknowns.
/// A trailing `=` (live mode writes it) is allowed; an equation with
/// something after the `=` is not.
pub fn evaluate(src: &str, settings: &MathSettings) -> Result<Answer, MathError> {
    let eq = parse_equation(src, settings.decimal_comma())?;
    if eq.rhs.is_some() {
        return Err(MathError::Syntax(
            "This is an equation: use Solve instead".into(),
        ));
    }
    let value = eq.lhs.eval_const(settings.degrees)?;
    if !value.is_finite() {
        return Err(MathError::Undefined);
    }
    Ok(Answer {
        value,
        text: format_number(value, settings),
        latex: to_latex(&eq.lhs),
    })
}

/// Reads LaTeX or typed input and writes it back as clean LaTeX, for
/// "Insert as formula" after typing. Syntax errors are returned so the
/// input line can show them.
pub fn normalize_latex(src: &str, settings: &MathSettings) -> Result<String, MathError> {
    let eq = parse_equation(src, settings.decimal_comma())?;
    let lhs = to_latex(&eq.lhs);
    Ok(match (&eq.rhs, eq.trailing_equals) {
        (Some(r), _) => format!("{lhs}={}", to_latex(r)),
        (None, true) => format!("{lhs}="),
        (None, false) => lhs,
    })
}

/// The formula as one line of plain text (see [`to_display`]).
pub fn display_text(src: &str, settings: &MathSettings) -> Result<String, MathError> {
    let eq = parse_equation(src, settings.decimal_comma())?;
    let lhs = to_display(&eq.lhs);
    Ok(match (&eq.rhs, eq.trailing_equals) {
        (Some(r), _) => format!("{lhs} = {}", to_display(r)),
        (None, true) => format!("{lhs} ="),
        (None, false) => lhs,
    })
}

/// The JSON of a new formula object for `add_object`, at `x`, `y` (pt).
/// `from_strokes` are the handwritten strokes it was read from.
pub fn math_object_json(latex: &str, x: f64, y: f64, from_strokes: &[String]) -> String {
    let mut o = serde_json::Map::new();
    o.insert("type".into(), serde_json::json!("math"));
    o.insert("latex".into(), serde_json::json!(latex));
    o.insert("x".into(), serde_json::json!(x));
    o.insert("y".into(), serde_json::json!(y));
    if !from_strokes.is_empty() {
        o.insert("fromStrokes".into(), serde_json::json!(from_strokes));
    }
    serde_json::Value::Object(o).to_string()
}

/// What a formula offers: whether it can be evaluated, solved (and for
/// which unknown) or graphed. The app shows the matching buttons.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Abilities {
    pub evaluate: bool,
    pub solve: bool,
    pub graph: bool,
    /// The unknowns, sorted.
    pub unknowns: Vec<String>,
}

pub fn abilities(src: &str, settings: &MathSettings) -> Result<Abilities, MathError> {
    let eq = parse_equation(src, settings.decimal_comma())?;
    let mut vars = eq.lhs.variables();
    if let Some(r) = &eq.rhs {
        vars.extend(r.variables());
    }
    let unknowns: Vec<String> = vars.into_iter().collect();
    let graph = graph::Series::parse(src, settings).is_ok();
    Ok(Abilities {
        evaluate: unknowns.is_empty() && eq.rhs.is_none(),
        solve: unknowns.len() == 1,
        graph,
        unknowns,
    })
}
