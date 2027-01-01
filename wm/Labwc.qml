pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../core"

// labwc state for the bar. Workspaces come from ext-workspace-v1, the title from foreign-toplevel.
// labwc workspaces span all monitors and have no layouts. It reports no window count per workspace and
// has no command to move a window or switch layouts (use its keybinds or window menu).
Singleton {
    id: root

    property bool barVisible: true
    readonly property var spaces: loader.item ? loader.item.list : []
    readonly property int count: spaces.length || LabwcConf.data.workspaces.length || 1

    readonly property var win: ToplevelManager.activeToplevel
    readonly property string activeOutput: win && win.screens.length ? win.screens[0].name
                                         : (Quickshell.screens.length ? Quickshell.screens[0].name : "")

    readonly property var outputs: {
        const tags = spaces.map(w => ({ state: (w.active ? 1 : 0) | (w.urgent ? 2 : 0), clients: 0 }));
        const all = {};
        for (const s of Quickshell.screens) {
            const here = win && win.screens.some(x => x.name === s.name);
            all[s.name] = { tags: tags, layout: "", layoutName: "",
                            title: here ? win.title : "", appid: here ? win.appId : "" };
        }
        return all;
    }

    // the active layout, from scripts/marwatu-wlkb.py (read only: labwc switches layouts itself)
    property string kbName: ""
    Process {
        id: kbWatch
        running: Session.isLabwc
        command: ["python3", Quickshell.shellPath("scripts/marwatu-wlkb.py")]
        stdout: SplitParser { onRead: line => root.kbName = line.trim() }
        onExited: kbRestart.start()
    }
    Timer { id: kbRestart; interval: 3000; onTriggered: kbWatch.running = Session.isLabwc }

    function view(n) { const w = spaces[n - 1]; if (w && w.canActivate) w.activate(); }
    function stepTag(dir) {
        const n = spaces.length;
        if (!n) return;
        const cur = Math.max(0, spaces.findIndex(w => w.active));
        view((cur + dir + n) % n + 1);
    }
    function quit() { Quickshell.execDetached(["labwc", "--exit"]); }

    LazyLoader {
        id: loader
        source: Qt.resolvedUrl("LabwcWorkspaces.qml")
        active: Session.isLabwc
    }
}
