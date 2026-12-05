use anyhow::Result;
use ksni::menu::{MenuItem, StandardItem};
use ksni::{Tray, TrayService};

use crate::config::{Config, IdentityMode};
use crate::identity;
use crate::session::{SessionManager, StartOptions};

struct BurnItTray {
    cfg: Config,
}

impl Tray for BurnItTray {
    fn id(&self) -> String {
        "burn-it-tray".into()
    }

    fn icon_name(&self) -> String {
        let mgr = SessionManager::new(self.cfg.clone());
        let active = mgr.list_sessions().map(|v| !v.is_empty()).unwrap_or(false);
        if active {
            "security-high".into()
        } else {
            "security-medium".into()
        }
    }

    fn title(&self) -> String {
        "Burn-It Ephemeral Workspace".into()
    }

    fn menu(&self) -> Vec<MenuItem<Self>> {
        vec![
            StandardItem {
                label: "Start CTF Workspace (Burner)".into(),
                activate: Box::new(|this: &mut Self| {
                    let mgr = SessionManager::new(this.cfg.clone());
                    if let Ok(prof) = this.cfg.resolve_profile("ctf") {
                        let _ = mgr.start(StartOptions {
                            profile: "ctf".into(),
                            storage: prof.storage,
                            identity: IdentityMode::Burner,
                            nested_wayland: prof.nested_wayland,
                            stay_on_current_desktop: false,
                            share_ro: prof.share_ro,
                            launch_browser: prof.launch_browser,
                            launch_terminal: prof.launch_terminal,
                            custom_command: Vec::new(),
                        });
                    }
                }),
                ..Default::default()
            }
            .into(),
            StandardItem {
                label: "Start RAM Browse Session (Burner)".into(),
                activate: Box::new(|this: &mut Self| {
                    let mgr = SessionManager::new(this.cfg.clone());
                    if let Ok(prof) = this.cfg.resolve_profile("browse") {
                        let _ = mgr.start(StartOptions {
                            profile: "browse".into(),
                            storage: prof.storage,
                            identity: IdentityMode::Burner,
                            nested_wayland: prof.nested_wayland,
                            stay_on_current_desktop: false,
                            share_ro: prof.share_ro,
                            launch_browser: prof.launch_browser,
                            launch_terminal: prof.launch_terminal,
                            custom_command: Vec::new(),
                        });
                    }
                }),
                ..Default::default()
            }
            .into(),
            MenuItem::Separator,
            StandardItem {
                label: "Switch Active Browser -> BURNER".into(),
                activate: Box::new(|this: &mut Self| {
                    let mgr = SessionManager::new(this.cfg.clone());
                    if let Ok(mut sess) = mgr.resolve_session(None) {
                        if identity::switch_identity(&this.cfg, &mut sess, IdentityMode::Burner)
                            .is_ok()
                        {
                            let _ = mgr.save_session_state(&sess);
                        }
                    }
                }),
                ..Default::default()
            }
            .into(),
            StandardItem {
                label: "Switch Active Browser -> PERSONAL CLEAN".into(),
                activate: Box::new(|this: &mut Self| {
                    let mgr = SessionManager::new(this.cfg.clone());
                    if let Ok(mut sess) = mgr.resolve_session(None) {
                        if identity::switch_identity(&this.cfg, &mut sess, IdentityMode::Personal)
                            .is_ok()
                        {
                            let _ = mgr.save_session_state(&sess);
                        }
                    }
                }),
                ..Default::default()
            }
            .into(),
            MenuItem::Separator,
            StandardItem {
                label: "Open Airlock & Burn Active Session".into(),
                activate: Box::new(|this: &mut Self| {
                    let _ = std::process::Command::new(&this.cfg.general.terminal)
                        .args(["-e", "burnit", "stop"])
                        .spawn();
                }),
                ..Default::default()
            }
            .into(),
            StandardItem {
                label: "Quit Tray".into(),
                activate: Box::new(|_| std::process::exit(0)),
                ..Default::default()
            }
            .into(),
        ]
    }
}

pub fn run_tray_daemon(cfg: Config) -> Result<()> {
    println!("Starting Burn-It KDE Plasma 6 StatusNotifierItem tray daemon...");
    let service = TrayService::new(BurnItTray { cfg });
    let _handle = service.handle();
    service
        .run()
        .map_err(|e| anyhow::anyhow!("Tray service stopped: {e:?}"))?;
    Ok(())
}
