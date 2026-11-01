// SPDX-License-Identifier: GPL-3.0-or-later

use super::layout::layout;

fn star(n: usize) -> (Vec<String>, Vec<u32>, Vec<(usize, usize)>) {
    let keys: Vec<String> = (0..n).map(|i| format!("Notes/Note {i}.md")).collect();
    let depths = (0..n).map(|i| u32::from(i > 0)).collect();
    let edges = (1..n).map(|i| (0, i)).collect();
    (keys, depths, edges)
}

fn run(keys: &[String], depths: &[u32], edges: &[(usize, usize)]) -> Vec<(f32, f32)> {
    let keys: Vec<&str> = keys.iter().map(String::as_str).collect();
    layout(&keys, depths, edges)
}

#[test]
fn the_same_graph_gets_the_same_layout() {
    let (keys, depths, edges) = star(12);
    let a = run(&keys, &depths, &edges);
    let b = run(&keys, &depths, &edges);
    assert_eq!(a, b);
    assert_eq!(a[0], (0.0, 0.0));
}

#[test]
fn nodes_spread_out_around_the_centre() {
    let (keys, depths, edges) = star(12);
    let pos = run(&keys, &depths, &edges);
    for (i, a) in pos.iter().enumerate() {
        for b in &pos[i + 1..] {
            let d = ((a.0 - b.0).powi(2) + (a.1 - b.1).powi(2)).sqrt();
            assert!(d > 20.0, "{a:?} and {b:?} overlap");
        }
    }
    for p in &pos[1..] {
        let d = (p.0 * p.0 + p.1 * p.1).sqrt();
        assert!((30.0..250.0).contains(&d), "{p:?} is {d} from the centre");
    }
}

#[test]
fn deeper_nodes_lie_further_out() {
    // 0 - 1 - 2 - 3 in a line, with a few leaves on 0.
    let keys: Vec<String> = ["a", "b", "c", "d", "e", "f"]
        .iter()
        .map(|s| s.to_string())
        .collect();
    let depths = vec![0, 1, 2, 3, 1, 1];
    let edges = vec![(0, 1), (1, 2), (2, 3), (0, 4), (0, 5)];
    let pos = run(&keys, &depths, &edges);
    let dist = |i: usize| (pos[i].0.powi(2) + pos[i].1.powi(2)).sqrt();
    assert!(dist(1) < dist(2) && dist(2) < dist(3), "{pos:?}");
}

#[test]
fn a_new_link_leaves_most_of_the_picture() {
    let (keys, depths, edges) = star(10);
    let before = run(&keys, &depths, &edges);
    let (keys2, depths2, edges2) = star(11);
    let after = run(&keys2, &depths2, &edges2);
    // Each old node stays on the same side of the centre.
    let mut same_side = 0;
    for i in 1..10 {
        let dot = before[i].0 * after[i].0 + before[i].1 * after[i].1;
        if dot > 0.0 {
            same_side += 1;
        }
    }
    assert!(same_side >= 7, "{before:?} {after:?}");
}

#[test]
fn layout_of_a_full_graph_is_quick() {
    // The most nodes the panel shows, with many links between them.
    let n = super::DEFAULT_MAX_NODES as usize;
    let keys: Vec<String> = (0..n).map(|i| format!("Big/Note {i}.md")).collect();
    let depths: Vec<u32> = (0..n).map(|i| (i.min(3)) as u32).collect();
    let mut edges = Vec::new();
    for i in 1..n {
        edges.push((i / 4, i));
        edges.push(((i * 7) % n, i));
    }
    let started = std::time::Instant::now();
    let pos = run(&keys, &depths, &edges);
    let took = started.elapsed();
    eprintln!("layout of {n} nodes, {} edges: {took:?}", edges.len());
    assert_eq!(pos.len(), n);
    assert!(pos.iter().all(|p| p.0.is_finite() && p.1.is_finite()));
    // Generous for debug builds on a busy machine; a release build takes
    // a few tens of milliseconds.
    assert!(took.as_secs_f64() < 5.0, "{took:?}");
}
