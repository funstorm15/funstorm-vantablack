# linPixel

**A dynamic island for KDE Plasma.** A small pill at the top of your screen that shows the
time and what's playing, and opens into a panel with your music, quick settings, clipboard,
files and notifications when you hover it.

Native Qt 6 / QML, made for Plasma 6 on Wayland. No Electron, no polling, about 0.1% CPU when idle.

<p align="center">
  <img src="docs/screenshots/pill.png" alt="The collapsed pill showing the time" height="52">
  &nbsp;&nbsp;
  <img src="docs/screenshots/peek.png" alt="A notification peek" height="52">
</p>

<p align="center">
  <img src="docs/screenshots/home.png" alt="Home: now playing, weather, system stats and a focus timer" width="49%">
  <img src="docs/screenshots/controls.png" alt="Controls: Wi-Fi, Bluetooth, brightness, volume, power mode and session buttons" width="49%">
</p>

## Features

- **The pill.** The clock when nothing is going on. Album art and a small visualizer while
  music plays. Scroll on it to change the volume.
- **Peeks.** The pill briefly widens for notifications, volume changes, new tracks, the timer
  and Claude Code sessions that need you.
- **Home.** Now playing, weather, CPU / RAM / battery rings and a focus timer.
- **Controls.** Everything from the system tray: Wi-Fi, Bluetooth, brightness, volume and
  output device, microphone, power mode, night light, do not disturb, keep awake, and lock /
  sleep / log out / restart / shut down.
- **Media.** Works with any MPRIS player (Spotify, Firefox, Chromium, VLC, mpv…), with seeking,
  shuffle, repeat and synced lyrics.
- **Clipboard.** Searchable history of text, code, links, colors and images. Password-manager
  entries are skipped, and the history stays in memory unless you turn on saving.
- **Files.** Drop files on the notch and drag them into any app later, or send them to your
  phone with KDE Connect.
- **Notifications.** A searchable history of your desktop notifications.
- **Claude Code.** Live sessions (working, needs you, done) and your usage limits. Optional:
  turn off the Agents tab if you don't use it.
- **Gets out of the way.** It turns into frosted glass, or hides, over fullscreen games and
  videos.
- **Looks.** 11 themes, from pure black to liquid glass; album-color accents; a notch or a
  floating island.

## Install

linPixel needs **KDE Plasma 6 on Wayland**. It works on any distro that has it.

**One command, any distro.** It installs the ready-made package where there is one, and
builds from source everywhere else (Fedora, openSUSE…):

```bash
curl -fsSL https://raw.githubusercontent.com/uckix/linPixel/main/install.sh | bash
```

Or install a package from the [latest release](https://github.com/uckix/linPixel/releases/latest)
yourself:

| Distro | Command |
| --- | --- |
| Arch, CachyOS, EndeavourOS, Manjaro | `sudo pacman -U https://github.com/uckix/linPixel/releases/latest/download/linpixel-x86_64.pkg.tar.zst` |
| Debian 13 | download `linpixel_amd64_debian13.deb`, then `sudo apt install ./linpixel_amd64_debian13.deb` |
| Ubuntu / Kubuntu 26.04 | download `linpixel_amd64_ubuntu26.04.deb`, then `sudo apt install ./linpixel_amd64_ubuntu26.04.deb` |

Then open **linPixel** from the app launcher. To start it when you log in, turn on Settings →
General → "Start linPixel when I log in".

<details>
<summary>Build from source by hand</summary>

You need Qt 6 (base, declarative, svg, multimedia, wayland), layer-shell-qt, Kirigami, KF6
GlobalAccel, WindowSystem, GuiAddons, Config, PulseAudioQt and libdbus.
`./install.sh --deps-only` installs them for you.

```bash
git clone https://github.com/uckix/linPixel.git
cd linPixel
qmake6 linpixel.pro          # add PREFIX=/usr for a system-wide install
make -j"$(nproc)"
make install                 # ~/.local by default, no root needed
```

`./install.sh --uninstall` removes a from-source install.
</details>

> **Glass themes:** these use KWin's blur effect, so they look frosted on a stock Plasma install.
> For real refraction at the edges, install a glass effect for KWin such as
> [kwin-effects-glass](https://github.com/4v3ngR/kwin-effects-glass).

## Use

| Keys | Action |
| --- | --- |
| Hover the pill | Open the panel |
| Ctrl+Alt+N | Open or close the panel |
| Ctrl+Alt+V | Clipboard, with search focused |
| Esc | Close |

You can change the shortcuts in System Settings → Shortcuts → linPixel.

From a terminal or a script:

```bash
linpixel toggle [home|controls|media|clipboard|files|agents|notifications]
linpixel settings
linpixel notify "Build finished" "142 tests passed" --app CI --level success
linpixel quit
```

`linpixel notify` makes a handy "done" signal for long builds: `make && linpixel notify "Build ok"`.

### Replacing the system tray

linPixel covers what the tray does, so you can remove the System Tray widget from your panel.
KDE's clipboard (Klipper, Meta+V) only runs while a clipboard widget is loaded. To keep it
without an icon, add the invisible **Clipboard (hidden)** widget that `make install` puts in
your widget list.

## Privacy

There are no accounts and no telemetry. Settings live in `~/.config/linpixel/`, data in
`~/.local/share/linpixel/` and the cache in `~/.cache/linpixel/`.

linPixel only goes online for:
- lyrics from [LRCLIB](https://lrclib.net) (sends the artist and track title)
- weather from [Open-Meteo](https://open-meteo.com) (sends your chosen city's coordinates)
- album art URLs that your player provides
- your Claude usage, from api.anthropic.com (uses your local Claude Code sign-in, and only
  while the Agents tab is turned on)

## Credits

The idea comes from Apple's Dynamic Island. linPixel was also inspired by
[OpenPixel](https://github.com/JustNightt/OpenPixel) (Windows) and
[QNotch](https://github.com/Somafet/qnotch). It is a separate implementation written from
scratch and contains no code or assets from either project.

The bundled [Geist](https://vercel.com/font) font is under the SIL Open Font License (see
`assets/fonts/OFL-Geist.txt`).

## License

[GPL-3.0](LICENSE)
