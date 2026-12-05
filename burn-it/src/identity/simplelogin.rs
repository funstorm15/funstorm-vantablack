use anyhow::{anyhow, Context, Result};
use reqwest::blocking::Client;
use serde::Deserialize;
use serde_json::json;

use crate::config::Config;

#[derive(Debug, Deserialize)]
struct SimpleLoginAliasResponse {
    id: u64,
    email: String,
}

fn api_key(cfg: &Config) -> Result<String> {
    std::env::var(&cfg.identity.alias.simplelogin_api_key_env).map_err(|_| {
        anyhow!(
            "Environment variable '{}' is not set for SimpleLogin API access.",
            cfg.identity.alias.simplelogin_api_key_env
        )
    })
}

/// Mint a new random SimpleLogin alias (`POST /api/alias/random/new`).
pub fn create_alias(cfg: &Config, note: &str) -> Result<(String, String)> {
    let key = api_key(cfg)?;
    let url = format!(
        "{}/alias/random/new",
        cfg.identity
            .alias
            .simplelogin_base_url
            .trim_end_matches('/')
    );

    let client = Client::new();
    let resp: SimpleLoginAliasResponse = client
        .post(&url)
        .header("Authentication", key)
        .json(&json!({ "note": note }))
        .send()
        .context("Failed to reach SimpleLogin API")?
        .error_for_status()
        .context("SimpleLogin API returned an error while creating alias")?
        .json()
        .context("Failed to parse SimpleLogin alias response")?;

    Ok((resp.id.to_string(), resp.email))
}

/// Delete a SimpleLogin alias (`DELETE /api/aliases/{alias_id}`).
pub fn delete_alias(cfg: &Config, alias_id: &str) -> Result<()> {
    let key = api_key(cfg)?;
    let url = format!(
        "{}/aliases/{}",
        cfg.identity
            .alias
            .simplelogin_base_url
            .trim_end_matches('/'),
        alias_id
    );

    let client = Client::new();
    client
        .delete(&url)
        .header("Authentication", key)
        .send()
        .context("Failed to reach SimpleLogin API for alias deletion")?
        .error_for_status()
        .context("SimpleLogin API returned an error while deleting alias")?;

    Ok(())
}
