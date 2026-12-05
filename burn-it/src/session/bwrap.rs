use std::path::Path;

use anyhow::Result;

use crate::config::Config;
use crate::session::SessionState;

pub const SANDBOX_HOME: &str = "/home/burnit";
pub const SANDBOX_RUNTIME: &str = "/run/user/burnit";

/// Environment every process inside the sandbox runs with. Shared by the long-lived
/// sandbox holder (`bwrap --setenv`) and every app joined later through `nsenter`
/// (`env -i`), so both see an identical, host-free environment.
pub fn sandbox_env(session: &SessionState) -> Vec<(String, String)> {
    let home = SANDBOX_HOME;
    let mut env: Vec<(String, String)> = vec![
        ("HOME".into(), home.into()),
        ("USER".into(), whoami()),
        ("XDG_CONFIG_HOME".into(), format!("{home}/.config")),
        ("XDG_CACHE_HOME".into(), format!("{home}/.cache")),
        ("XDG_DATA_HOME".into(), format!("{home}/.local/share")),
        ("PIP_CACHE_DIR".into(), format!("{home}/.cache/pip")),
        ("UV_CACHE_DIR".into(), format!("{home}/.cache/uv")),
        ("NPM_CONFIG_CACHE".into(), format!("{home}/.npm")),
        ("CARGO_HOME".into(), format!("{home}/.cargo")),
        ("GOPATH".into(), format!("{home}/.go")),
        (
            "CONTAINERS_STORAGE_CONF".into(),
            format!("{home}/.config/containers/storage.conf"),
        ),
        // No host accessibility bus or document portal is reachable from the sandbox;
        // stop GTK apps from trying (and logging errors about it).
        ("NO_AT_BRIDGE".into(), "1".into()),
        ("GTK_USE_PORTAL".into(), "0".into()),
        ("BURNIT_SESSION_ID".into(), session.id.clone()),
        (
            "BURNIT_IDENTITY".into(),
            format!("{:?}", session.identity).to_lowercase(),
        ),
        (
            "PATH".into(),
            format!("{home}/.local/bin:/usr/local/bin:/usr/bin:/bin"),
        ),
    ];

    for key in [
        "LANG",
        "LC_ALL",
        "TERM",
        "XDG_CURRENT_DESKTOP",
        "XDG_SESSION_TYPE",
    ] {
        if let Ok(v) = std::env::var(key) {
            env.push((key.into(), v));
        }
    }

    if std::env::var_os("XDG_RUNTIME_DIR").is_some() {
        env.push(("XDG_RUNTIME_DIR".into(), SANDBOX_RUNTIME.into()));
        if let Some(disp) = wayland_display() {
            env.push(("WAYLAND_DISPLAY".into(), disp));
        }
    }
    env
}

/// `Vec::extend` with a fixed `String` item type, so `"x".into()` elements infer cleanly.
fn ext(args: &mut Vec<String>, items: impl IntoIterator<Item = String>) {
    args.extend(items);
}

fn whoami() -> String {
    std::env::var("USER").unwrap_or_else(|_| "burnit".into())
}

fn wayland_display() -> Option<String> {
    let xdg_runtime = std::env::var("XDG_RUNTIME_DIR").ok()?;
    let disp = std::env::var("WAYLAND_DISPLAY").ok()?;
    Path::new(&xdg_runtime).join(&disp).exists().then_some(disp)
}

/// Build the Bubblewrap argument list for the session's single long-lived sandbox.
///
/// The sandbox isolates $HOME via OverlayFS, keeps host /usr read-only, redirects tool
/// caches into the ephemeral home and shares only the Wayland/audio sockets (never the
/// host D-Bus, ~/.ssh, ~/.gnupg or ~/.mozilla).
///
/// overlayfs refuses a second mount of the same upper/work dirs (EBUSY), so a session
/// gets exactly ONE bwrap. `inner_cmd` is its init process (normally `sleep infinity`);
/// terminals and browsers join it later via [`build_join_args`].
pub fn build_bwrap_args(
    cfg: &Config,
    session: &SessionState,
    inner_cmd: &[String],
) -> Result<Vec<String>> {
    let mut args: Vec<String> = vec![
        "--unshare-pid".into(),
        "--unshare-uts".into(),
        "--new-session".into(),
        "--hostname".into(),
        format!("burnit-{}", &session.id),
        "--proc".into(),
        "/proc".into(),
        "--dev".into(),
        "/dev".into(),
        "--tmpfs".into(),
        "/tmp".into(),
        "--tmpfs".into(),
        "/var/tmp".into(),
        "--ro-bind".into(),
        "/usr".into(),
        "/usr".into(),
        "--symlink".into(),
        "usr/bin".into(),
        "/bin".into(),
        "--symlink".into(),
        "usr/bin".into(),
        "/sbin".into(),
        "--symlink".into(),
        "usr/lib".into(),
        "/lib".into(),
        "--symlink".into(),
        "usr/lib".into(),
        "/lib64".into(),
    ];

    // Hardware acceleration (GPU/EGL) for Wayland Firefox and nested kwin_wayland
    if Path::new("/dev/dri").exists() {
        ext(
            &mut args,
            ["--dev-bind".into(), "/dev/dri".into(), "/dev/dri".into()],
        );
    }
    for sys_path in ["/sys/dev/char", "/sys/devices"] {
        if Path::new(sys_path).exists() {
            ext(
                &mut args,
                ["--ro-bind".into(), sys_path.into(), sys_path.into()],
            );
        }
    }

    // Essential read-only system config (DNS, certs, fonts, locales, machine id for D-Bus)
    for etc_path in [
        "/etc/resolv.conf",
        "/etc/hosts",
        "/etc/nsswitch.conf",
        "/etc/passwd",
        "/etc/group",
        "/etc/ssl",
        "/etc/ca-certificates",
        "/etc/fonts",
        "/etc/localtime",
        "/etc/machine-id",
        "/etc/locale.conf",
    ] {
        if Path::new(etc_path).exists() {
            ext(
                &mut args,
                ["--ro-bind".into(), etc_path.into(), etc_path.into()],
            );
        }
    }

    // Ephemeral $HOME via bwrap native --overlay
    args.push("--overlay-src".into());
    args.push(session.lower_dir.to_string_lossy().to_string());
    args.push("--overlay".into());
    args.push(session.upper_dir.to_string_lossy().to_string());
    args.push(session.work_dir.to_string_lossy().to_string());
    args.push(SANDBOX_HOME.into());

    // Optional read-only host toolkits / wordlists (--share-ro)
    for ro_path in &session.share_ro {
        if ro_path.exists() {
            let p = ro_path.to_string_lossy().to_string();
            ext(&mut args, ["--ro-bind".into(), p.clone(), p]);
        }
    }

    // Docker socket only when explicitly using the host Docker fallback
    if cfg.containers.backend == "docker" && Path::new("/run/docker.sock").exists() {
        ext(
            &mut args,
            [
                "--bind".into(),
                "/run/docker.sock".into(),
                "/run/docker.sock".into(),
            ],
        );
    }

    // Private runtime dir (0700, as XDG requires) holding only the Wayland + audio sockets
    if let Ok(xdg_runtime) = std::env::var("XDG_RUNTIME_DIR") {
        ext(
            &mut args,
            [
                "--perms".into(),
                "0700".into(),
                "--dir".into(),
                SANDBOX_RUNTIME.into(),
            ],
        );

        if let Some(disp) = wayland_display() {
            let host_sock = Path::new(&xdg_runtime).join(&disp);
            ext(
                &mut args,
                [
                    "--bind".into(),
                    host_sock.to_string_lossy().to_string(),
                    format!("{SANDBOX_RUNTIME}/{disp}"),
                ],
            );
        }

        for audio_sock in ["pipewire-0", "pulse/native"] {
            let host_audio = Path::new(&xdg_runtime).join(audio_sock);
            if host_audio.exists() {
                ext(
                    &mut args,
                    [
                        "--bind".into(),
                        host_audio.to_string_lossy().to_string(),
                        format!("{SANDBOX_RUNTIME}/{audio_sock}"),
                    ],
                );
            }
        }
    }

    // Clean environment: drop everything inherited, then set the sandbox env
    args.push("--clearenv".into());
    for (k, v) in sandbox_env(session) {
        ext(&mut args, ["--setenv".into(), k, v]);
    }

    args.push("--chdir".into());
    args.push(format!("{SANDBOX_HOME}/workspace"));
    args.push("--".into());
    args.extend(inner_cmd.iter().cloned());

    Ok(args)
}

/// Arguments (for `systemd-run ... --`) that run `inner_cmd` inside an already running
/// session sandbox whose init has host PID `sandbox_pid`, sharing its overlay $HOME.
pub fn build_join_args(
    session: &SessionState,
    sandbox_pid: u32,
    inner_cmd: &[String],
) -> Vec<String> {
    let mut args: Vec<String> = vec![
        "nsenter".into(),
        "--target".into(),
        sandbox_pid.to_string(),
        "--user".into(),
        "--mount".into(),
        "--pid".into(),
        "--uts".into(),
        "--preserve-credentials".into(),
        format!("--wdns={SANDBOX_HOME}/workspace"),
        "--".into(),
        "env".into(),
        "-i".into(),
    ];
    for (k, v) in sandbox_env(session) {
        args.push(format!("{k}={v}"));
    }
    args.extend(inner_cmd.iter().cloned());
    args
}
