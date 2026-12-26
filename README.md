# Victoria Shell

A desktop shell for **MangoWC (Wayland)** and **dwm (X11)** (through [dwm-ipc-qs](https://github.com/marwatoo/dwm-ipc-qs)), built on [Quickshell](https://quickshell.org). One config, one codebase: bar, dock, launcher, notifications, OSD, lock screen, quick-settings cards, Alt+Tab switcher and a full settings app. It replaces the separate `dwm-bar` and `mango-bar` configs.

![Victoria Shell on MangoWC, Debian 13](screen.png)

> **Heads-up:** this shell is **vibe coded with [Claude](https://claude.ai)**. It works on my machines (Debian 13 + MangoWC), but it has had little testing elsewhere. Expect rough edges; run `qs -c victoria-shell` from a terminal on first start to see any QML errors, and please open an issue if you hit one.

## Features

- **Bar and dock** with workspaces/tags, tray, battery, network, Bluetooth, keyboard layout, clock, notification count
- **Cards** (popups): audio and per-app volume, brightness, media (MPRIS), Wi-Fi/network, Bluetooth, battery and power profiles, weather, clipboard history, emoji picker, files, wallpaper, screenshots, night light, QR codes, updates, system info
- **Launcher**, **notification daemon** with history, **OSD** for volume and brightness
- **Lock screen** (ext-session-lock on Wayland, PAM password check)
- **Alt+Tab switcher** (MangoWC): icons or thumbnails, per window or per app
- **Settings app** for the shell and for the window manager (MangoWC shortcuts, rules, layouts, animations, startup; dwm tags and picom)
- **KDE Connect** and **LocalSend** integration, **yt-dlp** downloader and YouTube browser
- **Live TV** (M3U playlists) in the player
- **Browser remote control**: use a phone as touchpad, keyboard and media remote
- Themes for foot, micro and st that follow the shell colours

## Requirements

| | Debian 13 (trixie) | Fedora 45 |
|---|---|---|
| Quickshell | not in trixie, see [below](#5-quickshell) | in the official repos |
| MangoWC | [butterrepo](https://justaguy.dev/drew/butterrepo) (community APT repo) | [Terra](https://terra.fyralabs.com) repo |
| Fonts | a Nerd Font v3 (JetBrainsMono Nerd Font by default) | same |

The shell checks for its programs at start-up (`core/Deps.qml`) and shows a notification with what is missing. *Required* programs are needed for the shell to work properly; *optional* ones only enable the feature that uses them.

## Install: Debian 13 (trixie) + MangoWC

### 1. Add butterrepo (MangoWC and friends)

[butterrepo](https://justaguy.dev/drew/butterrepo) is a community APT repository with recent window managers, shells and tools packaged for Debian 13. Add it by following the steps on that page, then point it to the `apt.justaguy.dev` address:

```bash
sudo sed -i 's|https://justaguylinux.codeberg.page/butterrepo|https://apt.justaguy.dev|' /etc/apt/sources.list.d/butterrepo.list
sudo apt update
```

### 2. MangoWC

```bash
sudo apt install mangowc        # use `apt search mango` if the package name differs
```

### 3. Required packages

```bash
sudo apt install network-manager libnotify-bin wl-clipboard grim slurp wlsunset python3 foot
```

| Package | Used for |
|---|---|
| `network-manager` | `nmcli`: Wi-Fi, Ethernet, VPN |
| `libnotify-bin` | `notify-send` |
| `wl-clipboard` | `wl-copy` / `wl-paste`: clipboard history |
| `grim`, `slurp` | screenshots |
| `wlsunset` | night light |
| `python3` | helper scripts and the remote-control server (standard library only) |
| `foot` | terminal (themed by the shell) |

### 4. Optional packages

```bash
sudo apt install brightnessctl power-profiles-daemon upower bluez wireplumber \
    xdg-utils curl sqlite3 dbus-bin openssl librsvg2-bin imagemagick \
    swappy wf-recorder wlrctl wtype ydotool \
    yt-dlp ffmpeg celluloid kdeconnect swaybg zenity
```

| Package | Enables |
|---|---|
| `brightnessctl` | brightness card and keys |
| `power-profiles-daemon` | power profiles |
| `upower` | battery |
| `bluez` | Bluetooth (`bluetoothctl`) |
| `wireplumber` | audio (`wpctl`) |
| `xdg-utils`, `curl` | opening links; weather, converter and YouTube metadata |
| `sqlite3` | YouTube card history |
| `dbus-bin` | `dbus-monitor` (lock-on-suspend and power handling) |
| `openssl` | HTTPS for the remote control |
| `librsvg2-bin`, `imagemagick` | icon and file conversion (`rsvg-convert`, `convert`) |
| `swappy` | screenshot annotation |
| `wf-recorder` | screen recording |
| `wlrctl`, `wtype`, `ydotool` | touchpad and keyboard for the remote control and KDE Connect |
| `yt-dlp`, `ffmpeg`, `celluloid` | YouTube card, downloader, converter and playback |
| `kdeconnect` | phone integration |
| `swaybg`, `zenity` | wallpaper; file dialogs for KDE Connect and LocalSend |

`systemctl`, `loginctl` and `systemd-inhibit` come with `systemd`, which is already installed.

### 5. Quickshell

Quickshell is in Debian unstable/testing but **not in Debian 13 stable**. Check whether your repos offer it:

```bash
apt policy quickshell
```

If a candidate version is listed, `sudo apt install quickshell`. If not, build it from source with Qt 6 following Quickshell's [BUILD.md](https://git.outfoxxed.me/quickshell/quickshell/src/branch/master/BUILD.md), enabling the Wayland, Pipewire, UPower, Mpris, Bluetooth, SystemTray, Notifications and PAM features. Version 0.2 or newer is recommended.

### 6. A Nerd Font

Debian does not package the Nerd Font variants. Install JetBrainsMono Nerd Font (or any Nerd Font v3) by hand:

```bash
mkdir -p ~/.local/share/fonts && cd ~/.local/share/fonts
curl -LO https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip
unzip JetBrainsMono.zip && rm JetBrainsMono.zip && fc-cache -f
```

## Install: Fedora 45 + MangoWC

### 1. Add the Terra repository (MangoWC)

```bash
sudo dnf install --nogpgcheck --repofrompath 'terra,https://repos.fyralabs.com/terra$releasever' terra-release
```

See [Terra's install guide](https://developer.fyralabs.com/terra/installing) if that command has changed. Then:

```bash
sudo dnf install mangowm
```

### 2. Quickshell and required packages

```bash
sudo dnf install quickshell NetworkManager libnotify wl-clipboard grim slurp wlsunset python3 foot
```

### 3. Optional packages

```bash
sudo dnf install brightnessctl power-profiles-daemon upower bluez wireplumber \
    xdg-utils curl sqlite dbus-tools openssl librsvg2-tools ImageMagick \
    swappy wf-recorder wlrctl wtype ydotool \
    yt-dlp ffmpeg-free celluloid kdeconnect-kde swaybg zenity
```

The package names differ from Debian in a few places: `sqlite` (not `sqlite3`), `dbus-tools`, `librsvg2-tools`, `ImageMagick`, `kdeconnect-kde`. Fedora's `ffmpeg-free` has fewer codecs; enable [RPM Fusion](https://rpmfusion.org) and run `sudo dnf swap ffmpeg-free ffmpeg --allowerasing` for the full build.

### 4. A Nerd Font

```bash
mkdir -p ~/.local/share/fonts && cd ~/.local/share/fonts
curl -LO https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip
unzip JetBrainsMono.zip && rm JetBrainsMono.zip && fc-cache -f
```

## Install: dwm (X11) instead of MangoWC

Victoria Shell needs [**marwatoo/dwm-ipc-qs**](https://github.com/marwatoo/dwm-ipc-qs) for dwm: dwm 6.8 with the dwm-ipc patch (`dwm` and `dwm-msg`) and Quickshell integration (`quickbar = 1` hides dwm's own bar and systray and leaves Quickshell's windows unmanaged). A stock dwm will not work.

### 1. Packages (Debian 13)

```bash
# to build dwm
sudo apt install build-essential libx11-dev libxinerama-dev libxft-dev libfreetype-dev libfribidi-dev libyajl-dev
# to run the session and the shell
sudo apt install xorg xinit x11-utils x11-xkb-utils x11-xserver-utils network-manager libnotify-bin python3 \
    stterm picom lxpolkit flameshot nitrogen redshift xclip xdotool
```

Install Quickshell and a Nerd Font as in steps 5 and 6 of the Debian instructions above. dwm's `config.h` asks for `JetBrainsMonoNL NFP`, which is in the same JetBrainsMono download.

### 2. Build dwm

Clone into `~/.config/dwm`, where the shell looks for `config.h`:

```bash
git clone https://github.com/marwatoo/dwm-ipc-qs.git ~/.config/dwm
cd ~/.config/dwm
sudo make clean install
```

If you already have a `~/.config/dwm`, move it aside first. Start dwm with `exec dwm` in `~/.xinitrc`, or see the dwm-ipc-qs README for a display-manager entry.

### 3. Autostart

After [installing Victoria Shell](#install-victoria-shell), copy its start script:

```bash
cp ~/.config/quickshell/victoria-shell/dwm/start.sh ~/.config/dwm/start.sh
chmod +x ~/.config/dwm/start.sh
```

dwm runs it at start-up and it starts the shell (`qs -c victoria-shell`). Edit it to suit your machine: it sets the `fr,ma` keyboard layouts, expects `~/.config/picom/dwm.conf`, and starts a few programs not listed above. For the MangoWC steps under "Install Victoria Shell", skip **Autostart**; the lock screen and notification daemon steps still apply.

### Keybindings

Use the `config.h` from dwm-ipc-qs. It already binds the launcher, power menu, panels, volume and brightness keys to the shell. The copy in this repo's `dwm/` folder is different (it still uses rofi for the launcher and power menu).

Some bindings call personal scripts, with `/home/marwa/` paths in places. Change or remove those in `config.h`, then rebuild.

## Install Victoria Shell

```bash
git clone https://github.com/marwatoo/victoria-shell ~/.config/quickshell/victoria-shell
qs -c victoria-shell          # try it from a terminal first and watch for errors
```

Then:

1. **Autostart.** Add the lines from [`mango/config.example.conf`](mango/config.example.conf) to `~/.config/mango/config.conf`. They start the shell (`exec-once=qs -c victoria-shell`) and bind the launcher, power menu, volume and brightness keys, screenshots, panels and Alt+Tab. The last two lines `source=` the theme and settings files that the shell writes.
2. **Lock screen.** Install the PAM service (password check through `pam_unix`):
   ```bash
   sudo install -m 644 ~/.config/quickshell/victoria-shell/pam/marwatu /etc/pam.d/marwatu
   ```
3. **Only one notification daemon.** Stop `dunst`, `mako`, `swaync` or `xfce4-notifyd`; only one program can own `org.freedesktop.Notifications`.
4. **Linting (optional, for hacking on the shell).** `./lint.sh` needs `qmllint`: `sudo apt install qt6-declarative-dev-tools` (Debian) or `sudo dnf install qt6-qtdeclarative-devel` (Fedora).

## How it picks the window manager
`core/Session.qml` looks at the Qt platform the shell itself runs on (not `$DISPLAY`, which mango's Xwayland also sets):

| Session | Window manager | Link | Lock | Screenshots | Clipboard | Night light |
|---|---|---|---|---|---|---|
| X11 (`xcb`) | dwm + picom | `dwm-msg` | client-side lock (`marwatu-xlock.py`) | flameshot | xclip | redshift / gammastep / xsct |
| Wayland | MangoWC | `mmsg` | ext-session-lock | grim + slurp | wl-clipboard | wlsunset |

Force one for testing with `VICTORIA_WM=dwm` or `VICTORIA_WM=mango` (windows still follow the real platform).

`wm/Wm.qml` is the only thing the rest of the shell talks to. Pages and services that only make sense for one window
manager are hidden in the other (dwm: Tags, Layouts, Shortcuts, picom; mango: Windows, Animations, Layouts, Rules, Shortcuts, Keyboard & Mouse).
The backend for the other session stays idle: no `mmsg` under dwm, no `dwm-msg` or picom under mango, and `~/.config/mango/theme.conf` is never written under X11.

## Layout
Same folders as before (`core/ bar/ cards/ services/ wm/ dock/ lock/ windows/ themes/ settings/ widgets/ scripts/ lib/ data/ pam/`). What changed:

- `core/Session.qml` (new): session detection.
- `services/Remote.qml`, `remote/RemoteBridge.qml`, `scripts/remote.py`, `web/index.html`, `settings/pages/MwPageRemote.qml`: the browser remote control (below).
- `wm/`: `Wm` (facade), `Dwm` `XKb` `Picom` `Startup` `DwmKeys` `DwmHotkeys` `ToplevelsX11` (dwm); `Mango` `MangoConf` `Binds` `Autostart` `MangoHotkeys` `ToplevelsWayland` (mango); `Hotkeys` and `Toplevels` pick one.
- Windows that need layer-shell on Wayland but cannot have it on X11 are split into a shared body and one thin frame per platform:
  `cards/PanelsBody` + `PanelsWindow{X11,Wayland}`, `windows/ToastsBody` / `OsdBody` (same), `lock/LockBody` + `LockSurface{X11,Wayland}` + `LockWayland`,
  `settings/SettingsBody` + `SettingsWindow{X11,Wayland}`. `shell.qml` loads the right frame. The dock and bar are plain panel windows on both.
- `core/Deps.qml` checks the programs of the current session and prints install hints for apt, dnf or pacman.

## Memory use
* **KDE Connect** is on by default and keeps `scripts/kdc.py` running (about 27 MB just to load, measured with Python 3.12). If you do not use it, switch it off in Settings > KDE Connect.
* **LocalSend** and **Remote control** are off by default; each starts its own Python helper when switched on.
* Popup cards are only created while open. The emoji data is dropped 30 seconds after the picker closes, followed by a QML garbage collection (effect not measured).
* dwm: the keyboard layout watcher (`scripts/marwatu-xkb.py watch`) imports less at startup (about 14 MB before, 11 MB now, measured on a virtual X server).
* To see what uses memory (figures in KB):
  `ps -eo rss,pid,args --sort=-rss | grep -E 'qs -c|quickshell|victoria|marwatu' | grep -v grep`
* Optional, not tested here: `QSG_RENDER_LOOP=basic qs -c victoria-shell` may save some memory, but animations could be less smooth.

## Moving from dwm-bar / mango-bar
- State is copied once from `~/.local/state/dwm-bar` or `mango-bar` (whichever matches the session) to `~/.local/state/victoria-shell`; the old folder is left alone.
- Change `qs -c dwm-bar` / `qs -c mango-bar` to `qs -c victoria-shell` in `start.sh`, your mango config and your key bindings.
- The panel, toasts, OSD and settings layer-shell namespaces are now `victoria-shell-*` (update any mango `layerrule`). The dock now uses the default namespace.
- Kept on purpose so existing setups work: the `marwatu-*` helper scripts, `marwatu.conf`, the `marwatu` PAM service and the `# [MARWATU off]` markers.

## Remote control (browser as remote)
Settings > Connectivity > **Remote control** (or `qs -c victoria-shell ipc call settings page remote`). Ported from swaytv. It is **off by default**; the switch there
starts `scripts/remote.py` (a small HTTP + WebSocket server, standard library only), and switching it off stops it again
(`qs ipc call remote on | off | toggle`, `newpin`, `signout`). While it is off nothing is started and `remote/RemoteBridge.qml` is not even loaded.
`readonly property bool remoteAvailable: false` in `core/Config.qml` removes the feature completely (no settings page, no server).

The page shows an address such as `http://192.168.1.20:8765` and a 6-digit **PIN**. Open the address in any browser on the same network and enter the PIN once;
the browser is remembered. The browser page (`web/index.html`, one file, no dependencies) has three tabs:

| Tab | What it does |
|---|---|
| **Remote** | touchpad (one finger moves, tap = click, two-finger tap = right click, two fingers scroll, tap-and-drag drags), arrow keys, keyboard (typing, Ctrl / Alt / Shift / Super combinations, F-keys); back (Alt+Left), launcher, previous / play-pause / next (any MPRIS player), mute, volume and brightness sliders, now playing |
| **Apps** | running windows (tap = bring to front, x = close) and every installed app (tap = start), with search |
| **Controls** | mute sound / microphone, do not disturb, night light, keep awake, open the launcher, lock / suspend / log out / restart / shut down (with confirmation), pointer and scroll speed of that browser |

* **Touchpad and keyboard** use the input helper of `scripts/kdc.py` (the same one the phone uses): `xdotool` on X11, `wlrctl` + `wtype` or `ydotool` on Wayland. Without it the other controls still work; the page says which helper is missing.
* **Locked screen.** While the lock screen is up, only sound, brightness and media commands are carried out and touchpad / keyboard events are dropped.
* **Security.** The PIN and the hashes of the logged-in browsers live in `~/.local/state/victoria-shell/remote/remote.json` (mode 600); a browser that entered the PIN gets a random cookie.
  Wrong PINs are limited (5 per address, then a wait). By default the connection is plain HTTP, so the PIN and the keys you type travel unencrypted: fine on a home network.
  Turn on **Encrypt the connection (HTTPS)** on the settings page for a self-signed certificate (made once with `openssl`, kept in the `tls` folder next to `remote.json`; the browser warns once).
  **New PIN** / **Sign everyone out** lock everybody out at once. Do not forward the port to the internet.
* **Firewall.** The port (TCP, default 8765, changeable on the page) must be reachable from the phone, e.g. `sudo ufw allow from 192.168.1.0/24 to any port 8765 proto tcp`.
  `Config.remoteArgs: ["--host", "192.168.1.20"]` makes it listen on one address only.
* **Settings tab.** The remote has a fourth tab, **Settings**, with the settings pages of the computer (search included): switches, sliders, choices, text, colours and buttons, drawn from `web/settings.json`.
  That file is made from `settings/pages/*.qml` by `python3 scripts/gen_remote_settings.py` (add `--report` to see what was left out): run it again after a settings page changed.
  `remote.py` only lets a browser change what the file lists, and only to a value it allows; `RemoteBridge.qml` checks again. Not included on purpose: Remote control itself, About, and the list editors
  (shortcuts, window rules, startup programs, picom rules, dwm tags, dock pins and applet order, muted apps), which stay in the settings window.
* **Without KDE Connect.** The remote does not need it; `kdcEnabled` can stay off. Keep `scripts/kdc.py` next to `remote.py`, because the input helper is shared.
* Not ported from swaytv: the mirror of the TV's Settings panes and the Home / app-switcher navigation (victoria-shell has no TV UI to steer).
* Like the rest of this shell it is untested on a real session: run `qs -c victoria-shell` from a terminal once and look for errors mentioning `Remote`, `RemoteBridge` or `remote.py`.

## Alt+Tab switcher (mangowc only)
`switcher/`, Settings > Shell > **Alt+Tab** (hidden on dwm). Bind `qs -c victoria-shell ipc call switcher next | prev` to Alt+Tab / Alt+Shift+Tab (ready-made lines in `mango/config.example.conf`).
The overlay takes the keyboard while it is open: Tab / arrows step, **letting go of Alt picks**, Enter picks, Esc cancels, a click picks. If the overlay did not get the keyboard in time (Alt already released), it stays open until Enter / Esc / click.

* **Style:** icons only, or thumbnails (cards with the app icon, name and window title). No window pictures: mango cannot hand them out.
* **Cycle between:** *windows* (one stop per window, most recently used first) or *apps* (one stop per app, raises its last used window). `switcher nextwindow | prevwindow` (Alt+`) steps through the windows of the focused app only.
* **Group windows by app:** in *windows* mode, windows of one app sit together (separated in the icon bar, count badge on the others).
* Not run on a real session yet. Look for errors mentioning `Switcher` in `qs -c victoria-shell`.

## Plugins
Switched on in Settings > Plugins.

### YouTube
Settings > Plugins > **YouTube**. IPC commands, run with `qs -c victoria-shell ipc call yt ...`:

* `toggle` (SUPER+CTRL+v): the picker, with YouTube links from the clipboard history and the browser history.
* `play`: play the last link at once (clipboard first, else browser history).
* `open <url>`: open that link.

Reading browser history needs `sqlite3`; thumbnails and titles need `curl`. Read by `scripts/yt-history.sh` and `scripts/yt-list.sh`:
Firefox, Zen, LibreWolf, Chrome, Chromium, Brave, Vivaldi, Edge and Opera.
Brave Origin is covered in both `~/.config/BraveSoftware/Brave-Origin` and `Brave-Origin-Nightly` (listed as **Brave** in the picker).
To add another Chromium-based browser, add its config folder to both scripts.

### Live TV and player upgrades
Settings > Plugins > **Live TV**, then `qs -c victoria-shell ipc call iptv toggle`. M3U import, groups, search, logos, check / remove broken, export.
Channels that need a user agent or referrer open in mpv. Player keys: Space, arrows, M, F, Esc. The **External** button lists the players installed.

## Known gaps
- Mango's Wayland dock is now the dwm one (two anchors plus an explicit size) rather than mango-bar's stretched surface.
- `./lint.sh` needs `qmllint` (Qt 6 declarative tools). Run it first.
