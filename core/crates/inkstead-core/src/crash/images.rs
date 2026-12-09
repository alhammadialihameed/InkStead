// SPDX-License-Identifier: GPL-3.0-or-later

//! The binaries a report's frames point into, for the event's `debug_meta`
//! (PLT-14): with their debug ids and load addresses a GlitchTip or Sentry
//! server finds the symbols kept for the release (`tools/symbols/`) and
//! turns the frames back by itself.
//!
//! An image travels as a line among a report's frames, so the pending files
//! the apps write while dying carry it without a format of their own:
//!
//! ```text
//! image type=macho debug_id=6a0c…-… addr=0x104a28000 size=0x2c4000 file=Inkstead
//! image type=elf code_id=<GNU build id> addr=0x7a1c000000 size=0x1d000 file=libinkstead_ffi.so
//! image type=proguard uuid=<UUID of R8's mapping>
//! image type=sourcemap release=1.0.0+12 file=entry
//! ```
//!
//! [`CrashReport::new`](super::CrashReport::new) takes them out of the frames
//! before the frames are cleaned: an id would read as an identifier there.
//! Every field is checked to hold only what such a value can hold (hex, a
//! UUID, a library's base name), so no other text gets in this way. A debug
//! id is the same on every device that runs the release: it says nothing
//! about the person.

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};

/// One binary of the crashed process.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct DebugImage {
    /// `macho`, `elf`, `proguard` or `sourcemap`.
    #[serde(rename = "type")]
    pub kind: String,
    /// The UUID the server files the symbols under (for `proguard`: the
    /// mapping's UUID).
    pub debug_id: String,
    /// The GNU build id of an ELF library, in full.
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub code_id: String,
    /// The base name: `Inkstead`, `libinkstead_ffi.so`, `entry`.
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub code_file: String,
    /// Where it was loaded in that run; 0 when unknown.
    #[serde(default)]
    pub image_addr: u64,
    #[serde(default)]
    pub image_size: u64,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub arch: String,
}

/// The start of an image line.
pub const PREFIX: &str = "image ";
/// At most this many images go with a report.
pub const MAX_IMAGES: usize = 64;

impl DebugImage {
    /// The line for a report's frames (see the module).
    pub fn to_line(&self) -> String {
        let mut line = format!("image type={}", self.kind);
        if self.kind == "proguard" {
            line.push_str(&format!(" uuid={}", self.debug_id));
            return line;
        }
        if !self.debug_id.is_empty() {
            line.push_str(&format!(" debug_id={}", self.debug_id));
        }
        if !self.code_id.is_empty() {
            line.push_str(&format!(" code_id={}", self.code_id));
        }
        line.push_str(&format!(
            " addr={:#x} size={:#x}",
            self.image_addr, self.image_size
        ));
        if !self.arch.is_empty() {
            line.push_str(&format!(" arch={}", self.arch));
        }
        if !self.code_file.is_empty() {
            line.push_str(&format!(" file={}", self.code_file));
        }
        line
    }

    /// Reads an image line; `None` for anything else, also for a line with
    /// a field that holds more than an id, an address or a name can.
    pub fn parse(line: &str) -> Option<Self> {
        let rest = line.trim().strip_prefix(PREFIX)?;
        let mut image = DebugImage::default();
        let mut release = None;
        for field in rest.split_whitespace() {
            let (key, value) = field.split_once('=')?;
            match key {
                "type" if matches!(value, "macho" | "elf" | "proguard" | "sourcemap") => {
                    image.kind = value.to_owned();
                }
                "debug_id" | "uuid" => image.debug_id = uuid(value)?,
                "code_id" if is_hex(value) && value.len() <= 80 => {
                    image.code_id = value.to_ascii_lowercase();
                }
                "addr" => image.image_addr = hex_u64(value)?,
                "size" => image.image_size = hex_u64(value)?,
                "arch"
                    if value.len() <= 16
                        && value
                            .bytes()
                            .all(|b| b.is_ascii_alphanumeric() || b == b'_') =>
                {
                    image.arch = value.to_owned();
                }
                "file" if is_base_name(value) => image.code_file = value.to_owned(),
                "release" if is_release(value) => release = Some(value.to_owned()),
                _ => return None,
            }
        }
        if image.debug_id.is_empty() {
            image.debug_id = match image.kind.as_str() {
                "elf" if !image.code_id.is_empty() => {
                    debug_id_from_build_id(&unhex(&image.code_id)?)?
                }
                "sourcemap" => sourcemap_debug_id(release.as_deref()?),
                _ => return None,
            };
        }
        (!image.kind.is_empty()).then_some(image)
    }

    /// The image as `debug_meta` wants it.
    pub fn to_json(&self) -> Value {
        match self.kind.as_str() {
            "proguard" => json!({ "type": "proguard", "uuid": self.debug_id }),
            "sourcemap" => json!({
                "type": "sourcemap",
                "debug_id": self.debug_id,
                "code_file": self.code_file,
            }),
            _ => {
                let mut v = json!({
                    "type": self.kind,
                    "debug_id": self.debug_id,
                    "code_file": self.code_file,
                    "image_addr": format!("{:#x}", self.image_addr),
                    "image_size": self.image_size,
                });
                if !self.code_id.is_empty() {
                    v["code_id"] = json!(self.code_id);
                }
                if !self.arch.is_empty() {
                    v["arch"] = json!(self.arch);
                }
                v
            }
        }
    }
}

/// Takes the image lines out of a report's frames: the frames left, and the
/// images (each once, at most [`MAX_IMAGES`]). A line that starts like an
/// image but doesn't read as one is dropped, not kept as a frame.
pub fn split(frames: &[String]) -> (Vec<String>, Vec<DebugImage>) {
    let mut rest = Vec::with_capacity(frames.len());
    let mut images: Vec<DebugImage> = Vec::new();
    for f in frames {
        if !f.trim_start().starts_with(PREFIX) {
            rest.push(f.clone());
            continue;
        }
        if let Some(image) = DebugImage::parse(f)
            && images.len() < MAX_IMAGES
            && !images.contains(&image)
        {
            images.push(image);
        }
    }
    (rest, images)
}

/// Sentry's debug id for an ELF library: the first 16 bytes of its GNU
/// build id as a little-endian GUID (the first three groups byte-swapped).
/// `tools/symbols/debug_id.py` computes the same for the kept libraries.
pub fn debug_id_from_build_id(build_id: &[u8]) -> Option<String> {
    if build_id.is_empty() {
        return None;
    }
    let mut b = [0u8; 16];
    let n = build_id.len().min(16);
    b[..n].copy_from_slice(&build_id[..n]);
    b[0..4].reverse();
    b[4..6].reverse();
    b[6..8].reverse();
    Some(format_uuid(&b))
}

/// The debug id of a HarmonyOS release's ArkTS source maps: hvigor's
/// `sourceMaps.map` isn't a source map a server reads by debug id, so the
/// id names the release instead (`1.0.0+12`): the first 16 bytes of
/// SHA-256 over `inkstead-arkts:<release>`, as a version-8 UUID. The
/// collect script files the maps under the same id.
pub fn sourcemap_debug_id(release: &str) -> String {
    let hash = Sha256::digest(format!("inkstead-arkts:{release}").as_bytes());
    let mut b = [0u8; 16];
    b.copy_from_slice(&hash[..16]);
    b[6] = (b[6] & 0x0f) | 0x80;
    b[8] = (b[8] & 0x3f) | 0x80;
    format_uuid(&b)
}

fn format_uuid(b: &[u8; 16]) -> String {
    let h = crate::util::hex(b);
    format!(
        "{}-{}-{}-{}-{}",
        &h[0..8],
        &h[8..12],
        &h[12..16],
        &h[16..20],
        &h[20..32]
    )
}

/// A UUID, with or without dashes, as lowercase `8-4-4-4-12`.
fn uuid(value: &str) -> Option<String> {
    let hex: String = value.chars().filter(|&c| c != '-').collect();
    if hex.len() != 32 || !is_hex(&hex) || value.len() > 36 {
        return None;
    }
    let mut b = [0u8; 16];
    b.copy_from_slice(&unhex(&hex)?);
    Some(format_uuid(&b))
}

fn is_hex(s: &str) -> bool {
    !s.is_empty() && s.bytes().all(|b| b.is_ascii_hexdigit())
}

fn unhex(s: &str) -> Option<Vec<u8>> {
    if !s.len().is_multiple_of(2) {
        return None;
    }
    (0..s.len())
        .step_by(2)
        .map(|i| u8::from_str_radix(&s[i..i + 2], 16).ok())
        .collect()
}

fn hex_u64(s: &str) -> Option<u64> {
    let digits = s.strip_prefix("0x").unwrap_or(s);
    (is_hex(digits) && digits.len() <= 16)
        .then(|| u64::from_str_radix(digits, 16).ok())
        .flatten()
}

/// A binary's base name: no folder, no space, nothing a sentence has.
fn is_base_name(s: &str) -> bool {
    (1..=80).contains(&s.len())
        && s.bytes()
            .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'.' | b'_' | b'-' | b'+'))
}

/// `1.0.0+12`: a version and a build number.
fn is_release(s: &str) -> bool {
    (1..=40).contains(&s.len())
        && s.bytes()
            .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'.' | b'+' | b'-'))
}

/// The architecture this core was built for, as Sentry names it.
#[cfg_attr(windows, allow(dead_code))]
fn arch() -> &'static str {
    if cfg!(target_arch = "aarch64") {
        "arm64"
    } else if cfg!(target_arch = "x86_64") {
        "x86_64"
    } else if cfg!(target_arch = "arm") {
        "arm"
    } else if cfg!(target_arch = "x86") {
        "x86"
    } else {
        ""
    }
}

// --- the images of this process ---

/// The binaries of this process that are ours (the app, its frameworks and
/// libraries; not the system's), with their load addresses in this run.
pub fn loaded() -> Vec<DebugImage> {
    let mut out = platform::loaded();
    out.truncate(MAX_IMAGES);
    out
}

/// Whether a loaded binary is the app's own: inside the app's bundle on
/// Apple (`bundle` is the folder of the main executable's bundle), from the
/// app's install folder on Android and HarmonyOS.
#[cfg_attr(windows, allow(dead_code))]
pub(crate) fn is_ours(path: &str, bundle: &str) -> bool {
    if !bundle.is_empty() && path.starts_with(bundle) {
        return true;
    }
    path.contains("/data/app/")
        || path.contains("/bundle/libs/")
        || path
            .rsplit('/')
            .next()
            .is_some_and(|n| n.starts_with("libinkstead"))
}

/// Reads a Mach-O header and its load commands (64-bit, little-endian):
/// the UUID and the size of its segments, `__PAGEZERO` left out.
#[cfg_attr(not(any(target_vendor = "apple", test)), allow(dead_code))]
pub(crate) fn macho_uuid_and_size(bytes: &[u8]) -> Option<(String, u64)> {
    const MH_MAGIC_64: u32 = 0xfeed_facf;
    const LC_SEGMENT_64: u32 = 0x19;
    const LC_UUID: u32 = 0x1b;
    let u32_at = |o: usize| -> Option<u32> {
        Some(u32::from_le_bytes(bytes.get(o..o + 4)?.try_into().ok()?))
    };
    let u64_at = |o: usize| -> Option<u64> {
        Some(u64::from_le_bytes(bytes.get(o..o + 8)?.try_into().ok()?))
    };
    if u32_at(0)? != MH_MAGIC_64 {
        return None;
    }
    let ncmds = u32_at(16)? as usize;
    let mut offset = 32;
    let mut uuid = None;
    let mut size = 0u64;
    for _ in 0..ncmds.min(512) {
        let cmd = u32_at(offset)?;
        let cmdsize = u32_at(offset + 4)? as usize;
        if cmdsize < 8 {
            return None;
        }
        match cmd {
            LC_UUID => {
                let b: [u8; 16] = bytes.get(offset + 8..offset + 24)?.try_into().ok()?;
                uuid = Some(format_uuid(&b));
            }
            LC_SEGMENT_64 => {
                let name = bytes.get(offset + 8..offset + 24)?;
                if !name.starts_with(b"__PAGEZERO") {
                    size += u64_at(offset + 32)?;
                }
            }
            _ => {}
        }
        offset += cmdsize;
    }
    Some((uuid?, size))
}

/// The GNU build id in an ELF `PT_NOTE` segment's bytes.
#[cfg_attr(
    not(any(target_os = "linux", target_os = "android", test)),
    allow(dead_code)
)]
pub(crate) fn elf_build_id(notes: &[u8]) -> Option<Vec<u8>> {
    const NT_GNU_BUILD_ID: u32 = 3;
    let align4 = |n: usize| (n + 3) & !3;
    let mut offset = 0;
    while offset + 12 <= notes.len() {
        let field = |o: usize| u32::from_ne_bytes(notes[o..o + 4].try_into().unwrap()) as usize;
        let (namesz, descsz, kind) = (field(offset), field(offset + 4), field(offset + 8) as u32);
        let name_at = offset + 12;
        let desc_at = name_at + align4(namesz);
        let end = desc_at.checked_add(descsz)?;
        if end > notes.len() {
            return None;
        }
        if kind == NT_GNU_BUILD_ID && notes.get(name_at..name_at + namesz)? == b"GNU\0" {
            return Some(notes[desc_at..end].to_vec());
        }
        offset = desc_at + align4(descsz);
    }
    None
}

#[cfg(target_vendor = "apple")]
mod platform {
    use std::ffi::CStr;

    use super::{DebugImage, arch, is_ours, macho_uuid_and_size};

    // dyld's image list, in libSystem.
    unsafe extern "C" {
        fn _dyld_image_count() -> u32;
        fn _dyld_get_image_header(index: u32) -> *const std::ffi::c_void;
        fn _dyld_get_image_name(index: u32) -> *const std::ffi::c_char;
    }

    pub(super) fn loaded() -> Vec<DebugImage> {
        let mut out = Vec::new();
        // SAFETY: dyld's own list; names and headers stay valid while the
        // images are loaded, and ours are never unloaded.
        unsafe {
            let count = _dyld_image_count();
            if count == 0 {
                return out;
            }
            let main = CStr::from_ptr(_dyld_get_image_name(0)).to_string_lossy();
            // The bundle: `…/Inkstead.app/`; for a test binary its folder.
            let bundle = match main.find(".app/") {
                Some(i) => main[..i + 5].to_owned(),
                None => main
                    .rsplit_once('/')
                    .map_or(String::new(), |(d, _)| format!("{d}/")),
            };
            for i in 0..count {
                let name = _dyld_get_image_name(i);
                let header = _dyld_get_image_header(i);
                if name.is_null() || header.is_null() {
                    continue;
                }
                let path = CStr::from_ptr(name).to_string_lossy();
                if i != 0 && !is_ours(&path, &bundle) {
                    continue;
                }
                let header = header.cast::<u8>();
                let sizeofcmds = std::ptr::read_unaligned(header.add(20).cast::<u32>()) as usize;
                let bytes = std::slice::from_raw_parts(header, 32 + sizeofcmds);
                let Some((debug_id, size)) = macho_uuid_and_size(bytes) else {
                    continue;
                };
                out.push(DebugImage {
                    kind: "macho".to_owned(),
                    debug_id,
                    code_file: path.rsplit('/').next().unwrap_or("").to_owned(),
                    image_addr: header as u64,
                    image_size: size,
                    arch: arch().to_owned(),
                    ..DebugImage::default()
                });
            }
        }
        out
    }
}

#[cfg(any(target_os = "linux", target_os = "android"))]
mod platform {
    use std::ffi::{CStr, c_int, c_void};

    use super::{DebugImage, arch, debug_id_from_build_id, elf_build_id, is_ours};

    pub(super) fn loaded() -> Vec<DebugImage> {
        let mut out: Vec<DebugImage> = Vec::new();
        // SAFETY: the callback only reads what the loader hands it and
        // pushes into `out`, which outlives the call.
        unsafe { libc::dl_iterate_phdr(Some(each), (&raw mut out).cast()) };
        out
    }

    // The fields are 32 bits on 32-bit targets (armeabi-v7a).
    #[allow(clippy::unnecessary_cast)]
    unsafe extern "C" fn each(
        info: *mut libc::dl_phdr_info,
        _size: usize,
        data: *mut c_void,
    ) -> c_int {
        // SAFETY: the loader's own record of one loaded object.
        let (info, out) = unsafe { (&*info, &mut *(data as *mut Vec<DebugImage>)) };
        let path = if info.dlpi_name.is_null() {
            String::new()
        } else {
            // SAFETY: a NUL-terminated path from the loader.
            unsafe { CStr::from_ptr(info.dlpi_name) }
                .to_string_lossy()
                .into_owned()
        };
        // The main program has no name; on Android that is app_process.
        let main = path.is_empty() && !cfg!(target_os = "android");
        if !main && !is_ours(&path, "") {
            return 0;
        }
        // SAFETY: dlpi_phdr points at dlpi_phnum program headers.
        let headers =
            unsafe { std::slice::from_raw_parts(info.dlpi_phdr, info.dlpi_phnum as usize) };
        let mut low = u64::MAX;
        let mut high = 0u64;
        let mut build_id = None;
        for h in headers {
            match h.p_type {
                libc::PT_LOAD => {
                    low = low.min(h.p_vaddr as u64);
                    high = high.max(h.p_vaddr as u64 + h.p_memsz as u64);
                }
                libc::PT_NOTE if build_id.is_none() => {
                    let at = (info.dlpi_addr as u64 + h.p_vaddr as u64) as *const u8;
                    // SAFETY: a PT_NOTE segment is mapped and readable.
                    let notes = unsafe { std::slice::from_raw_parts(at, h.p_memsz as usize) };
                    build_id = elf_build_id(notes);
                }
                _ => {}
            }
        }
        let (Some(build_id), true) = (build_id, low < high) else {
            return 0;
        };
        let Some(debug_id) = debug_id_from_build_id(&build_id) else {
            return 0;
        };
        let file = if main {
            std::env::current_exe()
                .ok()
                .and_then(|p| p.file_name().map(|n| n.to_string_lossy().into_owned()))
                .unwrap_or_default()
        } else {
            path.rsplit('/').next().unwrap_or("").to_owned()
        };
        out.push(DebugImage {
            kind: "elf".to_owned(),
            debug_id,
            code_id: crate::util::hex(&build_id),
            code_file: file,
            image_addr: info.dlpi_addr as u64 + (low & !0xfff),
            image_size: high - (low & !0xfff),
            arch: arch().to_owned(),
        });
        0
    }
}

#[cfg(not(any(target_vendor = "apple", target_os = "linux", target_os = "android")))]
mod platform {
    pub(super) fn loaded() -> Vec<super::DebugImage> {
        Vec::new()
    }
}
