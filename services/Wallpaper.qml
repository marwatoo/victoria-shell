pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Wallpaper picker data + setter. Pictures come from Config.wallpaperDir (or the folder in the picker),
// the chosen one is remembered (Settings.wallpaper) and put back after a reboot.
// Setter, by session:
//   X11 (dwm):  nitrogen (--save, so it comes back after a login) or feh
//   Wayland:    awww / swww (daemon), swaybg or wbg, whichever is installed (first found)
// Config.wallpaperCmd ( %f = the file ) replaces the choice in either session.
Singleton {
    id: root

    readonly property string dir: (Config.wallpaperDir || "").replace(/^~/, Quickshell.env("HOME"))
    property var files: []
    property bool pendingRandom: false
    property bool restored: false

    function refresh() { if (!lister.running) lister.running = true; }

    // dwm (X11): nitrogen (what your start.sh used) or feh. `--save` / ~/.fehbg make it come back after a login.
    readonly property string x11Script: [
        'f="$1"; custom="$2"; restore="$3"',
        '[ -f "$f" ] || exit 0',
        'if [ -n "$custom" ]; then eval "$custom"; exit $?; fi',
        'if command -v nitrogen >/dev/null 2>&1; then exec nitrogen --set-zoom-fill --save "$f"; fi',
        'if command -v feh >/dev/null 2>&1; then exec feh --bg-fill "$f"; fi',
        '[ "$restore" = 1 ] || notify-send -a victoria-shell -u critical "No wallpaper tool" "Install nitrogen or feh"'
    ].join("\n")

    readonly property string waylandScript: [
        'f="$1"; custom="$2"; restore="$3"; ttype="$4"; tdur="$5"; tfps="$6"; tbez="$7"',
        '[ "$restore" = 1 ] && ttype=none',
        'if [ "$restore" = 1 ]; then',
        '  for p in swaybg awww-daemon swww-daemon wbg; do pgrep -x "$p" >/dev/null 2>&1 && exit 0; done',
        'fi',
        '[ -f "$f" ] || exit 0',
        'if [ -n "$custom" ]; then eval "$custom"; exit $?; fi',
        'for t in awww swww; do',
        '  if command -v $t >/dev/null 2>&1; then',
        '    pgrep -x $t-daemon >/dev/null 2>&1 || { setsid $t-daemon >/dev/null 2>&1 & sleep 0.6; }',
        '    exec $t img "$f" --transition-type "$ttype" --transition-duration "$tdur" --transition-fps "$tfps" --transition-bezier "$tbez"',
        '  fi',
        'done',
        'if command -v swaybg >/dev/null 2>&1; then',
        '  old=$(pgrep -x swaybg)',
        '  setsid swaybg -i "$f" -m fill >/dev/null 2>&1 &',
        '  sleep 0.4',
        '  [ -n "$old" ] && kill $old 2>/dev/null',
        '  exit 0',
        'fi',
        'if command -v wbg >/dev/null 2>&1; then pkill -x wbg; setsid wbg "$f" >/dev/null 2>&1 & exit 0; fi',
        'notify-send -a victoria-shell -u critical "No wallpaper tool" "Install swaybg (or awww / swww / wbg), or set Config.wallpaperCmd"'
    ].join("\n")

    function apply(path, restore) {
        if (!path) return;
        const custom = Config.wallpaperCmd !== "" ? Config.wallpaperCmd.replace(/%f/g, '"$1"') : "";
        if (Session.isDwm)
            Quickshell.execDetached(["sh", "-c", x11Script, "sh", path, custom, restore ? "1" : "0"]);
        else
            Quickshell.execDetached(["sh", "-c", waylandScript, "sh", path, custom, restore ? "1" : "0",
                                     Config.wallpaperTransition, String(Config.wallpaperDuration), String(Config.wallpaperFps), Config.wallpaperBezier]);
        if (!restore) Settings.set("wallpaper", path);
    }

    function random() {
        if (files.length === 0) { pendingRandom = true; refresh(); return; }
        let p = files[Math.floor(Math.random() * files.length)];
        if (files.length > 1 && p === Settings.wallpaper) p = files[(files.indexOf(p) + 1) % files.length];
        apply(p, false);
    }

    Process {
        id: lister
        command: ["sh", "-c", 'find -L "$1" -maxdepth 3 -type f \\( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" -o -iname "*.bmp" -o -iname "*.gif" \\) 2>/dev/null | sort', "sh", root.dir]
        stdout: StdioCollector {
            onStreamFinished: {
                root.files = text.split("\n").filter(s => s !== "");
                if (root.pendingRandom) { root.pendingRandom = false; root.random(); }
            }
        }
    }

    // after a reboot: put the remembered one back (only when no wallpaper program is running yet)
    Connections {
        target: Settings
        function onLoadedChanged() {
            if (Settings.loaded && !root.restored && Settings.wallpaper !== "") {
                root.restored = true;
                root.apply(Settings.wallpaper, true);
            }
        }
    }
}
