// SPDX-License-Identifier: GPL-3.0-or-later

use std::fs;
use std::io::{Cursor, Read as _, Write as _};

use age::secrecy::SecretString;
use inkstead_core::exchange::{EXPORT_MARKER, EXPORT_README, ImportSource};
use inkstead_core::{Error, Library, SortOrder};

const PASSWORD: &str = "  Library export café  ";

#[test]
fn encrypted_export_is_a_standard_age_zip_and_imports_as_a_copy() {
    inkstead_core::vault::set_work_factor_for_test(10);
    let tmp = tempfile::tempdir().unwrap();
    let root = tmp.path().join("Source");
    let source = Library::open(&root).unwrap();
    source.create_folder("", "Courses").unwrap();
    let item = source.create_note("Courses", "Public").unwrap();
    let note = source.open_note(&item.path).unwrap();
    note.set_text("# Public\nUnsaved text");
    let secret = source.create_note("Courses", "Private").unwrap();
    source
        .set_up_encryption("jetstream unroll lantern comet", false)
        .unwrap();
    let secret = source.encrypt_item(&secret.path).unwrap();
    source.lock_encryption().unwrap();
    let sealed = fs::read(root.join(&secret.path)).unwrap();

    let out = tmp.path().join("exports");
    let path = source
        .export_encrypted_library(&out, true, PASSWORD)
        .unwrap();
    assert!(path.to_str().unwrap().ends_with(".zip.age"));
    let ciphertext = fs::read(&path).unwrap();
    assert!(ciphertext.starts_with(b"age-encryption.org/v1\n-> scrypt "));
    assert!(
        !ciphertext
            .windows(b"Public.md".len())
            .any(|w| w == b"Public.md")
    );
    let decryptor = age::Decryptor::new(ciphertext.as_slice()).unwrap();
    let identity = age::scrypt::Identity::new(SecretString::from(PASSWORD.to_owned()));
    let mut stream = decryptor
        .decrypt([&identity as &dyn age::Identity].into_iter())
        .unwrap();
    let mut bytes = Vec::new();
    stream.read_to_end(&mut bytes).unwrap();
    let mut zip = zip::ZipArchive::new(Cursor::new(bytes)).unwrap();
    assert!(zip.by_name(EXPORT_README).is_ok());
    let marker: serde_json::Value =
        serde_json::from_reader(zip.by_name(EXPORT_MARKER).unwrap()).unwrap();
    assert_eq!(marker["history"], true);
    let top = marker["root"].as_str().unwrap();
    let names: Vec<_> = (0..zip.len())
        .map(|i| zip.by_index_raw(i).unwrap().name().unwrap().into_owned())
        .collect();
    assert!(
        names
            .iter()
            .any(|name| name.starts_with(&format!("{top}/.inkstead/crdt/")))
    );
    assert!(!names.iter().any(|name| name.contains(".inkstead/keys/")));
    assert!(!names.contains(&format!("{top}/Courses/Private.md")));
    let mut inner = Vec::new();
    zip.by_name(&format!("{top}/{}", secret.path))
        .unwrap()
        .read_to_end(&mut inner)
        .unwrap();
    assert_eq!(inner, sealed);

    let target = Library::open(tmp.path().join("Target")).unwrap();
    let report = target
        .import_encrypted_archive(&path, "", PASSWORD)
        .unwrap();
    assert_eq!(report.source, ImportSource::Inkstead);
    assert_eq!(report.folder, top);
    assert!(
        fs::read_to_string(target.root().join(&report.folder).join(item.path))
            .unwrap()
            .contains("Unsaved text")
    );
    assert_eq!(
        fs::read(target.root().join(&report.folder).join(secret.path)).unwrap(),
        sealed
    );
    assert!(
        !target
            .root()
            .join(&report.folder)
            .join(".inkstead")
            .exists()
    );
    assert_eq!(fs::read_dir(&out).unwrap().count(), 1);
}

#[test]
fn missing_password_wrong_password_and_damage_leave_no_import() {
    inkstead_core::vault::set_work_factor_for_test(10);
    let tmp = tempfile::tempdir().unwrap();
    let target = Library::open(tmp.path().join("Target")).unwrap();
    let out = tmp.path().join("exports");
    assert!(matches!(
        target.export_encrypted_library(&out, false, ""),
        Err(Error::PasswordRequired)
    ));
    assert!(!out.exists());

    let path = tmp.path().join("Other.ZIP.AGE");
    let mut zip = zip::ZipWriter::new(Cursor::new(Vec::new()));
    zip.start_file(
        "Note.md",
        zip::write::SimpleFileOptions::default().compression_method(zip::CompressionMethod::Stored),
    )
    .unwrap();
    zip.write_all(b"# A note\n").unwrap();
    zip.write_all(&[b' '; 64 * 1024]).unwrap();
    let zip = zip.finish().unwrap().into_inner();
    let mut recipient = age::scrypt::Recipient::new(SecretString::from(PASSWORD.to_owned()));
    recipient.set_work_factor(10);
    let encrypt = |bytes: &[u8], armored| {
        let encryptor =
            age::Encryptor::with_recipients([&recipient as &dyn age::Recipient].into_iter())
                .unwrap();
        let armor = age::armor::ArmoredWriter::wrap_output(Vec::new(), armored).unwrap();
        let mut writer = encryptor.wrap_output(armor).unwrap();
        writer.write_all(bytes).unwrap();
        writer.finish().unwrap().finish().unwrap()
    };
    let ciphertext = encrypt(&zip, age::armor::Format::Binary);
    fs::write(&path, &ciphertext).unwrap();
    assert!(matches!(
        target.import_archive(&path, ""),
        Err(Error::PasswordRequired)
    ));
    assert!(matches!(
        target.import_encrypted_archive(&path, "", ""),
        Err(Error::PasswordRequired)
    ));
    assert!(matches!(
        target.import_encrypted_archive(&path, "", PASSWORD.trim()),
        Err(Error::WrongPassword)
    ));

    let mut changed = ciphertext.clone();
    *changed.last_mut().unwrap() ^= 1;
    let mut extended = ciphertext.clone();
    extended.push(0);
    for bad in [
        b"invalid age header".to_vec(),
        changed,
        extended,
        ciphertext[..ciphertext.len() - 1].to_vec(),
        encrypt(b"invalid ZIP", age::armor::Format::Binary),
    ] {
        fs::write(&path, bad).unwrap();
        assert!(matches!(
            target.import_encrypted_archive(&path, "", PASSWORD),
            Err(Error::Format { .. })
        ));
        assert!(
            target
                .list_folder("", SortOrder::default())
                .unwrap()
                .is_empty()
        );
        assert_eq!(
            fs::read_dir(target.root().join(".inkstead/import-tmp"))
                .map(|d| d.count())
                .unwrap_or(0),
            0
        );
    }

    fs::write(&path, encrypt(&zip, age::armor::Format::AsciiArmor)).unwrap();
    let report = target
        .import_encrypted_archive(&path, "", PASSWORD)
        .unwrap();
    assert_eq!(report.folder, "Other");
    assert_eq!(report.notes, 1);
}
