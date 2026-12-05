pub mod addy;
pub mod browser;
pub mod justdeleteme;
pub mod simplelogin;
pub mod vault;

use anyhow::{bail, Result};
use serde::{Deserialize, Serialize};

use crate::config::{Config, IdentityMode};
use crate::session::SessionState;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AliasRecord {
    pub id: String,
    pub email: String,
    pub provider: String,
    pub label: Option<String>,
    pub domain: Option<String>,
    pub generated_password: Option<String>,
    pub burned: bool,
}

/// Switch the active session identity (`burner` <-> `personal`) and launch the physically
/// separated browser profile without disturbing running terminals or `/home/burnit/workspace`.
pub fn switch_identity(
    cfg: &Config,
    session: &mut SessionState,
    target: IdentityMode,
) -> Result<()> {
    session.identity = target;
    let browser_scope = browser::launch_isolated_browser(cfg, session, target)?;
    session.child_scopes.push(browser_scope);
    Ok(())
}

/// Mint a disposable email alias + volatile session password and record it on the session.
pub fn mint_burner_alias(
    cfg: &Config,
    session: &mut SessionState,
    label: Option<String>,
    domain: Option<String>,
) -> Result<AliasRecord> {
    let desc = label
        .clone()
        .or_else(|| domain.clone())
        .unwrap_or_else(|| format!("burnit-{}", session.id));

    let (provider, id, email) = match cfg.identity.alias.provider.as_str() {
        "addy" => {
            let (id, email) = addy::create_alias(cfg, &desc)?;
            ("addy".to_string(), id, email)
        }
        "simplelogin" => {
            let (id, email) = simplelogin::create_alias(cfg, &desc)?;
            ("simplelogin".to_string(), id, email)
        }
        other => {
            bail!(
                "Unsupported alias provider '{}'. Set identity.alias.provider to 'addy' or 'simplelogin'.",
                other
            );
        }
    };

    let pw = vault::generate_volatile_password(24);
    let _ = vault::copy_to_clipboard(&pw);

    if let Some(ref d) = domain {
        if !session.visited_domains.contains(d) {
            session.visited_domains.push(d.clone());
        }
    }

    let record = AliasRecord {
        id,
        email,
        provider,
        label,
        domain,
        generated_password: Some(pw),
        burned: false,
    };

    session.aliases.push(record.clone());
    Ok(record)
}

/// Disable/delete an active burner alias via its provider API.
pub fn burn_alias(cfg: &Config, alias: &AliasRecord) -> Result<()> {
    match alias.provider.as_str() {
        "addy" => addy::delete_or_deactivate_alias(cfg, &alias.id),
        "simplelogin" => simplelogin::delete_alias(cfg, &alias.id),
        _ => Ok(()),
    }
}
