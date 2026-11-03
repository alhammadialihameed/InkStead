// SPDX-License-Identifier: GPL-3.0-or-later

//! Native crashes on Android 10 (PLT-14). From Android 11 the app reads
//! `ApplicationExitInfo` on the next launch; Android 10 has nothing like
//! it, so there the core catches the fatal signals itself and writes the
//! same `pending-*.txt` file the app's own handlers write (kind `signal`):
//! the signal, the fault address, the time, whether it was early, and up to
//! 64 frames as `#00 pc 0x1234 libinkstead_ffi.so (symbol+16)`, with the
//! address relative to its library so the kept symbols can turn it back
//! (`llvm-symbolizer`, `ndk-stack`), followed by the image lines of the
//! app's libraries with their build ids and load addresses, made at install
//! (see `images`), so a server can do the same. The next launch hands it to
//! the core, which cleans it like every report.
//!
//! The handler allocates nothing: the path is made beforehand, the text
//! goes into a static buffer, and it calls only `clock_gettime`, `open`,
//! `write` and `close`, plus the unwinder and `dladdr` for the frames,
//! which every crash reporter on Android leans on. Then it puts back the
//! handler it found (ART's chain ends in debuggerd's) and lets that one run,
//! so the system's tombstone is written as before. Plain Unix, so the tests
//! run on the Mac.

#[cfg(target_os = "android")]
use std::ffi::c_char;
use std::ffi::{CString, c_int, c_void};
use std::mem::MaybeUninit;
use std::os::unix::ffi::OsStrExt;
use std::path::Path;
use std::sync::OnceLock;
use std::sync::atomic::{AtomicBool, AtomicI64, Ordering};

use super::unwind::{Buffer, write_frames};

/// The file a signal writes, next to the app's own pending files.
pub(crate) const FILE_NAME: &str = "pending-native.txt";
const EARLY_MS: i64 = 10_000;

const SIGNALS: [(c_int, &str); 6] = [
    (libc::SIGSEGV, "SIGSEGV"),
    (libc::SIGBUS, "SIGBUS"),
    (libc::SIGILL, "SIGILL"),
    (libc::SIGFPE, "SIGFPE"),
    (libc::SIGABRT, "SIGABRT"),
    (libc::SIGTRAP, "SIGTRAP"),
];

static INSTALLED: AtomicBool = AtomicBool::new(false);
static IN_HANDLER: AtomicBool = AtomicBool::new(false);
static LAUNCH_MS: AtomicI64 = AtomicI64::new(0);
static PATH: OnceLock<CString> = OnceLock::new();
/// The image lines of this process, made at install (see `images`).
static IMAGES: OnceLock<String> = OnceLock::new();
/// The handlers that were there before, per signal number.
static mut PREVIOUS: [MaybeUninit<libc::sigaction>; 32] = [const { MaybeUninit::uninit() }; 32];
/// The file's text, built here: a signal handler may not allocate.
static mut BUFFER: Buffer = Buffer::new();

/// Installs the handlers once per process; later calls do nothing. False
/// when the folder's path can't be a C string.
pub(crate) fn install(dir: &Path, launch_ms: i64) -> bool {
    let Ok(path) = CString::new(dir.join(FILE_NAME).as_os_str().as_bytes()) else {
        return false;
    };
    if INSTALLED.swap(true, Ordering::SeqCst) {
        return true;
    }
    let _ = PATH.set(path);
    let lines: String = super::images::loaded()
        .iter()
        .map(|i| i.to_line() + "\n")
        .collect();
    let _ = IMAGES.set(lines);
    LAUNCH_MS.store(launch_ms, Ordering::SeqCst);
    for (number, _) in SIGNALS {
        // SAFETY: a zeroed sigaction is valid; PREVIOUS is only written
        // here, once, before any of our handlers can run.
        unsafe {
            let mut action: libc::sigaction = std::mem::zeroed();
            action.sa_sigaction = on_signal as *const () as usize;
            // On the thread's alternate stack, which bionic gives every
            // thread, so a stack overflow is caught too.
            action.sa_flags = libc::SA_SIGINFO | libc::SA_ONSTACK;
            libc::sigemptyset(&mut action.sa_mask);
            let previous = &raw mut PREVIOUS[number as usize];
            libc::sigaction(number, &action, (*previous).as_mut_ptr());
        }
    }
    true
}

/// The Android version's API level (`ro.build.version.sdk`), 0 when it
/// can't be read.
#[cfg(target_os = "android")]
pub(crate) fn android_api_level() -> i32 {
    let mut value = [0 as c_char; libc::PROP_VALUE_MAX as usize];
    // SAFETY: the buffer has the PROP_VALUE_MAX bytes the call may fill.
    let len = unsafe {
        libc::__system_property_get(c"ro.build.version.sdk".as_ptr(), value.as_mut_ptr())
    };
    // c_char is unsigned on Android's arm64 and signed elsewhere.
    #[allow(clippy::unnecessary_cast)]
    let bytes: Vec<u8> = value[..len.max(0) as usize]
        .iter()
        .map(|&c| c as u8)
        .collect();
    std::str::from_utf8(&bytes)
        .ok()
        .and_then(|s| s.trim().parse().ok())
        .unwrap_or(0)
}

extern "C" fn on_signal(number: c_int, info: *mut libc::siginfo_t, _context: *mut c_void) {
    if !IN_HANDLER.swap(true, Ordering::SeqCst) {
        // SAFETY: only the first signal gets here (IN_HANDLER), so nothing
        // else touches BUFFER; info comes from the kernel.
        unsafe { write_file(number, info) };
    }
    // SAFETY: PREVIOUS[number] was filled by install for every signal this
    // handler is set for.
    unsafe {
        let previous = &raw const PREVIOUS[number as usize];
        libc::sigaction(number, (*previous).as_ptr(), std::ptr::null_mut());
        // A fault happens again on return, now in the previous handler,
        // with its address. A raised signal (abort) has to be raised again.
        if !from_kernel(info) {
            libc::raise(number);
        }
    }
}

/// Whether the kernel sent it for a fault, rather than kill or raise.
unsafe fn from_kernel(info: *const libc::siginfo_t) -> bool {
    // SAFETY: the kernel's siginfo.
    let code = unsafe { (*info).si_code };
    if cfg!(any(target_os = "linux", target_os = "android")) {
        // SI_USER is 0, SI_TKILL and SI_QUEUE are negative.
        code > 0
    } else {
        // Elsewhere SI_USER is not 0; raising again is always safe there.
        false
    }
}

unsafe fn write_file(number: c_int, info: *const libc::siginfo_t) {
    let Some(path) = PATH.get() else {
        return;
    };
    // SAFETY: called only from the handler, once.
    let Some(out) = (unsafe { (&raw mut BUFFER).as_mut() }) else {
        return;
    };
    out.len = 0;
    let name = SIGNALS
        .iter()
        .find(|(n, _)| *n == number)
        .map_or("signal", |(_, name)| name);
    let now = now_ms();
    out.push(b"signal\n");
    out.push(name.as_bytes());
    out.push(b"\n");
    if matches!(
        number,
        libc::SIGSEGV | libc::SIGBUS | libc::SIGILL | libc::SIGFPE
    ) {
        out.push(b"fault address ");
        // SAFETY: the kernel's siginfo; for these signals it has an address.
        out.push_hex(unsafe { fault_address(info) });
    }
    out.push(b"\n");
    out.push_decimal(now);
    out.push(b"\n");
    let launch = LAUNCH_MS.load(Ordering::SeqCst);
    out.push(if launch > 0 && now >= launch && now - launch < EARLY_MS {
        b"1\n"
    } else {
        b"0\n"
    });
    write_frames(out);
    // The images, made at install: where the frames' binaries were loaded.
    if let Some(images) = IMAGES.get() {
        out.push(images.as_bytes());
    }
    // SAFETY: plain system calls on a C string made beforehand.
    unsafe {
        let fd = libc::open(
            path.as_ptr(),
            libc::O_WRONLY | libc::O_CREAT | libc::O_TRUNC | libc::O_CLOEXEC,
            0o600,
        );
        if fd < 0 {
            return;
        }
        let bytes = &out.bytes[..out.len];
        let mut done = 0;
        while done < bytes.len() {
            let n = libc::write(fd, bytes[done..].as_ptr().cast(), bytes.len() - done);
            if n <= 0 {
                break;
            }
            done += n as usize;
        }
        libc::close(fd);
    }
}

unsafe fn fault_address(info: *const libc::siginfo_t) -> usize {
    // SAFETY: the kernel's siginfo.
    unsafe {
        #[cfg(any(target_os = "linux", target_os = "android"))]
        {
            (*info).si_addr() as usize
        }
        #[cfg(not(any(target_os = "linux", target_os = "android")))]
        {
            (*info).si_addr as usize
        }
    }
}

fn now_ms() -> i64 {
    let mut ts = libc::timespec {
        tv_sec: 0,
        tv_nsec: 0,
    };
    // SAFETY: clock_gettime is async-signal-safe and fills `ts`.
    unsafe { libc::clock_gettime(libc::CLOCK_REALTIME, &mut ts) };
    // Both are 32 bits on 32-bit targets.
    #[allow(clippy::unnecessary_cast)]
    let ms = ts.tv_sec as i64 * 1000 + ts.tv_nsec as i64 / 1_000_000;
    ms
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Run as its own process by the test below: installs the handlers and
    /// dies of SIGABRT. (Not SIGSEGV: on the Mac the test runner's own
    /// stack-overflow handler sits behind ours for that one; on Android
    /// ART's chain does, ending in debuggerd.)
    #[test]
    #[ignore = "a child process of a_fatal_signal_leaves_a_pending_file"]
    fn crash_child() {
        let Some(dir) = std::env::var_os("INKSTEAD_SIGNAL_TEST_DIR") else {
            return;
        };
        assert!(install(Path::new(&dir), now_ms()));
        // SAFETY: the point of the test.
        unsafe { libc::abort() };
    }

    #[test]
    fn a_fatal_signal_leaves_a_pending_file() {
        let dir = tempfile::tempdir().unwrap();
        let status = std::process::Command::new(std::env::current_exe().unwrap())
            .args([
                "--exact",
                "crash::signals::tests::crash_child",
                "--ignored",
                "--test-threads=1",
            ])
            .env("INKSTEAD_SIGNAL_TEST_DIR", dir.path())
            .stdout(std::process::Stdio::null())
            .stderr(std::process::Stdio::null())
            .status()
            .unwrap();
        use std::os::unix::process::ExitStatusExt;
        assert_eq!(status.signal(), Some(libc::SIGABRT), "{status:?}");

        let text = std::fs::read_to_string(dir.path().join(FILE_NAME)).unwrap();
        let lines: Vec<&str> = text.lines().collect();
        assert_eq!(lines[0], "signal");
        assert_eq!(lines[1], "SIGABRT");
        assert_eq!(lines[2], "", "no fault address for a raised signal");
        assert!(lines[3].parse::<i64>().unwrap() > 1_700_000_000_000);
        assert_eq!(lines[4], "1", "right after install it is early");
        let frames = &lines[5..];
        assert!(!frames.is_empty(), "{text}");
        assert!(frames[0].starts_with("#00 pc 0x"), "{text}");
        // Library names only, never a folder.
        assert!(frames.iter().all(|f| !f.contains('/')), "{text}");
        // The test binary's image goes with them.
        #[cfg(target_vendor = "apple")]
        assert!(
            frames
                .iter()
                .any(|f| crate::crash::images::DebugImage::parse(f).is_some()),
            "{text}"
        );
    }
}
