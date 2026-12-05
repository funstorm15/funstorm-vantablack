pub mod bwrap;
pub mod containers;
pub mod scope;
pub mod storage;

use std::fs;
use std::path::PathBuf;

use anyhow::{anyhow, bail, Context, Result};
use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use uuid::Uuid;

use crate::config::{Config, IdentityMode, StorageBackend};
use crate::identity::AliasRecord;

/// Prefix of every session directory and state file Burn-It creates. `sweep` only ever
/// deletes entries carrying it, so a misconfigured `scratch_base` cannot wipe user data.
pub const SESSION_PREFIX: &str = "burn-";

#[derive(Debug, Clone)]
pub struct StartOptions {
    pub profile: String,
    pub storage: StorageBackend,
    pub identity: IdentityMode,
    pub nested_wayland: bool,
    pub stay_on_current_desktop: bool,
    pub share_ro: Vec<PathBuf>,
    pub launch_browser: bool,
    pub launch_terminal: bool,
    pub custom_command: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SessionState {
    pub id: String,
    pub profile: String,
    pub storage: StorageBackend,
    pub identity: IdentityMode,
    pub scope_unit: String,
    #[serde(default)]
    pub child_scopes: Vec<String>,
    /// Host PID of the sandbox init process that apps join via `nsenter`.
    #[serde(default)]
    pub sandbox_pid: Option<u32>,
    pub root_dir: PathBuf,
    pub lower_dir: PathBuf,
    pub upper_dir: PathBuf,
    pub work_dir: PathBuf,
    pub share_ro: Vec<PathBuf>,
    pub stay_on_current_desktop: bool,
    pub nested_wayland: bool,
    pub created_at: DateTime<Utc>,
    pub aliases: Vec<AliasRecord>,
    pub visited_domains: Vec<String>,
}

impl SessionState {
    pub fn log_path(&self) -> PathBuf {
        self.root_dir.join("session.log")
    }

    /// Window-title / app-id tag the KWin router keys on. `--here` sessions use a
    /// different tag so the router leaves them on the current desktop.
    pub fn window_tag(&self) -> &'static str {
        if self.stay_on_current_desktop {
            "burnit-here"
        } else {
            "burnit"
        }
    }

    /// Run `cmd` inside this session's running sandbox, in its own transient scope.
    /// Returns the scope unit name (callers record it in `child_scopes`).
    pub fn run_in_sandbox(&self, label: &str, cmd: &[String]) -> Result<String> {
        let pid = self.live_sandbox_pid()?;
        let nonce = &Uuid::new_v4().to_string()[..4];
        let unit = format!("burnit-{}-{}-{}.scope", self.short_id(), label, nonce);
        let args = bwrap::build_join_args(self, pid, cmd);
        scope::launch_in_scope(&unit, &args, &self.log_path())?;
        Ok(unit)
    }

    fn short_id(&self) -> &str {
        self.id.strip_prefix(SESSION_PREFIX).unwrap_or(&self.id)
    }

    /// The sandbox PID, verified to still belong to this session's scope. Guards against
    /// PID reuse: joining a recycled PID would run the app outside any sandbox.
    fn live_sandbox_pid(&self) -> Result<u32> {
        let pid = self
            .sandbox_pid
            .ok_or_else(|| anyhow!("Session '{}' has no sandbox PID recorded", self.id))?;
        let cgroup = fs::read_to_string(format!("/proc/{pid}/cgroup")).unwrap_or_default();
        if !cgroup.contains(&self.scope_unit) {
            bail!(
                "Sandbox of session '{}' is no longer running. Burn it with `burnit stop {}`.",
                self.id,
                self.id
            );
        }
        Ok(pid)
    }
}

pub struct SessionManager {
    cfg: Config,
}

impl SessionManager {
    pub fn new(cfg: Config) -> Self {
        Self { cfg }
    }

    pub fn state_dir(&self) -> PathBuf {
        storage::runtime_base_dir().join("state")
    }

    pub fn start(&self, opts: StartOptions) -> Result<SessionState> {
        let short_id = Uuid::new_v4().to_string()[..8].to_string();
        let session_id = format!("{SESSION_PREFIX}{short_id}");
        let scope_unit = format!("burnit-{}.scope", short_id);

        let dirs = storage::prepare_session_dirs(&self.cfg, &session_id, opts.storage)?;

        let mut session = SessionState {
            id: session_id.clone(),
            profile: opts.profile,
            storage: opts.storage,
            identity: opts.identity,
            scope_unit: scope_unit.clone(),
            child_scopes: Vec::new(),
            sandbox_pid: None,
            root_dir: dirs.root_dir,
            lower_dir: dirs.lower_dir,
            upper_dir: dirs.upper_dir,
            work_dir: dirs.work_dir,
            share_ro: opts.share_ro,
            stay_on_current_desktop: opts.stay_on_current_desktop,
            nested_wayland: opts.nested_wayland,
            created_at: Utc::now(),
            aliases: Vec::new(),
            visited_domains: Vec::new(),
        };

        // Everything that seeds the home must be written BEFORE the overlay is mounted:
        // writing into a live overlay's upper/lower dir is undefined behaviour.
        let seeded =
            containers::setup_container_hygiene(&self.cfg, &session_id, &session.lower_dir)
                .and_then(|_| crate::identity::browser::seed_profiles(&self.cfg, &session));
        if let Err(e) = seeded {
            let _ = storage::destroy_session_dirs(&session.root_dir);
            return Err(e);
        }

        // One long-lived sandbox per session; apps join it.
        let holder = vec!["sleep".to_string(), "infinity".to_string()];
        let bwrap_args = bwrap::build_bwrap_args(&self.cfg, &session, &holder)?;
        match scope::launch_sandbox(&session.scope_unit, &bwrap_args, &session.log_path()) {
            Ok(pid) => session.sandbox_pid = Some(pid),
            Err(e) => {
                let log = fs::read_to_string(session.log_path()).unwrap_or_default();
                let _ = storage::destroy_session_dirs(&session.root_dir);
                return Err(e.context(log.trim().to_string()));
            }
        }
        // Save immediately so a failure below still leaves a stoppable session.
        self.save_session_state(&session)?;

        if !opts.custom_command.is_empty() {
            let unit = session.run_in_sandbox("cmd", &opts.custom_command)?;
            session.child_scopes.push(unit);
        } else {
            if opts.launch_terminal {
                let title = format!(
                    "[{}:{}] {}",
                    if session.stay_on_current_desktop {
                        "Burn-It-here"
                    } else {
                        "Burn-It"
                    },
                    format!("{:?}", session.identity).to_uppercase(),
                    session.id
                );
                let term_cmd: Vec<String> = if opts.nested_wayland {
                    vec![
                        "dbus-run-session".into(),
                        "kwin_wayland".into(),
                        "--xwayland".into(),
                        "--exit-with-session".into(),
                        self.cfg.general.terminal.clone(),
                    ]
                } else {
                    vec![
                        "dbus-run-session".into(),
                        self.cfg.general.terminal.clone(),
                        "--title".into(),
                        title,
                    ]
                };
                let unit = session.run_in_sandbox("term", &term_cmd)?;
                session.child_scopes.push(unit);
            }

            if opts.launch_browser {
                let unit = crate::identity::browser::launch_isolated_browser(
                    &self.cfg,
                    &session,
                    session.identity,
                )?;
                session.child_scopes.push(unit);
            }
        }

        self.save_session_state(&session)?;
        Ok(session)
    }

    pub fn save_session_state(&self, session: &SessionState) -> Result<()> {
        let dir = self.state_dir();
        fs::create_dir_all(&dir)?;
        let path = dir.join(format!("{}.json", session.id));
        let json = serde_json::to_string_pretty(session)?;
        fs::write(&path, json)
            .with_context(|| format!("Failed to write session state {}", path.display()))
    }

    pub fn remove_session_state(&self, session_id: &str) -> Result<()> {
        let path = self.state_dir().join(format!("{}.json", session_id));
        if path.exists() {
            fs::remove_file(path)?;
        }
        Ok(())
    }

    pub fn list_sessions(&self) -> Result<Vec<SessionState>> {
        let dir = self.state_dir();
        if !dir.exists() {
            return Ok(Vec::new());
        }
        let mut sessions = Vec::new();
        for entry in fs::read_dir(&dir)? {
            let entry = entry?;
            let path = entry.path();
            if path.extension().and_then(|s| s.to_str()) == Some("json") {
                if let Ok(raw) = fs::read_to_string(&path) {
                    if let Ok(state) = serde_json::from_str::<SessionState>(&raw) {
                        sessions.push(state);
                    }
                }
            }
        }
        sessions.sort_by_key(|s| std::cmp::Reverse(s.created_at));
        Ok(sessions)
    }

    pub fn resolve_session(&self, session_id: Option<&str>) -> Result<SessionState> {
        let sessions = self.list_sessions()?;
        if let Some(id) = session_id {
            sessions
                .into_iter()
                .find(|s| s.id == id)
                .ok_or_else(|| anyhow!("No active Burn-It session found with id '{}'", id))
        } else {
            sessions.into_iter().next().ok_or_else(|| {
                anyhow!("No active Burn-It sessions found. Start one with `burnit start`.")
            })
        }
    }

    pub fn destroy_session(&self, session: &SessionState) -> Result<()> {
        // 1. Stop app scopes, then the sandbox scope (its PID-namespace init takes every
        //    remaining sandbox process down with it).
        for child in &session.child_scopes {
            let _ = scope::stop_scope(child);
        }
        let _ = scope::stop_scope(&session.scope_unit);

        // 2. Clean up labeled Docker containers if Docker fallback was used
        let _ = containers::cleanup_session_containers(&self.cfg, &session.id);

        // 3. Remove ephemeral session directory tree (upperdir, workdir, lowerdir)
        storage::destroy_session_dirs(&session.root_dir)?;

        // 4. Remove state file
        self.remove_session_state(&session.id)?;

        // 5. Optional clipboard wipe
        if self.cfg.general.clear_clipboard_on_exit {
            let _ = std::process::Command::new("wl-copy")
                .arg("--clear")
                .stderr(std::process::Stdio::null())
                .status();
        }

        Ok(())
    }

    /// Remove session directories and state files whose sandbox is no longer running.
    /// With `force`, running sessions are torn down too. Only `burn-*` entries are touched.
    pub fn sweep_abandoned(&self, force: bool) -> Result<usize> {
        let mut removed = 0usize;
        let sessions = self.list_sessions()?;

        if force {
            for s in &sessions {
                for child in &s.child_scopes {
                    let _ = scope::stop_scope(child);
                }
                let _ = scope::stop_scope(&s.scope_unit);
            }
        }

        let active_ids: std::collections::HashSet<String> = sessions
            .iter()
            .filter(|s| !force && scope::is_scope_active(&s.scope_unit))
            .map(|s| s.id.clone())
            .collect();

        for base in [
            self.cfg.scratch_base_path(),
            storage::runtime_base_dir().join("sessions"),
        ] {
            if !base.exists() {
                continue;
            }
            for entry in fs::read_dir(&base)? {
                let entry = entry?;
                let name = entry.file_name().to_string_lossy().to_string();
                if !name.starts_with(SESSION_PREFIX) || !entry.file_type()?.is_dir() {
                    continue;
                }
                if !active_ids.contains(&name) {
                    storage::destroy_session_dirs(&entry.path())?;
                    let _ = self.remove_session_state(&name);
                    removed += 1;
                }
            }
        }

        // Drop state files whose directories are already gone
        for s in sessions {
            if !active_ids.contains(&s.id) && !s.root_dir.exists() {
                let _ = self.remove_session_state(&s.id);
            }
        }

        Ok(removed)
    }
}
