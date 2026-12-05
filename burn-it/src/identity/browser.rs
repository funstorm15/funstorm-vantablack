use std::fs;
use std::path::PathBuf;

use anyhow::Result;

use crate::config::{Config, IdentityMode, PersonalSubmode};
use crate::session::bwrap::SANDBOX_HOME;
use crate::session::SessionState;

const BURNER_USER_JS: &str = r#"// Burn-It Burner Mode Hardened Firefox Preferences
user_pref("browser.startup.homepage", "about:blank");
user_pref("privacy.resistFingerprinting", true);
user_pref("privacy.trackingprotection.enabled", true);
user_pref("privacy.sanitize.sanitizeOnShutdown", true);
user_pref("privacy.clearOnShutdown.cookies", true);
user_pref("privacy.clearOnShutdown.cache", true);
user_pref("privacy.clearOnShutdown.history", true);
user_pref("privacy.clearOnShutdown.sessions", true);
user_pref("signon.rememberSignons", false);
user_pref("browser.formfill.enable", false);
user_pref("dom.security.https_only_mode", true);
user_pref("toolkit.telemetry.enabled", false);
user_pref("datareporting.healthreport.uploadEnabled", false);
"#;

const PERSONAL_USER_JS: &str = r#"// Burn-It Personal-Clean Mode Firefox Preferences
user_pref("browser.startup.homepage", "about:blank");
user_pref("privacy.trackingprotection.enabled", true);
user_pref("dom.security.https_only_mode", true);
user_pref("toolkit.telemetry.enabled", false);
user_pref("browser.download.useDownloadDir", true);
"#;

fn profile_rel(mode: IdentityMode) -> &'static str {
    match mode {
        IdentityMode::Burner => "browser-burner",
        IdentityMode::Personal => "browser-personal",
    }
}

fn vault_dir() -> Option<PathBuf> {
    dirs::data_local_dir().map(|d| d.join("burnit/personal-auth"))
}

/// Seed both Firefox profiles (hardened `user.js`, plus AuthVault cookies when enabled)
/// into the session's LOWER dir. Must run before the overlay is mounted: writing into a
/// mounted overlay's layers is undefined behaviour.
pub fn seed_profiles(cfg: &Config, session: &SessionState) -> Result<()> {
    for (mode, prefs) in [
        (IdentityMode::Burner, BURNER_USER_JS),
        (IdentityMode::Personal, PERSONAL_USER_JS),
    ] {
        let dir = session.lower_dir.join(profile_rel(mode));
        fs::create_dir_all(&dir)?;
        fs::write(dir.join("user.js"), prefs)?;
    }

    if cfg.identity.personal_submode == PersonalSubmode::AuthVault {
        if let Some(vault) = vault_dir().filter(|v| v.exists()) {
            let dst = session.lower_dir.join(profile_rel(IdentityMode::Personal));
            for fname in VAULT_FILES {
                let src = vault.join(fname);
                if src.is_file() {
                    let _ = fs::copy(&src, dst.join(fname));
                }
            }
        }
    }
    Ok(())
}

const VAULT_FILES: [&str; 2] = ["cookies.sqlite", "webappsstore.sqlite"];

/// Launch an isolated Firefox inside the session's running sandbox, using the physically
/// separated profile (`browser-burner` vs `browser-personal`) and a distinct Wayland app id
/// (`MOZ_APP_REMOTINGNAME`) so the KWin router can place Burn-It windows.
/// Returns the transient scope unit name so teardown stops it reliably.
pub fn launch_isolated_browser(
    cfg: &Config,
    session: &SessionState,
    mode: IdentityMode,
) -> Result<String> {
    let mode_name = format!("{:?}", mode).to_lowercase();
    let remoting_name = format!("{}-{}-{}", session.window_tag(), mode_name, session.id);
    let inner_cmd = vec![
        "dbus-run-session".into(),
        "env".into(),
        format!("MOZ_APP_REMOTINGNAME={}", remoting_name),
        "MOZ_ENABLE_WAYLAND=1".into(),
        cfg.general.browser.clone(),
        "--no-remote".into(),
        "--new-instance".into(),
        "--profile".into(),
        format!("{}/{}", SANDBOX_HOME, profile_rel(mode)),
    ];
    session.run_in_sandbox(&mode_name, &inner_cmd)
}

/// When `personal_submode = "auth-vault"`, persist auth-only SQLite files back to
/// `~/.local/share/burnit/personal-auth/` on exit, before the rest of the session is burned.
pub fn sync_personal_auth_vault_on_exit(cfg: &Config, session: &SessionState) -> Result<()> {
    if cfg.identity.personal_submode != PersonalSubmode::AuthVault {
        return Ok(());
    }
    // Firefox writes go to the upper layer; untouched files are still in the lower one.
    let rel = profile_rel(IdentityMode::Personal);
    let Some(vault) = vault_dir() else {
        return Ok(());
    };
    for fname in VAULT_FILES {
        let src = [&session.upper_dir, &session.lower_dir]
            .iter()
            .map(|layer| layer.join(rel).join(fname))
            .find(|p| p.is_file());
        if let Some(src) = src {
            fs::create_dir_all(&vault)?;
            fs::copy(&src, vault.join(fname))?;
        }
    }
    Ok(())
}
