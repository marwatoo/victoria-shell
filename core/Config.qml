pragma Singleton
import QtQuick
import Quickshell
import "../wm"

// Everything you may want to change, in one place.
Singleton {
    // ---- bar modules: remove a name to hide that module completely
    // (media, extras, caffeine, shot, clip, notifs, nightlight, kdc, localsend, brightness, volume, bluetooth, keyboard, clock, battery, network, tray, power, privacy, updates, settings, sysmon, netspeed, vpn, weather, lock)
    // MARWATU adds: sysmon (CPU / RAM / temperature + popup), netspeed, vpn, weather, lock
    readonly property var modules: ["privacy", "updates", "media", "extras", "caffeine", "shot", "clip", "notifs", "nightlight", "kdc", "localsend",
                                    "sysmon", "netspeed", "vpn", "brightness", "volume", "bluetooth", "keyboard", "weather", "clock", "battery", "network", "tray",
                                    "quick", "qr", "lock", "power", "settings"]
    // new in 0.2 and OFF until you switch them on (settings window > Top bar), so an upgrade does not fill your bar
    readonly property var modulesOptIn: ["sysmon", "netspeed", "weather", "lock", "quick", "qr"]
    // a module shows when it is listed here AND switched on (opt-in modules) / not switched off (all the others) in the settings window
    function has(name) {
        if (modules.indexOf(name) < 0) return false;
        if (waylandOnly.indexOf(name) >= 0) return false;
        return modulesOptIn.indexOf(name) >= 0 ? Settings.modulesOn.indexOf(name) >= 0 : Settings.modulesOff.indexOf(name) < 0;
    }

    // modules that need one kind of session and are hidden in the other
    // (kdc and clip use xdotool + xclip on X11 and wlrctl / wtype + wl-clipboard on Wayland; night light uses redshift / gammastep / xsct
    // on X11 and wlsunset on Wayland: so nothing is Wayland-only any more)
    readonly property var waylandOnly: []

    // ---- the window manager Victoria Shell is talking to: "dwm" (X11 session) or "mango" (Wayland session), found at start-up (core/Session.qml)
    readonly property string wm: Session.wm

    // ---- dwm + picom (only used under dwm)
    // dwm-ipc socket: must be the `ipcsockpath` of your config.h
    readonly property string dwmSocket: "/tmp/dwm.sock"
    // the copy of config.h the shell reads (shortcuts, rules, layouts). Empty = look in ~/.config/dwm, then the usual source folders
    property string dwmConfigH: Quickshell.env("HOME") + "/.config/dwm/config.h"
    // the dwm SOURCE folder (the one with the Makefile), used by Settings > dwm > Shortcuts > Rebuild. Empty = the folder of config.h.
    // If your sources live elsewhere (e.g. ~/.local/src/dwm), set it here: Edit opens THAT config.h and Rebuild refreshes the copy above.
    property string dwmSrcDir: ""
    property string dwmStartScript: Quickshell.env("HOME") + "/.config/dwm/start.sh"
    property string picomConf: Quickshell.env("HOME") + "/.config/picom/dwm.conf"
    // terminal used for "Edit config.h" and apps that need one, while dwm runs (Settings > Applications still wins when you changed it)
    readonly property var dwmTerminal: ["st", "-e"]
    // what the bar starts if the built-in lock screen is switched off (Settings > Power & Battery > Lock screen)
    readonly property string x11LockCmd:
        "command -v xfce4-screensaver-command >/dev/null && exec xfce4-screensaver-command --lock; "
        + "command -v i3lock >/dev/null && exec i3lock; command -v slock >/dev/null && exec slock; "
        + "exec loginctl lock-session"

    // the external locker marwatu-xlock.py starts if the bar crashes while the built-in lock screen is up, and
    // the one used when the built-in one cannot grab the keyboard. It must work without a daemon: i3lock / slock / xsecurelock first.
    readonly property string x11FallbackLock:
        "command -v i3lock >/dev/null && exec i3lock -n -c 000000; command -v slock >/dev/null && exec slock; "
        + "command -v xsecurelock >/dev/null && exec xsecurelock; command -v xfce4-screensaver-command >/dev/null && exec xfce4-screensaver-command --lock; "
        + "exec loginctl lock-session"

    // ---- number of workspace tags shown in the bar
    //   dwm:   all the tags of dwm (`tags[]` in config.h)
    //   mango: mango reports the tags it has; the bar shows this many
    readonly property int mangoTagCount: 12
    readonly property int tagCount: Session.isDwm ? Dwm.tagCount : Session.isLabwc ? Labwc.count : mangoTagCount

    // ---- tags: labels shown instead of the Nerd Font icons (empty list = use the icons)
    // e.g. ["1","2","3","4","5","6","7","8","9"]  - handy when no Nerd Font v3 is installed
    readonly property var tagLabels: []

    // ---- keyboard layout names (dwm: as reported by marwatu-xkb.py, mango: as reported by mmsg) -> 2 letter code in the bar
    readonly property var keyboardCodes: ({ "french": "FR", "arabic (morocco)": "MA" })
    // layouts in the order the session switches through them (dwm: setxkbmap, see start.sh; mango: xkb_rules_layout), for the keyboard popup:
    // code = the 2 letters shown in the bar, name = shown in the popup, sample = the first keys of the letter row
    readonly property var keyboardLayouts: [
        { code: "FR", name: "Français", sample: "A Z E R T Y U I O P" },
        { code: "MA", name: "العربية (المغرب)", sample: "ض ص ق ف غ ع ه خ ح ج" }
    ]
    readonly property string keyboardShortcut: "Caps Lock"       // what your session uses to switch (dwm: setxkbmap -option grp:caps_toggle, mango: xkb_rules_options=grp:caps_toggle)

    // ---- wallpaper setter
    //   X11 (dwm):  nitrogen (--save) or feh
    //   Wayland:    empty = awww / swww / swaybg / wbg, whichever is installed. Your own command: %f is the picture, e.g. "swaybg -i %f -m fill"
    property string wallpaperCmd: ""
    // transition when the picture changes (Wayland, awww / swww only; swaybg and wbg cannot cross-fade).
    // type: fade | simple | wipe | grow | center | outer | any | random | none   duration in seconds
    property string wallpaperTransition: Settings.wallpaperTransition
    property real wallpaperDuration: Settings.wallpaperDuration
    property int wallpaperFps: 60                 // awww's default is 30, which looks choppy on a 60 Hz screen
    property string wallpaperBezier: ".42,0,.58,1"  // ease-in-out

    // ---- wallpaper picker (qs ipc call panel toggle wallpaper)
    property string wallpaperDir: Settings.wallpaperDir !== "" ? Settings.wallpaperDir : Quickshell.env("HOME") + "/Pictures/Wallpapers"

    // ---- package updates (bar module "updates", settings popup). Empty = detect pacman / dnf / apt.
    // updateCmd: a command that prints one pending package per line; updateRunCmd: what "Update now" runs in the terminal
    property string updateCmd: ""
    property string updateRunCmd: ""

    // ---- privacy indicator ("privacy" in `modules`): apps to leave out, lower-case names as PipeWire reports them
    readonly property var privacyIgnore: []

    // ---- system monitor module ("sysmon" in `modules`)
    property int sysmonIntervalMs: 2000

    // ---- launcher
    property var terminal: (Session.isDwm && Settings.terminal === "foot -e") ? dwmTerminal : Settings.terminal.split(" ").filter(s => s !== "")          // how apps with Terminal=true are started
    // typing "g something" in the launcher opens the URL ( %s = the search words )
    readonly property var webSearches: ({
        "g":  "https://duckduckgo.com/?q=%s",
        "yt": "https://www.youtube.com/results?search_query=%s",
        "w":  "https://en.wikipedia.org/w/index.php?search=%s"
    })

    // ---- power menu
    // Wayland: what is started if the built-in lock screen is switched off
    readonly property string waylandLockCmd:
        "command -v swaylock >/dev/null && exec swaylock -f; "
        + "command -v gtklock >/dev/null && exec gtklock; "
        + "command -v hyprlock >/dev/null && exec hyprlock; "
        + "command -v waylock >/dev/null && exec waylock; "
        + "exec loginctl lock-session"
    readonly property string lockCmd: Session.isDwm ? x11LockCmd : waylandLockCmd
    property bool lockBeforeSuspend: Settings.lockBeforeSuspend
    property int armTimeoutMs: 4000              // a "Confirm?" tile disarms itself after this long

    // ---- battery
    property int batteryWarn: Settings.batteryWarn                 // % : "Battery low"
    property int batteryCritical: Settings.batteryCritical              // % : sticky critical warning
    property int batterySuspend: Settings.batterySuspend               // % : suspend by itself (0 = never)
    property int chargeNotify: Settings.chargeNotify                 // % : tell me when charging reaches this (0 = off, e.g. 80)

    // ---- night light (empty latitude/longitude = use the fixed times)
    property string latitude: Settings.nlLat
    property string longitude: Settings.nlLon
    property string dayStart: Settings.nlDay
    property string nightStart: Settings.nlNight
    property int dayTemp: Settings.nlDayTemp
    property int nightTemp: 3500
    property int fadeSecs: Settings.nlFade

    // ---- phone (KDE Connect)
    property bool kdcEnabled: Settings.kdcEnabled   // switch in Settings > KDE Connect; works on X11 (xdotool, xclip) and Wayland
    property string kdcScript: Quickshell.shellPath("scripts/kdc.py")      // the kdc.py in this folder
    property var kdcArgs: []

    // ---- LocalSend: the bar module shows while Settings > LocalSend > "Enable LocalSend" is on (the daemon is localsend.py)
    property bool localsendEnabled: Settings.localsendEnabled

    // ---- Remote control: a browser as remote (media, volume, brightness, apps, windows, touchpad, keyboard, power)
    // remoteAvailable = false removes the feature completely (no page in Settings, nothing is started, remote.py never runs).
    // Otherwise it runs only while Settings > Remote control > "Enable remote control" is on (off by default).
    readonly property bool remoteAvailable: true
    property bool remoteEnabled: Settings.remoteEnabled
    property string remoteScript: Quickshell.shellPath("scripts/remote.py")
    property var remoteArgs: []              // extra arguments for remote.py, e.g. ["--host", "192.168.1.5"] to listen on one address only

    // ---- clipboard / notifications
    property bool clipPersist: Settings.clipPersist             // keep clipboard history on disk (plain text!) - off by default
    property int clipTtlHours: Settings.clipTtlHours                // unpinned entries older than this are dropped when loading (0 = keep)
    // entries matching one of these regular expressions are never recorded (tokens, keys...)
    readonly property var clipIgnore: ["^-----BEGIN [A-Z ]*PRIVATE KEY", "^WIFI:.*;;$", "^(ghp|gho|github_pat)_[A-Za-z0-9_]{20,}$", "^sk-[A-Za-z0-9_-]{20,}$"]
    property int clipMaxItems: Settings.clipMaxItems
    property int clipMaxChars: 30000             // one argument of a command is limited to ~128 KB (4 bytes x 30000)
    property int toastMs: Settings.toastMs

    // ---- emoji picker (qs ipc call panel toggle emoji)
    property int emojiCols: Settings.emojiCols                    // emojis per row
    property string emojiFont: "Noto Color Emoji"
    property int emojiMaxRecent: 36
    property bool emojiTones: Settings.emojiTones              // include skin-tone variants
    property bool emojiSimple: Settings.emojiSimple             // hide ZWJ sequences, flags and keycaps

    // ---- option spelling used in the generated ~/.config/mango/theme.conf (mango only)
    // "auto" = ask `mango -v` (mango < 0.18 uses rootcolor / focuscolor ..., 0.18+ uses root_color / focus_color ...)
    // "legacy" or "modern" forces one, if the detection ever guesses wrong
    property string mangoKeyStyle: "auto"

    // ---- svg icons (launcher, tray, tray menus, notifications; see Icons.qml)
    // "auto" = draw svg files directly when Qt has its svg plugin (Debian: `apt install libqt6svg6`, Fedora: `dnf install qt6-qtsvg`), otherwise render each one to a
    // PNG first (needs rsvg-convert, inkscape or imagemagick: `apt install librsvg2-bin` / `dnf install librsvg2-tools`). "native" or "convert" forces one.
    property string svgMode: "auto"

    // foot colour section names: "auto" = ask `foot --version` (foot < 1.24 reads [colors], 1.24+ reads [colors-dark] / [colors-light])
    // "legacy" or "modern" forces one, if the detection ever guesses wrong
    property string footColorStyle: "auto"

    // ---- hotkeys list (qs ipc call panel toggle hotkeys): dwm: read from your config.h (dwmConfigH above);
    // mango: the mango config it reads (`source=` files are followed)
    property string mangoConfig: Quickshell.env("HOME") + "/.config/mango/config.conf"
    // a bind whose command contains the text on the left is shown with the name on the right (first match wins)
    readonly property var hotkeyAliases: [
        ["browsers.py", "Web Browsers"], ["fm.py", "File Manager"], ["emoji_tui", "Emoji Picker"],
        ["hotkeys", "Hotkeys"], ["btui.py", "Bluetooth"], ["thunar", "Thunar"], ["pavucontrol", "Volume Control"],
        ["flameshot", "Screenshot"]
    ]

    // ---- file manager (qs ipc call panel toggle files)
    property string filesStart: Settings.filesStart
    property bool filesHidden: Settings.filesHidden             // show dotfiles at start
    property string filesSort: Settings.filesSort            // name | size | mtime | ext
    // g + key jumps (gh, gd ...)
    readonly property var filesBookmarks: ({
        "h": "~", "d": "~/Downloads", "D": "~/Documents", "c": "~/.config", "p": "~/Pictures", "v": "~/Videos",
        "m": "~/Music", "r": "/", "t": "/tmp", "e": "/etc", "u": "/usr", "n": "/mnt"
    })

    // ---- YouTube picker (qs ipc call yt toggle, SUPER+CTRL+v)
    property int ytPerSource: 12                 // links listed per category (clipboard, each browser)

    // ---- YouTube downloader + converter (qs ipc call panel toggle ytdl): yt-dlp downloads, ffmpeg converts
    property string ytdlFolder: Settings.ytdlFolder !== "" ? Settings.ytdlFolder : Quickshell.env("HOME") + "/Videos"      // where the converted files go (editable in the popup)

    property int notifHistory: Settings.notifHistory
}
