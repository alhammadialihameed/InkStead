// SPDX-License-Identifier: AGPL-3.0-or-later

//! Administration shared by the HTTP admin API and the command line.

use std::path::Path;

use crate::store::{Store, StoreError};
use crate::util::{b64, now_ms, percent_encode, random_bytes, secret_hash};

pub struct Invite {
    pub token: String,
    pub link: String,
    pub expires_ms: i64,
}

/// Creates a single-use invite valid for `hours`.
pub async fn create_invite(
    store: &dyn Store,
    public_url: &str,
    name: &str,
    hours: u32,
) -> Result<Invite, StoreError> {
    let token = b64(&random_bytes::<24>());
    let now = now_ms();
    let expires_ms = now + i64::from(hours.clamp(1, 24 * 30)) * 3_600_000;
    store
        .create_invite(secret_hash(&token), name.to_string(), expires_ms, now)
        .await?;
    let link = format!(
        "inkstead://server?u={}&t={}",
        percent_encode(public_url),
        token
    );
    Ok(Invite {
        token,
        link,
        expires_ms,
    })
}

/// Writes a consistent copy of the database and a list of blob files into `dir`.
pub async fn backup(
    store: &dyn Store,
    blob_dir: &Path,
    dir: &Path,
) -> Result<std::path::PathBuf, String> {
    std::fs::create_dir_all(dir).map_err(|e| format!("{}: {e}", dir.display()))?;
    let stamp = now_ms();
    let db = dir.join(format!("inkstead-{stamp}.db"));
    store.backup_to(&db).await.map_err(|e| e.to_string())?;
    let mut list = String::new();
    if let Ok(spaces) = std::fs::read_dir(blob_dir) {
        for space in spaces.flatten() {
            if let Ok(files) = std::fs::read_dir(space.path()) {
                for file in files.flatten() {
                    let name = file.file_name().to_string_lossy().to_string();
                    if !name.ends_with(".part") {
                        list.push_str(&format!(
                            "{}/{}\n",
                            space.file_name().to_string_lossy(),
                            name
                        ));
                    }
                }
            }
        }
    }
    std::fs::write(dir.join(format!("inkstead-{stamp}-blobs.txt")), list)
        .map_err(|e| e.to_string())?;
    Ok(db)
}

/// Renders text as a QR code with Unicode half blocks, for a terminal.
pub fn qr_text(text: &str) -> Option<String> {
    let code = qrcode::QrCode::with_error_correction_level(text, qrcode::EcLevel::M).ok()?;
    let width = code.width();
    let dark = |x: i64, y: i64| -> bool {
        x >= 0
            && y >= 0
            && (x as usize) < width
            && (y as usize) < width
            && code[(x as usize, y as usize)] == qrcode::Color::Dark
    };
    let quiet = 2i64;
    let mut out = String::new();
    let mut y = -quiet;
    while y < width as i64 + quiet {
        for x in -quiet..width as i64 + quiet {
            // Light modules print as blocks so the code reads on dark terminals.
            out.push(match (!dark(x, y), !dark(x, y + 1)) {
                (true, true) => '\u{2588}',
                (true, false) => '\u{2580}',
                (false, true) => '\u{2584}',
                (false, false) => ' ',
            });
        }
        out.push('\n');
        y += 2;
    }
    Some(out)
}
