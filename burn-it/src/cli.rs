use std::path::PathBuf;

use clap::{Parser, Subcommand};

use crate::config::{IdentityMode, StorageBackend};

#[derive(Debug, Parser)]
#[command(
    name = "burnit",
    version,
    about = "Ephemeral Linux workspace & switchable dual-identity manager for KDE Plasma 6 Wayland"
)]
pub struct Cli {
    /// Path to a custom TOML config file (defaults to ~/.config/burnit/config.toml)
    #[arg(short, long, global = true)]
    pub config: Option<PathBuf>,

    #[command(subcommand)]
    pub command: Command,
}

#[derive(Debug, Subcommand)]
pub enum Command {
    /// Check host primitives (bwrap, OverlayFS user_xattr, KWin, Podman/Docker)
    Doctor,

    /// Start a new ephemeral Burn-It workspace session
    Start {
        /// Profile name from config.toml (ctf, browse, dev)
        #[arg(short, long)]
        profile: Option<String>,

        /// Storage backend override (ram or scratch)
        #[arg(short, long, value_enum)]
        storage: Option<StorageBackend>,

        /// Initial browser identity mode override (burner or personal)
        #[arg(short, long, value_enum)]
        identity: Option<IdentityMode>,

        /// Launch a full nested kwin_wayland compositor window
        #[arg(long)]
        nested: bool,

        /// Keep windows on the current virtual desktop instead of routing to Desktop 6
        #[arg(long)]
        here: bool,

        /// Mount additional host paths read-only inside the sandbox (repeatable)
        #[arg(long = "share-ro")]
        share_ro: Vec<PathBuf>,

        /// Optional command to execute inside the sandbox instead of default GUI apps
        #[arg(last = true)]
        command: Vec<String>,
    },

    /// Stop a session, open the Airlock TUI to keep selected files, and burn the rest
    Stop {
        /// Session ID (defaults to the most recent active session)
        session_id: Option<String>,

        /// Skip interactive selection and burn everything immediately
        #[arg(short = 'y', long)]
        yes_burn_all: bool,

        /// Use non-interactive plain CLI prompt instead of ratatui TUI
        #[arg(long)]
        no_tui: bool,
    },

    /// List active Burn-It sessions and ephemeral upperdir usage
    List,

    /// Hot-switch active session identity (burner <-> personal) and launch isolated browser
    Id {
        /// Target identity mode
        #[arg(value_enum)]
        mode: IdentityMode,

        /// Session ID (defaults to the most recent active session)
        #[arg(short, long)]
        session_id: Option<String>,
    },

    /// Mint, list, or offboard burner email aliases
    Alias {
        #[command(subcommand)]
        action: AliasAction,
    },

    /// Start the native KDE Plasma 6 Wayland system tray toggle daemon
    Tray,

    /// Purge abandoned scratch sessions and dangling overlay directories
    Sweep {
        /// Force removal even if a stale state file exists
        #[arg(short, long)]
        force: bool,
    },

    /// Reload KWin over D-Bus after installing/updating the Desktop-6 router script
    KwinInstall,
}

#[derive(Debug, Subcommand)]
pub enum AliasAction {
    /// Mint a fresh disposable email alias via Addy.io or SimpleLogin
    New {
        /// Human-readable description/label for the alias
        label: Option<String>,

        /// Optional target signup domain to record for JustDeleteMe offboarding
        #[arg(short, long)]
        domain: Option<String>,

        /// Session ID (defaults to the most recent active session)
        #[arg(short, long)]
        session_id: Option<String>,
    },

    /// List burner aliases created during the current session
    List {
        /// Session ID (defaults to the most recent active session)
        #[arg(short, long)]
        session_id: Option<String>,
    },

    /// Look up account deletion URL & GDPR Art. 17 erasure template via JustDeleteMe
    Offboard {
        /// Domain name (e.g. example.com)
        domain: String,
    },
}
