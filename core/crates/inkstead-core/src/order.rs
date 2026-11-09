// SPDX-License-Identifier: GPL-3.0-or-later

//! Fractional order keys.
//!
//! Pages, layers and strokes are ordered by string keys that sort with plain
//! byte comparison. A new key can always be made between two existing ones, so
//! two devices can insert or move items at the same time without renumbering.
//! This is the base-62 scheme from David Greenspan's "Implementing Fractional
//! Indexing" (also used by the `fractional-indexing` JavaScript package): the
//! first key is `a0`, the next ones `a1`, `a2`, ..., and a key between `a0` and
//! `a1` is `a0V`.

use std::fmt;

const DIGITS: &[u8; 62] = b"0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";
const ZERO: u8 = b'0';
const LAST: u8 = b'z';
const SMALLEST_INTEGER: &[u8] = b"A00000000000000000000000000";

/// Returned for a malformed key or for keys in the wrong order.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct OrderKeyError(String);

impl fmt::Display for OrderKeyError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(&self.0)
    }
}

impl std::error::Error for OrderKeyError {}

fn err<T>(message: impl Into<String>) -> Result<T, OrderKeyError> {
    Err(OrderKeyError(message.into()))
}

fn digit(c: u8) -> Result<usize, OrderKeyError> {
    match DIGITS.iter().position(|&d| d == c) {
        Some(i) => Ok(i),
        None => err(format!("invalid order key digit {:?}", c as char)),
    }
}

fn midpoint(a: &[u8], b: Option<&[u8]>) -> Result<Vec<u8>, OrderKeyError> {
    if let Some(b) = b
        && a >= b
    {
        return err("order keys are not in ascending order");
    }
    if a.last() == Some(&ZERO) || b.and_then(<[u8]>::last) == Some(&ZERO) {
        return err("order key has a trailing zero");
    }
    if let Some(b) = b {
        let mut n = 0;
        while n < b.len() && a.get(n).copied().unwrap_or(ZERO) == b[n] {
            n += 1;
        }
        if n > 0 {
            let mut out = b[..n].to_vec();
            out.extend(midpoint(a.get(n..).unwrap_or(&[]), Some(&b[n..]))?);
            return Ok(out);
        }
    }
    let digit_a = match a.first() {
        Some(&c) => digit(c)?,
        None => 0,
    };
    let digit_b = match b {
        Some(b) => digit(b[0])?,
        None => DIGITS.len(),
    };
    if digit_b - digit_a > 1 {
        Ok(vec![DIGITS[(digit_a + digit_b).div_ceil(2)]])
    } else if let Some(b) = b.filter(|b| b.len() > 1) {
        Ok(vec![b[0]])
    } else {
        let mut out = vec![DIGITS[digit_a]];
        out.extend(midpoint(a.get(1..).unwrap_or(&[]), None)?);
        Ok(out)
    }
}

fn integer_length(head: u8) -> Result<usize, OrderKeyError> {
    match head {
        b'a'..=b'z' => Ok((head - b'a') as usize + 2),
        b'A'..=b'Z' => Ok((b'Z' - head) as usize + 2),
        _ => err(format!("invalid order key head {:?}", head as char)),
    }
}

fn integer_part(key: &[u8]) -> Result<&[u8], OrderKeyError> {
    let Some(&head) = key.first() else {
        return err("empty order key");
    };
    let len = integer_length(head)?;
    if len > key.len() {
        return err("order key is too short");
    }
    Ok(&key[..len])
}

fn validate(key: &[u8]) -> Result<(), OrderKeyError> {
    if key == SMALLEST_INTEGER {
        return err("order key is the reserved smallest key");
    }
    let int = integer_part(key)?;
    for &c in key {
        digit(c)?;
    }
    if key.len() > int.len() && key.last() == Some(&ZERO) {
        return err("order key has a trailing zero");
    }
    Ok(())
}

fn increment_integer(x: &[u8]) -> Result<Option<Vec<u8>>, OrderKeyError> {
    let head = x[0];
    let mut digs = x[1..].to_vec();
    let mut carry = true;
    for d in digs.iter_mut().rev() {
        let next = digit(*d)? + 1;
        if next == DIGITS.len() {
            *d = ZERO;
        } else {
            *d = DIGITS[next];
            carry = false;
            break;
        }
    }
    if !carry {
        let mut out = vec![head];
        out.extend(digs);
        return Ok(Some(out));
    }
    match head {
        b'Z' => Ok(Some(vec![b'a', ZERO])),
        b'z' => Ok(None),
        _ => {
            let h = head + 1;
            if h > b'a' {
                digs.push(ZERO);
            } else {
                digs.pop();
            }
            let mut out = vec![h];
            out.extend(digs);
            Ok(Some(out))
        }
    }
}

fn decrement_integer(x: &[u8]) -> Result<Option<Vec<u8>>, OrderKeyError> {
    let head = x[0];
    let mut digs = x[1..].to_vec();
    let mut borrow = true;
    for d in digs.iter_mut().rev() {
        let value = digit(*d)?;
        if value == 0 {
            *d = LAST;
        } else {
            *d = DIGITS[value - 1];
            borrow = false;
            break;
        }
    }
    if !borrow {
        let mut out = vec![head];
        out.extend(digs);
        return Ok(Some(out));
    }
    match head {
        b'a' => Ok(Some(vec![b'Z', LAST])),
        b'A' => Ok(None),
        _ => {
            let h = head - 1;
            if h < b'Z' {
                digs.push(LAST);
            } else {
                digs.pop();
            }
            let mut out = vec![h];
            out.extend(digs);
            Ok(Some(out))
        }
    }
}

fn concat(a: &[u8], b: Vec<u8>) -> Vec<u8> {
    let mut out = a.to_vec();
    out.extend(b);
    out
}

fn between(a: Option<&[u8]>, b: Option<&[u8]>) -> Result<Vec<u8>, OrderKeyError> {
    if let Some(a) = a {
        validate(a)?;
    }
    if let Some(b) = b {
        validate(b)?;
    }
    match (a, b) {
        (None, None) => Ok(b"a0".to_vec()),
        (None, Some(b)) => {
            let ib = integer_part(b)?;
            let fb = &b[ib.len()..];
            if ib == SMALLEST_INTEGER {
                return Ok(concat(ib, midpoint(&[], Some(fb))?));
            }
            if ib < b {
                return Ok(ib.to_vec());
            }
            match decrement_integer(ib)? {
                Some(key) => Ok(key),
                None => err("cannot make an order key before the smallest key"),
            }
        }
        (Some(a), None) => {
            let ia = integer_part(a)?;
            let fa = &a[ia.len()..];
            match increment_integer(ia)? {
                Some(key) => Ok(key),
                None => Ok(concat(ia, midpoint(fa, None)?)),
            }
        }
        (Some(a), Some(b)) => {
            if a >= b {
                return err("order keys are not in ascending order");
            }
            let ia = integer_part(a)?;
            let fa = &a[ia.len()..];
            let ib = integer_part(b)?;
            let fb = &b[ib.len()..];
            if ia == ib {
                return Ok(concat(ia, midpoint(fa, Some(fb))?));
            }
            let Some(next) = increment_integer(ia)? else {
                return err("cannot make an order key after the largest key");
            };
            if next.as_slice() < b {
                Ok(next)
            } else {
                Ok(concat(ia, midpoint(fa, None)?))
            }
        }
    }
}

/// Returns a key that sorts strictly between `a` and `b`. `None` means
/// "no bound" on that side.
pub fn key_between(a: Option<&str>, b: Option<&str>) -> Result<String, OrderKeyError> {
    let key = between(a.map(str::as_bytes), b.map(str::as_bytes))?;
    // Keys only ever contain ASCII digits and letters.
    Ok(key.into_iter().map(char::from).collect())
}

/// Returns a key after `last`, or the first key when `last` is `None`.
pub fn key_after(last: Option<&str>) -> Result<String, OrderKeyError> {
    key_between(last, None)
}

/// Returns a well-formed key that sorts after `key`, even when `key` is not
/// well formed (files from older versions or other apps, #169). The apps
/// order items by plain byte comparison of whatever key they carry, so a new
/// item on top has to sort after malformed keys too.
pub fn key_above(key: &str) -> Result<String, OrderKeyError> {
    if is_valid_key(key) {
        return key_after(Some(key));
    }
    let bytes = key.as_bytes();
    let Some(&head) = bytes.first() else {
        return key_after(None);
    };
    // Too short for its head (`b0` for `b00`): pad the integer with zeros.
    if let Ok(len) = integer_length(head)
        && bytes.len() < len
        && bytes.iter().all(|&c| digit(c).is_ok())
    {
        let mut padded = bytes.to_vec();
        padded.resize(len, ZERO);
        if validate(&padded).is_ok() {
            return Ok(padded.into_iter().map(char::from).collect());
        }
    }
    // Otherwise the first integer whose head sorts after this key's first
    // byte; every key starting with that byte sorts before it.
    let next = match head {
        h if h < b'A' => b'A',
        h if h < b'Z' => h + 1,
        h if h < b'a' => b'a',
        h if h < b'z' => h + 1,
        _ => return err(format!("no order key sorts after {key:?}")),
    };
    let mut out = vec![next];
    out.resize(integer_length(next)?, ZERO);
    if out == SMALLEST_INTEGER {
        out.push(b'V');
    }
    Ok(out.into_iter().map(char::from).collect())
}

/// Checks that `key` is a well-formed order key.
pub fn is_valid_key(key: &str) -> bool {
    validate(key.as_bytes()).is_ok()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn kb(a: Option<&str>, b: Option<&str>) -> String {
        key_between(a, b).unwrap()
    }

    #[test]
    fn matches_reference_implementation() {
        // Expected values from the JavaScript reference implementation.
        assert_eq!(kb(None, None), "a0");
        assert_eq!(kb(None, Some("a0")), "Zz");
        assert_eq!(kb(Some("a0"), None), "a1");
        assert_eq!(kb(Some("a0"), Some("a1")), "a0V");
        assert_eq!(kb(Some("a1"), Some("a2")), "a1V");
        assert_eq!(kb(Some("a0V"), Some("a1")), "a0l");
        assert_eq!(kb(Some("Zz"), Some("a0")), "ZzV");
        assert_eq!(kb(Some("Zz"), Some("a1")), "a0");
        assert_eq!(kb(None, Some("Y00")), "Xzzz");
        assert_eq!(kb(Some("bzz"), None), "c000");
        assert_eq!(kb(Some("a0"), Some("a0V")), "a0G");
        assert_eq!(kb(Some("a0"), Some("a0G")), "a08");
        assert_eq!(kb(Some("b125"), Some("b129")), "b127");
        assert_eq!(kb(Some("a0"), Some("a1V")), "a1");
        assert_eq!(kb(Some("Zz"), Some("a01")), "a0");
        assert_eq!(kb(None, Some("a0V")), "a0");
        assert_eq!(kb(None, Some("b999")), "b99");
        assert_eq!(
            kb(Some("zzzzzzzzzzzzzzzzzzzzzzzzzzy"), None),
            "zzzzzzzzzzzzzzzzzzzzzzzzzzz"
        );
        assert_eq!(
            kb(Some("zzzzzzzzzzzzzzzzzzzzzzzzzzz"), None),
            "zzzzzzzzzzzzzzzzzzzzzzzzzzzV"
        );
    }

    #[test]
    fn rejects_bad_input() {
        assert!(key_between(Some("a1"), Some("a0")).is_err());
        assert!(key_between(Some("a0"), Some("a0")).is_err());
        assert!(key_between(Some("a00"), None).is_err());
        assert!(key_between(Some("A00000000000000000000000000"), None).is_err());
        assert!(key_between(Some("a"), None).is_err());
        assert!(key_between(Some("a0!"), None).is_err());
        assert!(!is_valid_key(""));
        assert!(is_valid_key("a0V"));
    }

    #[test]
    fn appending_and_inserting_keeps_order() {
        let mut keys = vec![key_after(None).unwrap()];
        for _ in 0..200 {
            let next = key_after(keys.last().map(String::as_str)).unwrap();
            keys.push(next);
        }
        for _ in 0..50 {
            let k = key_between(Some(&keys[0]), Some(&keys[1])).unwrap();
            keys.insert(1, k);
        }
        let mut sorted = keys.clone();
        sorted.sort();
        assert_eq!(keys[0], sorted[0]);
        assert!(keys.windows(2).all(|w| w[0] != w[1]));
        // Appended keys stay in ascending order.
        let appended: Vec<_> = keys[51..].to_vec();
        assert!(appended.windows(2).all(|w| w[0] < w[1]));
    }

    #[test]
    fn a_key_above_a_malformed_key() {
        for bad in [
            "b0", "b1", "b6", "c", "a", "?x", "Z", "y00", "zz", "a0 ", "A",
        ] {
            let k = key_above(bad).unwrap();
            assert!(is_valid_key(&k), "{bad} -> {k}");
            assert!(k.as_str() > bad, "{bad} -> {k}");
        }
        assert_eq!(key_above("b0").unwrap(), "b00");
        assert_eq!(key_above("a5").unwrap(), "a6");
        assert_eq!(key_above("").unwrap(), "a0");
        assert!(key_above("\u{7f}").is_err());
    }
}
