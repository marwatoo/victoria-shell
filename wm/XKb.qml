pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Keyboard layout of an X11 (dwm) session, from marwatu-xkb.py (python3 + libX11, nothing else to install).
// Gives Wm.kbName / switchKeyboard() the keyboard layout group of the X session.
Singleton {
    id: root

    property int index: 0
    property var codes: []
    // a group without a name in the list shows as "L2" etc.: never fall back to the first layout, that hid the switch
    readonly property string name: codes.length > 0 ? (codes[index] || ("L" + (index + 1))) : ""

    function next() { Quickshell.execDetached(["python3", Quickshell.shellPath("scripts/marwatu-xkb.py"), "next"]); }
    function setIndex(n) { Quickshell.execDetached(["python3", Quickshell.shellPath("scripts/marwatu-xkb.py"), "set", String(n)]); }

    Process {
        id: watcher
        running: Session.isDwm
        command: ["python3", Quickshell.shellPath("scripts/marwatu-xkb.py"), "watch"]
        stdout: SplitParser {
            onRead: line => {
                const p = line.trim().split(/\s+/);
                if (p.length === 0 || p[0] === "") return;
                root.index = parseInt(p[0]) || 0;
                root.codes = p.slice(1);
            }
        }
        onExited: restart.start()
    }
    Timer { id: restart; interval: 3000; onTriggered: watcher.running = Session.isDwm }
}
