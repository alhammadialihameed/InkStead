// SPDX-License-Identifier: GPL-3.0-or-later

//! The HUKS store's key rule (src/key_guard.rs), on the host: the library itself needs HarmonyOS to link N-API.

#[path = "../src/key_guard.rs"]
mod key_guard;

use key_guard::{KeyAnswer, KeyStep, key_step, orphaned_name};

#[test]
fn a_missing_answer_never_makes_a_key_while_the_folder_is_unreadable() {
    // Items present and the keys folder unreadable (before the first unlock): HUKS saying "missing" is not trusted.
    assert_eq!(
        key_step(KeyAnswer::Missing, false, Some(true)),
        KeyStep::NotNow
    );
    assert_eq!(
        key_step(KeyAnswer::Missing, false, Some(false)),
        KeyStep::NotNow
    );
    assert_eq!(key_step(KeyAnswer::Missing, false, None), KeyStep::NotNow);
}

#[test]
fn items_from_an_earlier_key_are_set_aside_before_a_new_one() {
    assert_eq!(
        key_step(KeyAnswer::Missing, true, Some(true)),
        KeyStep::SetAsideThenMake
    );
    assert_eq!(
        key_step(KeyAnswer::Missing, true, Some(false)),
        KeyStep::Make
    );
    // The items could not be listed: nothing is made.
    assert_eq!(key_step(KeyAnswer::Missing, true, None), KeyStep::NotNow);
}

#[test]
fn an_existing_key_is_used_and_a_failure_waits() {
    for readable in [false, true] {
        for items in [None, Some(false), Some(true)] {
            assert_eq!(key_step(KeyAnswer::Exists, readable, items), KeyStep::Use);
            assert_eq!(
                key_step(KeyAnswer::Failed, readable, items),
                KeyStep::NotNow
            );
        }
    }
}

#[test]
fn the_old_items_folder_is_named_by_the_time() {
    assert_eq!(
        orphaned_name(1_764_345_600_000),
        "secrets-orphaned-1764345600000"
    );
}
