// SPDX-License-Identifier: GPL-3.0-or-later

//! The fixed subset of the Bases expression language (MD-19, Q-MD-10):
//! literals, properties (`status`, `note.status`, `file.name`,
//! `formula.x`), `== != > < >= <=`, `&& || !`, `+ - * / %`, list and
//! string methods (`contains`, `containsAny`, `containsAll`, `startsWith`,
//! `endsWith`, `isEmpty`, `lower`, `upper`, `length`), file methods
//! (`hasTag`, `inFolder`, `hasLink`, `hasProperty`) and the functions
//! `today()`, `now()`, `date()`, `if()`, `number()`, `list()`. Anything
//! else is "unsupported": the view shows a notice and no rows.

use chrono::{Duration, Months, NaiveDate};
use serde_json::Value as Json;

#[derive(Clone, Debug, PartialEq)]
pub enum Value {
    Null,
    Bool(bool),
    Num(f64),
    Str(String),
    List(Vec<Value>),
}

impl Value {
    pub fn from_json(v: &Json) -> Value {
        match v {
            Json::Null => Value::Null,
            Json::Bool(b) => Value::Bool(*b),
            Json::Number(n) => Value::Num(n.as_f64().unwrap_or(0.0)),
            Json::String(s) => Value::Str(s.clone()),
            Json::Array(a) => Value::List(a.iter().map(Value::from_json).collect()),
            Json::Object(_) => Value::Str(v.to_string()),
        }
    }

    pub fn truthy(&self) -> bool {
        match self {
            Value::Null => false,
            Value::Bool(b) => *b,
            Value::Num(n) => *n != 0.0,
            Value::Str(s) => !s.is_empty(),
            Value::List(l) => !l.is_empty(),
        }
    }

    /// As shown in a cell.
    pub fn text(&self) -> String {
        match self {
            Value::Null => String::new(),
            Value::Bool(b) => b.to_string(),
            Value::Num(n) => {
                if n.fract() == 0.0 && n.abs() < 1e15 {
                    format!("{}", *n as i64)
                } else {
                    let s = format!("{n:.4}");
                    s.trim_end_matches('0').trim_end_matches('.').to_owned()
                }
            }
            Value::Str(s) => s.clone(),
            Value::List(items) => {
                let parts: Vec<Json> = items
                    .iter()
                    .map(|v| match v {
                        Value::Num(n) => {
                            serde_json::Number::from_f64(*n).map_or(Json::Null, Json::Number)
                        }
                        Value::Bool(b) => Json::Bool(*b),
                        Value::Null => Json::Null,
                        other => Json::String(other.text()),
                    })
                    .collect();
                Json::Array(parts).to_string()
            }
        }
    }

    fn num(&self) -> Option<f64> {
        match self {
            Value::Num(n) => Some(*n),
            Value::Str(s) => s.trim().parse().ok(),
            Value::Bool(b) => Some(if *b { 1.0 } else { 0.0 }),
            _ => None,
        }
    }
}

/// Compares for sorting and `<`/`>`: numbers by value, dates and text as
/// text (case-insensitive, natural), empty last.
pub fn compare(a: &Value, b: &Value) -> std::cmp::Ordering {
    use std::cmp::Ordering;
    match (a, b) {
        (Value::Null, Value::Null) => Ordering::Equal,
        (Value::Null, _) => Ordering::Greater,
        (_, Value::Null) => Ordering::Less,
        (Value::Num(x), Value::Num(y)) => x.partial_cmp(y).unwrap_or(Ordering::Equal),
        _ => match (a.num(), b.num(), a, b) {
            (Some(x), Some(y), Value::Num(_), _) | (Some(x), Some(y), _, Value::Num(_)) => {
                x.partial_cmp(&y).unwrap_or(Ordering::Equal)
            }
            _ => crate::text::natural_cmp(&a.text().to_lowercase(), &b.text().to_lowercase()),
        },
    }
}

fn equal(a: &Value, b: &Value) -> bool {
    match (a, b) {
        (Value::Num(_), _) | (_, Value::Num(_)) => match (a.num(), b.num()) {
            (Some(x), Some(y)) => x == y,
            _ => false,
        },
        (Value::Str(x), Value::Str(y)) => strip_link(x).eq_ignore_ascii_case(strip_link(y)),
        (Value::Null, Value::Str(s)) | (Value::Str(s), Value::Null) => s.is_empty(),
        _ => a == b,
    }
}

fn strip_link(s: &str) -> &str {
    s.strip_prefix("[[")
        .and_then(|r| r.strip_suffix("]]"))
        .map(|r| r.split('|').next().unwrap_or(r))
        .unwrap_or(s)
}

#[derive(Clone, Debug, PartialEq)]
pub enum Expr {
    Lit(Value),
    /// `prop`, `note.prop`, `file.x`, `formula.x`.
    Prop(String, String),
    List(Vec<Expr>),
    Not(Box<Expr>),
    Neg(Box<Expr>),
    Bin(Box<Expr>, String, Box<Expr>),
    /// `target.method(args)`.
    Method(Box<Expr>, String, Vec<Expr>),
    /// `target.field` on a value (`x.length`).
    Field(Box<Expr>, String),
    Call(String, Vec<Expr>),
}

/// Why an expression cannot be used.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Unsupported(pub String);

#[derive(Clone, Debug, PartialEq)]
enum Tok {
    Num(f64),
    Str(String),
    Ident(String),
    Op(String),
}

fn lex(s: &str) -> Result<Vec<Tok>, Unsupported> {
    let mut out = Vec::new();
    let chars: Vec<char> = s.chars().collect();
    let mut i = 0;
    while i < chars.len() {
        let c = chars[i];
        if c.is_whitespace() {
            i += 1;
            continue;
        }
        if c.is_ascii_digit() || (c == '.' && chars.get(i + 1).is_some_and(char::is_ascii_digit)) {
            let start = i;
            while i < chars.len() && (chars[i].is_ascii_digit() || chars[i] == '.') {
                i += 1;
            }
            let text: String = chars[start..i].iter().collect();
            out.push(Tok::Num(
                text.parse()
                    .map_err(|_| Unsupported(format!("number {text}")))?,
            ));
            continue;
        }
        if c == '"' || c == '\'' {
            let mut text = String::new();
            i += 1;
            while i < chars.len() && chars[i] != c {
                if chars[i] == '\\' && i + 1 < chars.len() {
                    i += 1;
                }
                text.push(chars[i]);
                i += 1;
            }
            if i >= chars.len() {
                return Err(Unsupported("an unclosed string".into()));
            }
            i += 1;
            out.push(Tok::Str(text));
            continue;
        }
        if c.is_alphabetic() || c == '_' {
            let start = i;
            while i < chars.len() && (chars[i].is_alphanumeric() || chars[i] == '_') {
                i += 1;
            }
            out.push(Tok::Ident(chars[start..i].iter().collect()));
            continue;
        }
        let two: String = chars[i..(i + 2).min(chars.len())].iter().collect();
        if ["==", "!=", ">=", "<=", "&&", "||"].contains(&two.as_str()) {
            out.push(Tok::Op(two));
            i += 2;
            continue;
        }
        if "<>!+-*/%().,[]".contains(c) {
            out.push(Tok::Op(c.to_string()));
            i += 1;
            continue;
        }
        return Err(Unsupported(format!("the character {c:?}")));
    }
    Ok(out)
}

struct Parser {
    toks: Vec<Tok>,
    pos: usize,
}

impl Parser {
    fn peek(&self) -> Option<&Tok> {
        self.toks.get(self.pos)
    }

    fn op(&self, o: &str) -> bool {
        matches!(self.peek(), Some(Tok::Op(x)) if x == o)
    }

    fn eat(&mut self, o: &str) -> bool {
        if self.op(o) {
            self.pos += 1;
            true
        } else {
            false
        }
    }

    fn expect(&mut self, o: &str) -> Result<(), Unsupported> {
        if self.eat(o) {
            Ok(())
        } else {
            Err(Unsupported(format!("expected {o}")))
        }
    }

    fn or(&mut self) -> Result<Expr, Unsupported> {
        let mut e = self.and()?;
        while self.eat("||") {
            e = Expr::Bin(Box::new(e), "||".into(), Box::new(self.and()?));
        }
        Ok(e)
    }

    fn and(&mut self) -> Result<Expr, Unsupported> {
        let mut e = self.not()?;
        while self.eat("&&") {
            e = Expr::Bin(Box::new(e), "&&".into(), Box::new(self.not()?));
        }
        Ok(e)
    }

    fn not(&mut self) -> Result<Expr, Unsupported> {
        if self.eat("!") {
            return Ok(Expr::Not(Box::new(self.not()?)));
        }
        self.cmp()
    }

    fn cmp(&mut self) -> Result<Expr, Unsupported> {
        let e = self.add()?;
        for o in ["==", "!=", ">=", "<=", ">", "<"] {
            if self.eat(o) {
                return Ok(Expr::Bin(Box::new(e), o.into(), Box::new(self.add()?)));
            }
        }
        Ok(e)
    }

    fn add(&mut self) -> Result<Expr, Unsupported> {
        let mut e = self.mul()?;
        loop {
            let o = if self.eat("+") {
                "+"
            } else if self.eat("-") {
                "-"
            } else {
                return Ok(e);
            };
            e = Expr::Bin(Box::new(e), o.into(), Box::new(self.mul()?));
        }
    }

    fn mul(&mut self) -> Result<Expr, Unsupported> {
        let mut e = self.unary()?;
        loop {
            let o = if self.eat("*") {
                "*"
            } else if self.eat("/") {
                "/"
            } else if self.eat("%") {
                "%"
            } else {
                return Ok(e);
            };
            e = Expr::Bin(Box::new(e), o.into(), Box::new(self.unary()?));
        }
    }

    fn unary(&mut self) -> Result<Expr, Unsupported> {
        if self.eat("-") {
            return Ok(Expr::Neg(Box::new(self.unary()?)));
        }
        self.postfix()
    }

    fn args(&mut self) -> Result<Vec<Expr>, Unsupported> {
        let mut out = Vec::new();
        if self.eat(")") {
            return Ok(out);
        }
        loop {
            out.push(self.or()?);
            if self.eat(")") {
                return Ok(out);
            }
            self.expect(",")?;
        }
    }

    fn postfix(&mut self) -> Result<Expr, Unsupported> {
        let mut e = self.primary()?;
        loop {
            if self.eat(".") {
                let Some(Tok::Ident(name)) = self.peek().cloned() else {
                    return Err(Unsupported("a name after '.'".into()));
                };
                self.pos += 1;
                if self.eat("(") {
                    let args = self.args()?;
                    e = Expr::Method(Box::new(e), name, args);
                } else {
                    e = match e {
                        Expr::Prop(ns, p) if ns == "note" && p.is_empty() => {
                            Expr::Prop("note".into(), name)
                        }
                        Expr::Prop(ns, p) if (ns == "file" || ns == "formula") && p.is_empty() => {
                            Expr::Prop(ns, name)
                        }
                        other => Expr::Field(Box::new(other), name),
                    };
                }
            } else if self.op("[") {
                return Err(Unsupported("indexing with [ ]".into()));
            } else {
                return Ok(e);
            }
        }
    }

    fn primary(&mut self) -> Result<Expr, Unsupported> {
        let Some(t) = self.peek().cloned() else {
            return Err(Unsupported("an incomplete expression".into()));
        };
        self.pos += 1;
        match t {
            Tok::Num(n) => Ok(Expr::Lit(Value::Num(n))),
            Tok::Str(s) => Ok(Expr::Lit(Value::Str(s))),
            Tok::Op(o) if o == "(" => {
                let e = self.or()?;
                self.expect(")")?;
                Ok(e)
            }
            Tok::Op(o) if o == "[" => {
                let mut items = Vec::new();
                if !self.eat("]") {
                    loop {
                        items.push(self.or()?);
                        if self.eat("]") {
                            break;
                        }
                        self.expect(",")?;
                    }
                }
                Ok(Expr::List(items))
            }
            Tok::Ident(name) => match name.as_str() {
                "true" => Ok(Expr::Lit(Value::Bool(true))),
                "false" => Ok(Expr::Lit(Value::Bool(false))),
                "null" => Ok(Expr::Lit(Value::Null)),
                "note" | "file" | "formula" if !self.op("(") => Ok(Expr::Prop(name, String::new())),
                _ if self.eat("(") => {
                    let args = self.args()?;
                    match name.as_str() {
                        "today" | "now" | "date" | "if" | "number" | "list" => {
                            Ok(Expr::Call(name, args))
                        }
                        _ => Err(Unsupported(format!("the function {name}()"))),
                    }
                }
                _ => Ok(Expr::Prop("note".into(), name)),
            },
            Tok::Op(o) => Err(Unsupported(format!("'{o}' here"))),
        }
    }
}

/// Parses an expression.
pub fn parse(s: &str) -> Result<Expr, Unsupported> {
    let toks = lex(s)?;
    let mut p = Parser { toks, pos: 0 };
    let e = p.or()?;
    if p.pos != p.toks.len() {
        return Err(Unsupported(format!("{s:?}")));
    }
    check(&e)?;
    Ok(e)
}

const METHODS: &[&str] = &[
    "contains",
    "containsAny",
    "containsAll",
    "startsWith",
    "endsWith",
    "isEmpty",
    "lower",
    "upper",
    "hasTag",
    "inFolder",
    "hasLink",
    "hasProperty",
    "toString",
    "trim",
];

const FILE_FIELDS: &[&str] = &[
    "name", "basename", "path", "folder", "ext", "ctime", "mtime", "size", "tags", "links",
];

fn check(e: &Expr) -> Result<(), Unsupported> {
    match e {
        Expr::Prop(ns, p)
            if ns == "file" && !p.is_empty() && !FILE_FIELDS.contains(&p.as_str()) =>
        {
            Err(Unsupported(format!("file.{p}")))
        }
        Expr::Method(t, m, args) => {
            if !METHODS.contains(&m.as_str()) {
                return Err(Unsupported(format!("the method {m}()")));
            }
            check(t)?;
            args.iter().try_for_each(check)
        }
        Expr::Field(t, f) => {
            if f != "length" {
                return Err(Unsupported(format!(".{f}")));
            }
            check(t)
        }
        Expr::Bin(a, _, b) => {
            check(a)?;
            check(b)
        }
        Expr::Not(a) | Expr::Neg(a) => check(a),
        Expr::List(items) | Expr::Call(_, items) => items.iter().try_for_each(check),
        _ => Ok(()),
    }
}

/// What an expression is evaluated against.
pub trait Row {
    fn note(&self, key: &str) -> Value;
    fn file(&self, field: &str) -> Value;
    fn formula(&self, name: &str) -> Value;
    fn has_tag(&self, tag: &str) -> bool;
    fn has_link(&self, target: &str) -> bool;
    fn today(&self) -> NaiveDate;
}

fn date_of(v: &Value) -> Option<NaiveDate> {
    let s = v.text();
    NaiveDate::parse_from_str(s.get(..10)?, "%Y-%m-%d").ok()
}

/// `1d`, `2 days`, `1 week`, `3M`, `1y`, as a function on dates.
fn duration_of(s: &str) -> Option<(i64, char)> {
    let s = s.trim().to_lowercase();
    let digits: String = s
        .chars()
        .take_while(|c| c.is_ascii_digit() || *c == '-')
        .collect();
    let n: i64 = if digits.is_empty() {
        1
    } else {
        digits.parse().ok()?
    };
    let unit = s[digits.len()..].trim();
    let u = match unit {
        "d" | "day" | "days" => 'd',
        "w" | "week" | "weeks" => 'w',
        "m" | "month" | "months" => 'm',
        "y" | "year" | "years" => 'y',
        _ => return None,
    };
    Some((n, u))
}

fn shift(d: NaiveDate, n: i64, u: char) -> Option<NaiveDate> {
    match u {
        'd' => d.checked_add_signed(Duration::days(n)),
        'w' => d.checked_add_signed(Duration::weeks(n)),
        'm' | 'y' => {
            let months = if u == 'y' { n * 12 } else { n };
            if months >= 0 {
                d.checked_add_months(Months::new(months as u32))
            } else {
                d.checked_sub_months(Months::new((-months) as u32))
            }
        }
        _ => None,
    }
}

fn list_of(v: Value) -> Vec<Value> {
    match v {
        Value::List(l) => l,
        Value::Null => Vec::new(),
        other => vec![other],
    }
}

pub fn eval(e: &Expr, row: &dyn Row) -> Value {
    match e {
        Expr::Lit(v) => v.clone(),
        Expr::Prop(ns, p) => match ns.as_str() {
            "file" => row.file(p),
            "formula" => row.formula(p),
            _ => row.note(p),
        },
        Expr::List(items) => Value::List(items.iter().map(|x| eval(x, row)).collect()),
        Expr::Not(a) => Value::Bool(!eval(a, row).truthy()),
        Expr::Neg(a) => match eval(a, row).num() {
            Some(n) => Value::Num(-n),
            None => Value::Null,
        },
        Expr::Bin(a, op, b) => {
            if op == "&&" {
                return Value::Bool(eval(a, row).truthy() && eval(b, row).truthy());
            }
            if op == "||" {
                return Value::Bool(eval(a, row).truthy() || eval(b, row).truthy());
            }
            let (x, y) = (eval(a, row), eval(b, row));
            match op.as_str() {
                "==" => Value::Bool(equal(&x, &y)),
                "!=" => Value::Bool(!equal(&x, &y)),
                ">" | "<" | ">=" | "<=" => {
                    if x == Value::Null || y == Value::Null {
                        return Value::Bool(false);
                    }
                    let o = compare(&x, &y);
                    Value::Bool(match op.as_str() {
                        ">" => o.is_gt(),
                        "<" => o.is_lt(),
                        ">=" => o.is_ge(),
                        _ => o.is_le(),
                    })
                }
                "+" | "-" => {
                    if let (Some(d), Value::Str(s)) = (date_of(&x), &y)
                        && let Some((n, u)) = duration_of(s)
                    {
                        let n = if op == "-" { -n } else { n };
                        return shift(d, n, u).map_or(Value::Null, |d| {
                            Value::Str(d.format("%Y-%m-%d").to_string())
                        });
                    }
                    match (x.num(), y.num(), &x, &y) {
                        (Some(p), Some(q), _, _) => {
                            Value::Num(if op == "+" { p + q } else { p - q })
                        }
                        (_, _, Value::Str(p), _) if op == "+" => {
                            Value::Str(format!("{p}{}", y.text()))
                        }
                        _ => Value::Null,
                    }
                }
                _ => match (x.num(), y.num()) {
                    (Some(p), Some(q)) => match op.as_str() {
                        "*" => Value::Num(p * q),
                        "/" if q != 0.0 => Value::Num(p / q),
                        "%" if q != 0.0 => Value::Num(p % q),
                        _ => Value::Null,
                    },
                    _ => Value::Null,
                },
            }
        }
        Expr::Field(t, _) => match eval(t, row) {
            Value::List(l) => Value::Num(l.len() as f64),
            Value::Str(s) => Value::Num(s.chars().count() as f64),
            _ => Value::Num(0.0),
        },
        Expr::Method(t, m, args) => {
            let args: Vec<Value> = args.iter().map(|a| eval(a, row)).collect();
            let arg = |i: usize| args.get(i).cloned().unwrap_or(Value::Null);
            if let Expr::Prop(ns, p) = t.as_ref()
                && ns == "file"
                && p.is_empty()
            {
                return Value::Bool(match m.as_str() {
                    "hasTag" => args
                        .iter()
                        .any(|a| row.has_tag(a.text().trim_start_matches('#'))),
                    "inFolder" => {
                        let f = arg(0).text();
                        let f = f.trim_matches('/');
                        let folder = row.file("folder").text();
                        f.is_empty() || folder == f || folder.starts_with(&format!("{f}/"))
                    }
                    "hasLink" => row.has_link(strip_link(&arg(0).text())),
                    "hasProperty" => row.note(&arg(0).text()) != Value::Null,
                    _ => false,
                });
            }
            let v = eval(t, row);
            match m.as_str() {
                "contains" => Value::Bool(match &v {
                    Value::List(l) => l.iter().any(|x| equal(x, &arg(0))),
                    other => other
                        .text()
                        .to_lowercase()
                        .contains(&arg(0).text().to_lowercase()),
                }),
                "containsAny" | "containsAll" => {
                    let items = list_of(v);
                    let wants: Vec<Value> = args.iter().cloned().flat_map(list_of).collect();
                    let hit = |w: &Value| items.iter().any(|x| equal(x, w));
                    Value::Bool(if m == "containsAny" {
                        wants.iter().any(hit)
                    } else {
                        wants.iter().all(hit)
                    })
                }
                "startsWith" => Value::Bool(
                    v.text()
                        .to_lowercase()
                        .starts_with(&arg(0).text().to_lowercase()),
                ),
                "endsWith" => Value::Bool(
                    v.text()
                        .to_lowercase()
                        .ends_with(&arg(0).text().to_lowercase()),
                ),
                "isEmpty" => Value::Bool(!v.truthy()),
                "lower" => Value::Str(v.text().to_lowercase()),
                "upper" => Value::Str(v.text().to_uppercase()),
                "trim" => Value::Str(v.text().trim().to_owned()),
                "toString" => Value::Str(v.text()),
                "hasTag" => Value::Bool(list_of(v).iter().any(|x| equal(x, &arg(0)))),
                _ => Value::Null,
            }
        }
        Expr::Call(f, args) => {
            let a: Vec<Value> = args.iter().map(|x| eval(x, row)).collect();
            match f.as_str() {
                "today" | "now" => Value::Str(row.today().format("%Y-%m-%d").to_string()),
                "date" => a.first().and_then(date_of).map_or(Value::Null, |d| {
                    Value::Str(d.format("%Y-%m-%d").to_string())
                }),
                "if" => {
                    if a.first().is_some_and(Value::truthy) {
                        a.get(1).cloned().unwrap_or(Value::Null)
                    } else {
                        a.get(2).cloned().unwrap_or(Value::Null)
                    }
                }
                "number" => a
                    .first()
                    .and_then(Value::num)
                    .map_or(Value::Null, Value::Num),
                "list" => Value::List(a.into_iter().flat_map(list_of).collect()),
                _ => Value::Null,
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    struct R;
    impl Row for R {
        fn note(&self, key: &str) -> Value {
            match key {
                "status" => Value::Str("reading".into()),
                "pages" => Value::Num(300.0),
                "price" => Value::Str("15".into()),
                "tags" => Value::List(vec![
                    Value::Str("book".into()),
                    Value::Str("fiction".into()),
                ]),
                "author" => Value::Str("[[Tolkien]]".into()),
                "due" => Value::Str("2026-10-20".into()),
                _ => Value::Null,
            }
        }
        fn file(&self, field: &str) -> Value {
            match field {
                "name" => Value::Str("Hobbit".into()),
                "folder" => Value::Str("Books/Fantasy".into()),
                "ext" => Value::Str("md".into()),
                _ => Value::Null,
            }
        }
        fn formula(&self, _: &str) -> Value {
            Value::Null
        }
        fn has_tag(&self, tag: &str) -> bool {
            tag == "book" || tag == "book/fantasy"
        }
        fn has_link(&self, target: &str) -> bool {
            target == "Tolkien"
        }
        fn today(&self) -> NaiveDate {
            NaiveDate::from_ymd_opt(2026, 10, 25).unwrap()
        }
    }

    fn t(s: &str) -> Value {
        eval(&parse(s).unwrap_or_else(|e| panic!("{s}: {e:?}")), &R)
    }

    #[test]
    fn evaluates_the_subset() {
        assert_eq!(t("status == \"reading\""), Value::Bool(true));
        assert_eq!(t("note.status != 'done'"), Value::Bool(true));
        assert_eq!(t("pages > 200 && price < 20"), Value::Bool(true));
        assert_eq!(t("!(pages >= 300)"), Value::Bool(false));
        assert_eq!(t("price * 2 + 1"), Value::Num(31.0));
        assert_eq!(t("pages / price").text(), "20");
        assert_eq!(t("tags.contains(\"fiction\")"), Value::Bool(true));
        assert_eq!(t("tags.containsAny(\"x\", \"book\")"), Value::Bool(true));
        assert_eq!(t("tags.containsAll(\"x\", \"book\")"), Value::Bool(false));
        assert_eq!(t("tags.length"), Value::Num(2.0));
        assert_eq!(t("file.hasTag(\"book\")"), Value::Bool(true));
        assert_eq!(t("file.inFolder(\"Books\")"), Value::Bool(true));
        assert_eq!(t("file.inFolder(\"Book\")"), Value::Bool(false));
        assert_eq!(t("file.hasLink(\"[[Tolkien]]\")"), Value::Bool(true));
        assert_eq!(t("author == \"Tolkien\""), Value::Bool(true));
        assert_eq!(t("file.name.startsWith(\"hob\")"), Value::Bool(true));
        assert_eq!(t("due < today()"), Value::Bool(true));
        assert_eq!(t("due > today() - \"1 week\""), Value::Bool(true));
        assert_eq!(
            t("if(pages > 100, \"long\", \"short\")"),
            Value::Str("long".into())
        );
        assert_eq!(t("missing.isEmpty()"), Value::Bool(true));
        assert_eq!(t("file.hasProperty(\"status\")"), Value::Bool(true));
        assert_eq!(t("missing > 3"), Value::Bool(false));
    }

    #[test]
    fn rejects_the_rest() {
        for s in [
            "file.backlinks",
            "tags.map(x => x)",
            "values[0]",
            "sum(pages)",
            "status.reverse()",
            "a ? b : c",
            "pages ==",
        ] {
            assert!(parse(s).is_err(), "{s}");
        }
    }
}
