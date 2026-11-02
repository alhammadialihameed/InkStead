// SPDX-License-Identifier: GPL-3.0-or-later

//! A force-directed layout (Fruchterman and Reingold) that gives the same
//! positions for the same graph on every device: each node starts at a
//! place taken from a hash of its path, nodes are visited in a fixed order,
//! and only `+ - * /` and `sqrt` are used, which IEEE 754 rounds the same
//! everywhere (no `sin` or `cos`, whose results differ between C
//! libraries). A note that gains one link keeps most of its picture, since
//! the other nodes start where they did before.

/// The length an edge settles at, in points.
const EDGE: f64 = 70.0;
/// Pull towards the note, so loose ends don't drift away.
const GRAVITY: f64 = 0.04;
/// Rounds of the simulation for small graphs; big ones take fewer.
const ROUNDS: usize = 300;
/// Force evaluations per layout before rounds are cut, about 30 ms.
const BUDGET: usize = 12_000_000;

/// 64-bit FNV-1a.
fn hash(s: &str) -> u64 {
    let mut h: u64 = 0xcbf2_9ce4_8422_2325;
    for b in s.as_bytes() {
        h ^= u64::from(*b);
        h = h.wrapping_mul(0x0000_0100_0000_01b3);
    }
    h
}

/// A number in [0, 1) from 16 bits of `h`.
fn unit(h: u64, shift: u32) -> f64 {
    ((h >> shift) & 0xffff) as f64 / 65536.0
}

/// Where a node starts: in the direction its hash gives, at a distance
/// growing with its depth.
fn start(key: &str, depth: u32) -> (f64, f64) {
    let h = hash(key);
    // A direction from a point in the square, kept off the corners'
    // bias by picking again inside the circle.
    let mut x = unit(h, 0) * 2.0 - 1.0;
    let mut y = unit(h, 16) * 2.0 - 1.0;
    let mut len = (x * x + y * y).sqrt();
    let mut h2 = h;
    let mut tries = 0;
    while !(1e-3..=1.0).contains(&len) && tries < 8 {
        h2 = h2.rotate_left(13).wrapping_mul(0x9e37_79b9_7f4a_7c15);
        x = unit(h2, 0) * 2.0 - 1.0;
        y = unit(h2, 16) * 2.0 - 1.0;
        len = (x * x + y * y).sqrt();
        tries += 1;
    }
    if len < 1e-3 {
        (x, y, len) = (1.0, 0.0, 1.0);
    }
    let r = EDGE * f64::from(depth) * (0.8 + 0.4 * unit(h, 32));
    (x / len * r, y / len * r)
}

/// Positions for nodes `keys` (stable ids, node 0 the centre, kept at the
/// origin) at `depths` with undirected `edges` between them.
pub(super) fn layout(keys: &[&str], depths: &[u32], edges: &[(usize, usize)]) -> Vec<(f32, f32)> {
    let n = keys.len();
    let mut pos: Vec<(f64, f64)> = keys
        .iter()
        .zip(depths)
        .enumerate()
        .map(|(i, (k, &d))| if i == 0 { (0.0, 0.0) } else { start(k, d) })
        .collect();
    if n > 1 {
        let per_round = n * n / 2 + edges.len();
        let rounds = (BUDGET / per_round.max(1)).clamp(40, ROUNDS);
        let k2 = EDGE * EDGE;
        let mut disp = vec![(0.0f64, 0.0f64); n];
        for round in 0..rounds {
            for d in disp.iter_mut() {
                *d = (0.0, 0.0);
            }
            for i in 0..n {
                let (xi, yi) = pos[i];
                for j in (i + 1)..n {
                    let (mut dx, mut dy) = (xi - pos[j].0, yi - pos[j].1);
                    let mut d2 = dx * dx + dy * dy;
                    if d2 < 1e-6 {
                        // On top of each other: push apart along a fixed
                        // direction.
                        dx = 0.1 + (i % 7) as f64 * 0.01;
                        dy = 0.1 + (j % 5) as f64 * 0.01;
                        d2 = dx * dx + dy * dy;
                    }
                    // Repulsion k²/d along the unit vector: k² d / d².
                    let f = k2 / d2;
                    disp[i].0 += dx * f;
                    disp[i].1 += dy * f;
                    disp[j].0 -= dx * f;
                    disp[j].1 -= dy * f;
                }
            }
            for &(a, b) in edges {
                let (dx, dy) = (pos[a].0 - pos[b].0, pos[a].1 - pos[b].1);
                let d = (dx * dx + dy * dy).sqrt();
                // Attraction d²/k along the unit vector: d / k times d.
                let f = d / EDGE;
                disp[a].0 -= dx * f;
                disp[a].1 -= dy * f;
                disp[b].0 += dx * f;
                disp[b].1 += dy * f;
            }
            // Cooling: big steps first, small ones at the end.
            let t = EDGE * 1.5 * (1.0 - round as f64 / rounds as f64) + 0.5;
            for i in 1..n {
                let (mut dx, mut dy) = disp[i];
                dx -= pos[i].0 * GRAVITY * EDGE / 10.0;
                dy -= pos[i].1 * GRAVITY * EDGE / 10.0;
                let len = (dx * dx + dy * dy).sqrt();
                if len > 1e-9 {
                    let step = len.min(t) / len;
                    pos[i].0 += dx * step;
                    pos[i].1 += dy * step;
                }
            }
        }
    }
    // Rounded, so the numbers read the same in every language.
    pos.into_iter().map(|(x, y)| (round(x), round(y))).collect()
}

fn round(v: f64) -> f32 {
    ((v * 100.0).round() / 100.0) as f32
}
