// SPDX-License-Identifier: GPL-3.0-or-later

//! Cheap fuzzing for the parsers of files from outside: random bytes and
//! damaged copies of a valid file go in, and the parser must return (an
//! error is fine) without a panic. Deterministic, so a failure repeats;
//! no extra dependency.

/// A small xorshift generator.
pub(crate) struct Rng(u64);

impl Rng {
    pub(crate) fn new(seed: u64) -> Self {
        Self(seed.wrapping_mul(0x9E37_79B9_7F4A_7C15) | 1)
    }

    pub(crate) fn next(&mut self) -> u64 {
        let mut x = self.0;
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        self.0 = x;
        x
    }

    pub(crate) fn below(&mut self, n: usize) -> usize {
        (self.next() % n.max(1) as u64) as usize
    }
}

/// `rounds` inputs: random bytes, then copies of `valid` with bytes
/// changed, cut short, repeated or with extremes (0, 0xFF, large lengths)
/// written in.
pub(crate) fn inputs(valid: &[u8], rounds: usize) -> Vec<Vec<u8>> {
    let mut rng = Rng::new(valid.len() as u64 + rounds as u64);
    let mut out = Vec::with_capacity(rounds);
    for round in 0..rounds {
        if round % 4 == 0 || valid.is_empty() {
            let n = rng.below(512);
            out.push((0..n).map(|_| rng.next() as u8).collect());
            continue;
        }
        let mut b = valid.to_vec();
        for _ in 0..1 + rng.below(8) {
            if b.is_empty() {
                break;
            }
            let at = rng.below(b.len());
            match rng.below(6) {
                0 => b[at] = rng.next() as u8,
                1 => b.truncate(at),
                2 => {
                    let end = (at + 1 + rng.below(16)).min(b.len());
                    let piece = b[at..end].to_vec();
                    b.splice(at..at, piece);
                }
                3 => b[at] = 0xFF,
                4 => b[at] = 0,
                _ => {
                    let end = (at + 4).min(b.len());
                    for x in &mut b[at..end] {
                        *x = 0x7F;
                    }
                }
            }
        }
        out.push(b);
    }
    out
}
