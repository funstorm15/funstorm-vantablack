# Burn-It (`burnit`)

Ephemeral Linux workspace and switchable dual-identity (`burner` ↔ `personal`) manager for **CachyOS / Arch Linux + KDE Plasma 6 (Wayland)**.

Built on **Bubblewrap (`bwrap`) OverlayFS**, **`systemd-run --user --scope`**, an interactive **`ratatui` Airlock** exit gate, and a native **KDE Plasma 6 Wayland system tray (`ksni`)** with Virtual Desktop 6 routing.

## Quick Start on CachyOS / Arch Linux

### 1. Extract onto Desktop
```bash
unzip burn-it.zip -d ~/Desktop/
cd ~/Desktop/burn-it
```

### 2. Run Phase 0 Verification First (Non-Destructive)
Before compiling, verify `bwrap --overlay`, KDE Plasma 6 tools, and Wayland routing on your host:
```bash
chmod +x scripts/phase0-verify.sh
./scripts/phase0-verify.sh
```

### 3. Install Rust Toolchain (if not installed) & Build
```bash
sudo pacman -S --needed rust bubblewrap wl-clipboard util-linux
# Optional: podman for zero-clutter session-scoped containers
# sudo pacman -S --needed podman

cargo build --release
./target/release/burnit --help
```

### 4. Install Binary, Config, KWin Script & Boot-Sweep Service
```bash
install -Dm755 target/release/burnit ~/.local/bin/burnit
install -Dm644 config/default-config.toml ~/.config/burnit/config.toml
install -Dm644 systemd/burnit-sweep.service ~/.config/systemd/user/burnit-sweep.service
systemctl --user daemon-reload
systemctl --user enable burnit-sweep.service

# Install Plasma 6 KWin Desktop-6 routing script
mkdir -p ~/.local/share/kwin/scripts/burnit-router/contents/code
cp kde/kwin-script/metadata.json ~/.local/share/kwin/scripts/burnit-router/
cp kde/kwin-script/contents/code/main.js ~/.local/share/kwin/scripts/burnit-router/contents/code/
kwriteconfig6 --file kwinrc --group Plugins --key burnit-routerEnabled true
# Writes general.target_virtual_desktop into kwinrc and reloads KWin
~/.local/bin/burnit kwin-install
```

## Core Commands

| Command | Description |
| :--- | :--- |
| `burnit doctor` | Run built-in host environment & OverlayFS diagnostics |
| `burnit start --profile ctf` | Start an ephemeral workspace (`ctf`, `browse`, or `dev`) |
| `burnit start --storage ram --nested` | Start a RAM-backed session inside nested `kwin_wayland` |
| `burnit list` | List active Burn-It sessions and disk/RAM usage |
| `burnit id burner` / `burnit id personal` | Launch or hot-switch isolated browser identity |
| `burnit alias new [label]` | Mint a disposable email alias via Addy.io or SimpleLogin |
| `burnit stop [session_id]` | Open the Airlock TUI to save selected files and burn the rest |
| `burnit tray` | Launch the native KDE Plasma 6 system tray toggle |
| `burnit sweep` | Purge orphaned scratch sessions (also triggered on boot) |

## Configuration

Edit `~/.config/burnit/config.toml` to configure:
- Storage backend defaults (`ram` vs `scratch`) and RAM size caps
- Profiles (`ctf`, `browse`, `dev`) and read-only shared folders (`--share-ro`)
- Burner alias provider (`addy` or `simplelogin`) and API key env vars (`ADDY_API_KEY`, `SIMPLELOGIN_API_KEY`)
- Personal browser mode (`stateless` vs `auth-vault`) and optional CLI password manager bridge (`rbw`, `bw`, `keepassxc-cli`, `pass`)
- Airlock ignore patterns and export directory (`~/Burn-It-Saved`)

## License

MIT — see [LICENSE](LICENSE).
