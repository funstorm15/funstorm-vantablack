<div align="center">

<img src="sddm/funstorm/logo.png" alt="FunStorm" width="420">

# FunStorm Vantablack

**A full KDE Plasma 6 (Wayland) system in one dotfiles repo: liquid-glass split panels, a glass island notch (linPixel), smoked glass Plasma theme, translucent Darkly windows, tiling, a 3D desktop cube, Glass Grid and throwaway workspaces (Burn-It).**

[English](#english) • [Русский](#русский)

</div>

---

## English

### What you get

| | |
|---|---|
| **Glass panels** | Two clear-glass bubbles that hide when a window covers them: desktops `1 2 3 4 5` on the left, hidden/minimized windows on the right |
| **Liquid glass** | Clear refraction with a lit rim for panels, menus and popups ([kwin-effects-glass](https://github.com/4v3ngR/kwin-effects-glass)); the **LinPixel-Glass** Plasma desktop theme; the **FunGlass** Kvantum theme; no volume / layout boxes on screen |
| **Notch (linPixel)** | A floating glass island (`scale: 0.9`) at the top: clock, media with a live spectrum, volume and brightness, notifications, Night Light, clipboard, Burn-It and power tiles. `Meta` or `Alt+F1` opens its glass app launcher (search, categories, recents) |
| **Glass Grid** | `Meta+G`: every window as a glass card; `Tab` switches *This desktop* / *All desktops* |
| **Burn-It** | Throwaway sandboxed workspaces and burner browser identities (`burnit start`, `burnit stop`) |
| **Colours & Style** | `BreezeDarkTint` with grey accent (`#686b6f`), **Colloid-Dark** icons, **Darkly** widget style & window decorations (Tiny borders, translucent Dolphin/menus/tabbars via `darklyrc`), Inter + JetBrains Mono |
| **Tiling** | Krohnkite: spiral (Hyprland's *dwindle*) first, then monocle (every window opens full screen) and columns (*scrolling*), no gaps |
| **Focus** | Like Hyprland: the window under the pointer is active, instantly |
| **Desktops** | 5 desktops. `Alt+1…5` and `Alt+Tab` turn a 3D cube to the desktop and fly in; another key retargets instantly; with `Alt+Tab` you enter when you release `Alt`. Drag a window and press `Alt+N`: it comes along |
| **Animations** | Zoom desktop switch, Geometry Change smooth window move/resize, Magic Lamp minimize, Wobbly Windows, Eye on Screen, Night Light (`4100 K`) |
| **Wallpapers** | Omarchy's picker (slanted carousel), opened by **double-clicking the desktop** or `Meta+Ctrl+Space`; new wallpaper appears with Omarchy's slanted reveal animation; images stay at full resolution |
| **Login screen** | Omarchy's SDDM theme with the FunStorm logo, black (optional) |
| **Touchpad** | 3- and 4-finger gestures off (Omarchy-like), via InputActions |
| **Power & Extras** | `kwin-dimming-resume-guard` systemd user service (resets stuck KWin display dimming after suspend/unlock), Plasma clock `LC_TIME=en_US.UTF-8` drop-in, NVIDIA VA-API env (when installed), Ghostty config |

### Requirements

- Arch-based distro (made on **CachyOS**), **KDE Plasma 6.x on Wayland**
- An AUR helper (`paru` or `yay`) for the AUR packages
- Run the installer **inside your Plasma session as your normal user**

### Quick start

```bash
git clone https://github.com/funstorm15/funstorm-vantablack
cd funstorm-vantablack
./install.sh --dry-run   # see what would change
./install.sh             # asks before every step
```

Put your wallpapers in `~/Pictures/Wallpapers/vantablack` (or set `WALLPAPER_DIR`), then log out and back in once.

| Option | |
|---|---|
| `--dry-run` | print every action, change nothing |
| `--yes` | don't ask (sudo still asks for your password) |
| `--only packages,files,look,glass,kwin,shortcuts,panel,notch,burnit,wallpaper,login,splash` | run only these steps |
| `--undo` | restore the configs saved by the last run and remove what it added |

Before changing anything the installer copies your KDE configs to `~/.local/state/funstorm-vantablack/backup-*`.

| Step | What it does |
|---|---|
| `packages` | pacman + AUR packages (glass effect, Kvantum, cava, python-gobject, linPixel build deps, Rust for Burn-It, …) |
| `files` | effects, LinPixel-Glass theme, scripts, widgets, Darkly config, Kvantum theme, systemd user services, tools into `~/.local` and `~/.config` |
| `look` | BreezeDarkTint + `#686b6f` accent, LinPixel-Glass Plasma theme, Colloid-Dark icons, Inter / JetBrains Mono fonts, Darkly decoration (Tiny borders) |
| `glass` | liquid-glass settings, FunGlass Kvantum theme, on-screen boxes off |
| `kwin` | focus, 5 desktops, tiling layouts, effects (no stock blur), Night Light, window rules (Firefox PiP, no-maximize, Telegram no-steal) |
| `shortcuts` | the table below + optional `us,ru` layout (`Left Alt + Left Shift`) |
| `panel` | glass bubbles (left: workspaces, right: hidden windows) |
| `notch` | builds linPixel from `linpixel/`, autostarts it, `Meta` and `Alt+F1` → its launcher (the AppGrid menu gets no key, so the hiding panel can't get stuck open) |
| `burnit` | builds Burn-It from `burn-it/`, installs it and its boot-time sweep |
| `wallpaper`, `login`, `splash` | wallpaper, SDDM theme, Plymouth timing |

### Shortcuts

| Keys | Action |
|---|---|
| `Meta` or `Alt+F1` | app launcher (linPixel) |
| `Meta+G` | Glass Grid: all windows; `Tab` this desktop ⇄ all desktops, arrows + `Enter` to pick, `Delete` closes, `Esc` |
| `Alt+1…5` | cube to desktop 1–5 (while dragging a window: the window comes along) |
| `Alt+Tab` | cube; `Tab` again turns further, release `Alt` to enter |
| `Meta+Shift+1…5` | carry the window to that desktop and follow it |
| `Ctrl+Alt+N` | open / close the notch panel |
| `Ctrl+Alt+V` | clipboard history |
| `Meta+C` | open the cube freely |
| `Meta+Tab` / `Meta+Shift+Tab` | window switcher (next / previous window) |
| `Meta+W` | close window |
| `Meta+F` | fullscreen on/off |
| `Meta+Up` / `Meta+Down` | maximize / minimize window |
| `Meta+T` / `Meta+Shift+F` | float / tile window / toggle float all |
| `Meta+Ctrl+L` | switch tiling: spiral → monocle → columns |
| `Meta+Alt+H/J/K/L` | focus left/down/up/right |
| `Meta+.` / `Meta+,` | focus next / previous window (Krohnkite) |
| `Meta+Shift+H/J/K/L` | move window left/down/up/right |
| `Meta+Return` | set window as master |
| `Meta+R` / `Meta+Shift+R` | rotate layout / rotate part |
| `Meta+I` | increase master area |
| `Meta+Ctrl+←/→/↑/↓` | resize tile |
| `Meta+Shift+D` / `Meta+Shift+O` | minimize all / minimize all other windows |
| `Meta+L` | lock screen |
| `Meta+Esc` | show logout screen |
| `Meta+D` | show desktop |
| `Meta+Ctrl+Space` | wallpaper picker (or double-click the desktop) |
| `Meta+Space` | Konsole |
| `Left Alt + Left Shift` | switch keyboard layout (`us` ⇄ `ru`, optional) |

### Make it yours

- **Logo on the login screen:** replace `sddm/funstorm/logo.png` (transparent PNG, about 1100 px wide) before running the `login` step. The FunStorm logo is the author's brand, please use your own.
- **Wallpaper folder:** `WALLPAPER_DIR=/path ./install.sh --only wallpaper`, or pass a folder to `vantablack-wallpaper /path`.
- **Gestures:** `~/.config/inputactions/config.yaml` ([InputActions docs](https://wiki.inputactions.org)).

### How it works

Every part lives in its own folder and can be used on its own.

| Path | What it is |
|---|---|
| `linpixel/` | the notch: FunStorm's glass fork of [uckix/linPixel](https://github.com/uckix/linPixel) (Qt 6 / QML, GPL-3.0); see [`linpixel/UPSTREAM.md`](linpixel/UPSTREAM.md) |
| `burn-it/` | Burn-It (Rust): ephemeral bubblewrap workspaces and burner identities; see [`burn-it/README.md`](burn-it/README.md) |
| `kwin/effects/cubeswitch` | KDE's Cube effect, extended: jump to a desktop by number, `Alt+Tab` with release-to-enter, interruptible, fast, carries a dragged window |
| `kwin/effects/glassgrid` | Glass Grid: all windows as liquid-glass cards (own shaders in `contents/ui/shaders`) |
| `kwin/effects/kwin4_effect_geometry_change` | smooth animations when tiled/scripted windows change geometry (by Peter Fajdiga, GPL-3.0) |
| `kwin/scripts/funstorm-carry` | `Meta+Shift+N` carries the active window; a dragged window follows any desktop switch |
| `kwin/effects/zoomdesktop` | desktop-switch animation (based on KWin's Fade Desktop) |
| `kwin/scripts/krohnkite-overlay` | smaller layout popup + vector icons, laid over your installed Krohnkite |
| `plasma/desktoptheme/LinPixel-Glass` | smoked liquid-glass Plasma desktop theme tuned for linPixel |
| `plasma/color-schemes/BreezeDarkTint.colors` | base dark tint colour scheme (applied with `#686b6f` grey accent) |
| `darkly/darklyrc` | Darkly translucent menus, tabbars, Dolphin sidebar/view, and rounded window settings |
| `plasma/plasmoids/funstorm.workspaces` | Omarchy-style desktop numbers in a glass bubble |
| `plasma/plasmoids/funstorm.hiddenwindows` | minimized/covered windows in a glass bubble |
| `kvantum/FunGlass` | Kvantum theme with clear glass menus |
| `plasma/panel/glass-layout.js` + `glass-*.json` | builds the two glass bubbles (Panel Colorizer settings) |
| `plasma/wallpapers/funstorm.reveal` | wallpaper plugin with Omarchy's slanted reveal transition |
| `share/picker/picker.qml` | Omarchy's image picker ported to plain QtQuick |
| `bin/desktop-dblclick-patch` | adds double-click-to-pick-wallpaper to KDE's desktop; re-applies itself after Plasma updates (at login), falls back to stock if it can't |
| `bin/kwin-dimming-resume-guard` + `systemd/user/` | resets stuck KWin output dimming after suspend/unlock; Plasma shell 12h/24h `LC_TIME=en_US.UTF-8` drop-in |
| `bin/reactivate-shortcuts` | re-registers global shortcuts if they stop reacting: `reactivate-shortcuts kwin linpixel` |
| `bin/linpixel-restart` | restarts the notch with the session environment |
| `tools/` | virtual keyboard / pointer for testing window-manager behaviour |
| `sddm/funstorm` | Omarchy's SDDM theme, recoloured, FunStorm logo, empty-username fix |

### Troubleshooting

- **Shortcuts don't react:** log out and in once; KWin loads new effects at login. If they stop later (for example after a nested `kwin_wayland`, such as `burnit start --nested`, exits), run `reactivate-shortcuts kwin linpixel`.
- **Wallpaper picker is empty:** add images to the wallpaper folder.
- **Login says wrong password right after switching to SDDM:** fixed in this theme (it falls back to the first user when SDDM has no last user yet). If you changed the theme, check `journalctl -u sddm`.
- **Undo everything:** `./install.sh --undo`, then log out and in. The login screen step prints how to go back to your previous display manager.

---

## Русский

### Что внутри

Готовая конфигурация **KDE Plasma 6 (Wayland)** на **CachyOS / Arch Linux**:

- **Стеклянные панели:** два прозрачных «пузыря», прячутся, когда их закрывает окно: слева рабочие столы `1 2 3 4 5`, справа свёрнутые и перекрытые окна.
- **Жидкое стекло:** эффект преломления и блика на панелях и меню (`kwin-effects-glass`), тема Plasma **LinPixel-Glass**, тема Kvantum **FunGlass**, без экранных окошек громкости и раскладки.
- **Островок linPixel:** плавающий стеклянный остров (`scale: 0.9`): часы, музыка со спектром, громкость, яркость, уведомления, ночной свет, буфер обмена, плитки Burn-It и питания. `Meta` или `Alt+F1` открывает стеклянный лаунчер приложений.
- **Glass Grid** (`Meta+G`): все окна стеклянными карточками, `Tab` — «этот стол» / «все столы».
- **Burn-It:** одноразовые изолированные рабочие пространства и «одноразовые» личности браузера.
- **Оформление и цвета:** `BreezeDarkTint` с серым акцентом `#686b6f`, значки **Colloid-Dark**, стиль и декорации **Darkly** (полупрозрачные меню, вкладки и Dolphin через `darklyrc`, тонкие рамки), шрифты Inter и JetBrains Mono.
- **Тайлинг** (Krohnkite): сначала «спираль», затем monocle (каждое окно на весь экран) и «колонки» (`Meta+Ctrl+L`), без отступов.
- **Фокус** следует за мышью мгновенно, как в Hyprland.
- **Куб рабочих столов** на `Alt+1…5` и `Alt+Tab`, с удержанием Alt; перетаскиваемое окно едет вместе с тобой.
- **Анимации и комфорт:** плавная смена геометрии (`Geometry Change`), `Wobbly Windows`, `Magic Lamp`, `Eye on Screen`, Ночной свет `4100 K`, защита от застревания яркости после сна (`kwin-dimming-resume-guard`).
- **Обои:** окно выбора из Omarchy по двойному клику на рабочем столе, анимация смены как в Omarchy.
- **Экран входа SDDM** из Omarchy с логотипом FunStorm (по желанию).
- **Жесты 3 и 4 пальцами** выключены, как в Omarchy.

### Установка

```bash
git clone https://github.com/funstorm15/funstorm-vantablack
cd funstorm-vantablack
./install.sh --dry-run   # посмотреть, что изменится
./install.sh             # спрашивает перед каждым шагом
```

Обои положи в `~/Pictures/Wallpapers/vantablack`, потом один раз выйди из системы и зайди снова. Откатить всё назад: `./install.sh --undo`.

Нужно: дистрибутив на базе Arch (сделано на CachyOS), KDE Plasma 6 на Wayland, `paru` или `yay`. Запускай внутри своей сессии Plasma, не от root.

Шаги установщика: `packages files look glass kwin shortcuts panel notch burnit wallpaper login splash` (любой набор через `--only`). Каждая часть лежит в своей папке: `linpixel/`, `burn-it/`, `kwin/`, `plasma/`, `darkly/`, `kvantum/`, `systemd/`, `bin/`.

Горячие клавиши — в [таблице выше](#shortcuts). Главное: `Meta` / `Alt+F1` — лаунчер, `Meta+G` — все окна, `Alt+1…5` — куб, `Meta+Shift+1…5` — перенести окно.

Если горячие клавиши перестали работать: `reactivate-shortcuts kwin linpixel`.

**Свой логотип:** замени `sddm/funstorm/logo.png` перед шагом `login`. Логотип FunStorm — бренд автора, ставь свой.

---

## Credits and licenses

This repo mixes code under different licenses; see [`LICENSES.md`](LICENSES.md).

- [Omarchy](https://github.com/omacom/omarchy) (MIT): image picker, background transition, SDDM theme, Ghostty palette
- [uckix](https://github.com/uckix): [linPixel](https://github.com/uckix/linPixel) (GPL-3.0), adapted and included here as FunStorm's glass-island fork
- [KDE Plasma](https://invent.kde.org/plasma) (GPL): Cube effect (kdeplasma-addons), Fade Desktop (KWin), desktop folder view, BreezeDarkTint base
- [kwin-effects-glass](https://github.com/4v3ngR/kwin-effects-glass) (GPL-3.0): liquid-glass refraction blur, installed from the AUR
- [kwin4_effect_geometry_change](https://github.com/peterfajdiga/kwin4_effect_geometry_change) (GPL-3.0) by Peter Fajdiga: smooth window geometry change animations
- [Win11OS Kvantum theme](https://github.com/yeyushengfan258/Win11OS-kde) by Vince Liuice (GPL-3.0): base of FunGlass
- [Krohnkite](https://codeberg.org/anametologin/Krohnkite) (MIT): tiling, layout popup
- [InputActions](https://github.com/InputActions) gestures, [Panel Colorizer](https://github.com/luisbocanegra/plasma-panel-colorizer), [AppGrid](https://appgrid.xarbit.dev), [Darkly](https://github.com/Bali10050/Darkly), [Colloid icons](https://github.com/vinceliuice/Colloid-icon-theme)
