use std::process::Command;

use anyhow::{bail, Context, Result};
use zbus::blocking::Connection;

/// Write the router's target desktop (1-based) into kwinrc, where the KWin script reads it.
pub fn write_target_desktop(desktop: u32) -> Result<()> {
    let status = Command::new("kwriteconfig6")
        .args([
            "--file",
            "kwinrc",
            "--group",
            "Script-burnit-router",
            "--key",
            "TargetDesktop",
            &desktop.to_string(),
        ])
        .status()
        .context("Failed to run kwriteconfig6")?;
    if !status.success() {
        bail!("kwriteconfig6 exited with {status}");
    }
    Ok(())
}

/// Ask KWin over session D-Bus (`org.kde.KWin /KWin reconfigure`) to reload scripts and rules.
pub fn reconfigure_kwin() -> Result<()> {
    let conn = Connection::session().context("Failed to connect to session D-Bus")?;
    conn.call_method(
        Some("org.kde.KWin"),
        "/KWin",
        Some("org.kde.KWin"),
        "reconfigure",
        &(),
    )
    .context("D-Bus call org.kde.KWin.reconfigure failed")?;
    Ok(())
}
