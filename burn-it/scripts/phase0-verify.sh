#!/usr/bin/env bash
# Burn-It Phase 0 Non-Destructive Verification Script (CachyOS / Arch + KDE Plasma 6 Wayland)
set -euo pipefail

PASS=0
WARN=0
FAIL=0

ok()   { echo -e "\033[32m[PASS]\033[0m $*"; PASS=$((PASS + 1)); }
warn() { echo -e "\033[33m[WARN]\033[0m $*"; WARN=$((WARN + 1)); }
fail() { echo -e "\033[31m[FAIL]\033[0m $*"; FAIL=$((FAIL + 1)); }

echo "=== Burn-It Phase 0 Host Verification ==="
echo "Kernel: $(uname -r)"
echo "Desktop: ${XDG_CURRENT_DESKTOP:-unknown} | Wayland: ${WAYLAND_DISPLAY:-unset}"
echo

# 1. Check required & optional binaries
echo "--- 1. Checking System Primitives ---"
for bin in bwrap systemd-run wl-copy firefox; do
    if command -v "$bin" >/dev/null 2>&1; then
        ok "$bin found ($(command -v "$bin"))"
    else
        fail "$bin NOT found"
    fi
done

for opt in rustc cargo kwin_wayland qdbus6 kwriteconfig6 dbus-run-session podman docker rbw bw keepassxc-cli pass; do
    if command -v "$opt" >/dev/null 2>&1; then
        ok "optional: $opt found"
    else
        warn "optional: $opt not installed"
    fi
done

if command -v bwrap >/dev/null 2>&1; then
    echo "bwrap version: $(bwrap --version)"
fi
echo

# 2. Test bwrap --overlay on /run/user/$UID (RAM / tmpfs)
echo "--- 2. Testing bwrap --overlay on RAM (/run/user/$(id -u)) ---"
TEST_RAM="/run/user/$(id -u)/burnit-phase0-ram-$$"
trap 'rm -rf "$TEST_RAM" "${TEST_DISK:-}"' EXIT

mkdir -p "$TEST_RAM"/{lower,upper,work}
echo "host-clean" > "$TEST_RAM/lower/baseline.txt"

if bwrap \
    --ro-bind /usr /usr \
    --symlink usr/bin /bin \
    --symlink usr/lib /lib \
    --symlink usr/lib /lib64 \
    --proc /proc \
    --dev /dev \
    --overlay-src "$TEST_RAM/lower" \
    --overlay "$TEST_RAM/upper" "$TEST_RAM/work" /sandbox \
    /bin/sh -c 'echo "ephemeral-write" > /sandbox/created.txt && cat /sandbox/baseline.txt' >/dev/null 2>&1; then
    if [[ -f "$TEST_RAM/upper/created.txt" && ! -f "$TEST_RAM/lower/created.txt" ]]; then
        ok "bwrap --overlay on tmpfs (/run/user) works and isolates writes cleanly"
    else
        fail "bwrap ran on tmpfs but overlay isolation check failed"
    fi
else
    fail "bwrap --overlay failed on tmpfs (/run/user)"
fi

# 3. Test bwrap --overlay on host disk filesystem (~/.cache)
echo "--- 3. Testing bwrap --overlay on Disk (~/.cache) ---"
TEST_DISK="${XDG_CACHE_HOME:-$HOME/.cache}/burnit-phase0-disk-$$"
mkdir -p "$TEST_DISK"/{lower,upper,work}
echo "host-clean" > "$TEST_DISK/lower/baseline.txt"

if bwrap \
    --ro-bind /usr /usr \
    --symlink usr/bin /bin \
    --symlink usr/lib /lib \
    --symlink usr/lib /lib64 \
    --proc /proc \
    --dev /dev \
    --overlay-src "$TEST_DISK/lower" \
    --overlay "$TEST_DISK/upper" "$TEST_DISK/work" /sandbox \
    /bin/sh -c 'echo "disk-write" > /sandbox/created.txt' >/dev/null 2>&1; then
    if [[ -f "$TEST_DISK/upper/created.txt" && ! -f "$TEST_DISK/lower/created.txt" ]]; then
        ok "bwrap --overlay on host disk (~/.cache) works with user_xattr"
    else
        fail "bwrap ran on disk but overlay isolation check failed"
    fi
else
    warn "bwrap --overlay failed on ~/.cache disk FS (may need fuse-overlayfs or --storage ram)"
fi

# 4. Check Virtual Desktop count on KDE Plasma 6
echo "--- 4. Checking KDE Plasma 6 Virtual Desktops ---"
if command -v qdbus6 >/dev/null 2>&1; then
    DESKTOPS=$(qdbus6 org.kde.KWin /VirtualDesktopManager org.kde.KWin.VirtualDesktopManager.count 2>/dev/null || echo "0")
    if [[ "$DESKTOPS" -ge 6 ]]; then
        ok "KDE Plasma 6 has $DESKTOPS virtual desktops (Desktop 6 ready)"
    else
        warn "KDE Plasma 6 currently has $DESKTOPS virtual desktops (create 6 in System Settings -> Virtual Desktops for Desktop-6 routing)"
    fi
else
    warn "qdbus6 not found; skipping virtual desktop count check"
fi

echo
echo "=== Summary: $PASS passed, $WARN warnings, $FAIL failed ==="
if [[ "$FAIL" -gt 0 ]]; then
    exit 1
fi
