use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::process::Command;

use anyhow::{bail, Context, Result};
use walkdir::WalkDir;

use crate::config::{Config, StorageBackend};

#[derive(Debug, Clone)]
pub struct SessionDirs {
    pub root_dir: PathBuf,
    pub lower_dir: PathBuf,
    pub upper_dir: PathBuf,
    pub work_dir: PathBuf,
}

#[derive(Debug, Clone)]
pub struct DiffEntry {
    pub rel_path: PathBuf,
    pub abs_path: PathBuf,
    pub size_bytes: u64,
    pub is_noise: bool,
}

pub fn runtime_base_dir() -> PathBuf {
    if let Ok(xdg) = std::env::var("XDG_RUNTIME_DIR") {
        PathBuf::from(xdg).join("burnit")
    } else {
        PathBuf::from("/tmp/burnit-runtime")
    }
}

pub fn prepare_session_dirs(
    cfg: &Config,
    session_id: &str,
    backend: StorageBackend,
) -> Result<SessionDirs> {
    let base = match backend {
        StorageBackend::Ram => runtime_base_dir().join("sessions"),
        StorageBackend::Scratch => cfg.scratch_base_path(),
    };

    let root_dir = base.join(session_id);
    let lower_dir = root_dir.join("lower");
    let upper_dir = root_dir.join("upper");
    let work_dir = root_dir.join("work");

    for dir in [&lower_dir, &upper_dir, &work_dir] {
        fs::create_dir_all(dir)
            .with_context(|| format!("Failed to create session dir {}", dir.display()))?;
    }

    // Seed clean skeleton home directories inside lower_dir
    for sub in [
        "workspace",
        "Downloads",
        ".config",
        ".cache",
        ".local/share",
        ".local/bin",
        "browser-burner",
        "browser-personal",
    ] {
        fs::create_dir_all(lower_dir.join(sub))?;
    }

    Ok(SessionDirs {
        root_dir,
        lower_dir,
        upper_dir,
        work_dir,
    })
}

pub fn destroy_session_dirs(root_dir: &Path) -> Result<()> {
    if !root_dir.exists() {
        return Ok(());
    }
    if fs::remove_dir_all(root_dir).is_ok() {
        return Ok(());
    }
    // overlayfs leaves `work/work` (and sometimes `work/index`) at mode 000, which makes
    // remove_dir_all fail with EACCES. Make every directory owner-accessible, then retry.
    // WalkDir yields a directory before opening it, so the chmod lands before descent.
    for entry in WalkDir::new(root_dir)
        .follow_links(false)
        .into_iter()
        .flatten()
    {
        if entry.file_type().is_dir() {
            let _ = fs::set_permissions(entry.path(), fs::Permissions::from_mode(0o700));
        }
    }
    fs::remove_dir_all(root_dir)
        .with_context(|| format!("Failed to wipe session directory {}", root_dir.display()))
}

pub fn scan_upperdir_diff(upper_dir: &Path, ignore_patterns: &[String]) -> Result<Vec<DiffEntry>> {
    let mut entries = Vec::new();
    if !upper_dir.exists() {
        return Ok(entries);
    }

    for item in WalkDir::new(upper_dir).into_iter().filter_map(|e| e.ok()) {
        if !item.file_type().is_file() {
            continue;
        }
        let abs_path = item.path().to_path_buf();
        let rel_path = abs_path
            .strip_prefix(upper_dir)
            .unwrap_or(&abs_path)
            .to_path_buf();
        let rel_str = rel_path.to_string_lossy();
        let is_noise = ignore_patterns
            .iter()
            .any(|pat| rel_str.starts_with(pat) || rel_str.contains(pat));
        let size_bytes = item.metadata().map(|m| m.len()).unwrap_or(0);

        entries.push(DiffEntry {
            rel_path,
            abs_path,
            size_bytes,
            is_noise,
        });
    }

    entries.sort_by(|a, b| a.rel_path.cmp(&b.rel_path));
    Ok(entries)
}

pub fn dir_size_bytes(path: &Path) -> Result<u64> {
    if !path.exists() {
        return Ok(0);
    }
    let total = WalkDir::new(path)
        .into_iter()
        .filter_map(|e| e.ok())
        .filter(|e| e.file_type().is_file())
        .filter_map(|e| e.metadata().ok())
        .map(|m| m.len())
        .sum();
    Ok(total)
}

pub fn probe_overlay_support(backend: StorageBackend, cfg: &Config) -> Result<()> {
    let probe_id = format!("probe-{}", std::process::id());
    let dirs = prepare_session_dirs(cfg, &probe_id, backend)?;

    let status = Command::new("bwrap")
        .args([
            "--ro-bind",
            "/usr",
            "/usr",
            "--symlink",
            "usr/bin",
            "/bin",
            "--symlink",
            "usr/lib",
            "/lib",
            "--symlink",
            "usr/lib",
            "/lib64",
            "--proc",
            "/proc",
            "--dev",
            "/dev",
            "--overlay-src",
        ])
        .arg(&dirs.lower_dir)
        .arg("--overlay")
        .arg(&dirs.upper_dir)
        .arg(&dirs.work_dir)
        .arg("/sandbox")
        .args(["/bin/sh", "-c", "echo ok > /sandbox/probe.txt"])
        .status();

    let wrote_upper = dirs.upper_dir.join("probe.txt").is_file();
    let _ = destroy_session_dirs(&dirs.root_dir);

    match status {
        Ok(s) if s.success() && wrote_upper => Ok(()),
        Ok(s) => bail!("bwrap overlay probe exited with status {}", s),
        Err(e) => bail!("bwrap overlay probe failed to spawn: {}", e),
    }
}
