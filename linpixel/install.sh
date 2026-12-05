#!/usr/bin/env bash
# linPixel installer for any Linux running KDE Plasma 6 on Wayland.
#
#   curl -fsSL https://raw.githubusercontent.com/uckix/linPixel/main/install.sh | bash
#
# Arch, Debian 13 and Ubuntu 26.04 get the ready-made package from the latest release.
# Everything else (Fedora, openSUSE, others) builds from source into ~/.local, no root
# needed for the install itself.
#
# Options:
#   --source      build from source even where a package exists
#   --deps-only   install the build dependencies and stop
#   --yes         don't ask before installing packages
#   --uninstall   remove a from-source install (packages: use your package manager)
set -euo pipefail

REPO="uckix/linPixel"
RELEASE="https://github.com/$REPO/releases/latest/download"
FROM_SOURCE=0 DEPS_ONLY=0 YES=0 UNINSTALL=0
for a in "$@"; do
  case "$a" in
    --source) FROM_SOURCE=1 ;;
    --deps-only) DEPS_ONLY=1; FROM_SOURCE=1 ;;
    --yes|-y) YES=1 ;;
    --uninstall) UNINSTALL=1 ;;
    -h|--help)
      cat <<'HELP'
linPixel installer for any Linux running KDE Plasma 6 on Wayland.

  curl -fsSL https://raw.githubusercontent.com/uckix/linPixel/main/install.sh | bash
  curl -fsSL https://raw.githubusercontent.com/uckix/linPixel/main/install.sh | bash -s -- --source

  --source      build from source even where a package exists
  --deps-only   install the build dependencies and stop
  --yes         don't ask before installing packages
  --uninstall   remove a from-source install (packages: use your package manager)
HELP
      exit 0 ;;
    *) echo "unknown option: $a" >&2; exit 2 ;;
  esac
done

say()  { printf '\033[1m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[33mwarning:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }

SUDO=""
if [ "$(id -u)" -ne 0 ]; then
  command -v sudo >/dev/null && SUDO="sudo" || SUDO="pkexec"
fi

if [ "$UNINSTALL" = 1 ]; then
  pkill -x linpixel 2>/dev/null || true
  rm -f "$HOME/.local/bin/linpixel" "$HOME/.local/share/applications/linpixel.desktop" \
        "$HOME/.local/share/icons/hicolor/scalable/apps/linpixel.svg" "$HOME/.config/autostart/linpixel.desktop"
  rm -rf "$HOME/.local/share/plasma/plasmoids/io.linpixel.clipboardhost" "$HOME/.local/share/licenses/linpixel"
  say "Removed linPixel from ~/.local. Your settings are still in ~/.config/linpixel."
  exit 0
fi

[ -r /etc/os-release ] || die "can't tell which distribution this is (no /etc/os-release)"
. /etc/os-release
FAMILY=" ${ID:-} ${ID_LIKE:-} "

if [ "$DEPS_ONLY" = 0 ]; then
  [ "${XDG_SESSION_TYPE:-}" = "wayland" ] || warn "this isn't a Wayland session: linPixel needs Plasma 6 on Wayland"
  case "${XDG_CURRENT_DESKTOP:-}" in *KDE*) ;; *) warn "this isn't KDE Plasma: linPixel is built for Plasma 6" ;; esac
fi
[ "$(uname -m)" = "x86_64" ] || FROM_SOURCE=1   # release packages are x86_64 only

confirm() {
  [ "$YES" = 1 ] && return 0
  [ -t 0 ] || [ -r /dev/tty ] || return 0
  printf '%s [Y/n] ' "$1"; read -r reply </dev/tty || reply=""
  case "$reply" in [nN]*) die "cancelled" ;; esac
}

download() {   # url file
  if command -v curl >/dev/null; then curl -fL --progress-bar -o "$2" "$1"
  else wget -q --show-progress -O "$2" "$1"; fi
}

# ---------------------------------------------------------------- ready-made packages
if [ "$FROM_SOURCE" = 0 ]; then
  TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
  if command -v pacman >/dev/null && [[ "$FAMILY" == *" arch "* ]]; then
    say "Installing the Arch package"
    download "$RELEASE/linpixel-x86_64.pkg.tar.zst" "$TMP/linpixel-x86_64.pkg.tar.zst"
    if [ "$YES" = 1 ]; then $SUDO pacman -U --noconfirm "$TMP/linpixel-x86_64.pkg.tar.zst"; else $SUDO pacman -U "$TMP/linpixel-x86_64.pkg.tar.zst"; fi
    DONE=1
  elif command -v apt-get >/dev/null && { [ "${ID:-}" = "debian" ] && [ "${VERSION_ID%%.*}" -ge 13 ] 2>/dev/null; }; then
    say "Installing the Debian package"
    download "$RELEASE/linpixel_amd64_debian13.deb" "$TMP/linpixel.deb"
    chmod 644 "$TMP/linpixel.deb"
    $SUDO apt-get install -y "$TMP/linpixel.deb"
    DONE=1
  elif command -v apt-get >/dev/null && [[ "$FAMILY" == *" ubuntu "* ]] && [ "${VERSION_ID%%.*}" -ge 26 ] 2>/dev/null; then
    say "Installing the Ubuntu package"
    download "$RELEASE/linpixel_amd64_ubuntu26.04.deb" "$TMP/linpixel.deb"
    chmod 644 "$TMP/linpixel.deb"
    $SUDO apt-get install -y "$TMP/linpixel.deb"
    DONE=1
  fi
  if [ "${DONE:-0}" = 1 ]; then
    say "Installed. Start it from the app launcher or run: linpixel"
    exit 0
  fi
  say "No ready-made package for ${PRETTY_NAME:-this system}, building from source"
fi

# ---------------------------------------------------------------- build dependencies
CAPS=("cmake(Qt6Quick)" "cmake(Qt6QuickControls2)" "cmake(Qt6Svg)" "cmake(Qt6Multimedia)" "cmake(Qt6DBus)"
      "cmake(Qt6WaylandClient)" "cmake(LayerShellQt)" "cmake(KF6Kirigami)" "cmake(KF6GlobalAccel)"
      "cmake(KF6WindowSystem)" "cmake(KF6GuiAddons)" "cmake(KF6PulseAudioQt)" "pkgconfig(dbus-1)")
EXTRAS=()   # runtime tools every Plasma install already has; installed best-effort
if command -v pacman >/dev/null; then
  PM=(pacman -S --needed --noconfirm)
  PKGS=(base-devel git qt6-base qt6-declarative qt6-svg qt6-multimedia qt6-wayland layer-shell-qt
        kirigami kglobalaccel kwindowsystem kguiaddons pulseaudio-qt kconfig libpulse breeze-icons)
elif command -v apt-get >/dev/null; then
  $SUDO apt-get update
  PM=(env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends)
  PKGS=(git build-essential pkg-config qmake6 qt6-base-dev qt6-declarative-dev qt6-svg-dev qt6-multimedia-dev
        libkf6globalaccel-dev libkf6windowsystem-dev libkf6guiaddons-dev libkf6pulseaudioqt-dev
        liblayershellqtinterface-dev libdbus-1-dev qml6-module-qtquick qml6-module-qtquick-controls
        qml6-module-qtquick-templates qml6-module-qtquick-layouts qml6-module-qtquick-shapes
        qml6-module-qtquick-effects qml6-module-qtquick-window qml6-module-qtqml-workerscript
        qml6-module-org-kde-kirigami qt6-wayland qt6-svg-plugins layer-shell-qt breeze-icon-theme
        pulseaudio-utils libkf6config-bin)
elif command -v dnf >/dev/null; then
  # Library names differ between distros; the cmake()/pkgconfig()/file capabilities don't.
  PM=(dnf install -y)
  PKGS=(git gcc-c++ make qt6-qtbase-devel "${CAPS[@]}")
  EXTRAS=(/usr/bin/kreadconfig6 /usr/bin/pactl)
elif command -v zypper >/dev/null; then
  PM=(zypper --non-interactive install --no-recommends)
  PKGS=(git gcc-c++ make qt6-base-devel "${CAPS[@]}")
  EXTRAS=(kf6-kconfig-tools pulseaudio-utils)
else
  die "unknown package manager. Install Qt 6, layer-shell-qt, Kirigami, KF6 GlobalAccel, WindowSystem,
GuiAddons, PulseAudioQt and libdbus development packages, then run this again with --source."
fi

say "Installing build dependencies"
confirm "Install ${#PKGS[@]} packages with ${PM[0]}?"
$SUDO "${PM[@]}" "${PKGS[@]}"
for x in "${EXTRAS[@]}"; do
  [ -e "$x" ] && continue
  $SUDO "${PM[@]}" "$x" >/dev/null 2>&1 || warn "couldn't install $x (Plasma normally provides it)"
done
[ "$DEPS_ONLY" = 1 ] && { say "Dependencies installed"; exit 0; }

# ---------------------------------------------------------------- build and install
if [ -f linpixel.pro ] && [ -d src ]; then
  SRC=$PWD
else
  SRC="$HOME/.cache/linpixel-src"
  if [ -d "$SRC/.git" ]; then git -C "$SRC" pull --ff-only -q; else git clone --depth 1 "https://github.com/$REPO.git" "$SRC"; fi
fi
QMAKE=$(command -v qmake6 || command -v qmake-qt6 || ls /usr/lib*/qt6/bin/qmake 2>/dev/null | head -1 || true)
[ -n "$QMAKE" ] || die "qmake for Qt 6 not found"

say "Building"
cd "$SRC"
rm -rf build
"$QMAKE" linpixel.pro
make -j"$(nproc)"
make install
pkill -x linpixel 2>/dev/null || true

case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) warn "~/.local/bin isn't in your PATH: start linPixel from the app launcher, or add it" ;; esac
say "Installed to ~/.local. Start it from the app launcher or run: linpixel"
