// SPDX-License-Identifier: GPL-3.0-or-later

//! A schema-free reader for the protobuf wire format, enough to walk the
//! records of a Goodnotes file. Fields are read by number; unknown fields
//! are skipped.

/// One field of a message.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Value<'a> {
    Varint(u64),
    Fixed64(u64),
    Bytes(&'a [u8]),
    Fixed32(u32),
}

impl<'a> Value<'a> {
    pub fn as_u64(&self) -> Option<u64> {
        match *self {
            Value::Varint(v) | Value::Fixed64(v) => Some(v),
            Value::Fixed32(v) => Some(u64::from(v)),
            Value::Bytes(_) => None,
        }
    }

    pub fn as_bytes(&self) -> Option<&'a [u8]> {
        match *self {
            Value::Bytes(b) => Some(b),
            _ => None,
        }
    }

    /// A `float` field (fixed32) or a `double` (fixed64).
    pub fn as_f64(&self) -> Option<f64> {
        match *self {
            Value::Fixed32(v) => Some(f64::from(f32::from_bits(v))),
            Value::Fixed64(v) => Some(f64::from_bits(v)),
            _ => None,
        }
    }

    pub fn as_str(&self) -> Option<&'a str> {
        std::str::from_utf8(self.as_bytes()?).ok()
    }
}

/// Reads a varint at `*pos` and moves past it.
pub fn varint(buf: &[u8], pos: &mut usize) -> Option<u64> {
    let mut out = 0u64;
    for shift in (0..64).step_by(7) {
        let b = *buf.get(*pos)?;
        *pos += 1;
        out |= u64::from(b & 0x7F) << shift;
        if b & 0x80 == 0 {
            return Some(out);
        }
    }
    None
}

/// The fields of one message, in file order. Stops at the first field
/// that cannot be read, so a damaged tail loses only that tail.
pub fn fields(buf: &[u8]) -> Vec<(u32, Value<'_>)> {
    let mut out = Vec::new();
    let mut pos = 0;
    while pos < buf.len() {
        let Some(key) = varint(buf, &mut pos) else {
            break;
        };
        let num = (key >> 3) as u32;
        let value = match key & 7 {
            0 => match varint(buf, &mut pos) {
                Some(v) => Value::Varint(v),
                None => break,
            },
            1 => match buf.get(pos..pos + 8) {
                Some(b) => {
                    pos += 8;
                    Value::Fixed64(u64::from_le_bytes(b.try_into().unwrap_or_default()))
                }
                None => break,
            },
            2 => {
                let Some(len) = varint(buf, &mut pos) else {
                    break;
                };
                let Some(end) = usize::try_from(len).ok().and_then(|l| pos.checked_add(l)) else {
                    break;
                };
                match buf.get(pos..end) {
                    Some(b) => {
                        pos = end;
                        Value::Bytes(b)
                    }
                    None => break,
                }
            }
            5 => match buf.get(pos..pos + 4) {
                Some(b) => {
                    pos += 4;
                    Value::Fixed32(u32::from_le_bytes(b.try_into().unwrap_or_default()))
                }
                None => break,
            },
            // Groups (3, 4) and unknown wire types: nothing after this can
            // be trusted.
            _ => break,
        };
        if num == 0 {
            break;
        }
        out.push((num, value));
    }
    out
}

/// A stream of messages, each preceded by its length as a varint (the
/// layout of `index.notes.pb` and the page files).
pub fn delimited(buf: &[u8]) -> Vec<&[u8]> {
    let mut out = Vec::new();
    let mut pos = 0;
    while pos < buf.len() {
        let Some(len) = varint(buf, &mut pos) else {
            break;
        };
        let Some(end) = usize::try_from(len).ok().and_then(|l| pos.checked_add(l)) else {
            break;
        };
        let Some(msg) = buf.get(pos..end) else {
            break;
        };
        out.push(msg);
        pos = end;
    }
    out
}

/// A parsed message with lookups by field number.
#[derive(Clone, Debug, Default)]
pub struct Msg<'a> {
    pub fields: Vec<(u32, Value<'a>)>,
}

impl<'a> Msg<'a> {
    pub fn parse(buf: &'a [u8]) -> Self {
        Msg {
            fields: fields(buf),
        }
    }

    pub fn get(&self, num: u32) -> Option<Value<'a>> {
        self.fields.iter().find(|(n, _)| *n == num).map(|(_, v)| *v)
    }

    pub fn all(&self, num: u32) -> impl Iterator<Item = Value<'a>> + '_ {
        self.fields
            .iter()
            .filter(move |(n, _)| *n == num)
            .map(|(_, v)| *v)
    }

    pub fn msg(&self, num: u32) -> Option<Msg<'a>> {
        self.get(num).and_then(|v| v.as_bytes()).map(Msg::parse)
    }

    pub fn bytes(&self, num: u32) -> Option<&'a [u8]> {
        self.get(num).and_then(|v| v.as_bytes())
    }

    pub fn str(&self, num: u32) -> Option<&'a str> {
        self.get(num).and_then(|v| v.as_str())
    }

    pub fn u64(&self, num: u32) -> Option<u64> {
        self.get(num).and_then(|v| v.as_u64())
    }

    pub fn f64(&self, num: u32) -> Option<f64> {
        self.get(num).and_then(|v| v.as_f64())
    }
}

#[cfg(test)]
pub(crate) mod write {
    //! A writer for the test files.

    pub fn varint(out: &mut Vec<u8>, mut v: u64) {
        loop {
            let b = (v & 0x7F) as u8;
            v >>= 7;
            if v == 0 {
                out.push(b);
                return;
            }
            out.push(b | 0x80);
        }
    }

    #[derive(Default)]
    pub struct W(pub Vec<u8>);

    impl W {
        pub fn uint(mut self, num: u32, v: u64) -> Self {
            varint(&mut self.0, u64::from(num) << 3);
            varint(&mut self.0, v);
            self
        }

        pub fn float(mut self, num: u32, v: f32) -> Self {
            varint(&mut self.0, (u64::from(num) << 3) | 5);
            self.0.extend_from_slice(&v.to_le_bytes());
            self
        }

        pub fn double(mut self, num: u32, v: f64) -> Self {
            varint(&mut self.0, (u64::from(num) << 3) | 1);
            self.0.extend_from_slice(&v.to_le_bytes());
            self
        }

        pub fn bytes(mut self, num: u32, b: &[u8]) -> Self {
            varint(&mut self.0, (u64::from(num) << 3) | 2);
            varint(&mut self.0, b.len() as u64);
            self.0.extend_from_slice(b);
            self
        }

        pub fn str(self, num: u32, s: &str) -> Self {
            self.bytes(num, s.as_bytes())
        }

        pub fn msg(self, num: u32, m: W) -> Self {
            self.bytes(num, &m.0)
        }
    }

    /// Messages joined with a varint length before each.
    pub fn delimited(msgs: &[Vec<u8>]) -> Vec<u8> {
        let mut out = Vec::new();
        for m in msgs {
            varint(&mut out, m.len() as u64);
            out.extend_from_slice(m);
        }
        out
    }
}

#[cfg(test)]
mod tests {
    use super::write::W;
    use super::*;

    #[test]
    fn reads_every_wire_type() {
        let buf = W::default()
            .uint(1, 300)
            .float(2, 1.5)
            .double(3, -2.25)
            .str(4, "page")
            .msg(5, W::default().uint(1, 7))
            .0;
        let m = Msg::parse(&buf);
        assert_eq!(m.u64(1), Some(300));
        assert_eq!(m.f64(2), Some(1.5));
        assert_eq!(m.f64(3), Some(-2.25));
        assert_eq!(m.str(4), Some("page"));
        assert_eq!(m.msg(5).and_then(|n| n.u64(1)), Some(7));
    }

    #[test]
    fn stops_at_a_cut_field() {
        let mut buf = W::default().uint(1, 1).str(2, "abcdef").0;
        buf.truncate(buf.len() - 2);
        assert_eq!(fields(&buf).len(), 1);
    }

    #[test]
    fn splits_a_delimited_stream() {
        let a = W::default().uint(1, 1).0;
        let b = W::default().str(2, "x").0;
        let buf = write::delimited(&[a.clone(), b.clone()]);
        assert_eq!(delimited(&buf), vec![a.as_slice(), b.as_slice()]);
    }
}
