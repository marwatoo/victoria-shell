import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../core"
import "../services"
import "../settings"

FloatingWindow {
    id: win
    title: "Victoria Live TV"
    implicitWidth: 1100; implicitHeight: 720
    minimumSize: Qt.size(640, 400)
    color: Theme.bg
    fullscreen: YtSubs.full
    onVisibleChanged: if (!visible) Iptv.open = false
    Component.onDestruction: YtSubs.full = false
    Process {   // same dwm class fix as YtWindow
        running: Session.isDwm
        command: ["timeout", "5", "xdotool", "search", "--sync", "--onlyvisible", "--name", "^Victoria Live TV$",
            "set_window", "--classname", "victoria-tv", "--class", "victoria-tv", "windowunmap", "--sync", "windowmap"]
    }
    property string group: ""
    property var current: null
    readonly property var groupsOf: c => (c.group || "Other").split(";").map(g => g.trim()).filter(g => g)
    readonly property var groups: Iptv.channels.reduce((all, c) => all.concat(groupsOf(c)), []).filter((g, i, a) => a.indexOf(g) === i).sort()
    readonly property var shown: {
        const words = field.text.toLowerCase().split(" ");
        return Iptv.channels.filter(c => (!group || groupsOf(c).includes(group))
            && words.every(w => (c.name + " " + c.group).toLowerCase().includes(w)));
    }
    function play(c) {
        const how = Settings.iptvPlayer;
        let ext = YtSubs.players.find(p => p.id === how);
        if (!ext && (c.ua || c.ref)) ext = { id: "mpv", cmd: ["mpv"] };    // Qt cannot send these headers
        if (ext) {
            if (current) back();
            Quickshell.execDetached(YtSubs.externalCmd(ext, c.url, { title: c.name, ua: c.ua, ref: c.ref }));
            return;
        }
        current = c; player.item.loadStream(c); keys.forceActiveFocus();
    }
    function back() { YtSubs.full = false; player.item.stop(); current = null; }

    ColumnLayout {
        id: keys
        anchors.fill: parent; anchors.margins: YtSubs.full ? 0 : 10; spacing: 8
        focus: true
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Escape) { YtSubs.full ? YtSubs.full = false : win.current ? win.back() : Iptv.open = false; e.accepted = true; }
            else if (win.current && player.item.key(e.key)) e.accepted = true;
        }
        RowLayout {
            visible: !YtSubs.full; spacing: 8
            YtButton { visible: win.current !== null; code: 0xf004d; label: "Back"; onClicked: win.back() }
            TextField {
                id: field
                Layout.fillWidth: true; color: Theme.fg; font.family: Theme.font
                placeholderText: win.current ? win.current.name : "Search channels"
                background: Rectangle { color: Theme.field; radius: 9; border.color: Theme.border }
            }
            YtButton { label: "Settings"; onClicked: SettingsApp.show("iptv") }   // player, import, export
            YtButton { label: "Check"; onClicked: Iptv.run(["check"]) }
            YtButton { label: "Remove broken"; onClicked: Iptv.run(["prune"]) }
        }
        Text { visible: !YtSubs.full; color: Theme.dim; font.family: Theme.font
            text: Iptv.busy ? "Working…" : (Iptv.msg ? Iptv.msg + " · " : "") + win.shown.length + " channels · right-click removes" }
        RowLayout {
            spacing: 10
            ListView {
                visible: !YtSubs.full; clip: true
                Layout.preferredWidth: 180; Layout.fillHeight: true
                model: [""].concat(win.groups)
                delegate: Rectangle {
                    required property string modelData
                    width: ListView.view.width; height: 30; radius: 8
                    color: win.group === modelData ? Theme.selected : "transparent"
                    Text { anchors.fill: parent; anchors.leftMargin: 8; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight
                        text: parent.modelData || "All groups"; textFormat: Text.PlainText; color: Theme.fg; font.family: Theme.font }
                    TapHandler { onTapped: { win.group = parent.modelData; if (win.current) win.back(); } }
                }
            }
            Loader {
                id: player
                visible: win.current !== null; source: "YtPlayer.qml"
                Layout.fillWidth: true; Layout.fillHeight: true
            }
            GridView {
                visible: win.current === null; clip: true
                Layout.fillWidth: true; Layout.fillHeight: true
                cellWidth: width / Math.max(1, Math.floor(width / 170)); cellHeight: 140
                model: win.shown
                ScrollBar.vertical: ScrollBar {}
                delegate: Item {
                    id: tile
                    required property var modelData
                    width: GridView.view.cellWidth; height: GridView.view.cellHeight
                    Rectangle {
                        anchors.fill: parent; anchors.margins: 5; radius: Theme.radius
                        color: m.containsMouse ? Theme.hoverBg : Theme.alt
                        Image {
                            id: logo
                            anchors { top: parent.top; left: parent.left; right: parent.right; margins: 10 }
                            height: 70; fillMode: Image.PreserveAspectFit; asynchronous: true; sourceSize.height: 140
                            source: /^https?:/.test(tile.modelData.logo) ? tile.modelData.logo : ""
                        }
                        Text { anchors.centerIn: logo; visible: logo.status !== Image.Ready
                            text: tile.modelData.name.slice(0, 2).toUpperCase(); color: Theme.fg; font.family: Theme.font; font.pixelSize: 26 }
                        Text { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 8 }
                            text: tile.modelData.name; textFormat: Text.PlainText; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                            horizontalAlignment: Text.AlignHCenter; font.family: Theme.font
                            color: tile.modelData.ok === false ? Theme.red : Theme.fg }
                        MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: e => e.button === Qt.RightButton ? Iptv.run(["remove", tile.modelData.id]) : win.play(tile.modelData) }
                    }
                }
            }
        }
    }
}
