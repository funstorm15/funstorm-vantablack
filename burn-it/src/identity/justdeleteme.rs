use std::fs;
use std::path::PathBuf;

use anyhow::Result;
use serde::Deserialize;

use crate::config::Config;

const JDM_SITES_URL: &str =
    "https://raw.githubusercontent.com/jdm-contrib/jdm/master/_data/sites.json";

#[derive(Debug, Clone, Deserialize)]
pub struct JdmSite {
    pub name: String,
    #[serde(default)]
    pub domains: Vec<String>,
    pub url: Option<String>,
    pub difficulty: Option<String>,
    pub notes: Option<String>,
    pub email: Option<String>,
}

#[derive(Debug, Clone)]
pub struct OffboardReport {
    pub domain: String,
    pub matched_site: Option<JdmSite>,
    pub gdpr_draft: String,
}

impl OffboardReport {
    pub fn render_plain(&self) -> String {
        let mut out = String::new();
        out.push_str(&format!("Offboarding Report for: {}\n", self.domain));
        if let Some(site) = &self.matched_site {
            out.push_str(&format!("  Service    : {}\n", site.name));
            out.push_str(&format!(
                "  Difficulty : {}\n",
                site.difficulty.as_deref().unwrap_or("unknown")
            ));
            if let Some(url) = &site.url {
                out.push_str(&format!("  Delete URL : {}\n", url));
            }
            if let Some(email) = &site.email {
                out.push_str(&format!("  Privacy E-mail: {}\n", email));
            }
            if let Some(notes) = &site.notes {
                out.push_str(&format!("  Notes      : {}\n", notes));
            }
        } else {
            out.push_str(
                "  No exact JustDeleteMe entry found; use the GDPR Art. 17 template below.\n",
            );
        }
        out.push_str("\n--- GDPR Article 17 / CCPA Erasure Draft ---\n");
        out.push_str(&self.gdpr_draft);
        out
    }
}

pub fn lookup_domain(_cfg: &Config, domain: &str) -> Result<OffboardReport> {
    let normalized = domain.trim().to_lowercase();
    let sites = load_or_fetch_sites().unwrap_or_default();

    let matched = sites.into_iter().find(|s| {
        s.domains.iter().any(|d| {
            d.to_lowercase() == normalized
                || normalized.ends_with(&format!(".{}", d.to_lowercase()))
        }) || s.name.to_lowercase() == normalized
    });

    let gdpr_draft = format!(
        "Subject: Data Erasure Request (GDPR Article 17 / Right to Delete)\n\n\
         Hello Privacy Team,\n\n\
         I am requesting permanent deletion of my account and all associated personal data \
         on {domain}, registered under my email address [INSERT ALIAS/EMAIL].\n\n\
         Please confirm once the account and associated records have been erased.\n\n\
         Thank you."
    );

    Ok(OffboardReport {
        domain: normalized,
        matched_site: matched,
        gdpr_draft,
    })
}

fn cache_path() -> PathBuf {
    dirs::cache_dir()
        .unwrap_or_else(|| PathBuf::from("/tmp"))
        .join("burnit/justdeleteme-sites.json")
}

fn load_or_fetch_sites() -> Result<Vec<JdmSite>> {
    let path = cache_path();
    if path.is_file() {
        if let Ok(raw) = fs::read_to_string(&path) {
            if let Ok(parsed) = serde_json::from_str::<Vec<JdmSite>>(&raw) {
                return Ok(parsed);
            }
        }
    }

    let raw = reqwest::blocking::get(JDM_SITES_URL)?
        .error_for_status()?
        .text()?;
    if let Some(parent) = path.parent() {
        let _ = fs::create_dir_all(parent);
    }
    let _ = fs::write(&path, &raw);
    let parsed: Vec<JdmSite> = serde_json::from_str(&raw)?;
    Ok(parsed)
}
