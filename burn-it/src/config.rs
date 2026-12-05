use std::collections::HashMap;
use std::fs;
use std::path::{Path, PathBuf};

use anyhow::{anyhow, Context, Result};
use clap::ValueEnum;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, ValueEnum)]
#[serde(rename_all = "lowercase")]
pub enum StorageBackend {
    Ram,
    Scratch,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, ValueEnum)]
#[serde(rename_all = "lowercase")]
pub enum IdentityMode {
    Burner,
    Personal,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum PersonalSubmode {
    Stateless,
    AuthVault,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct Config {
    pub general: GeneralConfig,
    pub storage: StorageConfig,
    pub identity: IdentityConfig,
    pub containers: ContainersConfig,
    pub airlock: AirlockConfig,
    pub profiles: HashMap<String, ProfileConfig>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct GeneralConfig {
    pub default_profile: String,
    pub saved_dir: String,
    pub clear_clipboard_on_exit: bool,
    pub target_virtual_desktop: u32,
    pub terminal: String,
    pub browser: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct StorageConfig {
    pub ram_size_cap_mb: u64,
    pub scratch_base: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct IdentityConfig {
    pub default_mode: IdentityMode,
    pub personal_submode: PersonalSubmode,
    pub personal_auth_whitelist: Vec<String>,
    pub secret_bridge: String,
    pub alias: AliasConfig,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct AliasConfig {
    pub provider: String,
    pub addy_base_url: String,
    pub addy_api_key_env: String,
    pub simplelogin_base_url: String,
    pub simplelogin_api_key_env: String,
    pub auto_burn_on_exit: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct ContainersConfig {
    pub backend: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(default)]
pub struct AirlockConfig {
    pub ignore_patterns: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ProfileConfig {
    pub storage: StorageBackend,
    pub identity: IdentityMode,
    #[serde(default)]
    pub nested_wayland: bool,
    #[serde(default = "default_true")]
    pub launch_browser: bool,
    #[serde(default = "default_true")]
    pub launch_terminal: bool,
    #[serde(default)]
    pub share_ro: Vec<PathBuf>,
}

fn default_true() -> bool {
    true
}

impl Default for GeneralConfig {
    fn default() -> Self {
        Self {
            default_profile: "ctf".into(),
            saved_dir: "~/Burn-It-Saved".into(),
            clear_clipboard_on_exit: true,
            target_virtual_desktop: 6,
            terminal: "konsole".into(),
            browser: "firefox".into(),
        }
    }
}

impl Default for StorageConfig {
    fn default() -> Self {
        Self {
            ram_size_cap_mb: 4096,
            scratch_base: "~/.cache/burnit/sessions".into(),
        }
    }
}

impl Default for AliasConfig {
    fn default() -> Self {
        Self {
            provider: "addy".into(),
            addy_base_url: "https://app.addy.io/api/v1".into(),
            addy_api_key_env: "ADDY_API_KEY".into(),
            simplelogin_base_url: "https://app.simplelogin.io/api".into(),
            simplelogin_api_key_env: "SIMPLELOGIN_API_KEY".into(),
            auto_burn_on_exit: true,
        }
    }
}

impl Default for IdentityConfig {
    fn default() -> Self {
        Self {
            default_mode: IdentityMode::Burner,
            personal_submode: PersonalSubmode::Stateless,
            personal_auth_whitelist: vec![
                "github.com".into(),
                "app.hackthebox.com".into(),
                "tryhackme.com".into(),
            ],
            secret_bridge: "none".into(),
            alias: AliasConfig::default(),
        }
    }
}

impl Default for ContainersConfig {
    fn default() -> Self {
        Self {
            backend: "auto".into(),
        }
    }
}

impl Default for AirlockConfig {
    fn default() -> Self {
        Self {
            ignore_patterns: vec![
                ".cache/".into(),
                ".mozilla/".into(),
                ".local/share/Trash/".into(),
                ".bash_history".into(),
                ".zsh_history".into(),
                "__pycache__/".into(),
                "node_modules/".into(),
                ".npm/".into(),
                ".cargo/registry/".into(),
                "browser-burner/".into(),
                "browser-personal/".into(),
            ],
        }
    }
}

impl Default for Config {
    fn default() -> Self {
        let mut profiles = HashMap::new();
        profiles.insert(
            "ctf".into(),
            ProfileConfig {
                storage: StorageBackend::Scratch,
                identity: IdentityMode::Burner,
                nested_wayland: false,
                launch_browser: true,
                launch_terminal: true,
                share_ro: vec![],
            },
        );
        profiles.insert(
            "browse".into(),
            ProfileConfig {
                storage: StorageBackend::Ram,
                identity: IdentityMode::Burner,
                nested_wayland: false,
                launch_browser: true,
                launch_terminal: false,
                share_ro: vec![],
            },
        );
        profiles.insert(
            "dev".into(),
            ProfileConfig {
                storage: StorageBackend::Scratch,
                identity: IdentityMode::Personal,
                nested_wayland: false,
                launch_browser: true,
                launch_terminal: true,
                share_ro: vec![],
            },
        );

        Self {
            general: GeneralConfig::default(),
            storage: StorageConfig::default(),
            identity: IdentityConfig::default(),
            containers: ContainersConfig::default(),
            airlock: AirlockConfig::default(),
            profiles,
        }
    }
}

impl Config {
    pub fn load(override_path: Option<&Path>) -> Result<Self> {
        let path = match override_path {
            Some(p) => p.to_path_buf(),
            None => dirs::config_dir()
                .unwrap_or_else(|| PathBuf::from("."))
                .join("burnit/config.toml"),
        };

        if !path.exists() {
            return Ok(Self::default());
        }

        let raw = fs::read_to_string(&path)
            .with_context(|| format!("Failed to read config file {}", path.display()))?;
        let parsed: Config = toml::from_str(&raw)
            .with_context(|| format!("Failed to parse TOML config {}", path.display()))?;
        Ok(parsed)
    }

    pub fn resolve_profile(&self, name: &str) -> Result<ProfileConfig> {
        self.profiles.get(name).cloned().ok_or_else(|| {
            anyhow!(
                "Unknown profile '{}'. Available: {:?}",
                name,
                self.profiles.keys().collect::<Vec<_>>()
            )
        })
    }

    pub fn saved_dir_path(&self) -> PathBuf {
        expand_tilde(&self.general.saved_dir)
    }

    pub fn scratch_base_path(&self) -> PathBuf {
        expand_tilde(&self.storage.scratch_base)
    }
}

pub fn expand_tilde(input: &str) -> PathBuf {
    if let Some(rest) = input.strip_prefix("~/") {
        if let Some(home) = dirs::home_dir() {
            return home.join(rest);
        }
    }
    PathBuf::from(input)
}
