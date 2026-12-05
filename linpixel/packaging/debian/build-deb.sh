#!/usr/bin/env bash
# Builds a linPixel .deb on Debian or Ubuntu. Run from the repository root after installing
# the packages in packaging/debian/build-deps.txt.  OUT=name.deb sets the output file.
set -euo pipefail

VERSION=$(grep -oP 'kVersion = "\K[^"]+' src/main.cpp)
ARCH=$(dpkg --print-architecture)
OUT=${OUT:-linpixel_${VERSION}_${ARCH}.deb}
STAGE=$(mktemp -d)

rm -rf build
qmake6 PREFIX=/usr linpixel.pro
make -j"$(nproc)"
make install INSTALL_ROOT="$STAGE"
strip --strip-unneeded "$STAGE/usr/bin/linpixel"

# Debian keeps the license in the doc directory.
mkdir -p "$STAGE/usr/share/doc/linpixel"
mv "$STAGE/usr/share/licenses/linpixel/LICENSE" "$STAGE/usr/share/doc/linpixel/copyright"
rm -rf "$STAGE/usr/share/licenses"

# Shared libraries the binary links against.
mkdir -p debian
printf 'Source: linpixel\n\nPackage: linpixel\nArchitecture: any\n' > debian/control
SHLIBS=$(dpkg-shlibdeps -O "$STAGE/usr/bin/linpixel" 2>/dev/null | sed 's/^shlibs:Depends=//')
rm -rf debian

# Loaded at runtime, so dpkg-shlibdeps can't see them: QML modules, plugins and tools.
REQUIRED=(
  qml6-module-qtquick qml6-module-qtquick-controls qml6-module-qtquick-templates
  qml6-module-qtquick-layouts qml6-module-qtquick-shapes qml6-module-qtquick-effects
  qml6-module-qtquick-window qml6-module-qtqml-workerscript qml6-module-org-kde-kirigami
  qt6-wayland qt6-svg-plugins layer-shell-qt breeze-icon-theme pulseaudio-utils libkf6config-bin
)
RECOMMENDED=(network-manager bluez power-profiles-daemon kdeconnect)

DEPENDS="$SHLIBS"
missing=()
for p in "${REQUIRED[@]}"; do
  if apt-cache show "$p" >/dev/null 2>&1; then DEPENDS+=", $p"; else missing+=("$p"); fi
done
if ((${#missing[@]})); then
  echo "error: these runtime packages don't exist here: ${missing[*]}" >&2
  exit 1
fi
RECOMMENDS=""
for p in "${RECOMMENDED[@]}"; do
  if apt-cache show "$p" >/dev/null 2>&1; then RECOMMENDS+="${RECOMMENDS:+, }$p"; else echo "note: skipping missing recommend $p" >&2; fi
done

mkdir -p "$STAGE/DEBIAN"
cat > "$STAGE/DEBIAN/control" <<CONTROL
Package: linpixel
Version: ${VERSION}-1
Architecture: ${ARCH}
Maintainer: Shahriyor <137030144+uckix@users.noreply.github.com>
Installed-Size: $(du -sk "$STAGE/usr" | cut -f1)
Depends: ${DEPENDS}
Recommends: ${RECOMMENDS}
Section: kde
Priority: optional
Homepage: https://github.com/uckix/linPixel
Description: dynamic island for KDE Plasma 6 (Wayland)
 A small pill at the top of the screen that shows the time and what's
 playing, and opens into a panel with music and lyrics, quick settings,
 clipboard history, a file shelf and notifications.
CONTROL

dpkg-deb --root-owner-group --build "$STAGE" "$OUT"
rm -rf "$STAGE"
echo "built $OUT"
dpkg-deb --info "$OUT"
