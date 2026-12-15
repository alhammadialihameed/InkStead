// SPDX-License-Identifier: GPL-3.0-or-later

use std::path::Path;

use super::*;
use crate::{Library, OpenOptions};

const PASSWORD: &str = "correct horse battery staple";
const SECRET: &str = "Saffron lighthouse";

fn open(dir: &Path, data: &Path) -> Library {
    Library::open_with(
        dir,
        OpenOptions {
            device_id: None,
            app_data_dir: Some(data.to_owned()),
            ..Default::default()
        },
    )
    .unwrap()
}

struct Device {
    _dir: tempfile::TempDir,
    _data: tempfile::TempDir,
    lib: Library,
}

impl Device {
    fn new() -> Self {
        let dir = tempfile::tempdir().unwrap();
        let data = tempfile::tempdir().unwrap();
        let lib = open(dir.path(), data.path());
        Device {
            _dir: dir,
            _data: data,
            lib,
        }
    }

    fn root(&self) -> &Path {
        self.lib.root()
    }
}

/// A library with one note holding `SECRET`.
fn with_note() -> Device {
    let d = Device::new();
    d.lib.create_folder("", "Private").unwrap();
    let item = d.lib.create_note("Private", "Diary").unwrap();
    let note = d.lib.open_note(&item.path).unwrap();
    note.set_text(&format!("# Diary\n\n{SECRET}\n"));
    note.save().unwrap();
    d.lib.checkpoint_note(&item.path).unwrap();
    d
}

/// Every file in the folder, recursively.
fn files(dir: &Path) -> Vec<std::path::PathBuf> {
    let mut out = Vec::new();
    let mut stack = vec![dir.to_path_buf()];
    while let Some(d) = stack.pop() {
        for e in std::fs::read_dir(&d).unwrap().flatten() {
            let p = e.path();
            if p.is_dir() {
                stack.push(p);
            } else {
                out.push(p);
            }
        }
    }
    out
}

/// True when `word` appears in any file of the folder, also inside zstd
/// frames (pack records compress their content).
fn readable_anywhere(dir: &Path, word: &str) -> bool {
    files(dir).iter().any(|p| {
        let bytes = std::fs::read(p).unwrap();
        let found = contains(&bytes, word.as_bytes()) || in_zstd_frames(&bytes, word.as_bytes());
        if found {
            eprintln!("{word:?} readable in {}", p.display());
        }
        found
    })
}

fn contains(hay: &[u8], needle: &[u8]) -> bool {
    hay.windows(needle.len()).any(|w| w == needle)
}

fn in_zstd_frames(bytes: &[u8], needle: &[u8]) -> bool {
    const MAGIC: [u8; 4] = [0x28, 0xb5, 0x2f, 0xfd];
    (0..bytes.len().saturating_sub(4))
        .filter(|&i| bytes[i..i + 4] == MAGIC)
        .any(|i| {
            zstd::stream::decode_all(&bytes[i..])
                .map(|plain| contains(&plain, needle))
                .unwrap_or(false)
        })
}

/// Sends what `from` would send for each of its documents to `to`.
fn sync(from: &Library, to: &Library) {
    let mut ids: Vec<String> = from.log().doc_ids().unwrap().into_iter().collect();
    ids.sort();
    let mut updates = Vec::new();
    for id in ids {
        updates.extend(crate::crdt::outgoing_state(from.log(), &id).unwrap());
    }
    to.apply_remote_batch(&updates).unwrap();
}

#[test]
fn recovery_codes_read_back_however_they_are_typed() {
    let code = new_recovery_code();
    assert_eq!(code.len(), 29);
    assert_eq!(code.split('-').count(), 6);
    let typed = code.to_lowercase().replace('-', " ").replace('0', "o");
    assert_eq!(
        normalize_recovery_code(&typed),
        normalize_recovery_code(&code)
    );
    assert_ne!(new_recovery_code(), code);
}

#[test]
fn passwords_are_rated() {
    assert_eq!(password_strength(""), 0);
    assert!(password_strength("password") < MIN_STRENGTH);
    assert!(password_strength(PASSWORD) >= MIN_STRENGTH);
}

#[test]
fn a_weak_password_is_refused() {
    let d = Device::new();
    assert!(matches!(
        d.lib.set_up_encryption("1234", false),
        Err(Error::WeakPassword)
    ));
    assert!(!d.lib.encryption_status().unwrap().set_up);
}

#[test]
fn an_encrypted_note_leaves_nothing_readable_in_the_library() {
    let d = with_note();
    assert!(readable_anywhere(d.root(), SECRET));
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    assert_eq!(item.path, "Private/Diary.md.age");
    assert_eq!(item.name, "Diary");
    assert!(item.encrypted);
    assert!(!d.root().join("Private/Diary.md").exists());
    assert!(!readable_anywhere(d.root(), SECRET));
    assert!(!readable_anywhere(d._data.path(), SECRET));
    let bytes = std::fs::read(d.root().join("Private/Diary.md.age")).unwrap();
    assert!(looks_like_age(&bytes));

    // Unlocked, the note reads and edits as before.
    let note = d.lib.open_note("Private/Diary.md.age").unwrap();
    assert_eq!(note.title(), "Diary");
    assert!(note.text().contains(SECRET));
    note.insert(note.len_utf16(), "Second line\n").unwrap();
    note.save().unwrap();
    drop(note);
    assert!(!readable_anywhere(d.root(), "Second line"));
    let status = d.lib.encryption_status().unwrap();
    assert_eq!(status.encrypted_notes, ["Private/Diary.md.age"]);
}

#[test]
fn the_file_opens_with_age_and_the_password() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private/Diary.md").unwrap();
    // What `age -d -i .inkstead/keys/identity.age Diary.md.age` does.
    let wrapped = std::fs::read_to_string(d.root().join(".inkstead/keys/identity.age")).unwrap();
    let identity = unwrap(&wrapped, PASSWORD).unwrap();
    let file = std::fs::read(d.root().join("Private/Diary.md.age")).unwrap();
    let plain = decrypt_with(&identity, &file).unwrap();
    assert!(String::from_utf8(plain).unwrap().contains(SECRET));
}

#[test]
fn locked_notes_and_their_history_do_not_open() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private/Diary.md").unwrap();
    assert!(
        !d.lib
            .note_versions("Private/Diary.md.age")
            .unwrap()
            .is_empty()
    );
    d.lib.lock_encryption().unwrap();
    assert!(!d.lib.encryption_status().unwrap().unlocked);
    assert!(matches!(
        d.lib.open_note("Private/Diary.md.age"),
        Err(Error::Locked)
    ));
    assert!(matches!(
        d.lib.note_versions("Private/Diary.md.age"),
        Err(Error::Locked)
    ));
    // The library itself still works: listing, other notes, compaction.
    assert_eq!(
        d.lib
            .list_folder("Private", crate::SortOrder::default())
            .unwrap()
            .len(),
        1
    );
    d.lib.create_note("", "Shopping").unwrap();
    d.lib.compact_log().unwrap();

    assert!(matches!(
        d.lib.unlock_encryption("not the password"),
        Err(Error::WrongPassword)
    ));
    d.lib.unlock_encryption(PASSWORD).unwrap();
    let note = d.lib.open_note("Private/Diary.md.age").unwrap();
    assert!(note.text().contains(SECRET));
}

#[test]
fn an_open_note_is_saved_when_the_library_locks() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private/Diary.md").unwrap();
    let note = d.lib.open_note("Private/Diary.md.age").unwrap();
    note.insert(0, "Unsaved ").unwrap();
    d.lib.lock_encryption().unwrap();
    // Later edits to the note the app still holds can't be saved.
    assert!(matches!(note.insert(0, "Too late "), Err(Error::Locked)));
    assert!(note.text().is_empty());
    assert!(!note.can_undo());
    assert!(matches!(note.save(), Err(Error::Locked)));
    drop(note);
    d.lib.unlock_encryption(PASSWORD).unwrap();
    let note = d.lib.open_note("Private/Diary.md.age").unwrap();
    assert!(note.text().starts_with("Unsaved "));
}

#[test]
fn locked_note_reopens_from_disk_after_a_file_or_log_failure() {
    use std::fs;
    for failure in ["none", "file", "log"] {
        let d = with_note();
        d.lib.set_up_encryption(PASSWORD, false).unwrap();
        let path = "Private/Diary.md.age";
        d.lib.encrypt_item("Private/Diary.md").unwrap();
        let note = d.lib.open_note(path).unwrap();
        note.insert(0, "Durable draft ").unwrap();
        let file = d.root().join(path);
        let original = fs::read(&file).unwrap();
        if failure == "file" {
            fs::remove_file(&file).unwrap();
            fs::create_dir(&file).unwrap();
        }
        if failure == "log" {
            d.lib
                .log()
                .fail_sealed_append
                .store(true, std::sync::atomic::Ordering::Relaxed);
        }
        assert_eq!(d.lib.lock_encryption().is_ok(), failure == "none");
        assert!(!d.lib.encryption_unlocked());
        assert!(note.text().is_empty());
        assert!(matches!(d.lib.open_note(path), Err(Error::Locked)));
        drop(note);
        drop(d.lib);
        if failure == "file" {
            fs::remove_dir(&file).unwrap();
            fs::write(&file, original).unwrap();
        }
        assert!(!readable_anywhere(d._data.path(), "Durable draft"));
        assert!(!readable_anywhere(d._dir.path(), "Durable draft"));
        let lib = open(d._dir.path(), d._data.path());
        assert!(lib.unlock_encryption("wrong").is_err());
        assert!(!lib.encryption_unlocked());
        lib.unlock_encryption(PASSWORD).unwrap();
        let reopened = lib.open_note(path).unwrap();
        assert_eq!(
            reopened.text(),
            format!("Durable draft # Diary\n\n{SECRET}\n"),
            "{failure}"
        );
    }
}

#[test]
fn retry_merges_a_later_edit_and_never_replaces_it() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let path = "Private/Diary.md.age";
    d.lib.encrypt_item("Private/Diary.md").unwrap();
    let note = d.lib.open_note(path).unwrap();
    note.insert(0, "Early ").unwrap();
    d.lib
        .log()
        .fail_sealed_append
        .store(true, std::sync::atomic::Ordering::Relaxed);
    assert!(d.lib.lock_encryption().is_err());
    drop(note);
    drop(d.lib);
    // A second installation has the library but not the private retry record.
    let other_data = tempfile::tempdir().unwrap();
    let other = open(d._dir.path(), other_data.path());
    other.unlock_encryption(PASSWORD).unwrap();
    let later = other.open_note(path).unwrap();
    later
        .insert(later.text().encode_utf16().count() as u32, "Later")
        .unwrap();
    other.lock_encryption().unwrap();
    drop(later);
    drop(other);
    let lib = open(d._dir.path(), d._data.path());
    lib.unlock_encryption(PASSWORD).unwrap();
    assert_eq!(
        lib.open_note(path).unwrap().text(),
        format!("Early # Diary\n\n{SECRET}\nLater")
    );
}

#[test]
fn total_write_failure_keeps_only_ciphertext_until_replay_succeeds() {
    use std::sync::atomic::Ordering;
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let path = "Private/Diary.md.age";
    d.lib.encrypt_item("Private/Diary.md").unwrap();
    d.lib.set_encryption_auto_lock(0).unwrap();
    let note = d.lib.open_note(path).unwrap();
    note.insert(0, "Transient draft ").unwrap();
    let dir = d.lib.data_dir().unwrap().join("note-recovery");
    std::fs::write(&dir, []).unwrap();
    d.lib
        .log()
        .fail_sealed_append
        .store(true, Ordering::Relaxed);
    assert!(d.lib.lock_encryption_if_idle(true).is_err());
    assert!(note.text().is_empty());
    assert!(!d.lib.encryption_unlocked());
    let memory = d.lib.lock_recovery.lock().unwrap();
    assert_eq!(memory.len(), 1);
    assert!(
        d.lib
            .log()
            .vault()
            .open_update(&memory[0].0, &memory[0].1)
            .is_err()
    );
    assert!(!contains(&memory[0].1, b"Transient draft"));
    drop(memory);
    assert!(d.lib.lock_encryption().is_err());
    assert!(d.lib.lock_encryption_if_idle(true).is_err());
    std::fs::remove_file(dir).unwrap();
    for password in ["wrong", PASSWORD, PASSWORD] {
        assert!(d.lib.unlock_encryption(password).is_err());
        assert!(!d.lib.encryption_unlocked());
        assert!(matches!(d.lib.open_note(path), Err(Error::Locked)));
    }
    d.lib
        .log()
        .fail_sealed_append
        .store(false, Ordering::Relaxed);
    d.lib.unlock_encryption(PASSWORD).unwrap();
    let reopened = d.lib.open_note(path).unwrap();
    assert_eq!(
        reopened.text(),
        format!("Transient draft # Diary\n\n{SECRET}\n")
    );
    assert!(d.lib.lock_recovery.lock().unwrap().is_empty());
    assert!(matches!(note.save(), Err(Error::Locked)));
}

fn failed_log_save() -> (Device, String, std::path::PathBuf) {
    use std::sync::atomic::Ordering;
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private/Diary.md").unwrap();
    let note = d.lib.open_note("Private/Diary.md.age").unwrap();
    note.insert(0, "Retry once ").unwrap();
    d.lib
        .log()
        .fail_sealed_append
        .store(true, Ordering::Relaxed);
    assert!(d.lib.lock_encryption().is_err());
    d.lib
        .log()
        .fail_sealed_append
        .store(false, Ordering::Relaxed);
    let dir = d.lib.data_dir().unwrap().join("note-recovery");
    let file = std::fs::read_dir(dir)
        .unwrap()
        .next()
        .unwrap()
        .unwrap()
        .path();
    (d, note.doc_id(), file)
}

#[test]
fn damaged_recovery_stays_intact_and_locked() {
    let (d, doc, file) = failed_log_save();
    let original = std::fs::read(&file).unwrap();
    let mut damaged = original.clone();
    damaged[0] ^= 1;
    std::fs::write(&file, &damaged).unwrap();
    let before = d.lib.log().sealed_records(&doc).unwrap();
    for _ in 0..2 {
        let error = d.lib.unlock_encryption(PASSWORD).unwrap_err();
        assert!(
            matches!(error, Error::Format { message, .. } if message.contains("recovery record"))
        );
        assert!(!d.lib.encryption_unlocked());
        assert!(matches!(
            d.lib.open_note("Private/Diary.md.age"),
            Err(Error::Locked)
        ));
        assert_eq!(std::fs::read(&file).unwrap(), damaged);
        assert_eq!(d.lib.log().sealed_records(&doc).unwrap(), before);
    }
    std::fs::write(&file, original).unwrap();
    d.lib.unlock_encryption(PASSWORD).unwrap();
    assert!(
        d.lib
            .open_note("Private/Diary.md.age")
            .unwrap()
            .text()
            .starts_with("Retry once ")
    );
}

#[test]
fn restart_between_recovery_append_and_removal_applies_the_edit_once() {
    let (d, doc, file) = failed_log_save();
    let sealed = std::fs::read(&file).unwrap();
    d.lib.log().append_sealed(&doc, &sealed).unwrap();
    drop(d.lib);
    let lib = open(d._dir.path(), d._data.path());
    lib.unlock_encryption(PASSWORD).unwrap();
    assert!(!file.exists());
    assert_eq!(
        lib.log()
            .sealed_records(&doc)
            .unwrap()
            .iter()
            .filter(|bytes| **bytes == sealed)
            .count(),
        1
    );
    assert_eq!(
        lib.open_note("Private/Diary.md.age").unwrap().text(),
        format!("Retry once # Diary\n\n{SECRET}\n")
    );
}

#[test]
fn a_note_cannot_open_until_recovery_finishes_writing_the_file() {
    let (d, _, _) = failed_log_save();
    let path = "Private/Diary.md.age";
    let file = d.root().join(path);
    let original = std::fs::read(&file).unwrap();
    std::fs::remove_file(&file).unwrap();
    std::fs::create_dir(&file).unwrap();
    std::thread::scope(|scope| {
        let guard = d.lib.lock_tree();
        let unlock = scope.spawn(|| d.lib.unlock_encryption(PASSWORD));
        let deadline = std::time::Instant::now() + std::time::Duration::from_secs(10);
        while !d.lib.log().vault().is_unlocked() {
            assert!(std::time::Instant::now() < deadline);
            std::thread::sleep(std::time::Duration::from_millis(5));
        }
        assert!(!d.lib.encryption_unlocked());
        assert!(matches!(d.lib.open_note(path), Err(Error::Locked)));
        drop(guard);
        assert!(unlock.join().unwrap().is_err());
    });
    assert!(!d.lib.log().vault().is_unlocked());
    assert!(matches!(d.lib.open_note(path), Err(Error::Locked)));
    std::fs::remove_dir(&file).unwrap();
    std::fs::write(&file, original).unwrap();
    d.lib.unlock_encryption(PASSWORD).unwrap();
    assert_eq!(
        d.lib.open_note(path).unwrap().text(),
        format!("Retry once # Diary\n\n{SECRET}\n")
    );
}

#[test]
fn auto_lock_follows_the_setting() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    assert!(!d.lib.lock_encryption_if_idle(true).unwrap());
    assert!(d.lib.set_encryption_auto_lock(7).is_err());
    d.lib.set_encryption_auto_lock(0).unwrap();
    assert!(!d.lib.lock_encryption_if_idle(false).unwrap());
    assert!(d.lib.lock_encryption_if_idle(true).unwrap());
    assert_eq!(d.lib.encryption_status().unwrap().auto_lock_minutes, 0);
}

#[test]
fn a_damaged_file_or_record_is_reported_not_trusted() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private/Diary.md").unwrap();
    let vault = d.lib.log().vault();
    let path = d.root().join("Private/Diary.md.age");
    let mut bytes = std::fs::read(&path).unwrap();
    let last = bytes.len() - 1;
    bytes[last] ^= 0x55;
    assert!(matches!(
        vault.decrypt_file(&bytes, &path),
        Err(Error::Format { .. })
    ));
    assert!(matches!(
        vault.decrypt_file(b"not an age file", &path),
        Err(Error::Format { .. })
    ));
    // The damaged file on disk counts as an outside change that can't be
    // read: the note keeps its text from the log.
    std::fs::write(&path, &bytes).unwrap();
    d.lib.resume().unwrap();
    let note = d.lib.open_note("Private/Diary.md.age").unwrap();
    assert!(note.text().contains(SECRET));

    let doc = note.doc_id();
    let mut sealed = vault.seal(&doc, 1, b"update").unwrap();
    sealed[30] ^= 1;
    assert!(matches!(
        vault.open(&doc, &sealed),
        Err(Error::Format { .. })
    ));
    // A record moved to another document doesn't open either.
    let sealed = vault.seal(&doc, 1, b"update").unwrap();
    assert!(vault.open("md:other", &sealed).is_err());
}

#[test]
fn an_edit_made_with_age_is_merged_after_unlocking() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private/Diary.md").unwrap();
    let path = d.root().join("Private/Diary.md.age");
    let vault = d.lib.log().vault();
    let edited = format!("# Diary\n\n{SECRET}\nWritten elsewhere\n");
    std::fs::write(&path, vault.encrypt_file(edited.as_bytes()).unwrap()).unwrap();
    d.lib.resume().unwrap();
    let note = d.lib.open_note("Private/Diary.md.age").unwrap();
    assert!(note.text().contains("Written elsewhere"));
}

#[test]
fn a_recovery_code_sets_a_new_password() {
    let d = with_note();
    let code = d.lib.set_up_encryption(PASSWORD, true).unwrap().unwrap();
    d.lib.encrypt_item("Private/Diary.md").unwrap();
    assert!(d.lib.encryption_status().unwrap().has_recovery_code);
    assert!(d.root().join(".inkstead/keys/recovery.age").is_file());
    d.lib.lock_encryption().unwrap();
    assert!(matches!(
        d.lib
            .recover_encryption("AAAA-BBBB-CCCC-DDDD-EEEE-FFFF", "another fine password 7"),
        Err(Error::WrongPassword)
    ));
    d.lib
        .recover_encryption(&code.to_lowercase(), "another fine password 7")
        .unwrap();
    assert!(d.lib.encryption_status().unwrap().unlocked);
    d.lib.lock_encryption().unwrap();
    assert!(d.lib.unlock_encryption(PASSWORD).is_err());
    d.lib.unlock_encryption("another fine password 7").unwrap();

    d.lib.remove_encryption_recovery_code().unwrap();
    assert!(!d.root().join(".inkstead/keys/recovery.age").exists());
    let again = d.lib.new_encryption_recovery_code().unwrap();
    assert_ne!(again, code);
}

#[test]
fn changing_the_password_keeps_the_notes() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private/Diary.md").unwrap();
    let before = std::fs::read(d.root().join("Private/Diary.md.age")).unwrap();
    assert!(matches!(
        d.lib
            .change_encryption_password("wrong", "a new and longer password"),
        Err(Error::WrongPassword)
    ));
    assert!(matches!(
        d.lib.change_encryption_password(PASSWORD, "abc"),
        Err(Error::WeakPassword)
    ));
    d.lib
        .change_encryption_password(PASSWORD, "a new and longer password")
        .unwrap();
    assert_eq!(
        std::fs::read(d.root().join("Private/Diary.md.age")).unwrap(),
        before
    );
    d.lib.lock_encryption().unwrap();
    d.lib
        .unlock_encryption("a new and longer password")
        .unwrap();
}

#[test]
fn the_key_from_the_keystore_unlocks() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let key = d.lib.encryption_key().unwrap();
    d.lib.lock_encryption().unwrap();
    assert!(matches!(d.lib.encryption_key(), Err(Error::Locked)));
    #[allow(deprecated)]
    let other = age::x25519::Identity::generate();
    assert!(matches!(
        d.lib
            .unlock_encryption_with_key(other.to_string().expose_secret()),
        Err(Error::WrongPassword)
    ));
    d.lib.unlock_encryption_with_key(&key).unwrap();
    assert!(d.lib.encryption_status().unwrap().unlocked);
}

#[test]
fn decrypting_brings_the_plain_note_back() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private/Diary.md").unwrap();
    let item = d.lib.decrypt_item("Private/Diary.md.age").unwrap();
    assert_eq!(item.path, "Private/Diary.md");
    assert!(!item.encrypted);
    let text = std::fs::read_to_string(d.root().join("Private/Diary.md")).unwrap();
    assert!(text.contains(SECRET));
    assert!(!d.lib.log().needs_reseal().unwrap());
    // Readable without unlocking now.
    d.lib.lock_encryption().unwrap();
    let note = d.lib.open_note("Private/Diary.md").unwrap();
    assert!(note.text().contains(SECRET));
    assert!(!d.lib.note_versions("Private/Diary.md").unwrap().is_empty());
}

#[test]
fn an_encrypted_folder_encrypts_new_notes() {
    let d = with_note();
    d.lib.create_note("Private", "Plans").unwrap();
    d.lib.create_note("", "Outside").unwrap();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let folder = d.lib.encrypt_item("Private").unwrap();
    assert!(folder.encrypted);
    assert_eq!(folder.child_count, 2);
    let mut names: Vec<String> = d
        .lib
        .list_folder("Private", crate::SortOrder::default())
        .unwrap()
        .into_iter()
        .map(|i| i.path)
        .collect();
    names.sort();
    assert_eq!(names, ["Private/Diary.md.age", "Private/Plans.md.age"]);
    assert!(d.root().join("Outside.md").is_file());

    let new = d.lib.create_note("Private", "Later").unwrap();
    assert_eq!(new.path, "Private/Later.md.age");
    d.lib.lock_encryption().unwrap();
    assert!(matches!(
        d.lib.create_note("Private", "While locked"),
        Err(Error::Locked)
    ));
    d.lib.create_note("", "Fine").unwrap();
    d.lib.unlock_encryption(PASSWORD).unwrap();

    let status = d.lib.encryption_status().unwrap();
    assert_eq!(status.encrypted_folders, ["Private"]);
    d.lib.decrypt_item("Private").unwrap();
    assert!(d.root().join("Private/Diary.md").is_file());
    assert!(
        d.lib
            .encryption_status()
            .unwrap()
            .encrypted_folders
            .is_empty()
    );
}

#[test]
fn whatever_arrives_in_an_encrypted_folder_is_encrypted() {
    let d = Device::new();
    let lib = &d.lib;
    lib.create_folder("", "Private").unwrap();
    let outside = lib.create_note("", "Outside").unwrap().path;
    let n = lib.open_note(&outside).unwrap();
    n.set_text(&format!("# Outside\n\n{SECRET}\n"));
    n.save().unwrap();
    lib.create_folder("", "Loose").unwrap();
    let inner = lib.create_note("Loose", "Inner").unwrap().path;
    let n = lib.open_note(&inner).unwrap();
    n.set_text(&format!("# Inner\n\n{SECRET}\n"));
    n.save().unwrap();
    let source = d._data.path().join("Imported.md");
    std::fs::write(&source, format!("# Imported\n\n{SECRET}\n")).unwrap();
    lib.set_up_encryption(PASSWORD, false).unwrap();
    lib.encrypt_item("Private").unwrap();

    // Moved in: a note, and a folder with a note.
    let moved = lib.move_item(&outside, "Private").unwrap();
    assert_eq!(moved.path, "Private/Outside.md.age");
    let folder = lib.move_item("Loose", "Private").unwrap();
    assert_eq!(folder.path, "Private/Loose");
    // Imported, and a new notebook.
    let imported = lib
        .import_file(source.to_str().unwrap(), "Private")
        .unwrap();
    assert_eq!(imported.path, "Private/Imported.md.age");
    std::fs::remove_file(&source).unwrap();
    let book = lib.create_notebook_in("Private", "Lab").unwrap();
    assert!(book.encrypted, "{book:?}");

    lib.lock_encryption().unwrap();
    assert!(!readable_anywhere(d.root(), SECRET));
    for path in [
        moved.path.as_str(),
        "Private/Loose/Inner.md.age",
        &imported.path,
    ] {
        assert!(matches!(lib.open_note(path), Err(Error::Locked)), "{path}");
    }
    // While locked nothing new can go in.
    let plain = lib.create_note("", "Plain").unwrap().path;
    assert!(matches!(
        lib.move_item(&plain, "Private"),
        Err(Error::Locked)
    ));
    assert!(matches!(
        lib.create_notebook_in("Private", "Later"),
        Err(Error::Locked)
    ));
}

#[test]
fn a_folder_encrypted_on_its_own_stays_encrypted_when_its_parent_is_decrypted() {
    let d = Device::new();
    let lib = &d.lib;
    lib.create_folder("", "Private").unwrap();
    lib.create_folder("Private", "Inner").unwrap();
    let inner = lib.create_note("Private/Inner", "Diary").unwrap().path;
    let n = lib.open_note(&inner).unwrap();
    n.set_text(&format!("# Diary\n\n{SECRET}\n"));
    n.save().unwrap();
    let outer = lib.create_note("Private", "Plans").unwrap().path;
    lib.set_up_encryption(PASSWORD, false).unwrap();
    lib.encrypt_item("Private/Inner").unwrap();
    lib.encrypt_item("Private").unwrap();

    lib.decrypt_item("Private").unwrap();
    let status = lib.encryption_status().unwrap();
    assert_eq!(status.encrypted_folders, ["Private/Inner"]);
    // The inner folder keeps its encryption: on disk and while locked.
    assert!(lib.item("Private/Inner/Diary.md.age").is_ok());
    assert!(lib.item(&outer).is_ok(), "the outer note is plain again");
    lib.lock_encryption().unwrap();
    assert!(!readable_anywhere(d.root(), SECRET));
    assert!(matches!(
        lib.open_note("Private/Inner/Diary.md.age"),
        Err(Error::Locked)
    ));
}

#[test]
fn nothing_inside_an_encrypted_folder_is_decrypted_on_its_own() {
    let d = Device::new();
    let lib = &d.lib;
    lib.create_folder("", "Private").unwrap();
    lib.create_folder("Private", "Inner").unwrap();
    let diary = lib.create_note("Private", "Diary").unwrap().path;
    let n = lib.open_note(&diary).unwrap();
    n.set_text(&format!("# Diary\n\n{SECRET}\n"));
    n.save().unwrap();
    lib.create_notebook_in("Private", "Lab").unwrap();
    lib.set_up_encryption(PASSWORD, false).unwrap();
    lib.encrypt_item("Private").unwrap();

    for path in ["Private/Diary.md.age", "Private/Lab.ink", "Private/Inner"] {
        assert!(
            matches!(lib.decrypt_item(path), Err(Error::InvalidArgument(_))),
            "{path} was decrypted inside the encrypted folder"
        );
    }
    lib.lock_encryption().unwrap();
    assert!(!readable_anywhere(d.root(), SECRET));
    assert!(matches!(
        lib.open_note("Private/Diary.md.age"),
        Err(Error::Locked)
    ));
}

#[test]
fn notes_that_reach_an_encrypted_folder_any_other_way_are_encrypted() {
    let d = Device::new();
    let lib = &d.lib;
    lib.create_folder("", "Private").unwrap();
    lib.set_up_encryption(PASSWORD, false).unwrap();
    lib.encrypt_item("Private").unwrap();

    // Dropped into the folder by another app, then found by a scan.
    std::fs::write(
        d.root().join("Private/Dropped.md"),
        format!("# Dropped\n\n{SECRET} one\n"),
    )
    .unwrap();
    lib.rescan().unwrap();
    // An Evernote export imported into it.
    let enex = d._data.path().join("Notes.enex");
    std::fs::write(
        &enex,
        format!(
            "<?xml version=\"1.0\"?><en-export><note><title>Imported</title><content><![CDATA[<en-note><div>{SECRET} two</div></en-note>]]></content></note></en-export>"
        ),
    )
    .unwrap();
    lib.import_app_export(&enex, "Private").unwrap();
    std::fs::remove_file(&enex).unwrap();
    // The daily note, kept in it.
    lib.set_setting("daily.folder", "Private").unwrap();
    let daily = lib.daily_note("2026-11-24").unwrap();
    assert!(daily.path.ends_with(".md.age"), "{}", daily.path);
    // Asked again, the same note: not a second one.
    assert_eq!(lib.daily_note("2026-11-24").unwrap().path, daily.path);

    lib.lock_encryption().unwrap();
    assert!(!readable_anywhere(d.root(), SECRET));
    let plain: Vec<_> = files(&d.root().join("Private"))
        .into_iter()
        .filter(|p| p.to_string_lossy().ends_with(".md"))
        .collect();
    assert!(plain.is_empty(), "{plain:?}");
}

#[test]
fn renaming_an_encrypted_note_keeps_it_encrypted() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private/Diary.md").unwrap();
    let item = d
        .lib
        .rename_item("Private/Diary.md.age", "Journal")
        .unwrap();
    assert_eq!(item.path, "Private/Journal.md.age");
    assert!(item.encrypted);
    d.lib.lock_encryption().unwrap();
    d.lib.unlock_encryption(PASSWORD).unwrap();
    let note = d.lib.open_note(&item.path).unwrap();
    assert!(note.text().contains(SECRET));
}

#[test]
fn search_finds_the_title_but_not_the_text() {
    let d = with_note();
    let cache = tempfile::tempdir().unwrap();
    d.lib.attach_index(cache.path()).unwrap();
    d.lib.reindex().unwrap();
    assert!(!d.lib.search("Saffron", 10).unwrap().is_empty());
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private/Diary.md").unwrap();
    assert!(d.lib.search("Saffron", 10).unwrap().is_empty());
    d.lib.reindex().unwrap();
    assert!(d.lib.search("Saffron", 10).unwrap().is_empty());
    assert!(!d.lib.search("Diary", 10).unwrap().is_empty());
    assert!(!readable_anywhere(cache.path(), SECRET));
}

#[test]
fn an_unlocked_device_reseals_its_own_log_when_a_note_is_encrypted_elsewhere() {
    let a = with_note();
    let b = Device::new();
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    sync(&a.lib, &b.lib);
    b.lib.unlock_encryption(PASSWORD).unwrap();
    // B writes into the note while it is still plain: B's own log has it.
    let note = b.lib.open_note("Private/Diary.md").unwrap();
    let end = note.text().encode_utf16().count() as u32;
    note.replace(end, 0, "Marigold harbour\n").unwrap();
    note.save().unwrap();
    drop(note);
    sync(&b.lib, &a.lib);

    // A encrypts it; B, unlocked all the while, receives that.
    a.lib.encrypt_item("Private/Diary.md").unwrap();
    sync(&a.lib, &b.lib);
    assert!(b.lib.item("Private/Diary.md.age").is_ok());
    assert!(!b.lib.log().needs_reseal().unwrap());
    assert!(!readable_anywhere(b.root(), "Marigold harbour"));
    assert!(!readable_anywhere(b.root(), SECRET));
}

#[test]
fn an_encrypted_note_in_the_trash_stays_sealed_in_the_log() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    assert!(!readable_anywhere(d.root(), SECRET));
    let entry = d.lib.trash_item(&item.path).unwrap();
    // Locking and unlocking reseals and compacts the log.
    d.lib.lock_encryption().unwrap();
    d.lib.unlock_encryption(PASSWORD).unwrap();
    d.lib.log().compact(&Default::default()).unwrap();
    assert!(
        !readable_anywhere(d.root(), SECRET),
        "the note in the trash came out of its seal"
    );
    // Back from the trash, it is whole.
    let back = d.lib.restore_trash(&entry.id).unwrap();
    assert!(d.lib.open_note(&back.path).unwrap().text().contains(SECRET));
    assert!(!readable_anywhere(d.root(), SECRET));
}

#[test]
fn an_encrypted_note_keeps_a_local_edit_when_its_file_comes_back_older() {
    // Cloud folder mode, as on a device whose provider can put back a copy
    // of the file written elsewhere.
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = Library::open_with(
        dir.path(),
        OpenOptions {
            device_id: None,
            app_data_dir: Some(data.path().to_owned()),
            cloud_folder: true,
            settle_ms: Some(200),
        },
    )
    .unwrap();
    lib.create_folder("", "Private").unwrap();
    lib.set_up_encryption(PASSWORD, false).unwrap();
    lib.encrypt_item("Private").unwrap();
    let path = lib.create_note("Private", "Diary").unwrap().path;
    let note = lib.open_note(&path).unwrap();
    note.set_text("# Diary\n\nFirst line.\n");
    note.save().unwrap();
    let abs = dir.path().join(&path);

    // The provider brings the same text, encrypted again on another device
    // (age output differs each time); it waits to settle.
    let again = lib
        .log()
        .vault()
        .encrypt_file(b"# Diary\n\nFirst line.\n")
        .unwrap();
    std::thread::sleep(std::time::Duration::from_millis(20));
    std::fs::write(&abs, &again).unwrap();
    lib.rescan().unwrap();
    // Meanwhile the person writes; the file is left alone while it settles.
    note.set_text("# Diary\n\nFirst line.\nWritten here.\n");
    note.save().unwrap();
    // Once it settles, the copy (same text as before) takes nothing away.
    std::thread::sleep(std::time::Duration::from_millis(300));
    lib.rescan().unwrap();
    note.take_remote_edits().unwrap();
    let text = lib.open_note(&path).unwrap().text();
    assert!(
        text.contains("Written here."),
        "the local edit was lost: {text:?}"
    );
}

#[test]
fn another_device_gets_the_note_sealed_and_needs_the_password() {
    let a = with_note();
    let b = Device::new();
    sync(&a.lib, &b.lib);
    assert!(b.root().join("Private/Diary.md").is_file());

    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    a.lib.encrypt_item("Private/Diary.md").unwrap();
    // What goes on the wire for the note is sealed.
    let id = a.lib.item_id("Private/Diary.md.age").unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    let out = crate::crdt::outgoing_state(a.lib.log(), &doc).unwrap();
    assert!(!out.is_empty());
    assert!(out.iter().all(|(wire, data)| {
        *wire == format!("{SEALED_PREFIX}{doc}") && !contains(data, SECRET.as_bytes())
    }));
    sync(&a.lib, &b.lib);
    // B learns of the encryption and its file is encrypted at once.
    assert!(b.lib.encryption_status().unwrap().set_up);
    assert!(!b.root().join("Private/Diary.md").exists());
    let file = std::fs::read(b.root().join("Private/Diary.md.age")).unwrap();
    assert!(looks_like_age(&file));
    assert!(matches!(
        b.lib.open_note("Private/Diary.md.age"),
        Err(Error::Locked)
    ));
    // Its own log still holds the note in the clear until it unlocks.
    assert!(b.lib.log().needs_reseal().unwrap());
    b.lib.unlock_encryption(PASSWORD).unwrap();
    assert!(!b.lib.log().needs_reseal().unwrap());
    assert!(!readable_anywhere(b.root(), SECRET));
    assert!(!readable_anywhere(b._data.path(), SECRET));
    let note = b.lib.open_note("Private/Diary.md.age").unwrap();
    assert!(note.text().contains(SECRET));
}

#[test]
fn edits_on_two_devices_merge() {
    let a = with_note();
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    a.lib.encrypt_item("Private/Diary.md").unwrap();
    let b = Device::new();
    sync(&a.lib, &b.lib);
    b.lib.unlock_encryption(PASSWORD).unwrap();

    let path = "Private/Diary.md.age";
    let na = a.lib.open_note(path).unwrap();
    na.insert(0, "From A. ").unwrap();
    na.save().unwrap();
    drop(na);
    let nb = b.lib.open_note(path).unwrap();
    nb.insert(nb.len_utf16(), "From B.\n").unwrap();
    nb.save().unwrap();
    drop(nb);

    sync(&a.lib, &b.lib);
    sync(&b.lib, &a.lib);
    for lib in [&a.lib, &b.lib] {
        let text = lib.open_note(path).unwrap().text();
        assert!(text.starts_with("From A. "), "{text}");
        assert!(text.ends_with("From B.\n"), "{text}");
        assert!(!readable_anywhere(lib.root(), "From B."));
    }
}

#[test]
fn changes_that_arrive_while_locked_are_written_at_unlock() {
    let a = with_note();
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    a.lib.encrypt_item("Private/Diary.md").unwrap();
    let b = Device::new();
    sync(&a.lib, &b.lib);
    b.lib.unlock_encryption(PASSWORD).unwrap();
    b.lib.lock_encryption().unwrap();

    let na = a.lib.open_note("Private/Diary.md.age").unwrap();
    na.insert(0, "Late ").unwrap();
    na.save().unwrap();
    drop(na);
    sync(&a.lib, &b.lib);
    b.lib.unlock_encryption(PASSWORD).unwrap();
    let file = b.root().join("Private/Diary.md.age");
    let text = b.lib.log().vault().read_note(&file).unwrap();
    assert!(text.starts_with("Late "), "{text}");
}

#[test]
fn removing_the_encryption_reaches_a_locked_device() {
    let a = with_note();
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    a.lib.encrypt_item("Private/Diary.md").unwrap();
    let b = Device::new();
    sync(&a.lib, &b.lib);
    a.lib.decrypt_item("Private/Diary.md.age").unwrap();
    // Outgoing state of a plain note is its whole state in the clear.
    sync(&a.lib, &b.lib);
    let note = b.lib.open_note("Private/Diary.md").unwrap();
    assert!(note.text().contains(SECRET));
}

// Notebooks (round two of SYN-23).

const INK_SECRET: &str = "Quartz meridian";

/// A library with a notebook whose title and one asset hold `INK_SECRET`.
fn with_notebook() -> (Device, crate::NotebookId, String) {
    let d = Device::new();
    d.lib.create_folder("", "Private").unwrap();
    let item = d.lib.create_notebook_in("Private", "Lab").unwrap();
    let id = crate::NotebookId::parse(item.notebook_id.as_deref().unwrap()).unwrap();
    let book = d.lib.open_notebook(&id).unwrap();
    book.set_title(&format!("Lab {INK_SECRET}"));
    let src = book
        .add_asset(format!("PNGish {INK_SECRET} bytes").as_bytes(), "png")
        .unwrap();
    book.save().unwrap();
    (d, id, src)
}

fn plain_files(dir: &Path) -> Vec<std::path::PathBuf> {
    files(dir)
        .into_iter()
        .filter(|p| !p.to_string_lossy().ends_with(".age"))
        .collect()
}

#[test]
fn an_encrypted_notebook_keeps_only_age_files() {
    let (d, id, _) = with_notebook();
    assert!(readable_anywhere(d.root(), INK_SECRET));
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = d.lib.encrypt_item("Private/Lab.ink").unwrap();
    assert!(item.encrypted);
    assert_eq!(item.path, "Private/Lab.ink");
    assert_eq!(item.notebook_id.as_deref(), Some(id.as_str()));
    let status = d.lib.encryption_status().unwrap();
    assert_eq!(status.encrypted_notebooks, ["Private/Lab.ink"]);
    let dir = d.root().join("Private/Lab.ink");
    assert!(plain_files(&dir).is_empty(), "{:?}", plain_files(&dir));
    assert!(dir.join("book.json.age").is_file());
    assert!(!readable_anywhere(d.root(), INK_SECRET));
    assert!(!readable_anywhere(d._data.path(), INK_SECRET));
    // Unlocked, it opens and edits as before; new pages are sealed too.
    let book = d.lib.open_notebook(&id).unwrap();
    assert!(book.title().contains(INK_SECRET));
    let page = book
        .add_page(crate::PaperSize::A4, crate::Orientation::Portrait)
        .unwrap();
    book.save().unwrap();
    assert!(dir.join(format!("{page}.inkj.age")).is_file());
    assert!(!dir.join(format!("{page}.inkj")).exists());
    assert!(!book.page_svg(&page).unwrap().is_empty());
    assert!(plain_files(&dir).is_empty());
    assert!(!d.lib.log().needs_reseal().unwrap());
}

#[test]
fn an_encrypted_notebook_is_sealed_for_the_assistant_and_the_ai() {
    let (d, _, _) = with_notebook();
    assert!(!d.lib.is_sealed("Private/Lab.ink"));
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private/Lab.ink").unwrap();
    // Unlocked and not locked as a notebook: still kept away from the AI
    // index, external engines and the system assistant.
    assert!(d.lib.is_sealed("Private/Lab.ink"));
    assert!(d.lib.is_sealed("Private/Lab.ink/page.inkj"));
    assert!(d.lib.hidden_from_assistant("Private/Lab.ink"));
    assert!(!d.lib.is_sealed("Private"));
    d.lib.decrypt_item("Private/Lab.ink").unwrap();
    assert!(!d.lib.is_sealed("Private/Lab.ink"));
}

/// Live presence (cursor, pointer, live strokes) and sharing: an encrypted notebook, and a
/// notebook inside an encrypted folder, are private. `is_encrypted` saw only encrypted notes
/// and the encrypted folder itself, so the handwriting of these notebooks went to every
/// member as it was written, and Share copied their encrypted files into a library without
/// the key.
#[test]
fn an_encrypted_notebook_sends_no_presence_and_is_not_shared() {
    let (d, _, _) = with_notebook();
    d.lib.create_folder("", "Open").unwrap();
    assert!(!d.lib.presence_is_private("Private/Lab.ink"));
    assert!(d.lib.check_shareable("Private/Lab.ink").is_ok());
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private/Lab.ink").unwrap();
    assert!(d.lib.presence_is_private("Private/Lab.ink"));
    assert!(d.lib.check_shareable("Private/Lab.ink").is_err());
    // The plain folder that holds it can't be shared either: its pages would go along.
    assert!(!d.lib.presence_is_private("Private"));
    assert!(d.lib.check_shareable("Private").is_err());
    assert!(d.lib.check_shareable("Open").is_ok());
    d.lib.decrypt_item("Private/Lab.ink").unwrap();
    assert!(!d.lib.presence_is_private("Private/Lab.ink"));

    // A notebook inside an encrypted folder.
    d.lib.encrypt_item("Private").unwrap();
    assert!(d.lib.presence_is_private("Private/Lab.ink"));
    assert!(d.lib.check_shareable("Private/Lab.ink").is_err());
    assert!(d.lib.check_shareable("Private").is_err());
}

/// Web search on handwriting selected in an encrypted notebook asks first, as for an encrypted
/// note (SEL-03): `in_encrypted` walked the folders with `is_encrypted` and missed the notebook.
#[test]
fn web_search_from_an_encrypted_notebook_asks_first() {
    let (d, _, _) = with_notebook();
    let tools = |path: &str| {
        d.lib
            .selection_tools(
                path,
                "nucleus",
                crate::selection::SelectionKind::Handwriting,
            )
            .unwrap()
    };
    assert!(!tools("Private/Lab.ink").confirm_web);
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private/Lab.ink").unwrap();
    assert!(tools("Private/Lab.ink").confirm_web);
}

#[test]
fn a_locked_notebook_does_not_open_and_its_copies_go() {
    let (d, id, src) = with_notebook();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private/Lab.ink").unwrap();
    let book = d.lib.open_notebook(&id).unwrap();
    let copy = book.asset_path(&src).unwrap();
    assert!(!copy.starts_with(d.root()));
    assert!(
        String::from_utf8(std::fs::read(&copy).unwrap())
            .unwrap()
            .contains(INK_SECRET)
    );
    assert!(book.asset_bytes(&src).is_some());
    drop(book);
    d.lib.lock_encryption().unwrap();
    assert!(!copy.exists());
    assert!(matches!(d.lib.open_notebook(&id), Err(Error::Locked)));
    let listed = d
        .lib
        .list_folder("Private", crate::SortOrder::default())
        .unwrap();
    assert_eq!(listed.len(), 1);
    assert!(listed[0].encrypted);
    assert_eq!(listed[0].notebook_id.as_deref(), Some(id.as_str()));
    // The library still works while locked.
    d.lib.compact_log().unwrap();
    d.lib.resume().unwrap();
    d.lib.unlock_encryption(PASSWORD).unwrap();
    assert!(
        d.lib
            .open_notebook(&id)
            .unwrap()
            .title()
            .contains(INK_SECRET)
    );
}

#[test]
fn decrypting_a_notebook_brings_the_plain_files_back() {
    let (d, id, src) = with_notebook();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private/Lab.ink").unwrap();
    let item = d.lib.decrypt_item("Private/Lab.ink").unwrap();
    assert!(!item.encrypted);
    let dir = d.root().join("Private/Lab.ink");
    assert!(
        files(&dir)
            .iter()
            .all(|p| !p.to_string_lossy().ends_with(".age"))
    );
    d.lib.lock_encryption().unwrap();
    let book = d.lib.open_notebook(&id).unwrap();
    assert!(book.title().contains(INK_SECRET));
    assert!(book.asset_path(&src).unwrap().starts_with(d.root()));
}

#[test]
fn a_decrypted_notebook_syncs_to_a_new_device_while_locked() {
    let dir = tempfile::tempdir().unwrap();
    let data_a = tempfile::tempdir().unwrap();
    let data_b = tempfile::tempdir().unwrap();
    let a = open_cloud(dir.path(), data_a.path(), "d-a");
    let item = a.create_notebook_in("", "Lab").unwrap();
    let id = crate::NotebookId::parse(item.notebook_id.as_deref().unwrap()).unwrap();
    a.set_up_encryption(PASSWORD, false).unwrap();
    a.encrypt_item(&item.path).unwrap();
    let book = a.open_notebook(&id).unwrap();
    let title = "Retitled while encrypted";
    book.set_title(title);
    book.save().unwrap();
    drop(book);
    drop(a);

    // B can compact its own records, but A's edits are sealed in A's log.
    let b = open_cloud(dir.path(), data_b.path(), "d-b");
    b.unlock_encryption(PASSWORD).unwrap();
    assert!(!b.decrypt_item(&item.path).unwrap().encrypted);
    drop(b);
    let reopened = open_cloud(dir.path(), data_b.path(), "d-b");
    assert!(!reopened.encryption_status().unwrap().unlocked);

    // Sync sends the log state. The new device has no plain files to fall back to.
    let c = Device::new();
    sync(&reopened, &c.lib);
    let book = c
        .lib
        .open_notebook(&id)
        .expect("a new device can open the notebook synced by the locked sender");
    assert_eq!(book.title(), title);
}

#[test]
fn an_encrypted_folder_takes_its_notebooks_along() {
    let (d, _, _) = with_notebook();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private").unwrap();
    assert!(d.root().join("Private/Lab.ink/book.json.age").is_file());
    assert!(!readable_anywhere(d.root(), INK_SECRET));
    d.lib.decrypt_item("Private").unwrap();
    assert!(d.root().join("Private/Lab.ink/book.json").is_file());
}

#[test]
fn a_notebook_reaches_another_device_sealed() {
    let (a, id, _) = with_notebook();
    let b = Device::new();
    sync(&a.lib, &b.lib);
    assert!(b.root().join("Private/Lab.ink/book.json").is_file());
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    a.lib.encrypt_item("Private/Lab.ink").unwrap();
    sync(&a.lib, &b.lib);
    // B encrypts its copy at once, and needs the password to open it.
    let dir = b.root().join("Private/Lab.ink");
    assert!(dir.join("book.json.age").is_file());
    assert!(!dir.join("book.json").exists());
    assert!(matches!(b.lib.open_notebook(&id), Err(Error::Locked)));
    b.lib.unlock_encryption(PASSWORD).unwrap();
    assert!(!b.lib.log().needs_reseal().unwrap());
    // The asset bytes are a synced blob, not in this test; the rest is here.
    assert!(!readable_anywhere(&dir, "\"title\""));
    let book = b.lib.open_notebook(&id).unwrap();
    assert!(book.title().contains(INK_SECRET));
    // A page added on A arrives sealed and is written encrypted on B.
    let book_a = a.lib.open_notebook(&id).unwrap();
    let page = book_a
        .add_page(crate::PaperSize::A4, crate::Orientation::Portrait)
        .unwrap();
    book_a.save().unwrap();
    drop(book_a);
    drop(book);
    sync(&a.lib, &b.lib);
    assert!(dir.join(format!("{page}.inkj.age")).is_file());
    assert!(plain_files(&dir).is_empty(), "{:?}", plain_files(&dir));
}

#[test]
fn a_locked_notebook_asks_each_time_it_opens() {
    let (d, id, _) = with_notebook();
    let path = "Private/Lab.ink";
    // Locking needs a password, an unlocked library and a notebook.
    assert!(matches!(
        d.lib.lock_notebook(path),
        Err(Error::InvalidArgument(_))
    ));
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    assert!(matches!(
        d.lib.lock_notebook("Private"),
        Err(Error::InvalidArgument(_))
    ));
    d.lib.lock_encryption().unwrap();
    assert!(matches!(d.lib.lock_notebook(path), Err(Error::Locked)));
    d.lib.unlock_encryption(PASSWORD).unwrap();

    let item = d.lib.lock_notebook(path).unwrap();
    assert!(item.locked && item.encrypted);
    assert!(!readable_anywhere(d.root(), INK_SECRET));
    let status = d.lib.encryption_status().unwrap();
    assert_eq!(status.locked_notebooks, [path]);
    assert_eq!(status.encrypted_notebooks, [path]);
    // The one who locked it may go on using it.
    assert_eq!(d.lib.notebook_access(path).unwrap(), NotebookAccess::Open);
    assert!(d.lib.open_notebook(&id).is_ok());

    // "Lock now" closes it while the other encrypted notes stay open.
    d.lib.lock_notebooks().unwrap();
    assert!(d.lib.encryption_status().unwrap().unlocked);
    assert_eq!(
        d.lib.notebook_access(path).unwrap(),
        NotebookAccess::Authenticate
    );
    assert!(matches!(d.lib.open_notebook(&id), Err(Error::Locked)));
    assert!(matches!(
        d.lib.open_notebook_shared(&id),
        Err(Error::Locked)
    ));
    d.lib.grant_notebook(path).unwrap();
    assert!(
        d.lib
            .open_notebook(&id)
            .unwrap()
            .title()
            .contains(INK_SECRET)
    );

    // Unlocking the library doesn't open it by itself.
    d.lib.lock_encryption().unwrap();
    assert_eq!(d.lib.notebook_access(path).unwrap(), NotebookAccess::Unlock);
    assert!(matches!(d.lib.grant_notebook(path), Err(Error::Locked)));
    d.lib.unlock_encryption(PASSWORD).unwrap();
    assert_eq!(
        d.lib.notebook_access(path).unwrap(),
        NotebookAccess::Authenticate
    );
    let listed = d
        .lib
        .list_folder("Private", crate::SortOrder::default())
        .unwrap();
    assert!(listed[0].locked);
}

#[test]
fn other_items_open_as_before() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let note = d.lib.encrypt_item("Private/Diary.md").unwrap();
    d.lib.create_notebook_in("Private", "Plain").unwrap();
    let access = |p: &str| d.lib.notebook_access(p).unwrap();
    assert_eq!(access(&note.path), NotebookAccess::Open);
    assert_eq!(access("Private/Plain.ink"), NotebookAccess::Open);
    d.lib.lock_encryption().unwrap();
    assert_eq!(access(&note.path), NotebookAccess::Unlock);
    assert_eq!(access("Private/Plain.ink"), NotebookAccess::Open);
    // Granting a notebook that isn't locked does nothing.
    d.lib.grant_notebook("Private/Plain.ink").unwrap();
}

#[test]
fn an_unused_locked_notebook_locks_again() {
    let (d, id, _) = with_notebook();
    let path = "Private/Lab.ink";
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.set_encryption_auto_lock(15).unwrap();
    d.lib.lock_notebook(path).unwrap();
    assert!(!d.lib.lock_encryption_if_idle(false).unwrap());
    assert_eq!(d.lib.notebook_access(path).unwrap(), NotebookAccess::Open);
    d.lib
        .log()
        .vault()
        .backdate_grants(Duration::from_secs(16 * 60));
    // The library itself was used just now, so only the notebook locks.
    assert!(!d.lib.lock_encryption_if_idle(false).unwrap());
    assert!(d.lib.encryption_status().unwrap().unlocked);
    assert_eq!(
        d.lib.notebook_access(path).unwrap(),
        NotebookAccess::Authenticate
    );
    assert!(matches!(d.lib.open_notebook(&id), Err(Error::Locked)));
}

#[test]
fn an_open_locked_notebook_is_saved_and_closed_when_it_locks() {
    let (d, id, _) = with_notebook();
    let path = "Private/Lab.ink";
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.lock_notebook(path).unwrap();
    let book = d.lib.open_notebook_shared(&id).unwrap();
    let page = book
        .lock()
        .unwrap()
        .add_page(crate::PaperSize::A4, crate::Orientation::Portrait)
        .unwrap();
    d.lib.lock_notebooks().unwrap();
    assert!(d.lib.open_notebook_if_live(&id).is_none());
    let dir = d.root().join(path);
    assert!(dir.join(format!("{page}.inkj.age")).is_file());
    assert!(plain_files(&dir).is_empty());
}

#[test]
fn removing_the_lock_needs_the_check_and_brings_plain_files_back() {
    let (d, id, _) = with_notebook();
    let path = "Private/Lab.ink";
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.lock_notebook(path).unwrap();
    d.lib.lock_notebooks().unwrap();
    assert!(matches!(
        d.lib.remove_notebook_lock(path),
        Err(Error::Locked)
    ));
    assert!(matches!(d.lib.decrypt_item(path), Err(Error::Locked)));
    d.lib.grant_notebook(path).unwrap();
    let item = d.lib.remove_notebook_lock(path).unwrap();
    assert!(!item.locked && !item.encrypted);
    assert!(d.root().join(path).join("book.json").is_file());
    let status = d.lib.encryption_status().unwrap();
    assert!(status.locked_notebooks.is_empty());
    d.lib.lock_encryption().unwrap();
    assert!(d.lib.open_notebook(&id).is_ok());
}

#[test]
fn decrypting_a_folder_leaves_a_locked_notebook_locked() {
    let (d, _, _) = with_notebook();
    d.lib.create_notebook_in("Private", "Sketches").unwrap();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private").unwrap();
    d.lib.lock_notebook("Private/Lab.ink").unwrap();
    d.lib.decrypt_item("Private").unwrap();
    assert!(d.root().join("Private/Sketches.ink/book.json").is_file());
    assert!(d.root().join("Private/Lab.ink/book.json.age").is_file());
    let item = d.lib.item("Private/Lab.ink").unwrap();
    assert!(item.locked && item.encrypted);
}

#[test]
fn the_lock_reaches_another_device() {
    let (a, id, _) = with_notebook();
    let b = Device::new();
    sync(&a.lib, &b.lib);
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    a.lib.lock_notebook("Private/Lab.ink").unwrap();
    sync(&a.lib, &b.lib);
    let path = "Private/Lab.ink";
    assert!(b.lib.item(path).unwrap().locked);
    assert!(b.root().join("Private/Lab.ink/book.json.age").is_file());
    assert_eq!(b.lib.notebook_access(path).unwrap(), NotebookAccess::Unlock);
    b.lib.unlock_encryption(PASSWORD).unwrap();
    assert_eq!(
        b.lib.notebook_access(path).unwrap(),
        NotebookAccess::Authenticate
    );
    assert!(matches!(b.lib.open_notebook(&id), Err(Error::Locked)));
    b.lib.grant_notebook(path).unwrap();
    assert!(
        b.lib
            .open_notebook(&id)
            .unwrap()
            .title()
            .contains(INK_SECRET)
    );
}

#[test]
fn search_and_the_quick_switcher_never_see_inside_a_locked_notebook() {
    let (d, id, _) = with_notebook();
    let cache = tempfile::tempdir().unwrap();
    d.lib.attach_index(cache.path()).unwrap();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.lock_notebook("Private/Lab.ink").unwrap();
    // Opened and changed, its text still stays out of the index.
    let book = d.lib.open_notebook(&id).unwrap();
    book.set_title(&format!("Lab {INK_SECRET} again"));
    book.save().unwrap();
    drop(book);
    d.lib.reindex().unwrap();
    assert!(d.lib.search("Quartz", 10).unwrap().is_empty());
    assert!(d.lib.search("meridian", 10).unwrap().is_empty());
    let hits = d.lib.quick_switch("Lab", 10).unwrap();
    assert_eq!(hits.len(), 1);
    assert!(hits[0].locked && hits[0].encrypted);
    assert!(!readable_anywhere(cache.path(), INK_SECRET));
    assert!(!readable_anywhere(d._data.path(), INK_SECRET));
    assert!(d.lib.notebook_cover("Private/Lab.ink", 200).is_none());
}

/// A library with the locked notebook `Private/Lab.ink`, closed again,
/// and a note `Index` that links to it.
fn with_closed_notebook() -> (Device, tempfile::TempDir) {
    let (d, _, _) = with_notebook();
    let cache = tempfile::tempdir().unwrap();
    d.lib.attach_index(cache.path()).unwrap();
    let index = d.lib.create_note("", "Index").unwrap();
    let note = d.lib.open_note(&index.path).unwrap();
    note.set_text("See [[Private/Lab.ink]].\n");
    note.save().unwrap();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.lock_notebook("Private/Lab.ink").unwrap();
    d.lib.mark_opened("Private/Lab.ink").unwrap();
    d.lib.lock_notebooks().unwrap();
    d.lib.reindex().unwrap();
    (d, cache)
}

#[test]
fn a_closed_locked_notebook_hides_its_title_until_it_opens() {
    let (d, _cache) = with_closed_notebook();
    let path = "Private/Lab.ink";
    let item = d.lib.item(path).unwrap();
    assert!(item.locked && item.title_hidden);
    let listed = d.lib.list_folder("Private", Default::default()).unwrap();
    assert!(listed.iter().any(|i| i.path == path && i.title_hidden));
    let recent = d.lib.recent(10).unwrap();
    assert!(recent.iter().any(|i| i.path == path && i.title_hidden));
    assert!(d.lib.quick_switch("", 10).unwrap()[0].title_hidden);
    // Typing its name doesn't find it either: that would tell the title.
    assert!(d.lib.quick_switch("Lab", 10).unwrap().is_empty());
    // `Index` names it in its own text, which shows as it is.
    let hits = d.lib.search("Lab", 10).unwrap();
    assert!(hits.iter().all(|h| h.path == "Index.md"));
    assert!(!d.lib.encryption_status().unwrap().show_locked_titles);

    d.lib.grant_notebook(path).unwrap();
    assert!(!d.lib.item(path).unwrap().title_hidden);
    assert_eq!(d.lib.quick_switch("Lab", 10).unwrap().len(), 1);
    d.lib.lock_notebooks().unwrap();
    assert!(d.lib.item(path).unwrap().title_hidden);
    // A plain notebook or an encrypted note never hides its name.
    assert!(!d.lib.item("Index.md").unwrap().title_hidden);
}

#[test]
fn the_graph_names_a_closed_locked_notebook_only_when_titles_show() {
    let (d, _cache) = with_closed_notebook();
    let node = |d: &Device| {
        d.lib
            .local_graph("Index.md", &Default::default())
            .unwrap()
            .nodes
            .into_iter()
            .find(|n| n.path == "Private/Lab.ink")
            .unwrap()
    };
    let hidden = node(&d);
    assert!(hidden.locked && hidden.title_hidden);
    d.lib.set_show_locked_titles(true).unwrap();
    let shown = node(&d);
    assert!(shown.locked && !shown.title_hidden);
}

#[test]
fn showing_the_titles_is_a_synced_setting_left_out_by_default() {
    let (a, _, _) = with_notebook();
    let b = Device::new();
    sync(&a.lib, &b.lib);
    let path = "Private/Lab.ink";
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    a.lib.lock_notebook(path).unwrap();
    sync(&a.lib, &b.lib);
    let raw = a.lib.setting(super::SETTING).unwrap().unwrap();
    assert!(!raw.contains("showLockedTitles"));
    // Open here, so its title shows; closed on the other device.
    assert!(!a.lib.item(path).unwrap().title_hidden);
    assert!(b.lib.item(path).unwrap().title_hidden);

    a.lib.set_show_locked_titles(true).unwrap();
    assert!(a.lib.encryption_status().unwrap().show_locked_titles);
    sync(&a.lib, &b.lib);
    assert!(!b.lib.item(path).unwrap().title_hidden);
    assert!(b.lib.item(path).unwrap().locked);
}

#[test]
fn a_locked_notebook_is_not_counted_as_waiting_for_recognition() {
    use crate::ink::{Color, InkPoint, StrokeStyle, Tool};
    let (d, id, _) = with_notebook();
    let cache = tempfile::tempdir().unwrap();
    d.lib.attach_index(cache.path()).unwrap();
    let book = d.lib.open_notebook(&id).unwrap();
    let page = book.page_ids()[0].clone();
    {
        let editor = book.open_editor(&page).unwrap();
        let mut ed = editor.lock().unwrap();
        let points = (0..20)
            .map(|i| InkPoint::new(40.0 + f64::from(i) * 5.0, 100.0, i * 10))
            .collect();
        ed.add_stroke(
            StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.0),
            points,
        )
        .unwrap();
        ed.save().unwrap();
    }
    book.save().unwrap();
    drop(book);
    d.lib.reindex().unwrap();
    assert_eq!(d.lib.search_all("Quartz", 10).unwrap().pending_pages, 1);
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.lock_notebook("Private/Lab.ink").unwrap();
    d.lib.lock_notebooks().unwrap();
    d.lib.reindex().unwrap();
    assert_eq!(d.lib.search_all("Quartz", 10).unwrap().pending_pages, 0);
}

/// A library in an `Arc` (for the AI assistant) with one note holding
/// `SECRET`.
fn shared_with_note() -> (
    tempfile::TempDir,
    tempfile::TempDir,
    std::sync::Arc<Library>,
) {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let lib = std::sync::Arc::new(open(dir.path(), data.path()));
    lib.create_folder("", "Private").unwrap();
    let item = lib.create_note("Private", "Diary").unwrap();
    let note = lib.open_note(&item.path).unwrap();
    note.set_text(&format!("# Diary\n\n{SECRET}\n"));
    note.save().unwrap();
    lib.checkpoint_note(&item.path).unwrap();
    (dir, data, lib)
}

fn assistant(lib: &std::sync::Arc<Library>) -> crate::ai::Assistant {
    let a = crate::ai::Assistant::new(std::sync::Arc::clone(lib));
    a.use_test_model().unwrap();
    a.set_ai_enabled(true).unwrap();
    a
}

fn make_view(
    a: &crate::ai::Assistant,
    note: &str,
    kind: crate::ai::ViewKind,
) -> Result<String, crate::ai::AiError> {
    let spec = crate::ai::ViewSpec::BuiltIn(kind);
    let plan = a.prepare_view(note, &spec)?;
    let out = a.run(
        &plan,
        crate::ai::Decision::Send,
        &mut |_| {},
        &mut |_, _| {},
        &crate::ai::Cancel::new(),
    )?;
    a.save_view(&plan, &out)
}

/// AUD-23: the views of an encrypted note are encrypted too and are only
/// made while it is unlocked; nothing of them is ever readable on disk.
#[test]
fn views_of_an_encrypted_note_are_never_plain() {
    use crate::ai::ViewKind;
    set_work_factor_for_test(10);
    let (dir, data, lib) = shared_with_note();
    lib.set_up_encryption(PASSWORD, false).unwrap();
    let note = lib.encrypt_item("Private/Diary.md").unwrap().path;
    assert_eq!(note, "Private/Diary.md.age");
    let a = assistant(&lib);
    let view = make_view(&a, &note, ViewKind::KeyPoints).unwrap();
    assert_eq!(view, "Private/Diary.views/Key points.md.age");
    assert!(lib.in_encrypted_folder("Private/Diary.views"));
    // Readable through the library while unlocked, never on disk.
    let text = lib.open_note(&view).unwrap().text();
    assert!(text.contains(SECRET), "{text}");
    let views = a.views_of(&note).unwrap();
    assert_eq!(views.len(), 1);
    assert_eq!(views[0].view, "key-points");
    assert!(!readable_anywhere(dir.path(), SECRET));
    assert!(!readable_anywhere(data.path(), SECRET));
    // Locked: no view is made or updated, and the list shows names only.
    lib.lock_encryption().unwrap();
    assert!(make_view(&a, &note, ViewKind::KeyPoints).is_err());
    assert!(make_view(&a, &note, ViewKind::Overview).is_err());
    let locked = a.views_of(&note).unwrap();
    assert_eq!(locked.len(), 1);
    assert_eq!(locked[0].name, "Key points");
    assert!(locked[0].view.is_empty());
    assert!(!readable_anywhere(dir.path(), SECRET));
    assert!(!readable_anywhere(data.path(), SECRET));
}

/// AUD-23: views made before a note was encrypted are encrypted with it,
/// and decrypted with it again.
#[test]
fn views_follow_their_note_in_and_out_of_encryption() {
    use crate::ai::ViewKind;
    set_work_factor_for_test(10);
    let (dir, _data, lib) = shared_with_note();
    let a = assistant(&lib);
    let view = make_view(&a, "Private/Diary.md", ViewKind::Overview).unwrap();
    assert_eq!(view, "Private/Diary.views/Overview.md");
    lib.set_up_encryption(PASSWORD, false).unwrap();
    let note = lib.encrypt_item("Private/Diary.md").unwrap().path;
    assert!(lib.item("Private/Diary.views/Overview.md.age").is_ok());
    assert!(lib.item("Private/Diary.views/Overview.md").is_err());
    assert_eq!(a.views_of(&note).unwrap()[0].view, "overview");
    lib.checkpoint_note(&note).ok();
    assert!(!readable_anywhere(&dir.path().join("Private"), SECRET));
    lib.decrypt_item(&note).unwrap();
    assert!(lib.item("Private/Diary.views/Overview.md").is_ok());
    assert!(!lib.in_encrypted_folder("Private/Diary.views"));
}

/// EN-1: a stored encryption setting that can't be read is never "not set up".
#[test]
fn an_unreadable_setting_is_never_not_set_up() {
    for bad in [
        "{damaged",
        r#"{"v":2,"recipient":"age1x"}"#,
        r#"{"v":1,"recipient":""}"#,
        "",
        "  ",
    ] {
        let d = Device::new();
        d.lib.set_setting(SETTING, bad).unwrap();
        assert_eq!(d.lib.setting(SETTING).unwrap().as_deref(), Some(bad));
        assert!(matches!(
            d.lib.set_up_encryption(PASSWORD, false),
            Err(Error::EncryptionSettingUnreadable)
        ));
        assert!(matches!(
            d.lib.encryption_status(),
            Err(Error::EncryptionSettingUnreadable)
        ));
        assert!(matches!(
            d.lib.backup_keys(),
            Err(Error::EncryptionSettingUnreadable)
        ));
        // Never rewritten.
        assert_eq!(d.lib.setting(SETTING).unwrap().as_deref(), Some(bad));
    }
    // Nothing stored still means "not set up".
    let d = Device::new();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
}

/// EN-1: after a good read, the last known folders decide, and plain notes still save.
#[test]
fn after_a_good_read_an_unreadable_setting_keeps_folders_encrypted() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private").unwrap();
    // An encrypted folder that's still empty: only the last known list can tell.
    d.lib.create_folder("", "Empty").unwrap();
    d.lib.encrypt_item("Empty").unwrap();
    d.lib.set_setting(SETTING, "{damaged").unwrap();
    d.lib.load_encryption().unwrap();
    let first = d.lib.create_note("Empty", "First").unwrap();
    assert!(is_encrypted_path(&first.path), "{}", first.path);
    let inside = d.lib.create_note("Private", "Later").unwrap();
    assert!(is_encrypted_path(&inside.path), "{}", inside.path);
    let outside = d.lib.create_note("", "Shopping").unwrap();
    assert!(!is_encrypted_path(&outside.path));
}

/// EN-1: with no good read, a note is refused only where encryption may apply, and others save.
#[test]
fn without_a_good_read_only_folders_that_may_be_encrypted_refuse() {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    {
        let lib = open(dir.path(), data.path());
        lib.create_folder("", "Private").unwrap();
        let diary = lib.create_note("Private", "Diary").unwrap();
        let sibling = lib.create_note("Private", "Sibling").unwrap();
        assert!(lib.system_search_item(&sibling.path).is_some());
        lib.set_up_encryption(PASSWORD, false).unwrap();
        lib.encrypt_item(&diary.path).unwrap();
        lib.set_setting(SETTING, "{damaged").unwrap();
    }
    // Another start: the setting was never read in this process.
    let lib = open(dir.path(), data.path());
    assert!(matches!(
        lib.create_note("Private", "Later"),
        Err(Error::Locked)
    ));
    assert!(!files(&dir.path().join("Private")).iter().any(|p| {
        p.file_name()
            .is_some_and(|n| n.to_string_lossy() == "Later.md")
    }));
    let outside = lib.create_note("", "Shopping").unwrap();
    assert!(!is_encrypted_path(&outside.path));
    // The folder shows as encrypted, and the device's search gets nothing from it (1042-1, 1042-2).
    assert!(lib.item("Private").unwrap().encrypted);
    assert!(matches!(
        lib.system_search_items(),
        Err(Error::EncryptionSettingUnreadable)
    ));
    assert!(lib.system_search_item("Private/Sibling.md").is_none());
    assert!(lib.system_search_item("Shopping.md").is_some());
}

/// EN-1: an unlocked library still runs its auto-lock check with an unreadable setting, at the default time.
#[test]
fn an_unreadable_setting_still_runs_the_auto_lock() {
    let d = Device::new();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    assert!(d.lib.log().vault().is_unlocked());
    d.lib.set_setting(SETTING, "{damaged").unwrap();
    d.lib.load_encryption().unwrap();
    assert!(matches!(d.lib.lock_encryption_if_idle(true), Ok(false)));
    let vault = d.lib.log().vault();
    assert!(vault.is_unlocked());
    let timeout = std::time::Duration::from_secs(u64::from(DEFAULT_AUTO_LOCK) * 60);
    *vault.last_used.lock().unwrap() = Instant::now() - timeout;
    assert!(matches!(d.lib.lock_encryption_if_idle(true), Ok(true)));
    assert!(!vault.is_unlocked());
}

/// EN-1: a folder whose encrypted notes are only in a subfolder may still be encrypted, with no good read.
#[test]
fn sealed_notes_in_a_subfolder_count_for_the_folder_above() {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    {
        let lib = open(dir.path(), data.path());
        lib.create_folder("", "Private").unwrap();
        lib.create_folder("Private", "Old").unwrap();
        lib.create_note("Private/Old", "Diary").unwrap();
        lib.set_up_encryption(PASSWORD, false).unwrap();
        lib.encrypt_item("Private").unwrap();
        lib.set_setting(SETTING, "{damaged").unwrap();
    }
    let lib = open(dir.path(), data.path());
    assert!(lib.create_note("Private", "Later").is_err());
    assert!(!files(&dir.path().join("Private")).iter().any(|p| {
        p.file_name()
            .is_some_and(|n| n.to_string_lossy() == "Later.md")
    }));
    assert!(lib.item("Private").unwrap().encrypted);
}

/// EN-1: a sealed notebook also indicates that the folder above it may be encrypted.
#[test]
fn a_sealed_notebook_counts_as_folder_encryption_evidence() {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    {
        let lib = open(dir.path(), data.path());
        lib.create_folder("", "Private").unwrap();
        let book = lib.create_notebook_in("Private", "Lab").unwrap();
        lib.set_up_encryption(PASSWORD, false).unwrap();
        lib.encrypt_item(&book.path).unwrap();
        lib.set_setting(SETTING, "{damaged").unwrap();
    }
    let lib = open(dir.path(), data.path());
    assert!(matches!(
        lib.create_note("Private", "Later"),
        Err(Error::Locked)
    ));
    assert!(lib.item("Private").unwrap().encrypted);
    assert!(!dir.path().join("Private/Later.md").exists());
    assert!(dir.path().join("Private/Lab.ink/book.json.age").is_file());
}

/// EN-1: with no good read, a note another device moved to `.md.age` isn't left plain without an error.
#[test]
fn without_a_good_read_a_note_switched_to_encrypted_is_refused() {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    {
        let lib = open(dir.path(), data.path());
        lib.set_up_encryption(PASSWORD, false).unwrap();
        lib.set_setting(SETTING, "{damaged").unwrap();
    }
    let lib = open(dir.path(), data.path());
    assert!(lib.log().vault().folders_unknown());
    let source = dir.path().join("Moved.md");
    std::fs::write(&source, SECRET).unwrap();
    assert!(matches!(
        lib.move_on_disk("Moved.md", "Moved.md.age"),
        Err(Error::EncryptionSettingUnreadable)
    ));
    assert_eq!(std::fs::read_to_string(&source).unwrap(), SECRET);
    assert!(!dir.path().join("Moved.md.age").exists());
}

#[test]
fn late_sync_notebook_files_protect_the_folder() {
    let (a, notebook, _) = with_notebook();
    let rel = "Private/Lab.ink";
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    a.lib.encrypt_item(rel).unwrap();

    let mirror = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    {
        let b = open_cloud(mirror.path(), data.path(), "d-b");
        b.set_setting(SETTING, "{damaged").unwrap();
    }
    let b = open_cloud(mirror.path(), data.path(), "d-b");
    assert!(b.encrypted_folders_unknown());
    let manifest = crate::crdt::outgoing_state(a.lib.log(), crate::manifest::MANIFEST_DOC).unwrap();
    b.apply_remote_batch(&manifest).unwrap();
    let book_doc = crate::doc::notebook::book_doc_id(&notebook);
    let sealed_book = mirror.path().join(rel).join("book.json.age");
    assert!(!sealed_book.exists());
    assert!(!b.in_encrypted_folder("Private"));
    assert!(matches!(
        b.log().protection(&book_doc, true).unwrap(),
        crate::crdt::log::Protection::Plain
    ));

    // The provider catches up with the notebook files, with no new manifest or settings records.
    for source in files(&a.root().join(rel)) {
        let target = mirror.path().join(source.strip_prefix(a.root()).unwrap());
        std::fs::create_dir_all(target.parent().unwrap()).unwrap();
        std::fs::copy(source, target).unwrap();
    }
    b.rescan().unwrap();

    assert!(b.encrypted_folders_unknown());
    assert!(sealed_book.is_file());
    assert!(plain_files(&mirror.path().join(rel)).is_empty());
    assert!(matches!(
        b.log().protection(&book_doc, true).unwrap(),
        crate::crdt::log::Protection::Sealed
    ));
    assert!(b.item("Private").unwrap().encrypted);
    assert!(matches!(
        b.create_note("Private", "Later"),
        Err(Error::Locked)
    ));
    assert!(!mirror.path().join("Private/Later.md").exists());
    assert!(b.create_note("", "Outside").is_ok());
}

#[test]
fn late_sync_refused_rename_keeps_the_occupied_destination() {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let id = {
        let lib = open(dir.path(), data.path());
        let item = lib.create_note("", "Moved").unwrap();
        lib.set_setting(SETTING, "{damaged").unwrap();
        lib.item_id(&item.path).unwrap()
    };
    let lib = open(dir.path(), data.path());
    assert!(lib.encrypted_folders_unknown());
    let source = dir.path().join("Moved.md");
    let original = std::fs::read(&source).unwrap();
    let target = dir.path().join("Moved.md.age");
    let occupant = b"An existing destination";
    std::fs::write(&target, occupant).unwrap();

    let _guard = lib.lock_tree();
    lib.manifest
        .set_name(&id, "Moved.md.age", crate::crdt::origin::LOCAL_UI);
    lib.commit_manifest().unwrap();
    assert!(matches!(
        lib.apply_tree(&HashSet::new()),
        Err(Error::EncryptionSettingUnreadable)
    ));

    assert_eq!(std::fs::read(&source).unwrap(), original);
    assert_eq!(std::fs::read(&target).unwrap(), occupant);
    assert!(std::fs::read_dir(dir.path()).unwrap().all(|entry| {
        !entry
            .unwrap()
            .file_name()
            .to_string_lossy()
            .ends_with(".inkstead-aside")
    }));
}

#[test]
fn unreadable_sync_after_absent_setting_protects_the_folder_and_rename() {
    let a = with_note();
    let b = Device::new();
    assert!(b.lib.setting(SETTING).unwrap().is_none());
    let source = b.lib.create_note("", "Moved").unwrap();
    let source_path = b.root().join(&source.path);
    let original = std::fs::read(&source_path).unwrap();

    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    a.lib.encrypt_item("Private").unwrap();
    a.lib.set_setting(SETTING, "{damaged").unwrap();
    sync(&a.lib, &b.lib);

    assert!(matches!(
        b.lib.create_note("Private", "Later"),
        Err(Error::Locked)
    ));
    assert!(!b.root().join("Private/Later.md").exists());
    assert!(matches!(
        b.lib.move_on_disk(&source.path, "Moved.md.age"),
        Err(Error::EncryptionSettingUnreadable)
    ));
    assert_eq!(std::fs::read(&source_path).unwrap(), original);
    assert!(!b.root().join("Moved.md.age").exists());
}

#[test]
fn unreadable_sync_keeps_known_folders_and_protects_new_folders() {
    let a = Device::new();
    let b = Device::new();
    a.lib.create_folder("", "Earlier").unwrap();
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    a.lib.encrypt_item("Earlier").unwrap();
    sync(&a.lib, &b.lib);
    assert!(b.lib.is_encrypted("Earlier").unwrap());
    assert!(!b.lib.encryption_unlocked());

    a.lib.create_folder("", "New").unwrap();
    a.lib.create_note("New", "Diary").unwrap();
    a.lib.encrypt_item("New").unwrap();
    a.lib.set_setting(SETTING, "{damaged").unwrap();
    sync(&a.lib, &b.lib);

    assert!(matches!(
        b.lib.create_note("New", "Later"),
        Err(Error::Locked)
    ));
    assert!(b.lib.item("New").unwrap().encrypted);
    assert!(!b.root().join("New/Later.md").exists());
    assert!(matches!(
        b.lib.create_note("Earlier", "Later"),
        Err(Error::Locked)
    ));
    assert!(matches!(
        b.lib.system_search_items(),
        Err(Error::EncryptionSettingUnreadable)
    ));
    assert!(b.lib.create_note("", "Outside").is_ok());
}

#[test]
fn unreadable_sync_protects_the_folder_before_notebook_files_exist() {
    let (a, notebook, _) = with_notebook();
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    a.lib.encrypt_item("Private").unwrap();
    a.lib.set_setting(SETTING, "{damaged").unwrap();
    let book_doc = crate::doc::notebook::book_doc_id(&notebook);
    let manifest = crate::crdt::outgoing_state(a.lib.log(), crate::manifest::MANIFEST_DOC).unwrap();
    let settings = crate::crdt::outgoing_state(a.lib.log(), crate::penbox::SETTINGS_DOC).unwrap();

    // A sealing mark or a sealed record can be the first evidence to arrive.
    for evidence in [marks::MARKS_DOC, book_doc.as_str()] {
        let b = Device::new();
        assert!(!b.lib.is_cloud_folder());
        b.lib.apply_remote_batch(&settings).unwrap();
        assert!(matches!(
            b.lib.encryption_setting(),
            Err(Error::EncryptionSettingUnreadable)
        ));
        assert!(!b.lib.encryption_unlocked());
        b.lib.apply_remote_batch(&manifest).unwrap();
        assert!(!b.lib.in_encrypted_folder("Private"));

        let updates = crate::crdt::outgoing_state(a.lib.log(), evidence).unwrap();
        assert!(!updates.is_empty());
        b.lib.apply_remote_batch(&updates).unwrap();
        assert!(matches!(
            b.lib.log().protection(&book_doc, true).unwrap(),
            crate::crdt::log::Protection::Sealed
        ));
        assert!(!b.root().join("Private/Lab.ink").exists());
        assert!(
            matches!(b.lib.create_note("Private", "Later"), Err(Error::Locked)),
            "protection from {evidence}"
        );
        assert!(!b.root().join("Private/Later.md").exists());
    }
}

#[test]
fn unreadable_setting_mixed_folder_does_not_ratchet_or_seal_plain_notebook_after_good_read() {
    let a = Device::new();
    let b = Device::new();
    a.lib.create_folder("", "Mixed").unwrap();
    let diary = a.lib.create_note("Mixed", "Diary").unwrap();
    let note = a.lib.open_note(&diary.path).unwrap();
    note.set_text(&format!("# Diary\n\n{SECRET}\n"));
    note.save().unwrap();
    drop(note);
    let plain_item = a.lib.create_notebook_in("Mixed", "Plain").unwrap();
    let plain_id = crate::NotebookId::parse(plain_item.notebook_id.as_deref().unwrap()).unwrap();
    let plain_doc = crate::doc::notebook::book_doc_id(&plain_id);
    {
        let book = a.lib.open_notebook(&plain_id).unwrap();
        book.set_title(&format!("Plain {INK_SECRET}"));
        book.save().unwrap();
    }

    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    // Encrypt only the note inside Mixed, not the folder or the plain notebook.
    a.lib.encrypt_item(&diary.path).unwrap();
    let good_setting = a.lib.setting(SETTING).unwrap().unwrap();
    sync(&a.lib, &b.lib);
    assert!(!b.lib.encryption_unlocked());
    assert!(b.lib.is_encrypted("Mixed/Diary.md.age").unwrap());
    assert!(!b.lib.is_encrypted("Mixed").unwrap());
    assert!(b.root().join("Mixed/Plain.ink/book.json").is_file());

    // Setting becomes unreadable on A and syncs to B, which already had a good read.
    a.lib.set_setting(SETTING, "{damaged").unwrap();
    sync(&a.lib, &b.lib);
    b.lib.rescan().unwrap();
    b.lib.sync_notebook_folders().unwrap();

    // Provisional folder protection still guards new notes in Mixed.
    assert!(b.lib.item("Mixed").unwrap().encrypted);
    assert!(matches!(
        b.lib.create_note("Mixed", "Later"),
        Err(Error::Locked)
    ));
    assert!(!b.root().join("Mixed/Later.md").exists());
    // Plain notebook stays plain on disk and is never ratcheted into sealed_book_keys.
    let plain_dir = b.root().join("Mixed/Plain.ink");
    assert!(plain_dir.join("book.json").is_file());
    assert!(!plain_dir.join("book.json.age").exists());
    assert!(
        !b.lib
            .log()
            .vault()
            .sealed_book_keys()
            .contains(plain_id.as_str())
    );
    assert!(matches!(
        b.lib.log().protection(&plain_doc, true).unwrap(),
        crate::crdt::log::Protection::Plain
    ));
    // Individually encrypted note remains protected.
    let diary_id = b.lib.item_id("Mixed/Diary.md.age").unwrap();
    assert!(matches!(
        b.lib
            .log()
            .protection(&crate::doc::note::note_doc_id(&diary_id), true)
            .unwrap(),
        crate::crdt::log::Protection::Sealed
    ));

    // Restoring the readable setting keeps the plain notebook plain and readable while locked.
    a.lib.set_setting(SETTING, &good_setting).unwrap();
    sync(&a.lib, &b.lib);
    b.lib.rescan().unwrap();
    b.lib.sync_notebook_folders().unwrap();

    assert!(!b.lib.is_encrypted("Mixed").unwrap());
    assert!(plain_dir.join("book.json").is_file());
    assert!(!plain_dir.join("book.json.age").exists());
    assert!(
        !b.lib
            .log()
            .vault()
            .sealed_book_keys()
            .contains(plain_id.as_str())
    );
    assert!(matches!(
        b.lib.log().protection(&plain_doc, true).unwrap(),
        crate::crdt::log::Protection::Plain
    ));
    assert!(b.lib.open_notebook(&plain_id).is_ok());
    assert!(matches!(
        b.lib.open_note("Mixed/Diary.md.age"),
        Err(Error::Locked)
    ));
}

#[test]
fn unreadable_setting_mixed_folder_cold_open_does_not_ratchet_or_seal_plain_notebook() {
    let dir = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let (plain_id, sealed_id, good_setting) = {
        let lib = open(dir.path(), data.path());
        lib.create_folder("", "Mixed").unwrap();
        let diary = lib.create_note("Mixed", "Diary").unwrap();
        let plain = lib.create_notebook_in("Mixed", "Plain").unwrap();
        let plain_id = crate::NotebookId::parse(plain.notebook_id.as_deref().unwrap()).unwrap();
        lib.create_folder("", "SealedDir").unwrap();
        let sealed = lib.create_notebook_in("SealedDir", "Lab").unwrap();
        let sealed_id = crate::NotebookId::parse(sealed.notebook_id.as_deref().unwrap()).unwrap();
        lib.set_up_encryption(PASSWORD, false).unwrap();
        lib.encrypt_item(&diary.path).unwrap();
        lib.encrypt_item(&sealed.path).unwrap();
        let good_setting = lib.setting(SETTING).unwrap().unwrap();
        lib.set_setting(SETTING, "{damaged").unwrap();
        (plain_id, sealed_id, good_setting)
    };

    let lib = open(dir.path(), data.path());
    let plain_doc = crate::doc::notebook::book_doc_id(&plain_id);
    let sealed_doc = crate::doc::notebook::book_doc_id(&sealed_id);
    assert!(lib.encrypted_folders_unknown());
    lib.rescan().unwrap();
    lib.sync_notebook_folders().unwrap();

    // Mixed shows provisional protection, while its plain notebook stays plain and unratcheted.
    assert!(lib.item("Mixed").unwrap().encrypted);
    assert!(matches!(
        lib.create_note("Mixed", "Later"),
        Err(Error::Locked)
    ));
    let plain_dir = dir.path().join("Mixed/Plain.ink");
    assert!(plain_dir.join("book.json").is_file());
    assert!(!plain_dir.join("book.json.age").exists());
    assert!(
        !lib.log()
            .vault()
            .sealed_book_keys()
            .contains(plain_id.as_str())
    );
    assert!(matches!(
        lib.log().protection(&plain_doc, true).unwrap(),
        crate::crdt::log::Protection::Plain
    ));
    // Observed already-sealed notebook remains protected.
    assert!(dir.path().join("SealedDir/Lab.ink/book.json.age").is_file());
    assert!(
        lib.log()
            .vault()
            .sealed_book_keys()
            .contains(sealed_id.as_str())
    );
    assert!(matches!(
        lib.log().protection(&sealed_doc, true).unwrap(),
        crate::crdt::log::Protection::Sealed
    ));

    // Restoring the readable setting keeps Mixed/Plain.ink plain and opens it while locked.
    lib.set_setting(SETTING, &good_setting).unwrap();
    lib.load_encryption().unwrap();
    lib.rescan().unwrap();
    lib.sync_notebook_folders().unwrap();

    assert!(!lib.is_encrypted("Mixed").unwrap());
    assert!(plain_dir.join("book.json").is_file());
    assert!(!plain_dir.join("book.json.age").exists());
    assert!(
        !lib.log()
            .vault()
            .sealed_book_keys()
            .contains(plain_id.as_str())
    );
    assert!(matches!(
        lib.log().protection(&plain_doc, true).unwrap(),
        crate::crdt::log::Protection::Plain
    ));
    assert!(lib.open_notebook(&plain_id).is_ok());
    assert!(matches!(lib.open_notebook(&sealed_id), Err(Error::Locked)));
}

#[test]
fn reconcile_notebook_folders_does_not_seal_known_folders_when_setting_is_unreadable() {
    let a = Device::new();
    let b = Device::new();
    a.lib.create_folder("", "Earlier").unwrap();
    let kept = a.lib.create_notebook_in("Earlier", "Kept").unwrap();
    let kept_id = crate::NotebookId::parse(kept.notebook_id.as_deref().unwrap()).unwrap();
    sync(&a.lib, &b.lib);
    assert!(b.root().join("Earlier/Kept.ink/book.json").is_file());
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    a.lib.encrypt_item("Earlier").unwrap();
    a.lib.lock_notebook("Earlier/Kept.ink").unwrap();
    sync(&a.lib, &b.lib);
    assert!(b.lib.is_encrypted("Earlier").unwrap());
    assert!(!b.lib.encrypted_folders_unknown());
    assert!(b.root().join("Earlier/Kept.ink/book.json.age").is_file());

    // A decrypts Earlier (leaving the locked notebook Kept.ink encrypted) and creates a new plain
    // notebook, then the setting becomes unreadable.
    a.lib.decrypt_item("Earlier").unwrap();
    let fresh = a.lib.create_notebook_in("Earlier", "Fresh").unwrap();
    let fresh_id = crate::NotebookId::parse(fresh.notebook_id.as_deref().unwrap()).unwrap();
    let fresh_doc = crate::doc::notebook::book_doc_id(&fresh_id);
    let restored_setting = a.lib.setting(SETTING).unwrap().unwrap();
    a.lib.set_setting(SETTING, "{damaged").unwrap();
    sync(&a.lib, &b.lib);
    // Bring the fresh notebook's plain files into B as a cloud folder or rescan would, then reconcile.
    let fresh_dir = b.root().join("Earlier/Fresh.ink");
    std::fs::create_dir_all(&fresh_dir).unwrap();
    for file in files(&a.root().join("Earlier/Fresh.ink")) {
        let rel = file.strip_prefix(a.root()).unwrap();
        std::fs::copy(&file, b.root().join(rel)).unwrap();
    }
    b.lib.rescan().unwrap();
    b.lib.sync_notebook_folders().unwrap();

    // Even though Earlier is a known prior folder, unreadable settings must not seal Fresh.ink.
    assert!(fresh_dir.join("book.json").is_file());
    assert!(!fresh_dir.join("book.json.age").exists());
    assert!(
        !b.lib
            .log()
            .vault()
            .sealed_book_keys()
            .contains(fresh_id.as_str())
    );
    // Existing sealed notebook stays protected on disk while setting is unreadable.
    assert!(b.root().join("Earlier/Kept.ink/book.json.age").is_file());
    assert!(
        b.lib
            .log()
            .vault()
            .sealed_book_keys()
            .contains(kept_id.as_str())
    );

    // Once the readable setting arrives, Fresh.ink stays plain and opens while locked,
    // while Kept.ink stays sealed.
    a.lib.set_setting(SETTING, &restored_setting).unwrap();
    sync(&a.lib, &b.lib);
    b.lib.rescan().unwrap();
    b.lib.sync_notebook_folders().unwrap();

    assert!(fresh_dir.join("book.json").is_file());
    assert!(!fresh_dir.join("book.json.age").exists());
    assert!(matches!(
        b.lib.log().protection(&fresh_doc, true).unwrap(),
        crate::crdt::log::Protection::Plain
    ));
    assert!(b.lib.open_notebook(&fresh_id).is_ok());
    assert!(b.root().join("Earlier/Kept.ink/book.json.age").is_file());
    assert!(matches!(b.lib.open_notebook(&kept_id), Err(Error::Locked)));
}

#[test]
fn unreadable_setting_refuses_notebook_arrivals_without_partial_mutations() {
    let d = Device::new();
    let lib = &d.lib;
    lib.create_folder("", "Known").unwrap();
    lib.create_folder("", "Known2").unwrap();
    lib.create_folder("", "Mixed").unwrap();
    lib.create_folder("", "Public").unwrap();
    let trashed_plain = lib.create_notebook_in("Known", "FromTrash").unwrap();
    let trash_entry = lib.trash_item(&trashed_plain.path).unwrap();
    let mixed_diary = lib.create_note("Mixed", "Diary").unwrap();
    let solo = lib.create_notebook_in("", "Solo").unwrap();
    lib.create_folder("", "Bundle").unwrap();
    lib.create_note("Bundle", "PlainNote").unwrap();
    lib.create_folder("Bundle", "Sub").unwrap();
    lib.create_notebook_in("Bundle/Sub", "Nested").unwrap();

    lib.set_up_encryption(PASSWORD, false).unwrap();
    lib.encrypt_item("Known").unwrap();
    lib.encrypt_item("Known2").unwrap();
    lib.encrypt_item(&mixed_diary.path).unwrap();
    let already_sealed = lib.create_notebook_in("Known", "Already").unwrap();
    assert!(already_sealed.encrypted);

    // Damage the setting while still unlocked.
    lib.set_setting(SETTING, "{damaged").unwrap();
    lib.load_encryption().unwrap();
    assert!(lib.encryption_unlocked());
    assert!(lib.in_encrypted_folder("Known"));
    assert!(lib.in_encrypted_folder("Mixed"));
    assert!(!lib.in_encrypted_folder("Public"));

    let snapshot = || {
        let mut disk: Vec<String> = files(d.root())
            .into_iter()
            .filter_map(|p| {
                let rel = p
                    .strip_prefix(d.root())
                    .ok()?
                    .to_string_lossy()
                    .into_owned();
                (!rel.starts_with(".inkstead/")).then_some(rel)
            })
            .collect();
        disk.sort();
        let mut manifest_paths: Vec<String> = lib.tree().paths.values().cloned().collect();
        manifest_paths.sort();
        let records = lib.log().stats().unwrap().own_records;
        let sealed_books = lib.log().vault().sealed_book_keys();
        let trash: Vec<String> = lib
            .list_trash()
            .unwrap()
            .into_iter()
            .map(|e| e.id)
            .collect();
        (disk, manifest_paths, records, sealed_books, trash)
    };

    let sample_json = include_str!("../../tests/fixtures/sample-notebook.json");
    for target in ["Known", "Mixed"] {
        let before = snapshot();
        assert!(
            matches!(
                lib.create_notebook_in(target, "Created"),
                Err(Error::EncryptionSettingUnreadable)
            ),
            "create_notebook_in({target})"
        );
        assert_eq!(
            snapshot(),
            before,
            "create_notebook_in({target}) mutated state"
        );

        assert!(
            matches!(
                lib.move_item(&solo.path, target),
                Err(Error::EncryptionSettingUnreadable)
            ),
            "move_item(Solo, {target})"
        );
        assert_eq!(
            snapshot(),
            before,
            "move_item(Solo, {target}) mutated state"
        );

        assert!(
            matches!(
                lib.move_item("Bundle", target),
                Err(Error::EncryptionSettingUnreadable)
            ),
            "move_item(Bundle, {target})"
        );
        assert_eq!(
            snapshot(),
            before,
            "move_item(Bundle, {target}) mutated state"
        );
        assert!(d.root().join("Bundle/PlainNote.md").is_file());
        assert!(!d.root().join("Bundle/PlainNote.md.age").exists());
        assert!(d.root().join("Bundle/Sub/Nested.ink/book.json").is_file());

        assert!(
            matches!(
                lib.add_sample_notebook(target, sample_json),
                Err(Error::EncryptionSettingUnreadable)
            ),
            "add_sample_notebook({target})"
        );
        assert_eq!(
            snapshot(),
            before,
            "add_sample_notebook({target}) mutated state"
        );
    }

    // Restoring a trashed plain notebook into a protected folder refuses before untrash mutations.
    let before = snapshot();
    assert!(matches!(
        lib.restore_trash(&trash_entry.id),
        Err(Error::EncryptionSettingUnreadable)
    ));
    assert_eq!(snapshot(), before, "restore_trash mutated state");
    assert!(
        lib.trash_dir()
            .join(&trash_entry.id)
            .join("FromTrash.ink/book.json")
            .is_file()
    );

    // Normal operations where allowed still succeed with an unreadable setting.
    let created_public = lib.create_notebook_in("Public", "Allowed").unwrap();
    assert!(!created_public.encrypted);
    assert!(d.root().join("Public/Allowed.ink/book.json").is_file());

    let moved_public = lib.move_item(&solo.path, "Public").unwrap();
    assert_eq!(moved_public.path, "Public/Solo.ink");
    assert!(!moved_public.encrypted);

    let moved_sealed = lib.move_item(&already_sealed.path, "Known2").unwrap();
    assert_eq!(moved_sealed.path, "Known2/Already.ink");
    assert!(moved_sealed.encrypted);

    let note_in_known = lib.create_note("Known", "StillWorks").unwrap();
    assert!(is_encrypted_path(&note_in_known.path));
}

/// E5 (R-03): a notebook missing from the synced list keeps its sealed folder sealed while unlocked, unless someone
/// decrypted it since its last sealing.
#[test]
fn a_notebook_missing_from_the_list_stays_sealed_without_a_mark() {
    let (d, id, _) = with_notebook();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private/Lab.ink").unwrap();
    let dir = d.root().join("Private/Lab.ink");
    assert!(dir.join("book.json.age").is_file());
    let vault = d.lib.log().vault();
    assert!(vault.is_unlocked());
    // The id is missing from the list (a stale or lost setting): the folder stays sealed.
    vault.set_notebooks(HashSet::new());
    d.lib.sync_notebook_folders().unwrap();
    assert!(dir.join("book.json.age").is_file());
    assert!(!readable_anywhere(d.root(), INK_SECRET));
    assert_eq!(
        marks::seal_state(d.lib.log(), id.as_str()),
        marks::SealState::Sealed
    );
}

#[test]
fn notebook_files_that_arrive_without_an_opening_mark_stay_encrypted() {
    let (d, id, _) = with_notebook();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let log = d.lib.log();
    let dir = d.root().join("Private/Lab.ink");
    let sealed_book = dir.join("book.json.age");
    // Only the files arrived. The settings and log carry no notebook protection yet.
    super::files::seal_folder(log.vault(), &dir).unwrap();
    assert!(sealed_book.is_file());
    assert!(plain_files(&dir).is_empty());
    let marks = log.protection_marks().unwrap();
    assert!(!marks.sealed.contains(id.as_str()));
    assert!(!marks.opened.contains_key(id.as_str()));

    d.lib.sync_notebook_folders().unwrap();

    assert!(sealed_book.is_file());
    assert!(plain_files(&dir).is_empty());
}

/// E5: a decryption writes its mark, which allows plain; a later sealing needs a new decryption (E5g-2).
#[test]
fn a_decryption_mark_allows_plain_until_the_next_sealing() {
    let (d, id, _) = with_notebook();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private/Lab.ink").unwrap();
    d.lib.decrypt_item("Private/Lab.ink").unwrap();
    assert_eq!(
        marks::seal_state(d.lib.log(), id.as_str()),
        marks::SealState::Opened
    );
    d.lib.encrypt_item("Private/Lab.ink").unwrap();
    assert_eq!(
        marks::seal_state(d.lib.log(), id.as_str()),
        marks::SealState::Sealed
    );
    // With the earlier decryption's mark still there, a missing id doesn't open it.
    let dir = d.root().join("Private/Lab.ink");
    d.lib.log().vault().set_notebooks(HashSet::new());
    d.lib.sync_notebook_folders().unwrap();
    assert!(dir.join("book.json.age").is_file());
}

/// E5 (R03v3-1): the marks are never sealed, read while locked, and hold no title, path or text.
#[test]
fn the_marks_read_while_locked_and_hold_only_ids() {
    let (d, id, _) = with_notebook();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private/Lab.ink").unwrap();
    d.lib.decrypt_item("Private/Lab.ink").unwrap();
    d.lib.encrypt_item("Private/Lab.ink").unwrap();
    d.lib.decrypt_item("Private/Lab.ink").unwrap();
    let vault = d.lib.log().vault();
    assert!(!vault.is_sealed(marks::MARKS_DOC));
    d.lib.lock_encryption().unwrap();
    assert_eq!(
        marks::seal_state(d.lib.log(), id.as_str()),
        marks::SealState::Opened
    );
    // Only the notebook's id and the generations: no title, path or text.
    let doc = crate::crdt::load_plain(d.lib.log(), marks::MARKS_DOC)
        .unwrap()
        .unwrap();
    let text = {
        use yrs::{Map, Transact};
        let map = doc.get_or_insert_map("marks");
        let txn = doc.transact();
        map.keys(&txn)
            .map(str::to_owned)
            .collect::<Vec<_>>()
            .join("\n")
    };
    assert!(text.contains(id.as_str()), "{text}");
    for word in ["Lab", "Private", INK_SECRET] {
        assert!(!text.contains(word), "{word} in {text}");
    }
}

/// E5 (design test 1): a sealed note record whose id is missing from the sealed set stays sealed on compaction and
/// reseal, and nothing readable is left in the log.
#[test]
fn a_sealed_record_outside_the_sealed_set_stays_sealed() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    let id = d.lib.item_id(&item.path).unwrap();
    assert!(!readable_anywhere(d.root(), SECRET));
    // The id goes missing from the set (a stale tree): no mark proves a decryption.
    let vault = d.lib.log().vault();
    vault.remove_sealed(id.as_str());
    assert!(!d.lib.log().needs_reseal().unwrap());
    d.lib.log().reseal(&HashSet::new()).unwrap();
    assert!(!readable_anywhere(d.root(), SECRET));
    assert!(!readable_anywhere(d._data.path(), SECRET));
}

/// E5: a deliberate decryption writes its mark, so its records become plain again on reseal.
#[test]
fn a_decrypted_note_becomes_plain_in_the_log() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private/Diary.md").unwrap();
    d.lib.decrypt_item("Private/Diary.md.age").unwrap();
    let log_dir = d.root().join(crate::library::INKSTEAD_DIR);
    d.lib.log().reseal(&HashSet::new()).unwrap();
    assert!(!d.lib.log().needs_reseal().unwrap());
    assert!(readable_anywhere(&log_dir, SECRET));
}

/// E5 (design test 4): an update from another device for an encrypted note while locked is never stored plain, and
/// is in the note's records after the unlock.
#[test]
fn a_remote_update_while_locked_is_never_stored_plain() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    let id = d.lib.item_id(&item.path).unwrap();
    let doc_id = format!("md:{}", id.as_str());
    d.lib.lock_encryption().unwrap();
    let update = {
        use yrs::{GetString, Text, Transact};
        let doc = crate::crdt::new_doc();
        let text = doc.get_or_insert_text("remote");
        let mut txn = doc.transact_mut();
        text.insert(&mut txn, 0, "CANARY-REMOTE-UPDATE");
        assert_eq!(text.get_string(&txn), "CANARY-REMOTE-UPDATE");
        txn.encode_update_v1()
    };
    d.lib.log().append_remote(&doc_id, &update).unwrap();
    assert!(!readable_anywhere(d.root(), "CANARY-REMOTE-UPDATE"));
    assert!(!readable_anywhere(d._data.path(), "CANARY-REMOTE-UPDATE"));
    // After the unlock it's in the log, sealed, and the kept copy is gone.
    d.lib.unlock_encryption(PASSWORD).unwrap();
    assert!(!readable_anywhere(d.root(), "CANARY-REMOTE-UPDATE"));
    let records = d.lib.log().read_doc(&doc_id).unwrap();
    assert!(
        records.iter().any(|r| contains(r, b"CANARY-REMOTE-UPDATE")),
        "the update is in the note's records"
    );
    assert_eq!(d.lib.log().seal_locked_updates().sealed, 0);
}

/// E5 (design test 5): locked, a note with sealed records whose id is missing from the sealed set reads as locked,
/// never as a partial note.
#[test]
fn an_unproven_note_reads_as_locked_while_locked() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    let id = d.lib.item_id(&item.path).unwrap();
    let doc_id = format!("md:{}", id.as_str());
    d.lib.lock_encryption().unwrap();
    d.lib.log().vault().remove_sealed(id.as_str());
    assert!(matches!(d.lib.log().read_doc(&doc_id), Err(Error::Locked)));
}

/// E5 (design test 5, sending): unlocked, a note with sealed records whose id is missing from the sealed set is sent
/// only as its sealed records, never as plain state.
#[test]
fn an_unproven_note_is_sent_only_sealed() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    let id = d.lib.item_id(&item.path).unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    d.lib.log().vault().remove_sealed(id.as_str());
    assert!(d.lib.log().vault().is_unlocked());
    let out = crate::crdt::outgoing_state(d.lib.log(), &doc).unwrap();
    assert!(!out.is_empty());
    assert!(out.iter().all(|(wire, data)| {
        *wire == format!("{SEALED_PREFIX}{doc}") && !contains(data, SECRET.as_bytes())
    }));
}

/// A Yrs update holding `word`.
fn update_with(word: &str) -> Vec<u8> {
    use yrs::{Text, Transact};
    let doc = crate::crdt::new_doc();
    let text = doc.get_or_insert_text("t");
    let mut txn = doc.transact_mut();
    text.insert(&mut txn, 0, word);
    txn.encode_update_v1()
}

/// E5 (step 4, MUST 1): a note with sealed records whose id is missing from the sealed set is never written plain:
/// locked, another device's update is kept encrypted and a local one is refused; unlocked, a local one is sealed.
#[test]
fn an_unknown_note_is_never_written_plain() {
    use crate::crdt::log::RecordKind;
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    let id = d.lib.item_id(&item.path).unwrap();
    let doc_id = format!("md:{}", id.as_str());
    let log = d.lib.log();
    // Unlocked, unknown: a local record is sealed.
    log.vault().remove_sealed(id.as_str());
    log.append(
        RecordKind::Update,
        &doc_id,
        &update_with("CANARY-UNKNOWN-LOCAL"),
    )
    .unwrap();
    assert!(!readable_anywhere(d.root(), "CANARY-UNKNOWN-LOCAL"));
    // Locked, unknown: another device's update is kept encrypted, and a local one is refused.
    d.lib.lock_encryption().unwrap();
    log.vault().remove_sealed(id.as_str());
    log.append_remote(&doc_id, &update_with("CANARY-UNKNOWN-REMOTE"))
        .unwrap();
    assert!(matches!(
        log.append(
            RecordKind::Update,
            &doc_id,
            &update_with("CANARY-UNKNOWN-LOCKED")
        ),
        Err(Error::Locked)
    ));
    for word in ["CANARY-UNKNOWN-REMOTE", "CANARY-UNKNOWN-LOCKED"] {
        assert!(!readable_anywhere(d.root(), word), "{word}");
        assert!(!readable_anywhere(d._data.path(), word), "{word}");
    }
}

/// E5 (step 4, MUST 2): one damaged kept update never makes an unlock fail; the others still go in, and the damaged
/// one stays.
#[test]
fn a_damaged_kept_update_never_blocks_the_unlock() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    let id = d.lib.item_id(&item.path).unwrap();
    let doc_id = format!("md:{}", id.as_str());
    d.lib.lock_encryption().unwrap();
    d.lib
        .log()
        .append_remote(&doc_id, &update_with("CANARY-KEPT-GOOD"))
        .unwrap();
    let kept: Vec<std::path::PathBuf> = files(d.root())
        .into_iter()
        .filter(|p| p.to_string_lossy().contains("locked-updates"))
        .collect();
    assert_eq!(kept.len(), 1);
    // A damaged one, sorted first.
    let damaged = kept[0].with_file_name("0000000000000000-00000000.age");
    std::fs::write(&damaged, b"not an age file").unwrap();
    d.lib.unlock_encryption(PASSWORD).unwrap();
    assert!(damaged.is_file());
    assert!(!kept[0].exists());
    let records = d.lib.log().read_doc(&doc_id).unwrap();
    assert!(records.iter().any(|r| contains(r, b"CANARY-KEPT-GOOD")));
    assert_eq!(
        d.lib.log().seal_locked_updates(),
        crate::crdt::log::LockedUpdates { sealed: 0, kept: 1 }
    );
}

/// E5: a decryption that fails leaves no mark, so devices that miss the id keep the item sealed; one that works is
/// marked.
#[test]
fn a_failed_decryption_leaves_no_mark() {
    let d = with_note();
    let log = d.lib.log();
    let failed: Result<()> = marks::opened_after(log, &["n-failed"], || {
        Err(Error::InvalidArgument("CANARY decryption failed".into()))
    });
    assert!(failed.is_err());
    assert_eq!(marks::seal_state(log, "n-failed"), marks::SealState::Sealed);
    marks::opened_after(log, &["n-worked"], || Ok(())).unwrap();
    assert_eq!(marks::seal_state(log, "n-worked"), marks::SealState::Opened);
}

/// E5 (design tests 3 and 6): a decryption on one device while another changes the encryption setting: after both
/// sync, the mark is on both, and the second device's log of that note becomes plain. Without the mark, it would
/// stay sealed there.
#[test]
fn a_decryption_mark_survives_a_setting_change_and_reaches_the_other_device() {
    let a = with_note();
    let b = Device::new();
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = a.lib.encrypt_item("Private/Diary.md").unwrap();
    let id = a.lib.item_id(&item.path).unwrap();
    sync(&a.lib, &b.lib);
    b.lib.unlock_encryption(PASSWORD).unwrap();
    assert!(!readable_anywhere(b.root(), SECRET));
    // At the same time: A decrypts the note, B changes the auto-lock time.
    a.lib.decrypt_item("Private/Diary.md.age").unwrap();
    b.lib.set_encryption_auto_lock(15).unwrap();
    sync(&a.lib, &b.lib);
    sync(&b.lib, &a.lib);
    for lib in [&a.lib, &b.lib] {
        assert_eq!(
            marks::seal_state(lib.log(), id.as_str()),
            marks::SealState::Opened
        );
    }
    // B, at its next unlock, makes its own records of the note plain: the mark proves the decryption.
    b.lib.lock_encryption().unwrap();
    b.lib.unlock_encryption(PASSWORD).unwrap();
    assert!(!b.lib.log().needs_reseal().unwrap());
    assert!(readable_anywhere(
        &b.root().join(crate::library::INKSTEAD_DIR),
        SECRET
    ));
}

/// E5 (design test 7, stored updates): a kept update whose file can't be removed after it went in stays, the unlock
/// still works, and the next unlock appends it again without harm.
#[cfg(unix)]
#[test]
fn a_kept_update_that_cannot_be_removed_goes_in_again_without_harm() {
    use std::os::unix::fs::PermissionsExt;
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    let id = d.lib.item_id(&item.path).unwrap();
    let doc_id = format!("md:{}", id.as_str());
    d.lib.lock_encryption().unwrap();
    d.lib
        .log()
        .append_remote(&doc_id, &update_with("CANARY-KEPT-TWICE"))
        .unwrap();
    let kept = files(d.root())
        .into_iter()
        .find(|p| p.to_string_lossy().contains("locked-updates"))
        .unwrap();
    let dir = kept.parent().unwrap().to_owned();
    std::fs::set_permissions(&dir, std::fs::Permissions::from_mode(0o555)).unwrap();
    if std::fs::File::create(dir.join("probe")).is_ok() {
        eprintln!(
            "SKIPPED (doesn't count): {} stays writable for this user.",
            dir.display()
        );
        return;
    }
    d.lib.unlock_encryption(PASSWORD).unwrap();
    // It went in although its file couldn't be removed, and the file stays.
    assert!(kept.is_file());
    let first = d.lib.log().read_doc(&doc_id).unwrap();
    std::fs::set_permissions(&dir, std::fs::Permissions::from_mode(0o755)).unwrap();
    assert!(first.iter().any(|r| contains(r, b"CANARY-KEPT-TWICE")));
    d.lib.lock_encryption().unwrap();
    d.lib.unlock_encryption(PASSWORD).unwrap();
    assert!(!kept.exists());
    let records = d.lib.log().read_doc(&doc_id).unwrap();
    assert!(records.iter().any(|r| contains(r, b"CANARY-KEPT-TWICE")));
    assert!(!readable_anywhere(d.root(), "CANARY-KEPT-TWICE"));
}

/// E5: a decryption whose mark wasn't saved is finished by decrypting again, which writes the mark; but a sealing that
/// arrived since (another device) makes the retry wait.
#[test]
fn decrypting_again_writes_a_missing_mark() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    let id = d.lib.item_id(&item.path).unwrap();
    marks::FAIL_NEXT_OPENED
        .lock()
        .unwrap()
        .push(id.as_str().to_owned());
    assert!(d.lib.decrypt_item(&item.path).is_err());
    let doc = crate::doc::note::note_doc_id(&id);
    assert!(d.lib.log().stays_sealed(&doc).unwrap());
    d.lib.decrypt_item("Private/Diary.md").unwrap();
    assert_eq!(
        marks::seal_state(d.lib.log(), id.as_str()),
        marks::SealState::Opened
    );
}

/// E5 (independent should, the lag): a retry never covers a sealing that arrived after the decryption here.
#[test]
fn a_retry_waits_for_a_sealing_that_arrived_since() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    let id = d.lib.item_id(&item.path).unwrap();
    marks::FAIL_NEXT_OPENED
        .lock()
        .unwrap()
        .push(id.as_str().to_owned());
    assert!(d.lib.decrypt_item(&item.path).is_err());
    // Another device seals it; its rename hasn't arrived.
    marks::mark_sealed(d.lib.log(), &[id.as_str()]).unwrap();
    assert!(d.lib.decrypt_item("Private/Diary.md").is_err());
    assert_eq!(
        marks::seal_state(d.lib.log(), id.as_str()),
        marks::SealState::Sealed
    );
}

/// E5 (independent MUST 1): when a decrypted note's mark can't be saved, nothing plain is queued for sending; decrypting
/// it again writes the mark and queues it then.
#[test]
fn nothing_plain_is_sent_before_the_mark_is_saved() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    let id = d.lib.item_id(&item.path).unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    d.lib
        .hub
        .outbox_on
        .store(true, std::sync::atomic::Ordering::SeqCst);
    d.lib.cache.clear_outbox().unwrap();
    marks::FAIL_NEXT_OPENED
        .lock()
        .unwrap()
        .push(id.as_str().to_owned());
    assert!(d.lib.decrypt_item(&item.path).is_err());
    let plain_queued = |lib: &Library| {
        lib.cache
            .outbox(1000)
            .unwrap()
            .iter()
            .any(|e| e.doc == doc && contains(&e.data, SECRET.as_bytes()))
    };
    assert!(!plain_queued(&d.lib));
    // The retry writes the mark, and only then is the plain state queued.
    d.lib.decrypt_item("Private/Diary.md").unwrap();
    assert_eq!(
        marks::seal_state(d.lib.log(), id.as_str()),
        marks::SealState::Opened
    );
    assert!(plain_queued(&d.lib));
}

/// E5 (independent MUST 2): locked, another device's update for a note with sealed records whose id is missing from
/// the sealed set goes through the whole batch without being used plain, and the batch doesn't fail.
#[test]
fn a_locked_batch_never_uses_an_unknown_note_plain() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    let id = d.lib.item_id(&item.path).unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    d.lib.lock_encryption().unwrap();
    d.lib.log().vault().remove_sealed(id.as_str());
    d.lib
        .apply_remote_batch(&[(doc.clone(), update_with("CANARY-BATCH-LOCKED"))])
        .unwrap();
    assert!(!readable_anywhere(d.root(), "CANARY-BATCH-LOCKED"));
    assert!(!readable_anywhere(d._data.path(), "CANARY-BATCH-LOCKED"));
    // It waits for the next unlock.
    assert!(d.lib.log().vault().take_pending().contains(&doc));
}

#[test]
fn a_sealing_mark_protects_a_note_before_its_rename_and_ciphertext() {
    let a = with_note();
    let b = Device::new();
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    let id = a.lib.item_id("Private/Diary.md").unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    marks::mark_sealed(b.lib.log(), &[id.as_str()]).unwrap();
    let mark = crate::crdt::stored_state(b.lib.log(), marks::MARKS_DOC)
        .unwrap()
        .unwrap();
    a.lib.lock_encryption().unwrap();
    a.lib
        .apply_remote_batch(&[(marks::MARKS_DOC.to_owned(), mark)])
        .unwrap();
    let log = a.lib.log();
    assert_eq!(a.lib.item_id("Private/Diary.md"), Some(id));
    assert!(!log.vault().is_sealed(&doc));
    assert!(log.sealed_records(&doc).unwrap().is_empty());

    let canary = "CANARY-AFTER-MARK-BEFORE-RENAME";
    a.lib
        .apply_remote_batch(&[(doc.clone(), update_with(canary))])
        .unwrap();
    assert!(!readable_anywhere(log.root(), canary));
    assert!(matches!(
        log.append(
            crate::crdt::log::RecordKind::Update,
            &doc,
            &update_with("local edit before the rename")
        ),
        Err(Error::Locked)
    ));
    assert!(log.vault().take_pending().contains(&doc));
}

#[test]
fn an_unproven_note_defers_plain_edits_before_its_manifest_rename() {
    use crate::crdt::log::RecordKind;

    let a = with_note();
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    let id = a.lib.item_id("Private/Diary.md").unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    let log = a.lib.log();
    let sealed = log
        .vault()
        .seal(
            &doc,
            RecordKind::Update as u8,
            &update_with("sealed elsewhere"),
        )
        .unwrap();
    log.append_sealed(&doc, &sealed).unwrap();
    a.lib.lock_encryption().unwrap();
    assert_eq!(a.lib.item_id("Private/Diary.md"), Some(id));
    assert!(!log.vault().is_sealed(&doc));
    assert!(!a.lib.in_encrypted_folder("Private/Diary.md"));
    let canary = "CANARY-AFTER-CIPHERTEXT-BEFORE-RENAME";
    a.lib
        .apply_remote_batch(&[(doc.clone(), update_with(canary))])
        .unwrap();
    assert!(!readable_anywhere(log.root(), canary));
    assert!(log.vault().take_pending().contains(&doc));
}

/// E5 (independent should 4): a sealing that an opening didn't see always wins, also one made on another device at
/// the same time; an opening that saw every sealing opens.
#[test]
fn a_sealing_wins_over_an_opening_that_never_saw_it() {
    let a = Device::new();
    let b = Device::new();
    let item = "n-shared-item";
    let state = |lib: &Library| marks::seal_state(lib.log(), item);
    marks::mark_sealed(a.lib.log(), &[item]).unwrap();
    sync(&a.lib, &b.lib);
    // A opens, seals and opens again; B, which saw none of that, seals.
    marks::mark_opened(a.lib.log(), &[item]).unwrap();
    marks::mark_sealed(a.lib.log(), &[item]).unwrap();
    marks::mark_opened(a.lib.log(), &[item]).unwrap();
    assert_eq!(state(&a.lib), marks::SealState::Opened);
    marks::mark_sealed(b.lib.log(), &[item]).unwrap();
    sync(&a.lib, &b.lib);
    sync(&b.lib, &a.lib);
    assert_eq!(state(&a.lib), marks::SealState::Sealed);
    assert_eq!(state(&b.lib), marks::SealState::Sealed);
    // An opening that has seen B's sealing opens again.
    marks::mark_opened(a.lib.log(), &[item]).unwrap();
    sync(&a.lib, &b.lib);
    assert_eq!(state(&a.lib), marks::SealState::Opened);
    assert_eq!(state(&b.lib), marks::SealState::Opened);
}

/// E5 (independent should 5): a peer's sealed record survives local decryption. When a new sealing invalidates
/// the opening, the local plain records need to be sealed again.
#[test]
fn a_plain_record_of_an_unproven_note_needs_a_reseal() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    let id = d.lib.item_id(&item.path).unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    let log = d.lib.log();
    let peer = crate::crdt::log::CrdtLog::new(
        log.root().to_owned(),
        crate::DeviceId::parse("d-peer").unwrap(),
    );
    let sealed = log
        .vault()
        .seal(
            &doc,
            crate::crdt::log::RecordKind::Update as u8,
            &update_with("peer edit before decryption"),
        )
        .unwrap();
    peer.append_sealed(&doc, &sealed).unwrap();
    d.lib.decrypt_item(&item.path).unwrap();
    assert_eq!(log.sealed_records(&doc).unwrap(), vec![sealed]);
    assert!(!log.stays_sealed(&doc).unwrap());
    // Plain edits after the decryption.
    let note = d.lib.open_note("Private/Diary.md").unwrap();
    let end = note.text().encode_utf16().count() as u32;
    note.replace(end, 0, "CANARY-AFTER-DECRYPT\n").unwrap();
    note.save().unwrap();
    drop(note);
    // A sealing the opening never saw invalidates the opening for the peer record.
    marks::mark_sealed(d.lib.log(), &[id.as_str()]).unwrap();
    assert!(log.stays_sealed(&doc).unwrap());
    assert!(d.lib.log().needs_reseal().unwrap());
    d.lib.log().reseal(&HashSet::new()).unwrap();
    assert!(!readable_anywhere(
        &d.root().join(crate::library::INKSTEAD_DIR),
        "CANARY-AFTER-DECRYPT"
    ));
}

/// E5 (MUST 6): a decrypted note read while locked is complete, never only its plain records.
#[test]
fn a_decrypted_note_reads_in_full_while_locked() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    let id = d.lib.item_id(&item.path).unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    d.lib.decrypt_item(&item.path).unwrap();
    d.lib.lock_encryption().unwrap();
    let records = d.lib.log().read_doc(&doc).unwrap();
    assert!(records.iter().any(|r| contains(r, SECRET.as_bytes())));
}

/// E5 (should 7): the cached opened set follows every new mark at once.
#[test]
fn the_cached_marks_follow_every_change() {
    let d = Device::new();
    let log = d.lib.log();
    let item = "n-cached-item";
    assert_eq!(marks::seal_state(log, item), marks::SealState::Sealed);
    marks::mark_opened(log, &[item]).unwrap();
    assert_eq!(marks::seal_state(log, item), marks::SealState::Opened);
    marks::mark_sealed(log, &[item]).unwrap();
    assert_eq!(marks::seal_state(log, item), marks::SealState::Sealed);
    // Read twice with nothing new: the same answer.
    assert_eq!(marks::seal_state(log, item), marks::SealState::Sealed);
}

/// A note encrypted and decrypted as an app before E5 did: no marks and no snapshot.
fn decrypted_before_e5() -> (Device, crate::ids::ItemId, String) {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let id = d.lib.item_id("Private/Diary.md").unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    marks::OLDER_APP_ITEMS
        .lock()
        .unwrap()
        .push(id.as_str().to_owned());
    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    d.lib.decrypt_item(&item.path).unwrap();
    marks::OLDER_APP_ITEMS
        .lock()
        .unwrap()
        .retain(|i| i != id.as_str());
    assert!(!marks::has_any_mark(d.lib.log(), id.as_str()));
    (d, id, doc)
}

/// A note decrypted as an app before E5 did, with a plain edit after the decryption: its newest record here is plain.
fn decrypted_and_edited_before_e5() -> (Device, crate::ids::ItemId, String) {
    let (d, id, doc) = decrypted_before_e5();
    d.lib
        .log()
        .append_plain_for_test(&doc, &update_with("an edit after the decryption"))
        .unwrap();
    (d, id, doc)
}

/// E5 (MUST 3): a note decrypted before E5 gets its mark at the first unlock after the update, and then reads
/// normally while locked.
#[test]
fn a_note_decrypted_before_e5_reads_after_the_first_unlock() {
    let (d, id, doc) = decrypted_and_edited_before_e5();
    assert!(d.lib.log().stays_sealed(&doc).unwrap());
    d.lib.cache.remove(super::library::MARKS_MIGRATED).unwrap();
    d.lib.lock_encryption().unwrap();
    d.lib.unlock_encryption(PASSWORD).unwrap();
    assert_eq!(
        marks::seal_state(d.lib.log(), id.as_str()),
        marks::SealState::Opened
    );
    d.lib.lock_encryption().unwrap();
    assert!(d.lib.log().read_doc(&doc).is_ok());
}

/// E5 (MUST 3, condition 2): no mark when a sealing arrived after the item's last plain record here.
#[test]
fn the_migration_skips_an_item_sealed_after_its_last_plain_state() {
    let (d, id, doc) = decrypted_and_edited_before_e5();
    let sealed = d
        .lib
        .log()
        .vault()
        .seal(
            &doc,
            crate::crdt::log::RecordKind::Update as u8,
            &update_with("later"),
        )
        .unwrap();
    d.lib.log().append_sealed(&doc, &sealed).unwrap();
    assert!(d.lib.log().newest_is_sealed_anywhere(&doc).unwrap());
    d.lib.cache.remove(super::library::MARKS_MIGRATED).unwrap();
    d.lib.lock_encryption().unwrap();
    d.lib.unlock_encryption(PASSWORD).unwrap();
    assert_eq!(
        marks::seal_state(d.lib.log(), id.as_str()),
        marks::SealState::Sealed
    );
}

/// E5 (independent MUST, the lag): an item another device sealed under E5, whose rename and setting haven't arrived
/// yet (plain here, missing from the set), has a sealed mark, so the migration never opens it.
#[test]
fn the_migration_skips_an_item_with_any_mark() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    let id = d.lib.item_id(&item.path).unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    // Plain here and missing from the set, with a plain record newest: as if the sealing were still arriving.
    marks::FAIL_NEXT_OPENED
        .lock()
        .unwrap()
        .push(id.as_str().to_owned());
    assert!(d.lib.decrypt_item(&item.path).is_err());
    d.lib
        .log()
        .append_plain_for_test(&doc, &update_with("an edit"))
        .unwrap();
    assert!(marks::has_any_mark(d.lib.log(), id.as_str()));
    d.lib.cache.remove(super::library::MARKS_MIGRATED).unwrap();
    d.lib.lock_encryption().unwrap();
    d.lib.unlock_encryption(PASSWORD).unwrap();
    assert_eq!(
        marks::seal_state(d.lib.log(), id.as_str()),
        marks::SealState::Sealed
    );
}

/// E5 (independent MUST): a migration that fails never fails the unlock, and runs again at the next one.
#[test]
fn a_failing_migration_never_fails_the_unlock() {
    let (d, id, _) = decrypted_and_edited_before_e5();
    d.lib.cache.remove(super::library::MARKS_MIGRATED).unwrap();
    marks::FAIL_MIGRATION
        .lock()
        .unwrap()
        .push(d.root().to_owned());
    d.lib.lock_encryption().unwrap();
    d.lib.unlock_encryption(PASSWORD).unwrap();
    assert!(d.lib.log().vault().is_unlocked());
    assert!(d.lib.cache.get(super::library::MARKS_MIGRATED).is_none());
    // The next unlock runs it again.
    d.lib.lock_encryption().unwrap();
    d.lib.unlock_encryption(PASSWORD).unwrap();
    assert_eq!(
        marks::seal_state(d.lib.log(), id.as_str()),
        marks::SealState::Opened
    );
}

#[test]
fn a_failed_migration_still_reseals_a_protected_document() {
    let (d, _, legacy) = decrypted_before_e5();
    let item = d.lib.create_note("Private", "Still protected").unwrap();
    let item = d.lib.encrypt_item(&item.path).unwrap();
    let id = d.lib.item_id(&item.path).unwrap();
    let protected = crate::doc::note::note_doc_id(&id);
    let log = d.lib.log();
    // Both records share a segment. The old edit is evidence for migration, but the protected note needs a reseal.
    let canary = "CANARY-NEEDS-RESEAL-AFTER-MIGRATION-FAILURE";
    log.append_plain_for_test(&legacy, &update_with("legacy plain edit"))
        .unwrap();
    log.append_plain_for_test(&protected, &update_with(canary))
        .unwrap();
    assert!(readable_anywhere(log.root(), canary));
    assert!(log.vault().is_sealed(&protected));
    d.lib.cache.remove(super::library::MARKS_MIGRATED).unwrap();
    marks::FAIL_MIGRATION
        .lock()
        .unwrap()
        .push(d.root().to_owned());

    d.lib.lock_encryption().unwrap();
    d.lib.unlock_encryption(PASSWORD).unwrap();
    assert!(d.lib.cache.get(super::library::MARKS_MIGRATED).is_none());
    assert!(!readable_anywhere(log.root(), canary));
    assert!(log.newest_is_sealed_anywhere(&protected).unwrap());
    assert!(!log.newest_is_sealed_anywhere(&legacy).unwrap());
}

/// E5 (option b, older apps): after a decryption with its mark, a sealed record that arrives later without a mark (an
/// app before E5 sealed it again) keeps the note sealed.
#[test]
fn a_later_sealed_record_without_a_mark_wins_over_an_opening() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    let id = d.lib.item_id(&item.path).unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    d.lib.decrypt_item(&item.path).unwrap();
    assert!(!d.lib.log().stays_sealed(&doc).unwrap());
    let sealed = d
        .lib
        .log()
        .vault()
        .seal(
            &doc,
            crate::crdt::log::RecordKind::Update as u8,
            &update_with("sealed by an older app"),
        )
        .unwrap();
    d.lib.log().append_sealed(&doc, &sealed).unwrap();
    assert_eq!(
        marks::seal_state(d.lib.log(), id.as_str()),
        marks::SealState::Opened
    );
    assert!(d.lib.log().stays_sealed(&doc).unwrap());
    d.lib.lock_encryption().unwrap();
    assert!(matches!(d.lib.log().read_doc(&doc), Err(Error::Locked)));
}

/// E5 (option c): a note decrypted before E5 with no later edit can't be proven, so the migration leaves it sealed,
/// and `half_decrypted_items` lists it for the apps to offer "Make them readable?". A note with a mark isn't listed.
#[test]
fn a_skipped_pre_e5_note_is_listed_as_half_decrypted() {
    let (d, id, _) = decrypted_before_e5();
    d.lib.cache.remove(super::library::MARKS_MIGRATED).unwrap();
    d.lib.lock_encryption().unwrap();
    d.lib.unlock_encryption(PASSWORD).unwrap();
    assert_eq!(
        marks::seal_state(d.lib.log(), id.as_str()),
        marks::SealState::Sealed
    );
    assert_eq!(d.lib.half_decrypted_items().unwrap(), ["Private/Diary.md"]);
    // Made readable on a yes: decrypting the plain note writes its mark, and it's no longer listed.
    d.lib.decrypt_item("Private/Diary.md").unwrap();
    assert!(d.lib.half_decrypted_items().unwrap().is_empty());
}

/// An encrypted note with an opening (another device decrypted it), whose id is still in this device's sealed set.
fn opened_elsewhere_still_sealed_here() -> (Device, crate::ids::ItemId, String) {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    let id = d.lib.item_id(&item.path).unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    marks::mark_opened(d.lib.log(), &[id.as_str()]).unwrap();
    (d, id, doc)
}

/// E5 (packs): an opening on another device, then this device compacts (the note still in its set): the new sealed
/// pack lists the originals the opening saw, so once the decryption arrives it's proven.
#[test]
fn a_compaction_after_an_opening_keeps_it_proven() {
    let (d, id, doc) = opened_elsewhere_still_sealed_here();
    d.lib.log().reseal(&HashSet::new()).unwrap();
    d.lib.log().vault().remove_sealed(id.as_str());
    assert!(!d.lib.log().stays_sealed(&doc).unwrap());
}

/// E5 (packs): a compaction of a compaction still lists the originals, flattened.
#[test]
fn a_compaction_of_compactions_keeps_it_proven() {
    let (d, id, doc) = opened_elsewhere_still_sealed_here();
    d.lib.log().reseal(&HashSet::new()).unwrap();
    d.lib.log().reseal(&HashSet::new()).unwrap();
    d.lib.log().vault().remove_sealed(id.as_str());
    assert!(!d.lib.log().stays_sealed(&doc).unwrap());
}

/// E5 (packs): a sealing the opening never saw, merged into a pack, keeps the note sealed.
#[test]
fn a_pack_with_an_unseen_sealing_stays_sealed() {
    let (d, id, doc) = opened_elsewhere_still_sealed_here();
    let sealed = d
        .lib
        .log()
        .vault()
        .seal(
            &doc,
            crate::crdt::log::RecordKind::Update as u8,
            &update_with("unseen"),
        )
        .unwrap();
    d.lib.log().append_sealed(&doc, &sealed).unwrap();
    d.lib.log().reseal(&HashSet::new()).unwrap();
    d.lib.log().vault().remove_sealed(id.as_str());
    assert!(d.lib.log().stays_sealed(&doc).unwrap());
}

/// E5 (packs over sync): B opens, then A compacts and syncs; what A's new sealed pack covers reaches B in the synced
/// marks (no new wire name), so on B it's still proven.
#[test]
fn a_pack_sent_over_sync_keeps_its_sources() {
    let a = with_note();
    let b = Device::new();
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = a.lib.encrypt_item("Private/Diary.md").unwrap();
    let id = a.lib.item_id(&item.path).unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    sync(&a.lib, &b.lib);
    b.lib.unlock_encryption(PASSWORD).unwrap();
    marks::mark_opened(b.lib.log(), &[id.as_str()]).unwrap();
    a.lib.log().reseal(&HashSet::new()).unwrap();
    // What the pack covers goes in the synced marks; nothing under a wire name an older version would take for a
    // document.
    for each in a.lib.log().doc_ids().unwrap() {
        for (wire, _) in crate::crdt::outgoing_state(a.lib.log(), &each).unwrap() {
            assert!(!wire.starts_with("sources:"), "{wire}");
        }
    }
    sync(&a.lib, &b.lib);
    b.lib.log().vault().remove_sealed(id.as_str());
    assert!(!b.lib.log().stays_sealed(&doc).unwrap());
}

/// E5 (independent MUST, the migration and an older app): an app before E5 on another device seals the note (sealed
/// records, no mark), and its rename hasn't arrived; this device's own newest record is plain, but the migration still
/// writes no mark.
#[test]
fn the_migration_skips_a_note_an_older_app_sealed_elsewhere() {
    let (d, id, doc) = decrypted_and_edited_before_e5();
    let other = crate::crdt::log::CrdtLog::new(
        d.lib.log().root_for_test().to_owned(),
        crate::DeviceId::parse("d-c").unwrap(),
    );
    let sealed = d
        .lib
        .log()
        .vault()
        .seal(
            &doc,
            crate::crdt::log::RecordKind::Update as u8,
            &update_with("sealed elsewhere"),
        )
        .unwrap();
    other.append_sealed(&doc, &sealed).unwrap();
    d.lib.log().refresh().unwrap();
    d.lib.cache.remove(super::library::MARKS_MIGRATED).unwrap();
    d.lib.lock_encryption().unwrap();
    d.lib.unlock_encryption(PASSWORD).unwrap();
    assert_eq!(
        marks::seal_state(d.lib.log(), id.as_str()),
        marks::SealState::Sealed
    );
}

/// E5 (independent MUST, never stuck): a note decrypted properly, then an unseen sealing arrives (an app before E5);
/// decrypting it again on purpose writes a fresh opening that covers it.
#[test]
fn a_note_sealed_again_without_a_mark_can_be_decrypted_again() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    let id = d.lib.item_id(&item.path).unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    d.lib.decrypt_item(&item.path).unwrap();
    let sealed = d
        .lib
        .log()
        .vault()
        .seal(
            &doc,
            crate::crdt::log::RecordKind::Update as u8,
            &update_with("sealed by an older app"),
        )
        .unwrap();
    d.lib.log().append_sealed(&doc, &sealed).unwrap();
    assert!(d.lib.log().stays_sealed(&doc).unwrap());
    d.lib.decrypt_item("Private/Diary.md").unwrap();
    assert!(!d.lib.log().stays_sealed(&doc).unwrap());
}

/// E5 (snapshot retry): a migration pass stops after its marks; a sealing arrives before the next pass, which then
/// writes no snapshot of that document.
#[test]
fn a_retried_snapshot_skips_a_document_sealed_since() {
    let (d, id, doc) = decrypted_and_edited_before_e5();
    marks::mark_opened(d.lib.log(), &[id.as_str()]).unwrap();
    d.lib
        .cache
        .set(super::library::MIGRATION_SNAPSHOTS, doc.as_bytes())
        .unwrap();
    let sealed = d
        .lib
        .log()
        .vault()
        .seal(
            &doc,
            crate::crdt::log::RecordKind::Update as u8,
            &update_with("sealed since"),
        )
        .unwrap();
    d.lib.log().append_sealed(&doc, &sealed).unwrap();
    assert!(d.lib.log().stays_sealed(&doc).unwrap());
    d.lib.cache.remove(super::library::MARKS_MIGRATED).unwrap();
    let before = d.lib.log().record_counts().unwrap()[&doc];
    d.lib.migrate_decryption_marks().unwrap();
    assert_eq!(d.lib.log().record_counts().unwrap()[&doc], before);
    assert!(
        d.lib
            .cache
            .get(super::library::MIGRATION_SNAPSHOTS)
            .is_none()
    );
}

/// E5 (pack sources reconciled): recording a pack's sources fails once; the next unlock records it, and after sync B is
/// proven.
#[test]
fn pack_sources_that_failed_to_record_are_recorded_at_the_next_unlock() {
    let a = with_note();
    let b = Device::new();
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = a.lib.encrypt_item("Private/Diary.md").unwrap();
    let id = a.lib.item_id(&item.path).unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    sync(&a.lib, &b.lib);
    b.lib.unlock_encryption(PASSWORD).unwrap();
    marks::mark_opened(b.lib.log(), &[id.as_str()]).unwrap();
    // Recording the new pack's sources after the compaction fails (before it, there's nothing to record).
    marks::FAIL_RECORD_PACKS
        .lock()
        .unwrap()
        .push(a.lib.log().root_for_test().to_owned());
    a.lib.log().reseal(&HashSet::new()).unwrap();
    sync(&a.lib, &b.lib);
    b.lib.log().vault().remove_sealed(id.as_str());
    assert!(b.lib.log().stays_sealed(&doc).unwrap());
    // A's next unlock records it (and doesn't reseal, so only the unlock's reconcile can); after sync, B is proven.
    assert!(!a.lib.log().needs_reseal().unwrap());
    a.lib.lock_encryption().unwrap();
    a.lib.unlock_encryption(PASSWORD).unwrap();
    sync(&a.lib, &b.lib);
    b.lib.log().vault().remove_sealed(id.as_str());
    assert!(!b.lib.log().stays_sealed(&doc).unwrap());
}

/// E5 (snapshot retry): a document that's in the sealed set now gets no retried snapshot either.
#[test]
fn a_retried_snapshot_skips_a_document_in_the_sealed_set() {
    let (d, id, doc) = decrypted_and_edited_before_e5();
    marks::mark_opened(d.lib.log(), &[id.as_str()]).unwrap();
    d.lib
        .cache
        .set(super::library::MIGRATION_SNAPSHOTS, doc.as_bytes())
        .unwrap();
    d.lib.log().vault().add_sealed(id.as_str());
    d.lib.cache.remove(super::library::MARKS_MIGRATED).unwrap();
    let before = d.lib.log().record_counts().unwrap()[&doc];
    d.lib.migrate_decryption_marks().unwrap();
    assert_eq!(d.lib.log().record_counts().unwrap()[&doc], before);
}

/// E5 (independent MUST, a sealing still arriving): a note decrypted properly, then another device encrypts it under
/// E5 (its sealing mark and records arrive, its rename doesn't); decrypting the note that only looks plain here waits.
#[test]
fn a_fresh_decryption_waits_for_a_sealing_still_arriving() {
    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    let id = d.lib.item_id(&item.path).unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    d.lib.decrypt_item(&item.path).unwrap();
    marks::mark_sealed(d.lib.log(), &[id.as_str()]).unwrap();
    let sealed = d
        .lib
        .log()
        .vault()
        .seal(
            &doc,
            crate::crdt::log::RecordKind::Update as u8,
            &update_with("sealed on another device"),
        )
        .unwrap();
    d.lib.log().append_sealed(&doc, &sealed).unwrap();
    assert!(d.lib.decrypt_item("Private/Diary.md").is_err());
    assert!(d.lib.log().stays_sealed(&doc).unwrap());
    // It isn't offered as half decrypted; once the rename lands (sealed on disk), it decrypts the normal way.
    assert!(d.lib.half_decrypted_items().unwrap().is_empty());
    let sealed_item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    assert!(d.lib.half_decrypted_items().unwrap().is_empty());
    d.lib.decrypt_item(&sealed_item.path).unwrap();
    assert_eq!(
        marks::seal_state(d.lib.log(), id.as_str()),
        marks::SealState::Opened
    );
}

/// E5 (no sealing marks): a note decrypted before E5, with no marks at all, decrypts on purpose with a fresh opening,
/// and is proven after.
#[test]
fn a_note_with_no_sealing_marks_decrypts_with_a_fresh_opening() {
    let (d, _id, doc) = decrypted_and_edited_before_e5();
    assert!(d.lib.log().stays_sealed(&doc).unwrap());
    d.lib.decrypt_item("Private/Diary.md").unwrap();
    assert!(!d.lib.log().stays_sealed(&doc).unwrap());
}

/// E5 (half decrypted, sealed on disk): an item with no marks that's sealed on disk (`.md.age`), even outside the
/// sealed set, isn't listed as half decrypted.
#[test]
fn an_item_sealed_on_disk_is_not_listed_as_half_decrypted() {
    let (d, id, _doc) = decrypted_before_e5();
    assert_eq!(d.lib.half_decrypted_items().unwrap(), ["Private/Diary.md"]);
    // Sealed again by an app before E5 (no mark): `.md.age` on disk; then a stale sealed set leaves it out.
    marks::OLDER_APP_ITEMS
        .lock()
        .unwrap()
        .push(id.as_str().to_owned());
    let sealed = d.lib.encrypt_item("Private/Diary.md").unwrap();
    marks::OLDER_APP_ITEMS
        .lock()
        .unwrap()
        .retain(|i| i != id.as_str());
    assert!(sealed.path.ends_with(".md.age"));
    d.lib.log().vault().remove_sealed(id.as_str());
    assert!(!marks::has_any_mark(d.lib.log(), id.as_str()));
    assert!(d.lib.half_decrypted_items().unwrap().is_empty());
}

/// Opens the library in `dir` in cloud folder mode as `device`, with its own app data.
fn open_cloud(dir: &Path, data: &Path, device: &str) -> Library {
    Library::open_with(
        dir,
        OpenOptions {
            device_id: Some(crate::DeviceId::parse(device).unwrap()),
            app_data_dir: Some(data.to_owned()),
            cloud_folder: true,
            settle_ms: Some(0),
        },
    )
    .unwrap()
}

/// E5 (the plain snapshot, two devices in one cloud folder): B wrote and encrypted the note, so its text is only in B's
/// sealed records, in B's folder. C decrypts it; C's own reseal covers only C's folder, so a locked read on C has the
/// full text only through the plain snapshot the decryption writes.
#[test]
fn a_decryption_on_another_device_reads_in_full_while_locked() {
    let dir = tempfile::tempdir().unwrap();
    let data_b = tempfile::tempdir().unwrap();
    let data_c = tempfile::tempdir().unwrap();
    let b = open_cloud(dir.path(), data_b.path(), "d-b");
    b.create_folder("", "Private").unwrap();
    let item = b.create_note("Private", "Diary").unwrap();
    let note = b.open_note(&item.path).unwrap();
    note.set_text(&format!("# Diary\n\n{SECRET}\n"));
    note.save().unwrap();
    drop(note);
    b.set_up_encryption(PASSWORD, false).unwrap();
    let sealed = b.encrypt_item(&item.path).unwrap();
    let id = b.item_id(&sealed.path).unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    drop(b);
    let c = open_cloud(dir.path(), data_c.path(), "d-c");
    // C reads B's records (cloud folder mode reads other devices' records on a rescan).
    c.rescan().unwrap();
    // Before C decrypts, the text is nowhere in the clear, so the final read can only get it from C's snapshot.
    assert!(!readable_anywhere(dir.path(), SECRET));
    assert!(matches!(c.log().read_doc(&doc), Err(Error::Locked)));
    c.unlock_encryption(PASSWORD).unwrap();
    c.decrypt_item(&sealed.path).unwrap();
    c.lock_encryption().unwrap();
    let records = c.log().read_doc(&doc).unwrap();
    assert!(
        records.iter().any(|r| contains(r, SECRET.as_bytes())),
        "the locked read on C has the full text"
    );
}

#[test]
fn a_shared_note_can_be_decrypted_after_a_peer_appends_without_a_rescan() {
    let dir = tempfile::tempdir().unwrap();
    let data_a = tempfile::tempdir().unwrap();
    let data_b = tempfile::tempdir().unwrap();
    let data_c = tempfile::tempdir().unwrap();
    let a = open_cloud(dir.path(), data_a.path(), "d-a");
    let item = a.create_note("", "Diary").unwrap();
    a.set_up_encryption(PASSWORD, false).unwrap();
    let sealed = a.encrypt_item(&item.path).unwrap();
    let id = a.item_id(&sealed.path).unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    let b = open_cloud(dir.path(), data_b.path(), "d-b");
    let c = open_cloud(dir.path(), data_c.path(), "d-c");
    b.unlock_encryption(PASSWORD).unwrap();
    c.unlock_encryption(PASSWORD).unwrap();
    let before = c.log().read_doc(&doc).unwrap();
    assert!(!before.is_empty());

    let edit = {
        use yrs::{Text, Transact};
        let note = crate::crdt::new_doc();
        let body = note.get_or_insert_text("body");
        let mut txn = note.transact_mut();
        body.insert(&mut txn, 0, "the peer's new text");
        txn.encode_update_v1()
    };
    b.log()
        .append(crate::crdt::log::RecordKind::Update, &doc, &edit)
        .unwrap();
    assert!(b.log().sealed_records(&doc).unwrap().len() >= 2);
    let opened = c.decrypt_item(&sealed.path).unwrap();
    let fresh = crate::crdt::log::CrdtLog::new(c.log().root().to_owned(), c.log().device().clone());
    assert!(!fresh.stays_sealed(&doc).unwrap());
    c.lock_encryption().unwrap();
    assert!(
        c.open_note(&opened.path)
            .unwrap()
            .text()
            .contains("the peer's new text")
    );
}

#[test]
fn a_locked_receiver_seals_content_from_a_peer_that_missed_folder_encryption() {
    let a = Device::new();
    let b = Device::new();
    a.lib.create_folder("", "Private").unwrap();
    sync(&a.lib, &b.lib);
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    a.lib.encrypt_item("Private").unwrap();
    a.lib.lock_encryption().unwrap();

    let canary = "CANARY-FROM-PEER-WITH-OLD-FOLDER-SETTING";
    let note = b.lib.create_note("Private", "Late note").unwrap();
    let id = b.lib.item_id(&note.path).unwrap();
    let writer = b.lib.open_note(&note.path).unwrap();
    writer.set_text(canary);
    writer.save().unwrap();
    sync(&b.lib, &a.lib);
    let log = a.lib.log();
    assert!(!readable_anywhere(a.root(), canary));
    assert!(matches!(
        log.read_doc(&crate::doc::note::note_doc_id(&id)),
        Err(Error::Locked)
    ));
    a.lib.unlock_encryption(PASSWORD).unwrap();
    assert!(
        a.lib
            .open_note("Private/Late note.md.age")
            .unwrap()
            .text()
            .contains(canary)
    );
}

#[test]
fn protected_page_membership_is_classified_before_its_files_arrive() {
    let (a, id, _) = with_notebook();
    let b = Device::new();
    sync(&a.lib, &b.lib);
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    a.lib.encrypt_item("Private/Lab.ink").unwrap();
    a.lib.lock_encryption().unwrap();

    let book = b.lib.open_notebook(&id).unwrap();
    let page = book
        .add_page(crate::PaperSize::A4, crate::Orientation::Portrait)
        .unwrap();
    book.save().unwrap();
    let book_doc = crate::doc::notebook::book_doc_id(&id);
    let body = crate::crdt::stored_state(b.lib.log(), &book_doc)
        .unwrap()
        .unwrap();
    let page_doc = crate::doc::page::page_doc_id(&page);
    let canary = "CANARY-PAGE-WITHOUT-FILES";
    a.lib
        .apply_remote_batch(&[(book_doc, body), (page_doc.clone(), update_with(canary))])
        .unwrap();
    assert!(!readable_anywhere(a.root(), canary));
    assert!(matches!(
        a.lib.log().read_doc(&page_doc),
        Err(Error::Locked)
    ));
    a.lib.unlock_encryption(PASSWORD).unwrap();
    assert!(a.lib.log().sealed_records(&page_doc).unwrap().len() == 1);
}

#[test]
fn a_new_page_inherits_its_notebooks_sealing_mark_before_the_setting() {
    let (a, id, _) = with_notebook();
    let b = Device::new();
    let marker = Device::new();
    sync(&a.lib, &b.lib);
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    a.lib.lock_encryption().unwrap();

    marks::mark_sealed(marker.lib.log(), &[id.as_str()]).unwrap();
    let mark = crate::crdt::stored_state(marker.lib.log(), marks::MARKS_DOC)
        .unwrap()
        .unwrap();
    a.lib
        .apply_remote_batch(&[(marks::MARKS_DOC.to_owned(), mark)])
        .unwrap();
    let log = a.lib.log();
    let book_doc = crate::doc::notebook::book_doc_id(&id);
    assert!(!log.vault().notebooks().contains(id.as_str()));
    assert!(log.sealed_records(&book_doc).unwrap().is_empty());
    assert!(matches!(log.read_doc(&book_doc), Err(Error::Locked)));

    let book = b.lib.open_notebook(&id).unwrap();
    let page = book
        .add_page(crate::PaperSize::A4, crate::Orientation::Portrait)
        .unwrap();
    book.save().unwrap();
    let book_state = crate::crdt::stored_state(b.lib.log(), &book_doc)
        .unwrap()
        .unwrap();
    let page_doc = crate::doc::page::page_doc_id(&page);
    let canary = "CANARY-NEW-PAGE-AFTER-NOTEBOOK-SEALING-MARK";
    a.lib
        .apply_remote_batch(&[
            (book_doc, book_state),
            (page_doc.clone(), update_with(canary)),
        ])
        .unwrap();
    assert!(!readable_anywhere(log.root(), canary));
    assert!(matches!(log.read_doc(&page_doc), Err(Error::Locked)));

    a.lib.unlock_encryption(PASSWORD).unwrap();
    assert!(!log.sealed_records(&page_doc).unwrap().is_empty());
    assert!(
        log.read_doc(&page_doc)
            .unwrap()
            .iter()
            .any(|r| contains(r, canary.as_bytes()))
    );
    assert!(!readable_anywhere(log.root(), canary));
}

#[test]
fn history_inherits_an_unopened_sealed_record_of_its_note() {
    use crate::crdt::log::RecordKind;

    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let id = d.lib.item_id("Private/Diary.md").unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    let log = d.lib.log();
    let sealed = log
        .vault()
        .seal(
            &doc,
            RecordKind::Update as u8,
            &update_with("sealed on a peer"),
        )
        .unwrap();
    log.append_sealed(&doc, &sealed).unwrap();
    d.lib.lock_encryption().unwrap();
    assert!(!log.vault().is_sealed(&doc));
    assert!(!marks::has_any_mark(log, id.as_str()));

    let canary = "CANARY-HISTORY-OF-AN-UNPROVEN-NOTE";
    let list = crate::history::list_doc_id(&doc).unwrap();
    for history in [&list, &format!("{list}:v-test")] {
        assert!(matches!(
            log.append(RecordKind::Update, history, &update_with(canary)),
            Err(Error::Locked)
        ));
        log.append_remote(history, &update_with(canary)).unwrap();
    }
    assert!(!readable_anywhere(log.root(), canary));
}

#[test]
fn page_history_inherits_its_notebooks_sealing_mark() {
    let (a, id, _) = with_notebook();
    let b = Device::new();
    let marker = Device::new();
    sync(&a.lib, &b.lib);
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    a.lib.lock_encryption().unwrap();

    marks::mark_sealed(marker.lib.log(), &[id.as_str()]).unwrap();
    let mark = crate::crdt::stored_state(marker.lib.log(), marks::MARKS_DOC)
        .unwrap()
        .unwrap();
    let book = b.lib.open_notebook(&id).unwrap();
    let page = book
        .add_page(crate::PaperSize::A4, crate::Orientation::Portrait)
        .unwrap();
    book.save().unwrap();
    let book_doc = crate::doc::notebook::book_doc_id(&id);
    let book_state = crate::crdt::stored_state(b.lib.log(), &book_doc)
        .unwrap()
        .unwrap();
    let list = crate::history::list_doc_id(&crate::doc::page::page_doc_id(&page)).unwrap();
    let version = format!("{list}:v-test");
    let canary = "CANARY-HISTORY-OF-A-PROTECTED-PAGE";
    a.lib
        .apply_remote_batch(&[
            (marks::MARKS_DOC.to_owned(), mark),
            (book_doc, book_state),
            (list.clone(), update_with(canary)),
            (version.clone(), update_with(canary)),
        ])
        .unwrap();
    let log = a.lib.log();
    assert!(!readable_anywhere(log.root(), canary));
    assert!(matches!(log.read_doc(&version), Err(Error::Locked)));

    a.lib.unlock_encryption(PASSWORD).unwrap();
    assert_eq!(log.sealed_records(&list).unwrap().len(), 1);
    assert_eq!(log.sealed_records(&version).unwrap().len(), 1);
    assert!(!readable_anywhere(log.root(), canary));
}

#[test]
fn a_page_without_membership_waits_encrypted_until_the_book_arrives() {
    let (a, id, _) = with_notebook();
    let b = Device::new();
    sync(&a.lib, &b.lib);
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    a.lib.encrypt_item("Private/Lab.ink").unwrap();
    a.lib.lock_encryption().unwrap();

    let book = b.lib.open_notebook(&id).unwrap();
    let page = book
        .add_page(crate::PaperSize::A4, crate::Orientation::Portrait)
        .unwrap();
    book.save().unwrap();
    let page_doc = crate::doc::page::page_doc_id(&page);
    let canary = "CANARY-PAGE-WAITING-FOR-MEMBERSHIP";
    a.lib
        .apply_remote_batch(&[(page_doc.clone(), update_with(canary))])
        .unwrap();
    a.lib.unlock_encryption(PASSWORD).unwrap();
    assert!(!a.lib.log().has_doc(&page_doc).unwrap());
    assert!(!readable_anywhere(a.root(), canary));

    let book_doc = crate::doc::notebook::book_doc_id(&id);
    let body = crate::crdt::stored_state(b.lib.log(), &book_doc)
        .unwrap()
        .unwrap();
    a.lib.apply_remote_batch(&[(book_doc, body)]).unwrap();
    assert_eq!(a.lib.log().sealed_records(&page_doc).unwrap().len(), 1);
    assert!(!readable_anywhere(a.root(), canary));
}

#[test]
fn a_peer_sealing_after_migration_selection_does_not_get_an_opening() {
    use crate::crdt::log::RecordKind;
    let (d, id, doc) = decrypted_and_edited_before_e5();
    let log = d.lib.log();
    let canary = "CANARY-PEER-SEALING-DURING-MIGRATION";
    let sealed = log
        .vault()
        .seal(&doc, RecordKind::Update as u8, &update_with(canary))
        .unwrap();
    marks::MIGRATION_DELIVERIES
        .lock()
        .unwrap()
        .push(marks::MigrationDelivery {
            root: log.root().to_owned(),
            doc: doc.clone(),
            sealed,
        });
    d.lib.cache.remove(super::library::MARKS_MIGRATED).unwrap();
    d.lib.lock_encryption().unwrap();
    d.lib.unlock_encryption(PASSWORD).unwrap();
    assert!(log.stays_sealed(&doc).unwrap());
    assert!(!marks::has_any_mark(log, id.as_str()));
    assert!(!readable_anywhere(d.root(), canary));
}

fn fail_migration_once(lib: &Library) {
    lib.cache.remove(super::library::MARKS_MIGRATED).unwrap();
    marks::FAIL_MIGRATION
        .lock()
        .unwrap()
        .push(lib.root().to_owned());
    lib.lock_encryption().unwrap();
    lib.unlock_encryption(PASSWORD).unwrap();
    assert!(lib.cache.get(super::library::MARKS_MIGRATED).is_none());
}

#[test]
fn a_migration_retry_keeps_the_legacy_frames_in_their_original_segment() {
    use std::fs;

    use crate::crdt::log::RecordKind;
    let (d, id, doc) = decrypted_before_e5();
    let log = d.lib.log();
    let canary = "CANARY-ORIGINAL-MIGRATION-EDIT";
    log.append_plain_for_test(&doc, &update_with(canary))
        .unwrap();
    let folder = log.root().join(log.device().as_str());
    let original = fs::read_dir(&folder)
        .unwrap()
        .map(|e| e.unwrap().path())
        .find(|p| {
            p.extension().is_some_and(|ext| ext == "log")
                && fs::read(p).is_ok_and(|bytes| contains(&bytes, canary.as_bytes()))
        })
        .unwrap();
    let original_bytes = fs::read(&original).unwrap();

    fail_migration_once(&d.lib);
    let unrelated = crate::crdt::new_doc();
    let map = unrelated.get_or_insert_map("test");
    let mut txn = yrs::Transact::transact_mut(&unrelated);
    yrs::Map::insert(&map, &mut txn, "value", "ordinary compaction");
    log.append(
        RecordKind::Update,
        "test:compaction",
        &txn.encode_update_v1(),
    )
    .unwrap();
    log.compact(&std::collections::HashSet::new()).unwrap();
    assert!(fs::read(&original).unwrap().starts_with(&original_bytes));
    for path in fs::read_dir(&folder)
        .unwrap()
        .map(|entry| entry.unwrap().path())
    {
        if path != original && path.is_file() {
            assert!(!contains(&fs::read(path).unwrap(), canary.as_bytes()));
        }
    }
    d.lib.lock_encryption().unwrap();
    d.lib.unlock_encryption(PASSWORD).unwrap();
    assert_eq!(
        marks::seal_state(log, id.as_str()),
        marks::SealState::Opened
    );
}

#[test]
fn a_content_only_shared_batch_invalidates_the_migration_retry() {
    use crate::crdt::log::{CrdtLog, RecordKind};
    let root = tempfile::tempdir().unwrap();
    let data = tempfile::tempdir().unwrap();
    let a = open_cloud(root.path(), data.path(), "d-a");
    a.set_up_encryption(PASSWORD, false).unwrap();
    let ready = a.create_note("", "Diary").unwrap();
    let id = a.item_id(&ready.path).unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    marks::OLDER_APP_ITEMS
        .lock()
        .unwrap()
        .push(id.as_str().to_owned());
    let sealed = a.encrypt_item(&ready.path).unwrap();
    a.decrypt_item(&sealed.path).unwrap();
    marks::OLDER_APP_ITEMS
        .lock()
        .unwrap()
        .retain(|old| old != id.as_str());
    let log = a.log();
    let canary = "CANARY-INVALIDATED-MIGRATION-EDIT";
    log.append_plain_for_test(&doc, &update_with(canary))
        .unwrap();
    fail_migration_once(&a);
    let own = log.root().join(log.device().as_str());
    assert!(readable_anywhere(&own, canary));
    let peer = CrdtLog::new(
        log.root().to_owned(),
        crate::DeviceId::parse("d-b").unwrap(),
    );
    let later = log
        .vault()
        .seal(
            &doc,
            RecordKind::Update as u8,
            &update_with("new peer sealing"),
        )
        .unwrap();
    peer.append_sealed(&doc, &later).unwrap();

    a.rescan().unwrap();
    assert!(log.stays_sealed(&doc).unwrap());
    assert!(!marks::has_any_mark(log, id.as_str()));
    assert!(!readable_anywhere(&own, canary));
}

#[test]
fn compaction_reprotects_migration_records_when_a_peer_sealing_arrives() {
    use crate::crdt::log::{COMPACTION_DELIVERIES, CompactionDelivery, RecordKind};

    let (a, _, doc) = decrypted_before_e5();
    let log = a.lib.log();
    let canary = "CANARY-MIGRATION-EDIT-WITH-LATE-SEAL";
    log.append_plain_for_test(&doc, &update_with(canary))
        .unwrap();
    fail_migration_once(&a.lib);
    let own = log.root().join(log.device().as_str());
    assert!(readable_anywhere(&own, canary));
    assert!(
        log.migration_pending()
            .iter()
            .any(|candidate| candidate.docs.contains(&doc))
    );
    log.append(
        RecordKind::Update,
        "test:compaction",
        &update_with("appended after the retained migration frame"),
    )
    .unwrap();
    let sealed = log
        .vault()
        .seal(
            &doc,
            RecordKind::Update as u8,
            &update_with("peer sealing during compaction"),
        )
        .unwrap();
    COMPACTION_DELIVERIES
        .lock()
        .unwrap()
        .push(CompactionDelivery {
            root: log.root().to_owned(),
            doc: doc.clone(),
            sealed,
        });
    log.compact(&HashSet::new()).unwrap();

    assert!(log.stays_sealed(&doc).unwrap());
    assert!(!readable_anywhere(&own, canary));
    let records = log.read_doc(&doc).unwrap();
    assert!(records.iter().any(|r| contains(r, canary.as_bytes())));
}

#[test]
fn a_plain_file_arriving_first_in_a_protected_folder_is_queued_encrypted() {
    let a = Device::new();
    a.lib.create_folder("", "Private").unwrap();
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    a.lib.encrypt_item("Private").unwrap();
    a.lib.lock_encryption().unwrap();

    let rel = "Private/Late.md";
    let canary = "CANARY-PLAINTEXT-ARRIVED-BEFORE-MANIFEST";
    assert!(a.lib.item_id(rel).is_none());
    std::fs::write(a.root().join(rel), canary).unwrap();
    {
        let _guard = a.lib.lock_tree();
        a.lib.scan_external_locked().unwrap();
    }
    let id = a.lib.item_id(rel).unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    let log = a.lib.log();
    assert!(!readable_anywhere(log.root(), canary));
    assert!(matches!(log.read_doc(&doc), Err(Error::Locked)));

    a.lib.unlock_encryption(PASSWORD).unwrap();
    assert!(!readable_anywhere(log.root(), canary));
    assert!(
        a.lib
            .open_note("Private/Late.md.age")
            .unwrap()
            .text()
            .contains(canary)
    );
}

#[test]
fn a_restored_encrypted_file_arriving_before_its_manifest_is_never_logged_plain() {
    let a = Device::new();
    a.lib.create_folder("", "Private").unwrap();
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    a.lib.encrypt_item("Private").unwrap();
    let canary = "CANARY-RESTORED-ENCRYPTED-FILE";
    let rel = "Private/Diary.md.age";
    let bytes = a.lib.log().vault().encrypt_file(canary.as_bytes()).unwrap();
    assert!(a.lib.item_id(rel).is_none());
    // The provider can deliver the restored file in a batch before the manifest that names it.
    std::fs::write(a.root().join(rel), bytes).unwrap();
    {
        let _guard = a.lib.lock_tree();
        a.lib.scan_external_locked().unwrap();
    }
    let id = a.lib.item_id(rel).unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    assert!(!readable_anywhere(a.root(), canary));
    assert!(!a.lib.log().sealed_records(&doc).unwrap().is_empty());
    assert!(a.lib.open_note(rel).unwrap().text().contains(canary));
}

#[test]
fn a_page_waits_if_the_notebooks_sealing_mark_precedes_encryption_setup() {
    let (a, id, _) = with_notebook();
    let b = Device::new();
    let c = Device::new();
    let marker = Device::new();
    sync(&a.lib, &b.lib);
    sync(&a.lib, &c.lib);
    marks::mark_sealed(marker.lib.log(), &[id.as_str()]).unwrap();
    let mark = crate::crdt::stored_state(marker.lib.log(), marks::MARKS_DOC)
        .unwrap()
        .unwrap();
    let book = b.lib.open_notebook(&id).unwrap();
    let page = book
        .add_page(crate::PaperSize::A4, crate::Orientation::Portrait)
        .unwrap();
    book.save().unwrap();
    let doc = crate::doc::notebook::book_doc_id(&id);
    let book_state = crate::crdt::stored_state(b.lib.log(), &doc)
        .unwrap()
        .unwrap();
    let page_doc = crate::doc::page::page_doc_id(&page);
    let canary = "CANARY-PAGE-BEFORE-ENCRYPTION-SETUP";
    assert!(!a.lib.log().vault().is_set_up());
    let result = a.lib.apply_remote_batch(&[
        (marks::MARKS_DOC.to_owned(), mark),
        (page_doc.clone(), update_with(canary)),
        (doc.clone(), book_state.clone()),
    ]);
    assert!(!readable_anywhere(a.lib.log().root(), canary));
    assert!(matches!(result, Err(Error::Locked)));

    b.lib.set_up_encryption(PASSWORD, false).unwrap();
    let sealed = b
        .lib
        .log()
        .vault()
        .seal(
            &doc,
            crate::crdt::log::RecordKind::Update as u8,
            &book_state,
        )
        .unwrap();
    assert!(!c.lib.log().vault().is_set_up());
    let result = c.lib.apply_remote_batch(&[
        (format!("{SEALED_PREFIX}{doc}"), sealed),
        (page_doc, update_with(canary)),
    ]);
    assert!(!readable_anywhere(c.lib.log().root(), canary));
    assert!(matches!(result, Err(Error::Locked)));
}

#[test]
fn a_locally_created_page_remembers_its_protected_notebook_after_reopen() {
    use crate::crdt::log::{CrdtLog, RecordKind};

    let (a, id, _) = with_notebook();
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    let book = a.lib.open_notebook(&id).unwrap();
    let page = book
        .add_page(crate::PaperSize::A4, crate::Orientation::Portrait)
        .unwrap();
    let doc = crate::doc::page::page_doc_id(&page);
    drop(book);
    let peer = CrdtLog::new(
        a.lib.log().root().to_owned(),
        crate::DeviceId::parse("d-mark").unwrap(),
    );
    marks::mark_sealed(&peer, &[id.as_str()]).unwrap();
    assert_eq!(
        a.lib
            .log()
            .prepare_update(&doc, RecordKind::Update, &update_with("local page edit"))
            .unwrap()
            .0,
        format!("{SEALED_PREFIX}{doc}")
    );

    let Device { _dir, _data, lib } = a;
    drop(lib);
    let reopened = open(_dir.path(), _data.path());
    assert!(!reopened.encryption_unlocked());
    assert!(matches!(reopened.log().read_doc(&doc), Err(Error::Locked)));
}

#[test]
fn rebuilding_the_tree_keeps_a_trashed_notebooks_protected_ancestor() {
    let a = Device::new();
    let b = Device::new();
    a.lib.create_folder("", "Private").unwrap();
    sync(&a.lib, &b.lib);
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    a.lib.encrypt_item("Private").unwrap();
    a.lib.lock_encryption().unwrap();

    let item = b.lib.create_notebook_in("Private", "Trashed").unwrap();
    let id = crate::NotebookId::parse(item.notebook_id.as_deref().unwrap()).unwrap();
    let book_doc = crate::doc::notebook::book_doc_id(&id);
    let page = b.lib.open_notebook(&id).unwrap().page_ids().remove(0);
    let page_doc = crate::doc::page::page_doc_id(&page);
    let book = crate::crdt::stored_state(b.lib.log(), &book_doc)
        .unwrap()
        .unwrap();
    b.lib.trash_item(&item.path).unwrap();
    let manifest = crate::crdt::stored_state(b.lib.log(), crate::manifest::MANIFEST_DOC)
        .unwrap()
        .unwrap();
    a.lib.manifest.apply_logged(&manifest).unwrap();
    a.lib.forget_tree();
    a.lib
        .refresh_incoming_protection(&[(book_doc.clone(), book.clone())])
        .unwrap();
    let pending_page = crate::PageId::generate();
    a.lib
        .log()
        .vault()
        .add_sealed_book_key(pending_page.as_str());
    a.lib.create_folder("", "Other").unwrap();
    a.lib.tree();
    assert!(matches!(
        a.lib.log().read_doc(&book_doc),
        Err(Error::Locked)
    ));
    assert!(matches!(
        a.lib.log().read_doc(&page_doc),
        Err(Error::Locked)
    ));
    assert!(matches!(
        a.lib
            .log()
            .read_doc(&crate::doc::page::page_doc_id(&pending_page)),
        Err(Error::Locked)
    ));
    let canary = "CANARY-TRASHED-NOTEBOOK-WITH-PROTECTED-ANCESTOR";
    a.lib
        .log()
        .append_remote(&book_doc, &update_with(canary))
        .unwrap();
    assert!(!readable_anywhere(a.lib.log().root(), canary));
    a.lib
        .apply_remote_batch(&[
            (crate::manifest::MANIFEST_DOC.to_owned(), manifest),
            (book_doc, book),
        ])
        .unwrap();
}

#[test]
fn a_voice_inbox_in_a_protected_folder_waits_while_locked() {
    let d = Device::new();
    d.lib.create_folder("", "Voice notes").unwrap();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Voice notes").unwrap();
    d.lib.lock_encryption().unwrap();
    d.lib
        .hub
        .outbox_on
        .store(true, std::sync::atomic::Ordering::SeqCst);
    assert!(matches!(d.lib.voice_inbox(), Err(Error::Locked)));
    assert!(!d.root().join("Voice notes/Inbox.md").exists());

    d.lib.unlock_encryption(PASSWORD).unwrap();
    let path = d.lib.voice_inbox().unwrap();
    assert_eq!(path, "Voice notes/Inbox.md.age");
    let id = d.lib.item_id(&path).unwrap();
    let doc = crate::doc::note::note_doc_id(&id);
    assert!(!d.lib.log().sealed_records(&doc).unwrap().is_empty());
    let queued = d.lib.cache.outbox(100).unwrap();
    let wire = format!("{SEALED_PREFIX}{doc}");
    assert!(queued.iter().all(|edit| edit.doc != doc));
    assert!(queued.iter().any(|edit| edit.doc == wire));
    assert!(!d.root().join("Voice notes/Inbox.md").exists());
    assert_eq!(d.lib.voice_inbox().unwrap(), path);
}

#[test]
fn a_whiteboard_page_is_sealed_from_its_first_record_under_a_notebook_mark() {
    let (a, id, _) = with_notebook();
    let marker = Device::new();
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    let book = a.lib.open_notebook(&id).unwrap();
    marks::mark_sealed(marker.lib.log(), &[id.as_str()]).unwrap();
    let mark = crate::crdt::stored_state(marker.lib.log(), marks::MARKS_DOC)
        .unwrap()
        .unwrap();
    a.lib
        .apply_remote_batch(&[(marks::MARKS_DOC.to_owned(), mark)])
        .unwrap();
    assert!(!a.lib.log().vault().notebooks().contains(id.as_str()));
    a.lib
        .hub
        .outbox_on
        .store(true, std::sync::atomic::Ordering::SeqCst);
    let page = book.add_whiteboard_page(1).unwrap();
    let doc = crate::doc::page::page_doc_id(&page.id);
    assert!(!a.lib.log().sealed_records(&doc).unwrap().is_empty());
    let queued = a.lib.cache.outbox(100).unwrap();
    let wire = format!("{SEALED_PREFIX}{doc}");
    assert!(queued.iter().all(|edit| edit.doc != doc));
    assert!(queued.iter().any(|edit| edit.doc == wire));
    assert!(
        !a.root()
            .join("Private/Lab.ink")
            .join(format!("{}.inkj", page.id))
            .exists()
    );
}

#[test]
fn notebook_saves_keep_book_and_page_files_clear_of_new_protected_content() {
    let (a, id, _) = with_notebook();
    let marker = Device::new();
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    let book = a.lib.open_notebook(&id).unwrap();
    let page = book.pages()[0].id.clone();
    let editor = book.open_editor(&page).unwrap();
    let book_doc = crate::doc::notebook::book_doc_id(&id);
    let book_state = crate::crdt::stored_state(a.lib.log(), &book_doc)
        .unwrap()
        .unwrap();
    marks::mark_sealed(marker.lib.log(), &[id.as_str()]).unwrap();
    let mark = crate::crdt::stored_state(marker.lib.log(), marks::MARKS_DOC)
        .unwrap()
        .unwrap();
    a.lib
        .apply_remote_batch(&[(marks::MARKS_DOC.to_owned(), mark), (book_doc, book_state)])
        .unwrap();
    assert!(!a.lib.log().vault().notebooks().contains(id.as_str()));
    let dir = a.root().join("Private/Lab.ink");

    let title = "CANARY-UNLOCKED-PROTECTED-BOOK-SAVE";
    book.set_title(title);
    book.save().unwrap();
    assert!(!readable_anywhere(&dir, title));
    let path = dir.join("book.json.age");
    let encrypted = std::fs::read(&path).unwrap();
    let decoded = a.lib.log().vault().decrypt_file(&encrypted, &path).unwrap();
    assert!(contains(&decoded, title.as_bytes()));

    let ed = editor.lock().unwrap();
    ed.page().set_size(Some(987.125), Some(123.75));
    ed.page().save().unwrap();
    assert!(!readable_anywhere(&dir, "987.125"));
    ed.page().set_size(Some(654.125), Some(123.75));
    ed.begin_save().write().unwrap();
    assert!(!readable_anywhere(&dir, "654.125"));
    assert!(dir.join(format!("{page}.inkj.age")).is_file());
    ed.page().set_size(Some(456.125), Some(123.75));
    ed.write_svg().unwrap();
    assert!(!readable_anywhere(&dir, "456.125"));
    assert!(dir.join(format!("{page}.svg.age")).is_file());
}

#[test]
fn incomplete_log_evidence_blocks_a_locked_read() {
    use crate::crdt::log::{CrdtLog, RecordKind};
    use std::io::Write;

    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.lock_encryption().unwrap();
    let log = d.lib.log();
    let doc = crate::doc::note::note_doc_id(&d.lib.item_id("Private/Diary.md").unwrap());
    assert!(!log.read_doc(&doc).unwrap().is_empty());

    let dev = crate::DeviceId::parse("d-torn-tail").unwrap();
    let peer = CrdtLog::new(log.root().to_owned(), dev.clone());
    peer.append(RecordKind::Update, "test:torn-tail", b"valid frame")
        .unwrap();
    let segment = log.root().join(dev.as_str()).join("seg-000001.log");
    std::fs::OpenOptions::new()
        .append(true)
        .open(segment)
        .unwrap()
        .write_all(b"torn")
        .unwrap();
    assert!(matches!(log.read_doc(&doc), Err(Error::Locked)));
}

#[test]
fn notebook_settings_finish_sealing_a_folder_with_an_encrypted_book_file() {
    use crate::penbox::SETTINGS_DOC;

    let (a, id, asset) = with_notebook();
    let b = Device::new();
    a.lib.set_up_encryption(PASSWORD, false).unwrap();
    let book = a.lib.open_notebook(&id).unwrap();
    let page = book
        .add_page(crate::PaperSize::A4, crate::Orientation::Portrait)
        .unwrap();
    book.save().unwrap();
    sync(&a.lib, &b.lib);
    b.lib.unlock_encryption(PASSWORD).unwrap();
    b.lib.encrypt_item("Private/Lab.ink").unwrap();

    let dir = book.dir();
    let text = crate::recognize::files::text_path(&dir, &page);
    std::fs::write(&text, b"handwriting from before protection").unwrap();
    let audio = dir.join("audio");
    std::fs::create_dir(&audio).unwrap();
    std::fs::write(
        audio.join("r_existing.m4a"),
        b"audio from before protection",
    )
    .unwrap();
    std::fs::write(audio.join("r_existing.json"), b"recording metadata").unwrap();
    let files = [
        dir.join(format!("{page}.inkj")),
        dir.join(format!("{page}.svg")),
        text,
        dir.join(asset),
        audio.join("r_existing.m4a"),
        audio.join("r_existing.json"),
    ];
    let original = files
        .iter()
        .map(|path| std::fs::read(path).unwrap())
        .collect::<Vec<_>>();

    // The mark reaches the log before the notebook's settings. A save sees it before folder sync runs.
    let mark = crate::crdt::stored_state(b.lib.log(), marks::MARKS_DOC)
        .unwrap()
        .unwrap();
    a.lib.log().append_remote(marks::MARKS_DOC, &mark).unwrap();
    assert!(!a.lib.log().vault().notebooks().contains(id.as_str()));
    book.set_title("Protected title");
    book.save().unwrap();
    assert!(dir.join("book.json.age").is_file());
    assert!(!dir.join("book.json").exists());
    assert!(files.iter().all(|path| path.is_file()));

    // The recipient is enough to finish sealing, even on a locked device.
    a.lib.log().vault().lock();
    let settings = crate::crdt::stored_state(b.lib.log(), SETTINGS_DOC)
        .unwrap()
        .unwrap();
    a.lib.log().append_remote(SETTINGS_DOC, &settings).unwrap();
    a.lib.apply_settings_update(&settings).unwrap();
    assert!(a.lib.log().vault().notebooks().contains(id.as_str()));
    assert!(plain_files(&dir).is_empty(), "{:?}", plain_files(&dir));

    a.lib.unlock_encryption(PASSWORD).unwrap();
    for (path, expected) in files.into_iter().zip(original) {
        assert!(super::files::age_path(&path).is_file(), "{path:?}");
        assert_eq!(
            super::files::read_file(&path).unwrap(),
            expected,
            "{path:?}"
        );
    }
}

#[test]
fn explicit_encryption_finishes_partial_notebooks_and_registers_them() {
    for target in ["Private/Lab.ink", "Private"] {
        let (d, id, src) = with_notebook();
        d.lib.set_up_encryption(PASSWORD, false).unwrap();
        let book = d.lib.open_notebook(&id).unwrap();
        marks::mark_sealed(d.lib.log(), &[id.as_str()]).unwrap();
        book.save().unwrap();
        let dir = book.dir();
        assert!(dir.join("book.json.age").is_file());
        assert!(dir.join(src).is_file());

        d.lib.encrypt_item(target).unwrap();
        assert!(d.lib.log().vault().notebooks().contains(id.as_str()));
        assert!(plain_files(&dir).is_empty(), "{:?}", plain_files(&dir));
    }
}

#[test]
fn notebook_strays_are_sealed_when_the_book_file_is_already_encrypted() {
    let (d, id, _) = with_notebook();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let book = d.lib.open_notebook(&id).unwrap();
    let dir = book.dir();
    marks::mark_sealed(d.lib.log(), &[id.as_str()]).unwrap();
    book.save().unwrap();
    assert!(dir.join("book.json.age").is_file());
    assert!(!plain_files(&dir).is_empty());

    d.lib.log().vault().lock();
    assert!(d.lib.seal_strays_locked().unwrap());
    assert!(plain_files(&dir).is_empty(), "{:?}", plain_files(&dir));
}

#[test]
fn existing_encrypted_notebook_with_plain_crdt_segment_reseals_on_unlock() {
    let book_canary = "CANARY-LEGACY-NOTEBOOK-BOOK-PLAIN";
    let page_canary = "CANARY-LEGACY-NOTEBOOK-PAGE-PLAIN";
    let (d, id, _) = with_notebook();
    let book = d.lib.open_notebook(&id).unwrap();
    let page = book
        .add_page(crate::PaperSize::A4, crate::Orientation::Portrait)
        .unwrap();
    book.save().unwrap();
    let expected_pages = book.pages().len();
    drop(book);

    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    d.lib.encrypt_item("Private/Lab.ink").unwrap();

    let book_doc = crate::doc::notebook::book_doc_id(&id);
    let page_doc = crate::doc::page::page_doc_id(&page);
    d.lib
        .log()
        .append_plain_for_test(&book_doc, &update_with(book_canary))
        .unwrap();
    d.lib
        .log()
        .append_plain_for_test(&page_doc, &update_with(page_canary))
        .unwrap();

    let device_id = d.lib.device_id().to_owned();
    let root = d._dir;
    let data = d._data;
    drop(d.lib);

    let notebook_dir = root.path().join("Private/Lab.ink");
    let crdt_dir = root.path().join(crate::library::INKSTEAD_DIR).join("crdt");
    let pre_unlock_seg =
        std::fs::read(crdt_dir.join(device_id.as_str()).join("seg-000001.log")).unwrap();
    assert!(plain_files(&notebook_dir).is_empty());
    assert!(readable_anywhere(&crdt_dir, book_canary));
    assert!(readable_anywhere(&crdt_dir, page_canary));

    let reopened = Library::open_with(
        root.path(),
        OpenOptions {
            device_id: Some(device_id.clone()),
            app_data_dir: Some(data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    assert!(matches!(reopened.open_notebook(&id), Err(Error::Locked)));
    assert!(reopened.log().needs_reseal().unwrap());

    reopened.unlock_encryption(PASSWORD).unwrap();

    assert!(!reopened.log().needs_reseal().unwrap());
    assert!(plain_files(&notebook_dir).is_empty());
    assert!(!readable_anywhere(reopened.root(), INK_SECRET));
    assert!(!readable_anywhere(reopened.root(), book_canary));
    assert!(!readable_anywhere(reopened.root(), page_canary));
    assert!(!readable_anywhere(data.path(), INK_SECRET));
    assert!(!readable_anywhere(data.path(), book_canary));
    assert!(!readable_anywhere(data.path(), page_canary));

    let own_dir = crdt_dir.join(device_id.as_str());
    let own_files: Vec<String> = std::fs::read_dir(&own_dir)
        .unwrap()
        .flatten()
        .filter_map(|e| e.file_name().into_string().ok())
        .collect();
    assert!(
        own_files.iter().any(|name| name.starts_with("pack-")),
        "expected sealed pack file: {own_files:?}"
    );
    if let Ok(post_unlock_seg) = std::fs::read(own_dir.join("seg-000001.log")) {
        assert_ne!(
            post_unlock_seg, pre_unlock_seg,
            "old plaintext segment was not replaced"
        );
    }
    assert!(!reopened.log().sealed_records(&book_doc).unwrap().is_empty());
    assert!(!reopened.log().sealed_records(&page_doc).unwrap().is_empty());

    let book = reopened.open_notebook(&id).unwrap();
    assert!(book.title().contains(INK_SECRET));
    assert_eq!(book.pages().len(), expected_pages);
    drop(book);

    reopened.lock_encryption().unwrap();
    assert!(matches!(reopened.open_notebook(&id), Err(Error::Locked)));
    assert!(!readable_anywhere(reopened.root(), INK_SECRET));
    assert!(!readable_anywhere(reopened.root(), book_canary));
    assert!(!readable_anywhere(reopened.root(), page_canary));
}

#[test]
fn encrypt_item_retries_reseal_when_concurrent_peer_updates_arrive() {
    use crate::crdt::log::{MID_COMPACTION_DELIVERIES, MidCompactionDelivery};

    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let root = d.lib.log().root().to_owned();
    {
        let mut deliveries = MID_COMPACTION_DELIVERIES.lock().unwrap();
        for n in 0..2 {
            deliveries.push(MidCompactionDelivery {
                root: root.clone(),
                peer: "d-concurrent-peer".into(),
                doc: "md:other".into(),
                sealed: None,
                plain: Some(update_with(&format!("concurrent peer edit {n}"))),
            });
        }
    }

    let item = d.lib.encrypt_item("Private/Diary.md").unwrap();
    assert!(item.encrypted);
    assert!(!d.lib.log().needs_reseal().unwrap());
    assert!(!readable_anywhere(d.root(), SECRET));
    assert!(!readable_anywhere(d._data.path(), SECRET));
    assert!(d.lib.open_note(&item.path).unwrap().text().contains(SECRET));
}

#[test]
fn encrypt_item_fails_when_reseal_retries_are_exhausted_and_pause_recovers() {
    use crate::crdt::log::{MID_COMPACTION_DELIVERIES, MidCompactionDelivery};

    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let root = d.lib.log().root().to_owned();
    {
        let mut deliveries = MID_COMPACTION_DELIVERIES.lock().unwrap();
        for n in 0..5 {
            deliveries.push(MidCompactionDelivery {
                root: root.clone(),
                peer: "d-busy-peer".into(),
                doc: "md:other".into(),
                sealed: None,
                plain: Some(update_with(&format!("busy peer edit {n}"))),
            });
        }
    }

    let result = d.lib.encrypt_item("Private/Diary.md");
    assert!(matches!(result, Err(Error::Crdt { .. })), "{result:?}");
    assert!(d.lib.log().needs_reseal().unwrap());
    assert!(!readable_anywhere(d._data.path(), SECRET));

    // Going to the background while unlocked finishes the interrupted reseal.
    d.lib.pause().unwrap();
    assert!(!d.lib.log().needs_reseal().unwrap());
    assert!(!readable_anywhere(d.root(), SECRET));
    assert!(!readable_anywhere(d._data.path(), SECRET));
    assert!(
        d.lib
            .open_note("Private/Diary.md.age")
            .unwrap()
            .text()
            .contains(SECRET)
    );
}

#[test]
fn interrupted_reseal_recovers_after_reopen_and_unlock() {
    use crate::crdt::log::{MID_COMPACTION_DELIVERIES, MidCompactionDelivery};

    let d = with_note();
    d.lib.set_up_encryption(PASSWORD, false).unwrap();
    let log_root = d.lib.log().root().to_owned();
    {
        let mut deliveries = MID_COMPACTION_DELIVERIES.lock().unwrap();
        for n in 0..5 {
            deliveries.push(MidCompactionDelivery {
                root: log_root.clone(),
                peer: "d-interrupted-peer".into(),
                doc: "md:other".into(),
                sealed: None,
                plain: Some(update_with(&format!("interruption edit {n}"))),
            });
        }
    }

    let result = d.lib.encrypt_item("Private/Diary.md");
    assert!(matches!(result, Err(Error::Crdt { .. })), "{result:?}");

    let device_id = d.lib.device_id().to_owned();
    let root = d._dir;
    let data = d._data;
    drop(d.lib);

    let reopened = Library::open_with(
        root.path(),
        OpenOptions {
            device_id: Some(device_id),
            app_data_dir: Some(data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    assert!(matches!(
        reopened.open_note("Private/Diary.md.age"),
        Err(Error::Locked)
    ));
    assert!(reopened.log().needs_reseal().unwrap());

    reopened.unlock_encryption(PASSWORD).unwrap();
    assert!(!reopened.log().needs_reseal().unwrap());
    assert!(!readable_anywhere(reopened.root(), SECRET));
    assert!(!readable_anywhere(data.path(), SECRET));
    assert!(
        reopened
            .open_note("Private/Diary.md.age")
            .unwrap()
            .text()
            .contains(SECRET)
    );
}

#[test]
fn repeated_reseal_with_mid_compaction_peer_sealing_protects_interrupted_migration() {
    use crate::crdt::log::{MID_COMPACTION_DELIVERIES, MidCompactionDelivery, RecordKind};

    let (a, _, doc) = decrypted_before_e5();
    let log = a.lib.log();
    let canary = "CANARY-MID-COMPACTION-MIGRATION-SEAL";
    log.append_plain_for_test(&doc, &update_with(canary))
        .unwrap();
    fail_migration_once(&a.lib);
    let own = log.root().join(log.device().as_str());
    assert!(readable_anywhere(&own, canary));

    let sealed = log
        .vault()
        .seal(
            &doc,
            RecordKind::Update as u8,
            &update_with("peer sealing arriving mid-compaction"),
        )
        .unwrap();
    MID_COMPACTION_DELIVERIES
        .lock()
        .unwrap()
        .push(MidCompactionDelivery {
            root: log.root().to_owned(),
            peer: "d-mid-seal-peer".into(),
            doc: doc.clone(),
            sealed: Some(sealed),
            plain: None,
        });

    log.reseal(&HashSet::new()).unwrap();
    log.reseal(&HashSet::new()).unwrap();

    assert!(log.stays_sealed(&doc).unwrap());
    assert!(!log.needs_reseal().unwrap());
    assert!(!readable_anywhere(&own, canary));
    let records = log.read_doc(&doc).unwrap();
    assert!(records.iter().any(|r| contains(r, canary.as_bytes())));
}

#[test]
fn encrypt_item_fails_when_incomplete_peer_segment_freezes_reseal_and_recovers_on_unlock() {
    let d = with_note();
    let plain = d.lib.create_note("Private", "Public").unwrap();
    let note = d.lib.open_note(&plain.path).unwrap();
    note.set_text("Plain sibling note in the same segment\n");
    note.save().unwrap();
    drop(note);
    d.lib.set_up_encryption(PASSWORD, false).unwrap();

    // A truncated peer frame keeps the protection view incomplete and freezes
    // own segments that hold sibling plain documents.
    let peer_dir = d
        .root()
        .join(crate::library::INKSTEAD_DIR)
        .join("crdt")
        .join("d-incomplete-peer");
    std::fs::create_dir_all(&peer_dir).unwrap();
    let peer_seg = peer_dir.join("seg-000001.log");
    let mut partial = crate::crdt::log::MAGIC.to_vec();
    partial.extend_from_slice(&crate::crdt::log::LOG_VERSION.to_le_bytes());
    partial.extend_from_slice(&128u32.to_le_bytes());
    partial.extend_from_slice(b"truncated");
    std::fs::write(&peer_seg, &partial).unwrap();

    let result = d.lib.encrypt_item("Private/Diary.md");
    assert!(matches!(result, Err(Error::Crdt { .. })), "{result:?}");
    assert!(!readable_anywhere(d._data.path(), SECRET));

    // Once the incomplete peer segment is resolved, reopening and unlocking reseals.
    std::fs::remove_file(&peer_seg).unwrap();
    let device_id = d.lib.device_id().to_owned();
    let root = d._dir;
    let data = d._data;
    drop(d.lib);

    let reopened = Library::open_with(
        root.path(),
        OpenOptions {
            device_id: Some(device_id),
            app_data_dir: Some(data.path().to_owned()),
            ..Default::default()
        },
    )
    .unwrap();
    assert!(reopened.log().needs_reseal().unwrap());
    reopened.unlock_encryption(PASSWORD).unwrap();
    assert!(!reopened.log().needs_reseal().unwrap());
    assert!(!readable_anywhere(reopened.root(), SECRET));
    assert!(!readable_anywhere(data.path(), SECRET));
}

#[path = "notebook_writes.rs"]
mod notebook_writes;
