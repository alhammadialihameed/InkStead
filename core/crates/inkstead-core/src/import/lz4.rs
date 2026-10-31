// SPDX-License-Identifier: GPL-3.0-or-later

//! Apple's LZ4 framing (`compression_encode_buffer` with
//! `COMPRESSION_LZ4`), used for Goodnotes stroke data: blocks that start
//! with `bv41` (LZ4 compressed: the decoded and the stored size as
//! little-endian u32, then the data) or `bv4-` (stored: the size, then the
//! bytes), and an end marker `bv4$`. A match may reach back into the output of earlier
//! blocks, so all blocks decode into one buffer.

/// Output larger than this is refused, so a damaged size field cannot ask
/// for gigabytes.
const MAX_OUTPUT: usize = 256 << 20;

/// The decoded bytes and how many input bytes were used, including the
/// end marker. `None` when the data is not Apple LZ4 or is damaged.
pub fn decode(input: &[u8]) -> Option<(Vec<u8>, usize)> {
    let mut out = Vec::new();
    let mut pos = 0;
    loop {
        let magic = input.get(pos..pos + 4)?;
        match magic {
            b"bv4$" => return Some((out, pos + 4)),
            b"bv4-" => {
                // Stored: the size, then the bytes as they are.
                let size =
                    u32::from_le_bytes(input.get(pos + 4..pos + 8)?.try_into().ok()?) as usize;
                if out.len() + size > MAX_OUTPUT {
                    return None;
                }
                out.extend_from_slice(input.get(pos + 8..pos + 8 + size)?);
                pos += 8 + size;
            }
            b"bv41" => {
                let size =
                    u32::from_le_bytes(input.get(pos + 4..pos + 8)?.try_into().ok()?) as usize;
                let stored =
                    u32::from_le_bytes(input.get(pos + 8..pos + 12)?.try_into().ok()?) as usize;
                let data = input.get(pos + 12..pos + 12 + stored)?;
                if out.len() + size > MAX_OUTPUT {
                    return None;
                }
                let start = out.len();
                block(data, &mut out, start + size)?;
                if out.len() != start + size {
                    return None;
                }
                pos += 12 + stored;
            }
            _ => return None,
        }
    }
}

/// Decodes one raw LZ4 block, appending to `out` until it holds `end`
/// bytes or the block ends.
fn block(src: &[u8], out: &mut Vec<u8>, end: usize) -> Option<()> {
    let mut i = 0;
    while i < src.len() {
        let token = src[i];
        i += 1;
        let mut lit = usize::from(token >> 4);
        if lit == 15 {
            lit += extra_len(src, &mut i)?;
        }
        out.extend_from_slice(src.get(i..i + lit)?);
        i += lit;
        if i >= src.len() || out.len() >= end {
            // The last sequence has literals only.
            break;
        }
        let offset = usize::from(u16::from_le_bytes([*src.get(i)?, *src.get(i + 1)?]));
        i += 2;
        if offset == 0 || offset > out.len() {
            return None;
        }
        let mut len = usize::from(token & 0x0F);
        if len == 15 {
            len += extra_len(src, &mut i)?;
        }
        len += 4;
        if out.len() + len > end {
            return None;
        }
        // Byte by byte: the source may overlap what is being written.
        let from = out.len() - offset;
        for k in 0..len {
            let b = out[from + k];
            out.push(b);
        }
    }
    Some(())
}

fn extra_len(src: &[u8], i: &mut usize) -> Option<usize> {
    let mut n = 0usize;
    loop {
        let b = *src.get(*i)?;
        *i += 1;
        n = n.checked_add(usize::from(b))?;
        if b != 255 {
            return Some(n);
        }
    }
}

#[cfg(test)]
pub(crate) mod write {
    /// Frames `data` as one stored block, the simplest valid stream.
    pub fn stored(data: &[u8]) -> Vec<u8> {
        let mut out = b"bv4-".to_vec();
        out.extend_from_slice(&(data.len() as u32).to_le_bytes());
        out.extend_from_slice(data);
        out.extend_from_slice(b"bv4$");
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn framed(magic: &[u8], size: usize, payload: &[u8]) -> Vec<u8> {
        let mut out = magic.to_vec();
        out.extend_from_slice(&(size as u32).to_le_bytes());
        out.extend_from_slice(&(payload.len() as u32).to_le_bytes());
        out.extend_from_slice(payload);
        out
    }

    #[test]
    fn decodes_literals_and_an_overlapping_match() {
        // "abc" as literals, then a match of 9 bytes at offset 3.
        let payload = [0x35, b'a', b'b', b'c', 3, 0];
        let mut input = framed(b"bv41", 12, &payload);
        input.extend_from_slice(b"bv4$trailer");
        let (out, used) = decode(&input).unwrap();
        assert_eq!(out, b"abcabcabcabc");
        assert_eq!(&input[used..], b"trailer");
    }

    #[test]
    fn a_match_reaches_into_the_block_before() {
        let mut input = write::stored(b"wxyz");
        input.truncate(input.len() - 4);
        input.extend(framed(b"bv41", 4, &[0x00, 4, 0]));
        input.extend_from_slice(b"bv4$");
        assert_eq!(decode(&input).unwrap().0, b"wxyzwxyz");
    }

    #[test]
    fn long_literal_runs_use_extra_length_bytes() {
        let lit = vec![7u8; 300];
        let mut payload = vec![0xF0, 255, 30];
        payload.extend_from_slice(&lit);
        let mut input = framed(b"bv41", 300, &payload);
        input.extend_from_slice(b"bv4$");
        assert_eq!(decode(&input).unwrap().0, lit);
    }

    #[test]
    fn refuses_a_bad_offset_or_missing_end() {
        let mut input = framed(b"bv41", 8, &[0x10, b'a', 9, 0]);
        input.extend_from_slice(b"bv4$");
        assert!(decode(&input).is_none());
        assert!(decode(&framed(b"bv41", 1, &[0x10, b'a'])).is_none());
        assert_eq!(decode(&write::stored(b"hi")).unwrap().0, b"hi");
    }
}
