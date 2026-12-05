use std::fs::File;
use std::os::fd::AsRawFd;
use std::os::unix::process::CommandExt;
use std::path::Path;
use std::process::{Command, Stdio};

use anyhow::{anyhow, bail, Context, Result};
use serde::Deserialize;

#[derive(Debug, Deserialize)]
struct BwrapInfo {
    #[serde(rename = "child-pid")]
    child_pid: u32,
}

fn log_stdio(log_path: &Path) -> Result<(Stdio, Stdio)> {
    let log = File::options()
        .create(true)
        .append(true)
        .open(log_path)
        .with_context(|| format!("Failed to open session log {}", log_path.display()))?;
    Ok((Stdio::from(log.try_clone()?), Stdio::from(log)))
}

/// Start the session's single long-lived `bwrap` sandbox inside a transient
/// `systemd-run --user --scope` cgroup and return the host PID of its init process,
/// which later apps join with `nsenter`. bwrap's output goes to `log_path`.
pub fn launch_sandbox(scope_unit: &str, bwrap_args: &[String], log_path: &Path) -> Result<u32> {
    let (reader, writer) = std::io::pipe().context("Failed to create bwrap info pipe")?;
    let info_fd = writer.as_raw_fd();
    let (out, err) = log_stdio(log_path)?;

    let mut cmd = Command::new("systemd-run");
    cmd.args([
        "--user",
        "--scope",
        "--collect",
        "--quiet",
        "--unit",
        scope_unit,
        "--description",
        "Burn-It Ephemeral Workspace Session",
        "--",
        "bwrap",
        "--info-fd",
    ])
    .arg(info_fd.to_string())
    .args(bwrap_args)
    .stdin(Stdio::null())
    .stdout(out)
    .stderr(err);

    // SAFETY: fcntl is async-signal-safe; we only clear FD_CLOEXEC on the pipe's write end
    // so bwrap (exec'd by systemd-run --scope in the same process) inherits it.
    unsafe {
        cmd.pre_exec(move || {
            let flags = libc::fcntl(info_fd, libc::F_GETFD);
            if flags < 0 || libc::fcntl(info_fd, libc::F_SETFD, flags & !libc::FD_CLOEXEC) < 0 {
                return Err(std::io::Error::last_os_error());
            }
            Ok(())
        });
    }

    let mut child = cmd
        .spawn()
        .with_context(|| format!("Failed to launch systemd-run scope '{}'", scope_unit))?;
    drop(writer);

    // Read exactly one JSON object; don't wait for EOF (the sandbox may keep the fd).
    let info = serde_json::Deserializer::from_reader(reader)
        .into_iter::<BwrapInfo>()
        .next();
    match info {
        Some(Ok(info)) => Ok(info.child_pid),
        _ => {
            let status = child.wait().ok();
            bail!(
                "Sandbox failed to start (systemd-run/bwrap exited: {}). See {}",
                status
                    .map(|s| s.to_string())
                    .unwrap_or_else(|| "unknown".into()),
                log_path.display()
            )
        }
    }
}

/// Run `cmd_args` (typically `nsenter ...` from `bwrap::build_join_args`) in its own
/// transient user scope so it is tracked and can be stopped on teardown.
pub fn launch_in_scope(scope_unit: &str, cmd_args: &[String], log_path: &Path) -> Result<()> {
    let (program, rest) = cmd_args
        .split_first()
        .ok_or_else(|| anyhow!("empty command for scope '{}'", scope_unit))?;
    let (out, err) = log_stdio(log_path)?;
    Command::new("systemd-run")
        .args([
            "--user",
            "--scope",
            "--collect",
            "--quiet",
            "--unit",
            scope_unit,
            "--description",
            "Burn-It Ephemeral Workspace App",
            "--",
        ])
        .arg(program)
        .args(rest)
        .stdin(Stdio::null())
        .stdout(out)
        .stderr(err)
        .spawn()
        .with_context(|| format!("Failed to launch systemd-run scope '{}'", scope_unit))?;
    Ok(())
}

/// Terminate every process belonging to the transient session scope.
pub fn stop_scope(scope_unit: &str) -> Result<()> {
    let _ = Command::new("systemctl")
        .args(["--user", "stop", scope_unit])
        .stderr(Stdio::null())
        .status();
    Ok(())
}

/// Check whether a transient systemd user scope is still active.
pub fn is_scope_active(scope_unit: &str) -> bool {
    Command::new("systemctl")
        .args(["--user", "is-active", "--quiet", scope_unit])
        .status()
        .map(|s| s.success())
        .unwrap_or(false)
}
