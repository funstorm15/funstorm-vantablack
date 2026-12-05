use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::Path;
use std::process::{Command, Stdio};

use anyhow::Result;

use crate::config::Config;

/// Configure zero-clutter container hygiene inside the ephemeral session:
/// - Rootless Podman: writes storage.conf pointing graphroot/runroot inside the ephemeral home.
/// - Docker fallback: installs a lightweight `docker` wrapper in ~/.local/bin that injects
///   `--label burnit.session=<id>` on run/create/build so exit cleanup prunes only session containers.
pub fn setup_container_hygiene(cfg: &Config, session_id: &str, upper_dir: &Path) -> Result<()> {
    let containers_cfg_dir = upper_dir.join(".config/containers");
    fs::create_dir_all(&containers_cfg_dir)?;

    let storage_conf = "[storage]\ndriver = \"overlay\"\nrunroot = \"/home/burnit/.local/share/containers/runroot\"\ngraphroot = \"/home/burnit/.local/share/containers/storage\"\n".to_string();
    fs::write(containers_cfg_dir.join("storage.conf"), storage_conf)?;

    if cfg.containers.backend == "auto" || cfg.containers.backend == "docker" {
        let bin_dir = upper_dir.join(".local/bin");
        fs::create_dir_all(&bin_dir)?;
        let shim_path = bin_dir.join("docker");
        let shim = format!(
            r#"#!/usr/bin/env bash
set -euo pipefail
REAL_DOCKER="/usr/bin/docker"
SUBCMD="${{1:-}}"
case "$SUBCMD" in
    run|create|build)
        shift
        exec "$REAL_DOCKER" "$SUBCMD" --label "burnit.session={session_id}" "$@"
        ;;
    *)
        exec "$REAL_DOCKER" "$@"
        ;;
esac
"#
        );
        fs::write(&shim_path, shim)?;
        let mut perms = fs::metadata(&shim_path)?.permissions();
        perms.set_mode(0o755);
        fs::set_permissions(&shim_path, perms)?;
    }

    Ok(())
}

/// Remove any host Docker containers/images tagged with `burnit.session=<session_id>`.
pub fn cleanup_session_containers(cfg: &Config, session_id: &str) -> Result<()> {
    if cfg.containers.backend == "podman" {
        // Podman graphroot lives inside upperdir and vanishes automatically when upperdir is deleted.
        return Ok(());
    }

    let filter = format!("label=burnit.session={}", session_id);
    if let Ok(output) = Command::new("docker")
        .args(["ps", "-aq", "--filter", &filter])
        .output()
    {
        let ids: Vec<String> = String::from_utf8_lossy(&output.stdout)
            .lines()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(String::from)
            .collect();
        if !ids.is_empty() {
            let _ = Command::new("docker")
                .arg("rm")
                .arg("-f")
                .args(&ids)
                .stdout(Stdio::null())
                .status();
        }
    }

    let _ = Command::new("docker")
        .args(["image", "prune", "-f", "--filter", &filter])
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status();

    Ok(())
}
