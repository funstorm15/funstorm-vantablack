use anyhow::{anyhow, Context, Result};
use reqwest::blocking::Client;
use serde::Deserialize;
use serde_json::json;

use crate::config::Config;

#[derive(Debug, Deserialize)]
struct AddyAliasResponse {
    data: AddyAliasData,
}

#[derive(Debug, Deserialize)]
struct AddyAliasData {
    id: String,
    email: String,
}

fn api_key(cfg: &Config) -> Result<String> {
    std::env::var(&cfg.identity.alias.addy_api_key_env).map_err(|_| {
        anyhow!(
            "Environment variable '{}' is not set for Addy.io API access.",
            cfg.identity.alias.addy_api_key_env
        )
    })
}

/// Mint a new Addy.io email alias (`POST /api/v1/aliases`).
pub fn create_alias(cfg: &Config, description: &str) -> Result<(String, String)> {
    let key = api_key(cfg)?;
    let url = format!(
        "{}/aliases",
        cfg.identity.alias.addy_base_url.trim_end_matches('/')
    );

    let client = Client::new();
    let resp: AddyAliasResponse = client
        .post(&url)
        .bearer_auth(&key)
        .header("Accept", "application/json")
        .header("X-Requested-With", "XMLHttpRequest")
        .json(&json!({
            "description": description,
            "format": "random_characters"
        }))
        .send()
        .context("Failed to reach Addy.io API")?
        .error_for_status()
        .context("Addy.io API returned an error while creating alias")?
        .json()
        .context("Failed to parse Addy.io alias response")?;

    Ok((resp.data.id, resp.data.email))
}

/// Delete (burn) an Addy.io alias (`DELETE /api/v1/aliases/{id}`).
pub fn delete_or_deactivate_alias(cfg: &Config, alias_id: &str) -> Result<()> {
    let key = api_key(cfg)?;
    let url = format!(
        "{}/aliases/{}",
        cfg.identity.alias.addy_base_url.trim_end_matches('/'),
        alias_id
    );

    let client = Client::new();
    client
        .delete(&url)
        .bearer_auth(&key)
        .header("Accept", "application/json")
        .header("X-Requested-With", "XMLHttpRequest")
        .send()
        .context("Failed to reach Addy.io API for alias deletion")?
        .error_for_status()
        .context("Addy.io API returned an error while deleting alias")?;

    Ok(())
}
