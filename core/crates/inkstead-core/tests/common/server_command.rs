// SPDX-License-Identifier: GPL-3.0-or-later

use std::path::Path;
use std::process::Command;

pub fn isolated_server_command(binary: &Path) -> Command {
    let mut command = Command::new(binary);
    command
        .env_clear()
        .env("PATH", std::env::var_os("PATH").unwrap_or_default());

    // Winsock needs SystemRoot to initialize even for a loopback listener.
    #[cfg(windows)]
    if let Some(system_root) = std::env::var_os("SystemRoot") {
        command.env("SystemRoot", system_root);
    }

    command
}
