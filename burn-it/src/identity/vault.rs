use std::io::Write;
use std::process::{Command, Stdio};

use anyhow::{anyhow, Result};
use rand::Rng;

use crate::config::Config;

const CHARSET: &[u8] =
    b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789!@#$%^&*-_=+";

/// Generate a strong volatile password stored only in session RAM.
pub fn generate_volatile_password(length: usize) -> String {
    let mut rng = rand::thread_rng();
    (0..length)
        .map(|_| {
            let idx = rng.gen_range(0..CHARSET.len());
            CHARSET[idx] as char
        })
        .collect()
}

/// Copy a secret string to the Wayland clipboard using `wl-copy`.
pub fn copy_to_clipboard(secret: &str) -> Result<()> {
    let mut child = Command::new("wl-copy")
        .stdin(Stdio::piped())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()?;
    if let Some(mut stdin) = child.stdin.take() {
        stdin.write_all(secret.as_bytes())?;
    }
    let _ = child.wait();
    Ok(())
}

/// Optional read-only secret bridge for Personal mode (`rbw`, `bw`, `pass`, `keepassxc-cli`).
pub fn fetch_personal_secret(cfg: &Config, entry_name: &str) -> Result<String> {
    let output = match cfg.identity.secret_bridge.as_str() {
        "rbw" => Command::new("rbw").args(["get", entry_name]).output()?,
        "pass" => Command::new("pass").args(["show", entry_name]).output()?,
        "bw" => Command::new("bw")
            .args(["get", "password", entry_name])
            .output()?,
        "none" => {
            return Err(anyhow!(
                "No personal secret bridge configured (set identity.secret_bridge in config.toml)."
            ))
        }
        other => return Err(anyhow!("Unsupported secret_bridge '{}'", other)),
    };

    if !output.status.success() {
        return Err(anyhow!(
            "Secret bridge '{}' failed for '{}'",
            cfg.identity.secret_bridge,
            entry_name
        ));
    }

    Ok(String::from_utf8_lossy(&output.stdout).trim().to_string())
}
