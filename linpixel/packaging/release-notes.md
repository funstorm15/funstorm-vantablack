A dynamic island for KDE Plasma 6 on Wayland: the clock and what's playing in a pill at the top of the screen, opening into a panel with music and lyrics, quick settings, clipboard history, a file shelf and notifications.

## Install

**Any distro, one command** (picks the right package below, or builds from source):

```bash
curl -fsSL https://raw.githubusercontent.com/uckix/linPixel/main/install.sh | bash
```

**Arch, CachyOS, EndeavourOS, Manjaro**

```bash
sudo pacman -U https://github.com/uckix/linPixel/releases/latest/download/linpixel-x86_64.pkg.tar.zst
```

**Debian 13**

```bash
wget https://github.com/uckix/linPixel/releases/latest/download/linpixel_amd64_debian13.deb
sudo apt install ./linpixel_amd64_debian13.deb
```

**Ubuntu / Kubuntu 26.04**

```bash
wget https://github.com/uckix/linPixel/releases/latest/download/linpixel_amd64_ubuntu26.04.deb
sudo apt install ./linpixel_amd64_ubuntu26.04.deb
```

Then start **linPixel** from the app launcher. To start it at login, turn on Settings → General → "Start linPixel when I log in".

Needs KDE Plasma 6 on Wayland. `SHA256SUMS` lists the file checksums.
