# burn-it audit — 2026-12-05

Source: ~/Downloads/burn-it.zip → ~/Projects/burn-it-audit/burn-it (local git; commit 1 = zip as received).

## Bugs found and fixed

| # | Severity | Bug | Fix |
|---|----------|-----|-----|
| 1 | critical | Did not compile: zbus with `default-features = false` and no async runtime | Cargo.toml: zbus features `async-io`, `blocking-api` |
| 2 | critical | Only the first app of a session started. Each app ran its own `bwrap --overlay` on the same upper/work dirs; the kernel refuses the 2nd mount (EBUSY), silently (stderr → /dev/null). Browser in `ctf`, and `burnit id`, never worked | One long-lived sandbox per session (`sleep infinity` init, PID from `bwrap --info-fd`); terminal/browser join it via `nsenter` in their own scopes. PID-reuse guard via /proc/PID/cgroup. Output goes to `session.log` |
| 3 | critical | `stop`/`sweep` could not delete a used session: overlayfs leaves `work/work` at mode 000 → EACCES; files stayed on disk | `destroy_session_dirs` chmods dirs 0700 and retries |
| 4 | high | `stop --no-tui` burned everything while its message implied it wouldn't | Plain y/N prompt; default is cancel |
| 5 | high | `sweep` deleted every entry of `scratch_base`, not only sessions (misconfig → data loss) | Only `burn-*` directories are touched |
| 6 | high | Login service ran `sweep --force` → kills sessions still running (e.g. 2nd login) | Service runs `sweep` (skips live scopes) |
| 7 | medium | `--here` and `general.target_virtual_desktop` ignored by KWin router | Router reads `TargetDesktop` from kwinrc (`burnit kwin-install` writes it); `--here` windows are tagged `burnit-here` and skipped |
| 8 | medium | Profile files written into a live overlay's upper dir (undefined behaviour) | Firefox profiles + AuthVault cookies seeded into lower dir before mount; vault sync reads both layers and reports errors |
| 9 | low | Sandbox inherited host env except D-Bus; runtime dir 0755 | `--clearenv` + explicit env; runtime dir 0700; `/etc/machine-id` bound |
| 10 | low | Firefox profiles flooded the airlock keep-list; docker prune output on every stop; `list` showed UTC | Ignore `browser-*/`; silenced; local time |

## Verified on this machine (CachyOS, Plasma 6 Wayland, bwrap 0.13.1, rust 1.100.1)

- `cargo build`, `cargo build --release`, `cargo clippy --all-targets` (0 warnings), `cargo test` (5/5 pass; 2 new regression tests for #3 and #5).
- `burnit doctor`: all OK (podman not installed — optional).
- Headless sessions (scratch + RAM): command runs inside; `/home` only has `burnit`; `~/.ssh` not visible; no host D-Bus; runtime dir 0700 with only wayland/pipewire/pulse sockets; own PID namespace; Firefox `user.js` seeded.
- `stop --no-tui`: "n" keeps the session, "y" burns it. After burn: 0 scopes, 0 processes, session dir and state file gone.
- GUI: `start --profile ctf --here` opened Konsole + burner Firefox in one sandbox; `burnit id personal` opened a second Firefox with the personal profile in the same session; `stop -y` removed 122 MB / 359 files, nothing left.

## Not verified

- The interactive ratatui airlock (needs a human at the keyboard); the export it calls is covered by a test.
- Addy.io / SimpleLogin alias minting and burning (needs your API keys).
- Tray icon (`burnit tray`), nested `kwin_wayland` mode, KWin router script install, podman backend.
- Remaining log noise: xdg-desktop-portal warnings inside the sandbox (no FUSE there). Harmless.
- PKGBUILD still points to github.com/burn-it/burn-it with `sha256sums=('SKIP')` — needs the real repo URL before publishing.
