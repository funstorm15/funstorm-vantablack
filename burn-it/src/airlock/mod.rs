pub mod tui;

use std::fs;
use std::path::{Path, PathBuf};

use anyhow::{Context, Result};
use chrono::Local;

use crate::config::Config;
use crate::identity;
use crate::session::storage::{self, DiffEntry};
use crate::session::{SessionManager, SessionState};

#[derive(Debug, Clone)]
pub struct AirlockSelection {
    pub files_to_keep: Vec<DiffEntry>,
    pub alias_ids_to_keep: Vec<String>,
    pub confirmed_burn: bool,
}

/// Run the full Airlock Exit Gate:
/// 1. Diff upperdir against ignore rules.
/// 2. Present ratatui TUI (files + burner aliases) unless `--yes-burn-all` or `--no-tui`.
/// 3. Safely copy approved files to `~/Burn-It-Saved/<timestamp>-<session_id>/`.
/// 4. Persist Personal AuthVault cookies if `personal_submode = "auth-vault"`.
/// 5. Burn non-kept aliases via Addy.io / SimpleLogin API.
/// 6. Tear down all scopes, prune containers, wipe upperdir, and clear clipboard.
pub fn run_exit_airlock(
    cfg: &Config,
    mgr: &SessionManager,
    session: &SessionState,
    yes_burn_all: bool,
    no_tui: bool,
) -> Result<()> {
    let entries = storage::scan_upperdir_diff(&session.upper_dir, &cfg.airlock.ignore_patterns)?;
    let total_bytes: u64 = entries.iter().map(|e| e.size_bytes).sum();

    let selection = if yes_burn_all {
        AirlockSelection {
            files_to_keep: Vec::new(),
            alias_ids_to_keep: Vec::new(),
            confirmed_burn: true,
        }
    } else if no_tui {
        // Plain prompt: nothing is kept, so the user must explicitly confirm the burn.
        let keep_hint = entries.iter().filter(|e| !e.is_noise).take(20);
        println!(
            "Session '{}' has {} file(s) ({}) in its home:",
            session.id,
            entries.len(),
            format_bytes(total_bytes)
        );
        for e in keep_hint {
            println!(
                "  {}  ({})",
                e.rel_path.display(),
                format_bytes(e.size_bytes)
            );
        }
        println!("Run without --no-tui to pick files to keep.");
        AirlockSelection {
            files_to_keep: Vec::new(),
            alias_ids_to_keep: Vec::new(),
            confirmed_burn: confirm_plain(&format!(
                "Burn session '{}' and ALL its files? [y/N] ",
                session.id
            )),
        }
    } else {
        tui::run_tui(session, &entries)?
    };

    if !selection.confirmed_burn {
        println!(
            "Airlock cancelled. Session '{}' remains active.",
            session.id
        );
        return Ok(());
    }

    // 1. Export approved files safely out of upperdir before burning
    if !selection.files_to_keep.is_empty() {
        let dest_dir = export_files(cfg, &session.id, &selection.files_to_keep)?;
        println!(
            "Saved {} file(s) to {}",
            selection.files_to_keep.len(),
            dest_dir.display()
        );
    }

    // 2. Persist AuthVault auth-only store if opted in
    if let Err(e) = identity::browser::sync_personal_auth_vault_on_exit(cfg, session) {
        eprintln!("Warning: could not save personal auth vault: {e}");
    }

    // 3. Burn unkept aliases via provider API
    if cfg.identity.alias.auto_burn_on_exit {
        for alias in &session.aliases {
            if alias.burned || selection.alias_ids_to_keep.contains(&alias.id) {
                continue;
            }
            match identity::burn_alias(cfg, alias) {
                Ok(()) => println!("Burned alias: {}", alias.email),
                Err(e) => eprintln!("Warning: could not burn alias {}: {}", alias.email, e),
            }
        }
    }

    // 4. Print JustDeleteMe hints for any domains recorded in the session
    for domain in &session.visited_domains {
        if let Ok(report) = identity::justdeleteme::lookup_domain(cfg, domain) {
            if let Some(site) = &report.matched_site {
                if let Some(url) = &site.url {
                    println!(
                        "Offboard hint [{} | {}]: {}",
                        site.name,
                        site.difficulty.as_deref().unwrap_or("?"),
                        url
                    );
                }
            }
        }
    }

    // 5. Destroy all scopes, containers, overlay directories, and clipboard
    mgr.destroy_session(session)?;
    println!(
        "Burned session '{}' ({} across {} file(s)). 0 bytes left.",
        session.id,
        format_bytes(total_bytes),
        entries.len()
    );
    Ok(())
}

fn confirm_plain(prompt: &str) -> bool {
    use std::io::Write;
    print!("{prompt}");
    let _ = std::io::stdout().flush();
    let mut answer = String::new();
    if std::io::stdin().read_line(&mut answer).is_err() {
        return false;
    }
    matches!(answer.trim().to_lowercase().as_str(), "y" | "yes")
}

pub fn export_files(cfg: &Config, session_id: &str, files: &[DiffEntry]) -> Result<PathBuf> {
    let stamp = Local::now().format("%Y%m%d-%H%M");
    let dest_root = cfg
        .saved_dir_path()
        .join(format!("{}-{}", stamp, session_id));
    fs::create_dir_all(&dest_root)
        .with_context(|| format!("Failed to create export dir {}", dest_root.display()))?;

    for item in files {
        let target = safe_join(&dest_root, &item.rel_path);
        if let Some(parent) = target.parent() {
            fs::create_dir_all(parent)?;
        }
        fs::copy(&item.abs_path, &target).with_context(|| {
            format!(
                "Failed to copy '{}' to '{}'",
                item.abs_path.display(),
                target.display()
            )
        })?;
    }

    Ok(dest_root)
}

fn safe_join(base: &Path, rel: &Path) -> PathBuf {
    let mut out = base.to_path_buf();
    for comp in rel.components() {
        if let std::path::Component::Normal(c) = comp {
            out.push(c);
        }
    }
    out
}

pub fn format_bytes(bytes: u64) -> String {
    const KB: f64 = 1024.0;
    const MB: f64 = KB * 1024.0;
    const GB: f64 = MB * 1024.0;
    let b = bytes as f64;
    if b >= GB {
        format!("{:.2} GB", b / GB)
    } else if b >= MB {
        format!("{:.2} MB", b / MB)
    } else if b >= KB {
        format!("{:.1} KB", b / KB)
    } else {
        format!("{} B", bytes)
    }
}
