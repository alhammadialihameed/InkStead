// SPDX-License-Identifier: GPL-3.0-or-later

//! The passphrase of an encrypted export (`.zip.age`, SYN-21), and opening
//! one again.

use std::collections::HashSet;
use std::fs;
use std::io::{self, BufRead, Read, Write};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use age::secrecy::SecretString;

use crate::error::{Error, Result};

/// The scrypt work factor of every encrypted export, on every device: never
/// timed on the device, where one slow moment would make a weaker file.
///
/// scrypt needs `128 * r * 2^factor` bytes, and age's `r` is 8, so 18 takes
/// 256 MiB while the key is made, to write a file and to open one. The key
/// of the encrypted notes takes the same (`vault::WORK_FACTOR`).
const WORK_FACTOR: u8 = 18;

/// The highest work factor that is opened. An export can come from anyone,
/// and each step up doubles the memory: 1 GiB at 20, 4 GiB at 22. The check
/// comes before any of it is used. Exports are only ever written with
/// [`WORK_FACTOR`], so nothing higher is needed.
const MAX_WORK_FACTOR: u8 = WORK_FACTOR;

/// The longest header that is read, with the newline of its last line. One
/// with a passphrase takes about 150 bytes; age keeps all of it in memory.
const MAX_HEADER: usize = 64 * 1024;
/// How the last line of a header starts, and how long it is without its
/// newline: 43 characters of base64 follow.
const HEADER_END: &[u8] = b"--- ";
const HEADER_END_LEN: usize = HEADER_END.len() + 43;
/// What age reads between the header and the content.
const NONCE: usize = 16;

/// Why [`decrypt_export`] could not open a file. Nothing was written.
#[derive(Debug, thiserror::Error)]
pub enum DecryptExportError {
    /// The passphrase is wrong, or the part of the header that goes with it
    /// was changed or damaged. age can't tell these apart: both only show
    /// as a file key that doesn't decrypt.
    #[error("the passphrase is wrong, or the start of the file was changed")]
    WrongPassphrase,

    /// The file is cut off, or was changed after it was made, or is no age
    /// file at all. After the header only damage can give this: each part
    /// of the content is checked, and so is its end.
    #[error("this file is damaged, incomplete or not an encrypted export")]
    Damaged,

    /// An age file for a key, such as an automatic backup, not for a
    /// passphrase. No passphrase opens it. This comes from the header
    /// before it can be checked.
    #[error("this file is encrypted for a key, not with a passphrase")]
    EncryptedToKey,

    /// Trying a passphrase would take more memory than is allowed. Nothing
    /// was tried, so this says nothing about the passphrase.
    #[error("opening this file takes too much memory (work factor {required}, at most {maximum})")]
    TooMuchWork { required: u8, maximum: u8 },

    /// An age file of another version than 1.
    #[error("this kind of encrypted file can't be opened")]
    UnknownFormat,

    /// Reading the file or writing the result failed, for example because
    /// the disk is full. `path` says which of the two.
    #[error("{}: {source}", path.display())]
    Io {
        path: PathBuf,
        #[source]
        source: io::Error,
    },
}

impl DecryptExportError {
    fn io(path: &Path, source: io::Error) -> Self {
        DecryptExportError::Io {
            path: path.to_owned(),
            source,
        }
    }

    /// An error while reading `src` through age. Its own errors have no
    /// system error code; the disk's do.
    fn reading(src: &Path, e: io::Error) -> Self {
        let of_age = matches!(
            e.kind(),
            io::ErrorKind::InvalidData | io::ErrorKind::UnexpectedEof
        );
        if of_age && e.raw_os_error().is_none() {
            DecryptExportError::Damaged
        } else {
            DecryptExportError::io(src, e)
        }
    }

    fn opening(src: &Path, e: age::DecryptError) -> Self {
        match e {
            age::DecryptError::DecryptionFailed => DecryptExportError::WrongPassphrase,
            age::DecryptError::ExcessiveWork { required, .. } => DecryptExportError::TooMuchWork {
                required,
                maximum: MAX_WORK_FACTOR,
            },
            age::DecryptError::UnknownFormat => DecryptExportError::UnknownFormat,
            age::DecryptError::Io(e) => DecryptExportError::reading(src, e),
            _ => DecryptExportError::Damaged,
        }
    }
}

/// The age encryptor for an export's passphrase.
pub(super) fn encryptor(passphrase: &str) -> Result<age::Encryptor> {
    encryptor_with(passphrase, WORK_FACTOR)
}

fn encryptor_with(passphrase: &str, work_factor: u8) -> Result<age::Encryptor> {
    let mut recipient = age::scrypt::Recipient::new(SecretString::from(passphrase.to_owned()));
    recipient.set_work_factor(work_factor);
    age::Encryptor::with_recipients(std::iter::once(&recipient as &dyn age::Recipient))
        .map_err(|e| Error::InvalidArgument(format!("age: {e}")))
}

/// Decrypts an encrypted export (`.zip.age`) with its passphrase into `dest`
/// (a `.zip`, replaced when it is there), for the import of such an archive.
///
/// The caller deletes `dest` after the import: it is not encrypted. After an
/// error nothing is left. Only a crash or a power cut can leave the hidden
/// file this writes first; [`remove_decrypt_leftovers`] removes it, which
/// this also does first in the folder of `dest`. So always use the same
/// folder, and call that when the app starts.
pub fn decrypt_export(src: &Path, passphrase: &str, dest: &Path) -> Result<(), DecryptExportError> {
    let dir = match dest.parent() {
        Some(dir) if !dir.as_os_str().is_empty() => dir,
        _ => Path::new("."),
    };
    remove_decrypt_leftovers(dir);
    let mut content = open(src, passphrase)?;
    let mut temp = TempFile::create(dir)?;
    copy(&mut content, src, &mut temp.file, &temp.path)?;
    temp.keep_as(dest)
}

/// Whether a file's first line, the whole of it, names an age version that
/// isn't 1.
fn is_other_version(head: &[u8]) -> bool {
    let Some(end) = head.iter().position(|b| *b == b'\n') else {
        return false;
    };
    head[..end]
        .strip_prefix(b"age-encryption.org/v")
        .is_some_and(|v| !v.is_empty() && v.iter().all(u8::is_ascii_digit) && v != b"1")
}

/// Where a header ends, its last newline included. Its last line is the
/// first one that starts with [`HEADER_END`], which neither a stanza nor
/// base64 can. `None` when that isn't all there, or not as long as it is.
fn header_len(head: &[u8]) -> Option<usize> {
    let mut start = 0;
    loop {
        let line = head[start..].iter().position(|b| *b == b'\n')?;
        if head[start..].starts_with(HEADER_END) {
            return (line == HEADER_END_LEN).then_some(start + line + 1);
        }
        start += line + 1;
    }
}

/// Reads no more than `left` bytes, or everything at `usize::MAX`. age reads
/// each line of a header whole, however long it is, so it only gets as much
/// as the header takes.
struct Limited<R> {
    from: R,
    left: Arc<AtomicUsize>,
}

impl<R: BufRead> BufRead for Limited<R> {
    fn fill_buf(&mut self) -> io::Result<&[u8]> {
        let left = self.left.load(Ordering::Relaxed);
        let buf = self.from.fill_buf()?;
        if left == 0 && !buf.is_empty() {
            return Err(io::ErrorKind::InvalidData.into());
        }
        Ok(&buf[..buf.len().min(left)])
    }

    fn consume(&mut self, n: usize) {
        self.from.consume(n);
        let left = self.left.load(Ordering::Relaxed);
        if left != usize::MAX {
            self.left.store(left.saturating_sub(n), Ordering::Relaxed);
        }
    }
}

impl<R: BufRead> Read for Limited<R> {
    fn read(&mut self, out: &mut [u8]) -> io::Result<usize> {
        let buf = self.fill_buf()?;
        let n = buf.len().min(out.len());
        out[..n].copy_from_slice(&buf[..n]);
        self.consume(n);
        Ok(n)
    }
}

type Content<R> =
    age::stream::StreamReader<Limited<io::Chain<io::Cursor<Vec<u8>>, io::BufReader<R>>>>;

/// The decrypted content of `src`, checked part by part as it is read.
fn open(src: &Path, passphrase: &str) -> Result<Content<fs::File>, DecryptExportError> {
    let file = fs::File::open(src).map_err(|e| DecryptExportError::io(src, e))?;
    open_from(file, src, passphrase)
}

/// [`open`], from what is in `src`. Until the header is checked, this reads
/// [`MAX_HEADER`] bytes, and one buffer more when the nonce is after them.
fn open_from<R: Read>(
    mut from: R,
    src: &Path,
    passphrase: &str,
) -> Result<Content<R>, DecryptExportError> {
    let mut head = Vec::new();
    (&mut from)
        .take(MAX_HEADER as u64)
        .read_to_end(&mut head)
        .map_err(|e| DecryptExportError::io(src, e))?;
    if is_other_version(&head) {
        return Err(DecryptExportError::UnknownFormat);
    }
    let header = header_len(&head).ok_or(DecryptExportError::Damaged)?;
    let left = Arc::new(AtomicUsize::new(header + NONCE));
    let limited = Limited {
        from: io::Cursor::new(head).chain(io::BufReader::new(from)),
        left: Arc::clone(&left),
    };
    let decryptor =
        age::Decryptor::new_buffered(limited).map_err(|e| DecryptExportError::opening(src, e))?;
    left.store(usize::MAX, Ordering::Relaxed);
    if !decryptor.is_scrypt() {
        return Err(DecryptExportError::EncryptedToKey);
    }
    let mut identity = age::scrypt::Identity::new(SecretString::from(passphrase.to_owned()));
    identity.set_max_work_factor(MAX_WORK_FACTOR);
    decryptor
        .decrypt(std::iter::once(&identity as &dyn age::Identity))
        .map_err(|e| DecryptExportError::opening(src, e))
}

/// Copies `from` (read from `src`) into `to` (written to `temp`), so an error
/// says which of the two failed.
fn copy(
    from: &mut impl Read,
    src: &Path,
    to: &mut impl Write,
    temp: &Path,
) -> Result<(), DecryptExportError> {
    let mut buf = vec![0u8; 64 * 1024];
    loop {
        let n = match from.read(&mut buf) {
            Ok(0) => return Ok(()),
            Ok(n) => n,
            Err(e) if e.kind() == io::ErrorKind::Interrupted => continue,
            Err(e) => return Err(DecryptExportError::reading(src, e)),
        };
        to.write_all(&buf[..n])
            .map_err(|e| DecryptExportError::io(temp, e))?;
    }
}

// The decrypted file before it has its name.

const TEMP_START: &str = ".inkstead-decrypt-";
const TEMP_END: &str = ".inkstead-tmp";
/// Where files can't be locked, a file that didn't change for this long
/// isn't being written any more.
const TEMP_IDLE: Duration = Duration::from_secs(60 * 60);

/// A name for a temporary file: 16 random bytes and a check value made from
/// them, so a file that something else made can't have such a name by
/// accident.
fn temp_name() -> String {
    let random = crate::sync::crypto::random::<16>();
    format!(
        "{TEMP_START}{}-{}{TEMP_END}",
        crate::util::hex(&random),
        temp_check(&random)
    )
}

fn temp_check(random: &[u8]) -> String {
    let key = blake3::derive_key("inkstead 2026-11 decrypted export temp name v1", random);
    crate::util::hex(&key[..8])
}

fn is_temp_name(name: &str) -> bool {
    let Some((random, check)) = name
        .strip_prefix(TEMP_START)
        .and_then(|n| n.strip_suffix(TEMP_END))
        .and_then(|n| n.split_once('-'))
    else {
        return false;
    };
    crate::util::unhex(random).is_some_and(|r| r.len() == 16 && temp_check(&r) == check)
}

/// The temporary files this process is writing, by name.
static WRITING: Mutex<Option<HashSet<String>>> = Mutex::new(None);

fn writing() -> MutexGuard<'static, Option<HashSet<String>>> {
    WRITING.lock().unwrap_or_else(PoisonError::into_inner)
}

/// A temporary file of its own, removed when it is dropped unless
/// [`TempFile::keep_as`] gave it its name. Locked while it is written, so
/// [`remove_decrypt_leftovers`] in another process leaves it alone.
struct TempFile {
    file: fs::File,
    path: PathBuf,
    name: String,
    kept: bool,
}

impl TempFile {
    fn create(dir: &Path) -> Result<TempFile, DecryptExportError> {
        let name = temp_name();
        let path = dir.join(&name);
        // Before the file is there, so a cleanup in this process skips it.
        writing().get_or_insert_default().insert(name.clone());
        let mut options = fs::OpenOptions::new();
        options.write(true).create_new(true);
        #[cfg(unix)]
        {
            use std::os::unix::fs::OpenOptionsExt;
            options.mode(0o600);
        }
        match options.open(&path) {
            Ok(file) => {
                // Not every system can lock a file: see `TEMP_IDLE`.
                let _ = file.try_lock();
                Ok(TempFile {
                    file,
                    path,
                    name,
                    kept: false,
                })
            }
            Err(e) => {
                writing().get_or_insert_default().remove(&name);
                Err(DecryptExportError::io(&path, e))
            }
        }
    }

    /// Gives the finished file its name. It stays locked until it has it.
    fn keep_as(mut self, dest: &Path) -> Result<(), DecryptExportError> {
        self.file
            .sync_all()
            .map_err(|e| DecryptExportError::io(&self.path, e))?;
        fs::rename(&self.path, dest).map_err(|e| DecryptExportError::io(dest, e))?;
        self.kept = true;
        Ok(())
    }
}

impl Drop for TempFile {
    fn drop(&mut self) {
        if !self.kept {
            let _ = fs::remove_file(&self.path);
        }
        writing().get_or_insert_default().remove(&self.name);
    }
}

/// Removes what a crash or a power cut left in `dir` while
/// [`decrypt_export`] was writing there: the hidden, unencrypted file that
/// didn't get its name yet. Returns how many files were removed.
///
/// Only a regular file directly in `dir` with a name [`decrypt_export`]
/// makes is ever removed, never a folder or a link, and not while it is
/// being written. A file that can't be removed stays for the next time.
pub fn remove_decrypt_leftovers(dir: &Path) -> u32 {
    let Ok(entries) = fs::read_dir(dir) else {
        return 0;
    };
    let mut removed = 0;
    for entry in entries.flatten() {
        let Ok(name) = entry.file_name().into_string() else {
            continue;
        };
        // The entry's own type: a link is not followed.
        let is_file = entry.file_type().is_ok_and(|t| t.is_file());
        if !is_file || !is_temp_name(&name) {
            continue;
        }
        if writing().as_ref().is_some_and(|w| w.contains(&name)) {
            continue;
        }
        let path = entry.path();
        let Ok(file) = fs::File::open(&path) else {
            continue;
        };
        // The lock is kept until the file is gone.
        let unused = match file.try_lock() {
            Ok(()) => true,
            Err(fs::TryLockError::WouldBlock) => false,
            Err(fs::TryLockError::Error(_)) => is_idle(&file),
        };
        if unused && fs::remove_file(&path).is_ok() {
            removed += 1;
        }
    }
    removed
}

/// Whether a file wasn't changed for [`TEMP_IDLE`]. A time in the future
/// counts as just changed.
fn is_idle(file: &fs::File) -> bool {
    file.metadata()
        .and_then(|m| m.modified())
        .is_ok_and(|t| t.elapsed().is_ok_and(|e| e >= TEMP_IDLE))
}

#[cfg(test)]
mod tests {
    use std::time::SystemTime;

    use super::*;

    const PASSPHRASE: &str = "correct horse battery";

    /// What an age file with this content is, with little work to open it.
    fn sealed(content: &[u8]) -> Vec<u8> {
        sealed_by(encryptor_with(PASSPHRASE, 10).unwrap(), content)
    }

    fn sealed_by(encryptor: age::Encryptor, content: &[u8]) -> Vec<u8> {
        let mut out = encryptor.wrap_output(Vec::new()).unwrap();
        out.write_all(content).unwrap();
        out.finish().unwrap()
    }

    /// Where the header ends and the 16 bytes before the content start.
    fn header_end(file: &[u8]) -> usize {
        let mac = file.windows(5).position(|w| w == b"\n--- ").unwrap() + 1;
        mac + file[mac..].iter().position(|b| *b == b'\n').unwrap() + 1
    }

    /// The file with another work factor in its header.
    fn with_factor(file: &[u8], factor: &str) -> Vec<u8> {
        let end = file.windows(4).position(|w| w == b" 10\n").unwrap();
        [
            &file[..end],
            format!(" {factor}\n").as_bytes(),
            &file[end + 4..],
        ]
        .concat()
    }

    struct Setup {
        dir: tempfile::TempDir,
        src: PathBuf,
        _outside: tempfile::TempDir,
    }

    impl Setup {
        fn new() -> Setup {
            let outside = tempfile::tempdir().unwrap();
            Setup {
                dir: tempfile::tempdir().unwrap(),
                src: outside.path().join("Export.zip.age"),
                _outside: outside,
            }
        }

        fn dest(&self) -> PathBuf {
            self.dir.path().join("Export.zip")
        }

        fn decrypt(&self, file: &[u8], passphrase: &str) -> Result<Vec<u8>, DecryptExportError> {
            fs::write(&self.src, file).unwrap();
            decrypt_export(&self.src, passphrase, &self.dest())?;
            let content = fs::read(self.dest()).unwrap();
            fs::remove_file(self.dest()).unwrap();
            Ok(content)
        }

        /// The error of a file that doesn't open; it leaves nothing behind.
        fn refused(&self, file: &[u8], passphrase: &str) -> DecryptExportError {
            let error = self.decrypt(file, passphrase).unwrap_err();
            assert_eq!(self.names(), Vec::<String>::new(), "after {error:?}");
            error
        }

        fn names(&self) -> Vec<String> {
            let mut names: Vec<String> = fs::read_dir(self.dir.path())
                .unwrap()
                .map(|e| e.unwrap().file_name().into_string().unwrap())
                .collect();
            names.sort();
            names
        }
    }

    #[test]
    fn a_file_opens_with_its_passphrase() {
        let s = Setup::new();
        // Nothing, less than one part, and exactly and more than some parts.
        for size in [0, 1000, 2 * 64 * 1024, 200_000] {
            let content = vec![7u8; size];
            let opened = s.decrypt(&sealed(&content), PASSPHRASE).unwrap();
            assert!(opened == content, "{size} bytes");
        }
        assert!(s.names().is_empty());
    }

    #[test]
    fn a_wrong_passphrase_and_a_changed_start_are_the_same_error() {
        use DecryptExportError::WrongPassphrase;
        let s = Setup::new();
        let file = sealed(b"content");
        assert!(matches!(s.refused(&file, "wrong"), WrongPassphrase));
        assert!(matches!(s.refused(&file, ""), WrongPassphrase));
        // With the right passphrase: another work factor, and a changed
        // salt. age can't tell these from a wrong passphrase.
        let factor = with_factor(&file, "11");
        assert!(matches!(s.refused(&factor, PASSPHRASE), WrongPassphrase));
        let mut salt = file.clone();
        let at = b"age-encryption.org/v1\n-> scrypt ".len();
        salt[at] = if salt[at] == b'A' { b'B' } else { b'A' };
        assert!(matches!(s.refused(&salt, PASSPHRASE), WrongPassphrase));
    }

    #[test]
    fn a_changed_or_cut_off_file_is_damaged() {
        let s = Setup::new();
        let damaged = |file: &[u8], what: &str| {
            let error = s.refused(file, PASSPHRASE);
            assert!(
                matches!(error, DecryptExportError::Damaged),
                "{what}: {error:?}"
            );
        };
        let file = sealed(&vec![7u8; 200_000]);
        let header = header_end(&file);
        let content = header + 16;
        let part = 64 * 1024 + 16;

        // The header's check value, the bytes before the content, its
        // first, a later and its last part.
        for at in [
            header - 10,
            header + 3,
            content + 5,
            content + part + 5,
            file.len() - 1,
        ] {
            let mut changed = file.clone();
            changed[at] = if changed[at] == b'A' { b'B' } else { b'A' };
            damaged(&changed, &format!("changed at {at} of {}", file.len()));
        }
        // In the header, at its end, in and after the bytes before the
        // content, in a part, exactly after one or more, and at the end.
        for len in [
            0,
            10,
            header - 10,
            header,
            header + 8,
            content,
            content + 100,
            content + part,
            content + 2 * part,
            file.len() - 1,
        ] {
            damaged(&file[..len], &format!("cut at {len} of {}", file.len()));
        }
        damaged(&[&file[..], b"more"].concat(), "something after the end");
        damaged(b"PK\x03\x04 a plain zip", "a zip");
        let endless = [b"age-encryption.org/v1\n-> ".to_vec(), vec![b'a'; 100_000]].concat();
        damaged(&endless, "a header without an end");
        let late = [endless, b"\n--- ".to_vec()].concat();
        damaged(&late, "a header that is too long");
    }

    /// Fails when more than `left` bytes are read from it: the header has to
    /// be refused or opened before.
    struct Counted<R> {
        from: R,
        left: usize,
    }

    impl<R: Read> Read for Counted<R> {
        fn read(&mut self, out: &mut [u8]) -> io::Result<usize> {
            let n = self.from.read(out)?;
            self.left = self.left.checked_sub(n).expect("too much was read");
            Ok(n)
        }
    }

    /// Opens `file` followed by bytes without an end, and without a newline.
    fn open_endless(file: &[u8], extra: usize) -> Result<(), DecryptExportError> {
        let from = Counted {
            from: file.chain(io::repeat(b'A')),
            left: MAX_HEADER + extra,
        };
        open_from(from, Path::new("endless.age"), PASSPHRASE).map(drop)
    }

    #[test]
    fn no_header_makes_it_read_more_than_the_limit() {
        let start = &b"age-encryption.org/v1\n-> scrypt AAAAAAAAAAAAAAAAAAAAAA 11\n"[..];
        let body = &[b'A'; 43][..];
        let end = [&b"\n--- "[..], body].concat();
        for (what, parts) in [
            ("nothing", vec![]),
            ("no end", vec![start, body]),
            (
                "a last line without an end",
                vec![start, body, &b"\n--- "[..]],
            ),
            (
                "a last line that is too short",
                vec![start, body, b"\n--- AAAA\n"],
            ),
            (
                "a last line that is too long",
                vec![start, body, &end[..], b"A\n"],
            ),
            (
                "a short one in a stanza",
                vec![start, b"--- \n", body, &end[..], b"\n"],
            ),
            (
                "a whole one in a stanza",
                vec![start, &end[1..], b"\n", body, &end[..], b"\n"],
            ),
            (
                "a stanza without an end",
                vec![start, &[b'A'; 64][..], b"\n"],
            ),
        ] {
            let error = open_endless(&parts.concat(), 0).unwrap_err();
            assert!(
                matches!(error, DecryptExportError::Damaged),
                "{what}: {error:?}"
            );
        }
    }

    #[test]
    fn a_header_may_be_as_long_as_the_limit() {
        // Where it ends is found, with its newline inside the limit only.
        let end = [&b"--- "[..], &[b'A'; 43], b"\n"].concat();
        let lines = |len: usize| {
            let mut head = b"x\n".repeat(len / 2);
            head.resize(len - 1, b'x');
            head.push(b'\n');
            head
        };
        let at_limit = [lines(MAX_HEADER - end.len()), end.clone()].concat();
        assert_eq!(header_len(&at_limit), Some(MAX_HEADER));
        let over = [lines(MAX_HEADER - end.len() + 1), end].concat();
        assert_eq!(over[MAX_HEADER], b'\n');
        assert_eq!(header_len(&over[..MAX_HEADER]), None);
        assert_eq!(header_len(&over), Some(MAX_HEADER + 1));

        // A real one is opened without reading any more.
        let s = Setup::new();
        let file = sealed(&vec![7u8; 200_000]);
        assert_eq!(header_len(&file), Some(header_end(&file)));
        open_endless(&file, 0).unwrap();
        assert_eq!(s.decrypt(&file, PASSPHRASE).unwrap(), vec![7u8; 200_000]);
    }

    /// A valid header close to the limit: 98 bytes for each recipient. The
    /// last 2 KiB are for what age adds.
    #[test]
    fn a_long_header_is_read_whole() {
        let recipients: Vec<age::x25519::Recipient> = (0..(MAX_HEADER - 2048) / 98)
            .map(|_| age::x25519::Identity::generate().to_public())
            .collect();
        let recipients = recipients.iter().map(|r| r as &dyn age::Recipient);
        let encryptor = age::Encryptor::with_recipients(recipients).unwrap();
        let file = sealed_by(encryptor, b"a backup");
        let header = header_end(&file);
        assert!((60_000..=MAX_HEADER).contains(&header), "{header}");
        let error = open_endless(&file, 0).unwrap_err();
        assert!(
            matches!(error, DecryptExportError::EncryptedToKey),
            "{error:?}"
        );
    }

    #[test]
    fn age_never_gets_more_than_the_limit() {
        let left = Arc::new(AtomicUsize::new(5));
        let mut limited = Limited {
            from: &b"0123456789"[..],
            left: Arc::clone(&left),
        };
        let mut line = Vec::new();
        let error = limited.read_until(b'\n', &mut line).unwrap_err();
        assert_eq!(error.kind(), io::ErrorKind::InvalidData);
        assert_eq!(line, b"01234");
        left.store(usize::MAX, Ordering::Relaxed);
        limited.read_to_end(&mut line).unwrap();
        assert_eq!(line, b"0123456789");
        // At the limit and the end at once, it is only the end.
        let mut whole = Limited {
            from: &b"01"[..],
            left: Arc::new(AtomicUsize::new(2)),
        };
        assert_eq!(whole.read_until(b'\n', &mut Vec::new()).unwrap(), 2);
    }

    #[test]
    fn a_file_for_a_key_or_of_another_version_says_so() {
        let s = Setup::new();
        let key = age::x25519::Identity::generate().to_public();
        let recipients = std::iter::once(&key as &dyn age::Recipient);
        let encryptor = age::Encryptor::with_recipients(recipients).unwrap();
        let error = s.refused(&sealed_by(encryptor, b"a backup"), PASSPHRASE);
        assert!(
            matches!(error, DecryptExportError::EncryptedToKey),
            "{error:?}"
        );

        let next = [&b"age-encryption.org/v2\n"[..], &sealed(b"content")[22..]].concat();
        let error = s.refused(&next, PASSPHRASE);
        assert!(
            matches!(error, DecryptExportError::UnknownFormat),
            "{error:?}"
        );
        // Cut off in that line, it could be any version.
        for cut in [19, 20, 21] {
            let error = s.refused(&next[..cut], PASSPHRASE);
            assert!(
                matches!(error, DecryptExportError::Damaged),
                "{cut}: {error:?}"
            );
        }
    }

    /// The factor is refused before any work: at 30 it would be 1 TiB.
    #[test]
    fn too_much_work_is_refused_before_it_starts() {
        let s = Setup::new();
        let file = sealed(b"content");
        for factor in [MAX_WORK_FACTOR + 1, 22, 30, 63] {
            match s.refused(&with_factor(&file, &factor.to_string()), PASSPHRASE) {
                DecryptExportError::TooMuchWork { required, maximum } => {
                    assert_eq!((required, maximum), (factor, 18));
                }
                error => panic!("{factor}: {error:?}"),
            }
        }
    }

    /// The real factor, as every device writes and reads it.
    #[test]
    fn exports_have_one_fixed_work_factor_that_opens() {
        assert_eq!((WORK_FACTOR, MAX_WORK_FACTOR), (18, 18));
        let s = Setup::new();
        let file = sealed_by(encryptor(PASSPHRASE).unwrap(), b"content");
        let header = String::from_utf8_lossy(&file[..header_end(&file)]).into_owned();
        let line = header.lines().nth(1).unwrap();
        assert!(
            line.starts_with("-> scrypt ") && line.ends_with(" 18"),
            "{line}"
        );
        assert_eq!(s.decrypt(&file, PASSPHRASE).unwrap(), b"content");
    }

    #[test]
    fn disk_errors_are_not_damage() {
        use DecryptExportError::Io;
        let s = Setup::new();
        let gone = s.dir.path().join("gone.zip.age");
        let error = decrypt_export(&gone, PASSPHRASE, &s.dest()).unwrap_err();
        assert!(
            matches!(&error, Io { path, .. } if *path == gone),
            "{error:?}"
        );
        fs::write(&s.src, sealed(b"content")).unwrap();
        let nowhere = s.dir.path().join("no folder/Export.zip");
        let error = decrypt_export(&s.src, PASSPHRASE, &nowhere).unwrap_err();
        assert!(matches!(error, Io { .. }), "{error:?}");
        assert!(s.names().is_empty());

        /// Fails with this system error.
        struct Broken(i32);
        impl Read for Broken {
            fn read(&mut self, _: &mut [u8]) -> io::Result<usize> {
                Err(io::Error::from_raw_os_error(self.0))
            }
        }
        impl Write for Broken {
            fn write(&mut self, _: &[u8]) -> io::Result<usize> {
                Err(io::Error::from_raw_os_error(self.0))
            }
            fn flush(&mut self) -> io::Result<()> {
                Ok(())
            }
        }
        let (src, temp) = (Path::new("src"), Path::new("temp"));
        // 5 is EIO, 28 is ENOSPC: the disk is full.
        let error = copy(&mut Broken(5), src, &mut Vec::new(), temp).unwrap_err();
        assert!(
            matches!(&error, Io { path, source } if path == src && source.raw_os_error() == Some(5)),
            "{error:?}"
        );
        let error = copy(&mut &b"content"[..], src, &mut Broken(28), temp).unwrap_err();
        assert!(
            matches!(&error, Io { path, source } if path == temp && source.raw_os_error() == Some(28)),
            "{error:?}"
        );
    }

    #[test]
    fn a_failed_rename_leaves_nothing_decrypted() {
        let s = Setup::new();
        fs::write(&s.src, sealed(b"content")).unwrap();
        // A folder that isn't empty has the name already.
        fs::create_dir(s.dest()).unwrap();
        fs::write(s.dest().join("mine.txt"), "mine").unwrap();
        let error = decrypt_export(&s.src, PASSPHRASE, &s.dest()).unwrap_err();
        assert!(
            matches!(&error, DecryptExportError::Io { path, .. } if *path == s.dest()),
            "{error:?}"
        );
        assert_eq!(s.names(), ["Export.zip"]);
        assert_eq!(fs::read(s.dest().join("mine.txt")).unwrap(), b"mine");
    }

    #[test]
    fn what_a_crash_left_goes_the_next_time() {
        let s = Setup::new();
        let left = s.dir.path().join(temp_name());
        fs::write(&left, "decrypted").unwrap();
        assert_eq!(
            s.decrypt(&sealed(b"content"), PASSPHRASE).unwrap(),
            b"content"
        );
        assert!(!left.exists());
        // Also when the file doesn't open, and when the app starts.
        fs::write(&left, "decrypted").unwrap();
        s.refused(&sealed(b"content"), "wrong");
        fs::write(&left, "decrypted").unwrap();
        assert_eq!(remove_decrypt_leftovers(s.dir.path()), 1);
        assert_eq!(remove_decrypt_leftovers(s.dir.path()), 0);
        assert_eq!(remove_decrypt_leftovers(&s.dir.path().join("gone")), 0);
    }

    #[test]
    fn only_its_own_files_are_removed() {
        let s = Setup::new();
        let name = temp_name();
        assert!(is_temp_name(&name));
        let random = &name[TEMP_START.len()..TEMP_START.len() + 32];
        let mut others = vec![
            // Almost the name: no check value, a wrong one, other ends.
            format!("{TEMP_START}{random}{TEMP_END}"),
            format!("{TEMP_START}{random}-0123456789abcdef{TEMP_END}"),
            format!("{TEMP_START}-{}{TEMP_END}", temp_check(&[])),
            format!("{name}.zip"),
            name[1..].to_owned(),
            // The temporary files of the rest of the core, and any other.
            ".Waves.md.123-4.inkstead-tmp".to_owned(),
            "Export.zip.inkstead-tmp".to_owned(),
            "Export.zip".to_owned(),
        ];
        for other in &others {
            assert!(!is_temp_name(other), "{other}");
            fs::write(s.dir.path().join(other), "mine").unwrap();
        }
        // A folder with such a name, also with such a file in it.
        let folder = temp_name();
        fs::create_dir(s.dir.path().join(&folder)).unwrap();
        fs::write(s.dir.path().join(&folder).join(temp_name()), "mine").unwrap();
        others.push(folder.clone());
        // A link with such a name, and the file it leads to.
        #[cfg(unix)]
        {
            let link = temp_name();
            let target = s.dir.path().join("Export.zip");
            std::os::unix::fs::symlink(&target, s.dir.path().join(&link)).unwrap();
            others.push(link);
        }
        assert_eq!(remove_decrypt_leftovers(s.dir.path()), 0);
        others.sort();
        assert_eq!(s.names(), others);
        let inside = s.dir.path().join(&folder);
        assert_eq!(fs::read_dir(inside).unwrap().count(), 1);
        assert_eq!(fs::read(s.dir.path().join("Export.zip")).unwrap(), b"mine");
    }

    #[test]
    fn a_file_that_is_being_written_stays() {
        let s = Setup::new();
        // In this process: by its name. It goes when it is dropped.
        let temp = TempFile::create(s.dir.path()).unwrap();
        assert!(is_temp_name(&temp.name));
        assert_eq!(remove_decrypt_leftovers(s.dir.path()), 0);
        assert_eq!(s.names(), [temp.name.clone()]);
        drop(temp);
        assert!(s.names().is_empty());

        // In another process: by its lock, where files can be locked.
        let path = s.dir.path().join(temp_name());
        let other = fs::File::create(&path).unwrap();
        if other.try_lock().is_ok() {
            assert_eq!(remove_decrypt_leftovers(s.dir.path()), 0);
            assert!(path.exists());
        }
        drop(other);
        assert_eq!(remove_decrypt_leftovers(s.dir.path()), 1);
    }

    #[cfg(unix)]
    #[test]
    fn only_this_user_can_read_the_decrypted_file() {
        use std::os::unix::fs::PermissionsExt;
        let s = Setup::new();
        let temp = TempFile::create(s.dir.path()).unwrap();
        let mode = fs::metadata(&temp.path).unwrap().permissions().mode();
        assert_eq!(mode & 0o777, 0o600);
    }

    /// Without locks, only a file that didn't change for an hour goes.
    #[test]
    fn a_file_counts_as_unused_after_an_hour() {
        let s = Setup::new();
        let file = fs::File::create(s.dir.path().join("file")).unwrap();
        let now = SystemTime::now();
        for (time, idle) in [
            (now, false),
            (now - TEMP_IDLE + Duration::from_secs(60), false),
            (now - TEMP_IDLE - Duration::from_secs(60), true),
            (now + Duration::from_secs(60), false),
        ] {
            file.set_modified(time).unwrap();
            assert_eq!(is_idle(&file), idle);
        }
    }
}
