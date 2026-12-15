pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Where the shell keeps its state (~/.local/state/victoria-shell). The folder is private (0700), so every
// file inside it (clipboard history, notifications...) is unreadable by other users.
// First start after moving from the old mango-bar / dwm-bar configs: the state of the one that matches this session is copied
// over once (settings, clipboard, notification history, learned layouts ...). The old folder is left alone.
Singleton {
    id: root

    // "file://" url of a path (spaces, # and ? escaped) for Image sources
    function fileUrl(p) { return "file://" + encodeURI(p).replace(/#/g, "%23").replace(/\?/g, "%3F"); }

    readonly property string dir: Quickshell.env("HOME") + "/.local/state/victoria-shell"

    // false until the folder exists (and the carry-over, if any, is done): StateFile waits for it, so nothing is read too early
    property bool ready: false

    readonly property string oldName: Session.isDwm ? "dwm-bar" : "mango-bar"
    Process {
        running: true
        command: ["sh", "-c", [
            'if [ ! -d "$1" ]; then',
            '  mkdir -p "$(dirname "$1")"',
            '  if [ -d "$2" ]; then cp -a "$2" "$1"; else mkdir -p "$1"; fi',
            'fi',
            'chmod 700 "$1"',
            '[ -d "$4" ] || { [ -d "$3" ] && cp -a "$3" "$4"; }',
            'true'
        ].join("\n"), "sh", root.dir,
                  Quickshell.env("HOME") + "/.local/state/" + root.oldName,
                  Quickshell.env("HOME") + "/.cache/" + root.oldName,
                  Quickshell.env("HOME") + "/.cache/victoria-shell"]
        onExited: root.ready = true
    }
}
