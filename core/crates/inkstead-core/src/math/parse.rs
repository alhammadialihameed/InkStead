// SPDX-License-Identifier: GPL-3.0-or-later

//! The expression parser. Typed input and recognizer LaTeX go through the
//! same tokens: `\frac{a}{b}` and `a/b`, `\cdot` and `×`, `x^{2}` and
//! `x²` all read the same. A product needs no sign between a number or
//! letter and what follows (`2x`, `3(x+1)`, `ab`); letters that do not
//! spell a function or a constant are single variables.

use super::{Constant, Expr, Func, MathError, greek_name, is_greek_name};

#[derive(Clone, Debug, PartialEq)]
enum Tok {
    Num(f64),
    /// A variable or constant name.
    Ident(String),
    /// A name declared on a live math page (AUD-21): always a variable,
    /// also when it is a word (`ISO`) or spells a constant (`e`).
    Name(String),
    Func(Func),
    Plus,
    Minus,
    Star,
    /// A written times sign: `×`, `\times`, or a lone `x` with spaces on
    /// both sides between two operands (#171). Kept as a sign in LaTeX.
    Cross,
    Slash,
    Caret,
    LParen,
    RParen,
    LBrace,
    RBrace,
    LBracket,
    RBracket,
    Bar,
    Comma,
    Equals,
    Underscore,
    Frac,
    Sqrt,
    /// Recognized, rendered, not evaluated (`\int`, `\sum`, `≤`).
    Unsupported(String),
}

fn describe(t: &Tok) -> String {
    match t {
        Tok::Num(v) => super::plain_number(*v),
        Tok::Ident(s) | Tok::Name(s) => s.clone(),
        Tok::Func(f) => f.name().to_owned(),
        Tok::Plus => "+".into(),
        Tok::Minus => "−".into(),
        Tok::Star | Tok::Cross => "×".into(),
        Tok::Slash => "/".into(),
        Tok::Caret => "^".into(),
        Tok::LParen => "(".into(),
        Tok::RParen => ")".into(),
        Tok::LBrace => "{".into(),
        Tok::RBrace => "}".into(),
        Tok::LBracket => "[".into(),
        Tok::RBracket => "]".into(),
        Tok::Bar => "|".into(),
        Tok::Comma => ",".into(),
        Tok::Equals => "=".into(),
        Tok::Underscore => "_".into(),
        Tok::Frac => "\\frac".into(),
        Tok::Sqrt => "√".into(),
        Tok::Unsupported(s) => s.clone(),
    }
}

fn syntax(msg: impl Into<String>) -> MathError {
    MathError::Syntax(msg.into())
}

/// Digits of other scripts as ASCII.
fn ascii_digit(c: char) -> Option<char> {
    match c {
        '0'..='9' => Some(c),
        '\u{0660}'..='\u{0669}' => char::from_digit(c as u32 - 0x0660, 10),
        '\u{06F0}'..='\u{06F9}' => char::from_digit(c as u32 - 0x06F0, 10),
        _ => None,
    }
}

fn superscript_value(c: char) -> Option<char> {
    Some(match c {
        '⁰' => '0',
        '¹' => '1',
        '²' => '2',
        '³' => '3',
        '⁴' => '4',
        '⁵' => '5',
        '⁶' => '6',
        '⁷' => '7',
        '⁸' => '8',
        '⁹' => '9',
        '⁻' => '-',
        '⁺' => '+',
        _ => return None,
    })
}

const UNSUPPORTED_COMMANDS: &[(&str, &str)] = &[
    ("int", "An integral"),
    ("iint", "An integral"),
    ("iiint", "An integral"),
    ("oint", "An integral"),
    ("sum", "A sum"),
    ("prod", "A product"),
    ("lim", "A limit"),
    ("infty", "Infinity"),
    ("partial", "A derivative"),
    ("nabla", "A derivative"),
    ("le", "An inequality"),
    ("leq", "An inequality"),
    ("ge", "An inequality"),
    ("geq", "An inequality"),
    ("neq", "An inequality"),
    ("ne", "An inequality"),
    ("lt", "An inequality"),
    ("gt", "An inequality"),
    ("pm", "A plus-minus sign"),
    ("mp", "A plus-minus sign"),
    ("approx", "An approximation"),
    ("to", "A limit"),
    ("rightarrow", "An arrow"),
    ("Rightarrow", "An arrow"),
];

/// Commands that only change spacing or size.
const IGNORED_COMMANDS: &[&str] = &[
    "left",
    "right",
    "big",
    "Big",
    "bigg",
    "Bigg",
    "bigl",
    "bigr",
    "Bigl",
    "Bigr",
    "displaystyle",
    "textstyle",
    "quad",
    "qquad",
    "limits",
];

fn command_token(name: &str) -> Result<Option<Tok>, MathError> {
    if IGNORED_COMMANDS.contains(&name) {
        return Ok(None);
    }
    if let Some((_, what)) = UNSUPPORTED_COMMANDS.iter().find(|(n, _)| *n == name) {
        return Ok(Some(Tok::Unsupported((*what).to_owned())));
    }
    Ok(Some(match name {
        "frac" | "dfrac" | "tfrac" => Tok::Frac,
        "sqrt" => Tok::Sqrt,
        "times" => Tok::Cross,
        "cdot" | "ast" => Tok::Star,
        "div" => Tok::Slash,
        "pi" => Tok::Ident("pi".into()),
        "vert" | "lvert" | "rvert" | "mid" => Tok::Bar,
        "lfloor" | "rfloor" | "lceil" | "rceil" => {
            return Err(syntax("Use floor(x) or ceil(x)"));
        }
        _ => {
            if let Some((_, f)) = Func::NAMES.iter().find(|(n, _)| *n == name) {
                Tok::Func(*f)
            } else if is_greek_name(name) {
                Tok::Ident(name.to_owned())
            } else {
                return Err(syntax(format!("Unknown command \\{name}")));
            }
        }
    }))
}

/// Names declared on the page (AUD-21), which a run of letters is read
/// as before splitting it into single letters.
#[derive(Default)]
pub(crate) struct Known<'a> {
    /// Names without a subscript (`ISO`, `rate`, `e`).
    pub words: Vec<&'a str>,
    /// Every declared name, with subscripts (`t_1`).
    pub all: Option<&'a std::collections::BTreeSet<String>>,
}

impl Known<'_> {
    fn has(&self, name: &str) -> bool {
        self.all.is_some_and(|a| a.contains(name))
    }
}

/// Splits a run of letters into function names, constants, Greek letter
/// names and single-letter variables. A declared name wins over a
/// function name that is not longer.
fn letters(run: &str, out: &mut Vec<Tok>, known: &Known) {
    let mut rest = run;
    'outer: while !rest.is_empty() {
        let word = known
            .words
            .iter()
            .filter(|w| rest.starts_with(**w))
            .max_by_key(|w| w.len());
        if let Some(word) = word {
            let func = Func::NAMES
                .iter()
                .filter(|(n, _)| rest.starts_with(n))
                .map(|(n, _)| n.len())
                .max()
                .unwrap_or(0);
            if word.len() >= func {
                out.push(Tok::Name((*word).to_owned()));
                rest = &rest[word.len()..];
                continue 'outer;
            }
        }
        for (name, f) in Func::NAMES {
            if rest.starts_with(name) {
                out.push(Tok::Func(*f));
                rest = &rest[name.len()..];
                continue 'outer;
            }
        }
        for name in [
            "pi", "theta", "alpha", "beta", "gamma", "delta", "lambda", "omega", "phi",
        ] {
            if rest.starts_with(name) {
                out.push(Tok::Ident(name.to_owned()));
                rest = &rest[name.len()..];
                continue 'outer;
            }
        }
        let c = rest.chars().next().unwrap_or('x');
        let name = match c {
            'π' => "pi".to_owned(),
            _ => greek_name(c)
                .map(str::to_owned)
                .unwrap_or_else(|| c.to_string()),
        };
        out.push(Tok::Ident(name));
        rest = &rest[c.len_utf8()..];
    }
}

fn is_letter(c: char) -> bool {
    c.is_ascii_alphabetic() || c == 'π' || greek_name(c).is_some()
}

/// `₁` as `1`.
fn subscript_digit(c: char) -> Option<char> {
    match c {
        '\u{2080}'..='\u{2089}' => char::from_digit(c as u32 - 0x2080, 10),
        _ => None,
    }
}

/// Whether the `x` at `i` stands alone between spaces, after an operand and
/// before one: then it is the times sign, not the variable (#171). On a
/// live math page that declares `x`, it stays the variable.
fn spaced_cross(chars: &[char], i: usize, before: Option<&Tok>) -> bool {
    let spaced = |c: Option<&char>| c.is_some_and(|c| c.is_whitespace());
    if i == 0 || !spaced(chars.get(i - 1)) || !spaced(chars.get(i + 1)) {
        return false;
    }
    let after_operand = matches!(
        before,
        Some(
            Tok::Num(_) | Tok::Ident(_) | Tok::Name(_) | Tok::RParen | Tok::RBrace | Tok::RBracket
        )
    );
    let next = chars[i + 1..].iter().find(|c| !c.is_whitespace());
    let before_operand = next
        .is_some_and(|c| c.is_alphanumeric() || matches!(c, '(' | '[' | '{' | '\\' | '√' | '.'));
    after_operand && before_operand
}

/// Whether the `x` at `i` sits right between two numbers (`2x2`, #172):
/// written by hand that is the times sign; `2x` and `2x^2` keep the variable.
fn between_numbers(chars: &[char], i: usize, before: Option<&Tok>) -> bool {
    let digit = |c: Option<&char>| c.is_some_and(|c| ascii_digit(*c).is_some());
    matches!(before, Some(Tok::Num(_)))
        && i > 0
        && digit(chars.get(i - 1))
        && digit(chars.get(i + 1))
}

fn tokenize(src: &str, decimal_comma: bool, known: &Known) -> Result<Vec<Tok>, MathError> {
    let chars: Vec<char> = src.chars().collect();
    let mut out: Vec<Tok> = Vec::new();
    let mut i = 0;
    while i < chars.len() {
        let c = chars[i];
        if c.is_whitespace() || matches!(c, '\u{200E}' | '\u{200F}' | '\u{2066}'..='\u{2069}') {
            i += 1;
            continue;
        }
        if ascii_digit(c).is_some()
            || (c == '.' && chars.get(i + 1).and_then(|d| ascii_digit(*d)).is_some())
        {
            let mut num = String::new();
            let mut seen_point = false;
            while i < chars.len() {
                let d = chars[i];
                if let Some(a) = ascii_digit(d) {
                    num.push(a);
                } else if (d == '.' || d == '\u{066B}' || (d == ',' && decimal_comma))
                    && !seen_point
                    && chars.get(i + 1).and_then(|n| ascii_digit(*n)).is_some()
                {
                    num.push('.');
                    seen_point = true;
                } else if d == '\u{066C}'
                    && chars.get(i + 1).and_then(|n| ascii_digit(*n)).is_some()
                {
                    // Arabic thousands separator.
                } else {
                    break;
                }
                i += 1;
            }
            let v: f64 = num
                .parse()
                .map_err(|_| syntax(format!("{num} is not a number")))?;
            out.push(Tok::Num(v));
            continue;
        }
        if let Some(first) = superscript_value(c) {
            // x² is x^(2); ⁻¹ is ^(-1).
            let mut text = String::from(first);
            i += 1;
            while let Some(s) = chars.get(i).and_then(|c| superscript_value(*c)) {
                text.push(s);
                i += 1;
            }
            out.push(Tok::Caret);
            out.push(Tok::LParen);
            out.extend(tokenize(&text, false, &Known::default())?);
            out.push(Tok::RParen);
            continue;
        }
        // A handwritten times sign read as the letter: `a x b`, `3 x 4`.
        if c == 'x'
            && !known.has("x")
            && (spaced_cross(&chars, i, out.last()) || between_numbers(&chars, i, out.last()))
        {
            out.push(Tok::Cross);
            i += 1;
            continue;
        }
        if c == '\\' {
            i += 1;
            let start = i;
            while i < chars.len() && chars[i].is_ascii_alphabetic() {
                i += 1;
            }
            if i == start {
                // \, \; \! \  are spacing; \{ \} are braces; \| is a bar.
                match chars.get(i) {
                    Some('{') => out.push(Tok::LParen),
                    Some('}') => out.push(Tok::RParen),
                    Some('|') => out.push(Tok::Bar),
                    Some(_) => {}
                    None => return Err(syntax("The formula ends with \\")),
                }
                i += 1;
                continue;
            }
            let name: String = chars[start..i].iter().collect();
            if matches!(
                name.as_str(),
                "operatorname" | "mathrm" | "text" | "mathit" | "mathbf"
            ) {
                // \operatorname{sin} and \mathrm{d}: the letters inside.
                while chars.get(i).is_some_and(|c| c.is_whitespace()) {
                    i += 1;
                }
                if chars.get(i) == Some(&'{') {
                    let end = chars[i..].iter().position(|c| *c == '}').map(|p| p + i);
                    let Some(end) = end else {
                        return Err(syntax("A { has no matching }"));
                    };
                    let inner: String = chars[i + 1..end].iter().collect();
                    let inner = inner.trim();
                    match Func::NAMES.iter().find(|(n, _)| *n == inner) {
                        Some((_, f)) => out.push(Tok::Func(*f)),
                        None => letters(inner, &mut out, known),
                    }
                    i = end + 1;
                }
                continue;
            }
            if matches!(name.as_str(), "left" | "right") && chars.get(i) == Some(&'.') {
                i += 1;
                continue;
            }
            if let Some(t) = command_token(&name)? {
                out.push(t);
            }
            continue;
        }
        if is_letter(c) {
            let start = i;
            while i < chars.len() && is_letter(chars[i]) {
                i += 1;
            }
            let run: String = chars[start..i].iter().collect();
            letters(&run, &mut out, known);
            // t₁ is t_1; so is t1 when t_1 is declared on the page.
            let digits = |from: usize, f: fn(char) -> Option<char>| -> String {
                chars[from..].iter().map_while(|c| f(*c)).collect()
            };
            if let Some(Tok::Ident(name) | Tok::Name(name)) = out.last_mut() {
                let sub = digits(i, subscript_digit);
                let plain = digits(i, |c| c.is_ascii_digit().then_some(c));
                if !sub.is_empty() {
                    name.push('_');
                    name.push_str(&sub);
                    i += sub.chars().count();
                    continue;
                }
                if !plain.is_empty() && known.has(&format!("{name}_{plain}")) {
                    name.push('_');
                    name.push_str(&plain);
                    i += plain.len();
                    continue;
                }
            }
            // A subscript on a variable is part of its name: x_1, x_{12}.
            if chars.get(i) == Some(&'_')
                && matches!(out.last(), Some(Tok::Ident(_) | Tok::Name(_)))
            {
                let sub: Option<(String, usize)> = match chars.get(i + 1) {
                    Some('{') => chars[i + 2..]
                        .iter()
                        .position(|c| *c == '}')
                        .map(|p| (chars[i + 2..i + 2 + p].iter().collect(), i + 3 + p)),
                    Some(c) if c.is_alphanumeric() => {
                        // t_12 is t_{12} when that name is declared.
                        let run: String = chars[i + 1..]
                            .iter()
                            .take_while(|c| c.is_alphanumeric())
                            .collect();
                        let whole = match out.last() {
                            Some(Tok::Ident(n) | Tok::Name(n)) => known.has(&format!("{n}_{run}")),
                            _ => false,
                        };
                        if whole {
                            let next = i + 1 + run.chars().count();
                            Some((run, next))
                        } else {
                            Some((c.to_string(), i + 2))
                        }
                    }
                    _ => None,
                };
                if let Some((sub, next)) = sub
                    && !sub.is_empty()
                    && sub.chars().all(char::is_alphanumeric)
                    && let Some(Tok::Ident(name) | Tok::Name(name)) = out.last_mut()
                {
                    name.push('_');
                    name.push_str(&sub);
                    i = next;
                }
            }
            continue;
        }
        let t = match c {
            '+' => Tok::Plus,
            '-' | '−' | '–' | '—' => Tok::Minus,
            '×' | '✕' => Tok::Cross,
            '*' | '·' | '⋅' | '∙' => Tok::Star,
            '/' | '÷' | '∕' => Tok::Slash,
            '^' => Tok::Caret,
            '(' => Tok::LParen,
            ')' => Tok::RParen,
            '{' => Tok::LBrace,
            '}' => Tok::RBrace,
            '[' => Tok::LBracket,
            ']' => Tok::RBracket,
            '|' => Tok::Bar,
            ',' | ';' | '\u{060C}' | '\u{061B}' => Tok::Comma,
            '=' => Tok::Equals,
            '_' => Tok::Underscore,
            '√' => Tok::Sqrt,
            '∛' => Tok::Func(Func::Cbrt),
            '∫' | '∬' | '∮' => Tok::Unsupported("An integral".into()),
            '∑' | 'Σ' => Tok::Unsupported("A sum".into()),
            '∏' => Tok::Unsupported("A product".into()),
            '∞' => Tok::Unsupported("Infinity".into()),
            '<' | '>' | '≤' | '≥' | '≠' => Tok::Unsupported("An inequality".into()),
            '±' | '∓' => Tok::Unsupported("A plus-minus sign".into()),
            '≈' => Tok::Unsupported("An approximation".into()),
            '!' => Tok::Unsupported("A factorial".into()),
            _ => return Err(syntax(format!("{c} is not part of a formula"))),
        };
        out.push(t);
        i += 1;
    }
    Ok(out)
}

struct Parser {
    toks: Vec<Tok>,
    pos: usize,
    /// Open `|`, so a `|` closes instead of starting a new one.
    abs_depth: u32,
    /// Nesting, against stack overflows on hostile input.
    depth: u32,
}

const MAX_DEPTH: u32 = 200;

impl Parser {
    fn peek(&self) -> Option<&Tok> {
        self.toks.get(self.pos)
    }

    fn bump(&mut self) -> Option<Tok> {
        let t = self.toks.get(self.pos).cloned();
        if t.is_some() {
            self.pos += 1;
        }
        t
    }

    fn eat(&mut self, t: &Tok) -> bool {
        if self.peek() == Some(t) {
            self.pos += 1;
            true
        } else {
            false
        }
    }

    fn expect(&mut self, t: &Tok) -> Result<(), MathError> {
        if self.eat(t) {
            return Ok(());
        }
        Err(match self.peek() {
            Some(other) => syntax(format!(
                "Expected {} before {}",
                describe(t),
                describe(other)
            )),
            None => syntax(format!("Expected {} at the end", describe(t))),
        })
    }

    fn enter(&mut self) -> Result<(), MathError> {
        self.depth += 1;
        if self.depth > MAX_DEPTH {
            return Err(syntax("The formula is nested too deeply"));
        }
        Ok(())
    }

    fn expr(&mut self) -> Result<Expr, MathError> {
        self.enter()?;
        let mut left = self.term()?;
        loop {
            if self.eat(&Tok::Plus) {
                let right = self.term()?;
                left = Expr::bin(Expr::Add, left, right);
            } else if self.eat(&Tok::Minus) {
                let right = self.term()?;
                left = Expr::bin(Expr::Sub, left, right);
            } else {
                break;
            }
        }
        self.depth -= 1;
        Ok(left)
    }

    /// Whether the next token starts a factor that multiplies without a
    /// sign.
    fn implicit_next(&self) -> bool {
        match self.peek() {
            Some(
                Tok::Ident(_)
                | Tok::Name(_)
                | Tok::Func(_)
                | Tok::LParen
                | Tok::LBrace
                | Tok::LBracket,
            )
            | Some(Tok::Frac | Tok::Sqrt) => true,
            Some(Tok::Bar) => self.abs_depth == 0,
            _ => false,
        }
    }

    fn term(&mut self) -> Result<Expr, MathError> {
        let mut left = self.unary()?;
        loop {
            if self.eat(&Tok::Star) {
                let right = self.unary()?;
                left = Expr::bin(Expr::Mul, left, right);
            } else if self.eat(&Tok::Cross) {
                let right = self.unary()?;
                left = Expr::bin(Expr::Times, left, right);
            } else if self.eat(&Tok::Slash) {
                let right = self.unary()?;
                left = Expr::bin(Expr::Div, left, right);
            } else if self.implicit_next() {
                let right = self.power()?;
                left = Expr::bin(Expr::Mul, left, right);
            } else {
                break;
            }
        }
        Ok(left)
    }

    fn unary(&mut self) -> Result<Expr, MathError> {
        self.enter()?;
        let e = if self.eat(&Tok::Minus) {
            let inner = self.unary()?;
            match inner {
                Expr::Num(v) => Expr::Num(-v),
                other => Expr::Neg(Box::new(other)),
            }
        } else if self.eat(&Tok::Plus) {
            self.unary()?
        } else {
            self.power()?
        };
        self.depth -= 1;
        Ok(e)
    }

    fn power(&mut self) -> Result<Expr, MathError> {
        let base = self.atom()?;
        if self.eat(&Tok::Caret) {
            let exp = self.unary()?;
            return Ok(Expr::bin(Expr::Pow, base, exp));
        }
        Ok(base)
    }

    /// `{…}`, `(…)` or `[…]`.
    fn group(&mut self) -> Result<Expr, MathError> {
        let close = match self.bump() {
            Some(Tok::LBrace) => Tok::RBrace,
            Some(Tok::LParen) => Tok::RParen,
            Some(Tok::LBracket) => Tok::RBracket,
            Some(other) => {
                return Err(syntax(format!("Expected {{ before {}", describe(&other))));
            }
            None => return Err(syntax("The formula is not finished")),
        };
        let saved = self.abs_depth;
        self.abs_depth = 0;
        let e = self.expr()?;
        self.abs_depth = saved;
        if self.peek() == Some(&Tok::Comma) {
            return Err(syntax("A list of values is not a formula"));
        }
        self.expect(&close)?;
        Ok(e)
    }

    fn function(&mut self, f: Func) -> Result<Expr, MathError> {
        let mut base = None;
        if f == Func::Log && self.eat(&Tok::Underscore) {
            base = Some(self.atom()?);
        }
        let mut exponent = None;
        if self.eat(&Tok::Caret) {
            // \sin^2 x is (sin x)^2.
            exponent = Some(self.atom()?);
        }
        let mut args = match self.peek() {
            Some(Tok::LParen | Tok::LBrace | Tok::LBracket) => {
                let close = match self.bump() {
                    Some(Tok::LBrace) => Tok::RBrace,
                    Some(Tok::LBracket) => Tok::RBracket,
                    _ => Tok::RParen,
                };
                let saved = self.abs_depth;
                self.abs_depth = 0;
                let mut args = vec![self.expr()?];
                while self.eat(&Tok::Comma) {
                    args.push(self.expr()?);
                }
                self.abs_depth = saved;
                self.expect(&close)?;
                args
            }
            Some(_) => vec![self.unary()?],
            None => return Err(syntax(format!("{} needs a value", f.name()))),
        };
        if let Some(b) = base {
            args.insert(0, b);
        }
        let ok = match f {
            Func::Min | Func::Max => !args.is_empty(),
            Func::Log => args.len() <= 2,
            _ => args.len() == 1,
        };
        if !ok {
            return Err(syntax(format!("{} takes one value", f.name())));
        }
        let call = Expr::Func(f, args);
        Ok(match exponent {
            Some(e) => Expr::bin(Expr::Pow, call, e),
            None => call,
        })
    }

    fn atom(&mut self) -> Result<Expr, MathError> {
        self.enter()?;
        let e = match self.peek().cloned() {
            None => return Err(syntax("The formula is not finished")),
            Some(Tok::Num(v)) => {
                self.pos += 1;
                Expr::Num(v)
            }
            Some(Tok::Ident(name)) => {
                self.pos += 1;
                match name.as_str() {
                    "pi" => Expr::Const(Constant::Pi),
                    "e" => Expr::Const(Constant::E),
                    _ => Expr::Var(name),
                }
            }
            Some(Tok::Name(name)) => {
                self.pos += 1;
                Expr::Var(name)
            }
            Some(Tok::Func(f)) => {
                self.pos += 1;
                self.function(f)?
            }
            Some(Tok::Frac) => {
                self.pos += 1;
                let num = self.group()?;
                let den = self.group()?;
                Expr::bin(Expr::Div, num, den)
            }
            Some(Tok::Sqrt) => {
                self.pos += 1;
                let index = if self.eat(&Tok::LBracket) {
                    let saved = self.abs_depth;
                    self.abs_depth = 0;
                    let n = self.expr()?;
                    self.abs_depth = saved;
                    self.expect(&Tok::RBracket)?;
                    Some(n)
                } else {
                    None
                };
                let radicand = match self.peek() {
                    Some(Tok::LBrace | Tok::LParen) => self.group()?,
                    _ => self.atom()?,
                };
                match index {
                    Some(n) => Expr::Func(Func::Root, vec![n, radicand]),
                    None => Expr::Func(Func::Sqrt, vec![radicand]),
                }
            }
            Some(Tok::LParen | Tok::LBrace | Tok::LBracket) => self.group()?,
            Some(Tok::Bar) => {
                self.pos += 1;
                self.abs_depth += 1;
                let inner = self.expr()?;
                self.abs_depth -= 1;
                self.expect(&Tok::Bar)?;
                Expr::Func(Func::Abs, vec![inner])
            }
            Some(Tok::Unsupported(what)) => return Err(MathError::Unsupported(what)),
            Some(other) => {
                return Err(syntax(format!("Unexpected {}", describe(&other))));
            }
        };
        self.depth -= 1;
        Ok(e)
    }
}

/// A formula: one side, or two around `=`.
#[derive(Clone, Debug, PartialEq)]
pub struct Equation {
    pub lhs: Expr,
    pub rhs: Option<Expr>,
    /// Ends in `=` with nothing after it (live evaluation writes those).
    pub trailing_equals: bool,
}

fn parse_tokens(toks: Vec<Tok>) -> Result<Equation, MathError> {
    if toks.is_empty() {
        return Err(syntax("Write a formula"));
    }
    let mut p = Parser {
        toks,
        pos: 0,
        abs_depth: 0,
        depth: 0,
    };
    let lhs = p.expr()?;
    let mut rhs = None;
    let mut trailing_equals = false;
    if p.eat(&Tok::Equals) {
        if p.peek().is_none() {
            trailing_equals = true;
        } else {
            rhs = Some(p.expr()?);
        }
    }
    match p.peek() {
        None => {}
        Some(Tok::Equals) => return Err(syntax("Only one = can be solved")),
        Some(Tok::Comma) => return Err(syntax("Write one formula at a time")),
        Some(other) => return Err(syntax(format!("Unexpected {}", describe(other)))),
    }
    Ok(Equation {
        lhs,
        rhs,
        trailing_equals,
    })
}

/// Parses a formula with at most one `=`. `decimal_comma` reads `3,5` as
/// three and a half.
pub fn parse_equation(src: &str, decimal_comma: bool) -> Result<Equation, MathError> {
    parse_tokens(tokenize(src, decimal_comma, &Known::default())?)
}

/// Parses a formula on a live math page, where the declared `names` are
/// read as whole names (AUD-21).
pub(crate) fn parse_equation_known(
    src: &str,
    decimal_comma: bool,
    names: &std::collections::BTreeSet<String>,
) -> Result<Equation, MathError> {
    let known = Known {
        words: names
            .iter()
            .filter(|n| !n.contains('_'))
            .map(String::as_str)
            .collect(),
        all: Some(names),
    };
    parse_tokens(tokenize(src, decimal_comma, &known)?)
}

/// Parses an expression without `=`.
pub fn parse_expression(src: &str, decimal_comma: bool) -> Result<Expr, MathError> {
    let eq = parse_equation(src, decimal_comma)?;
    if eq.rhs.is_some() || eq.trailing_equals {
        return Err(syntax("Expected an expression without ="));
    }
    Ok(eq.lhs)
}
