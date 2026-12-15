import QtQuick
import QtQuick.Layouts
import "../core"

// Power menu: centred popup with one tile per action (placed by Panels.qml, shown when Ui.panel === "power").
// Keys (handled in Panels.qml): arrows / Tab = select, Enter = run, L / O / R / S = jump to an action, Esc = close.
// Log out / reboot / shut down need a second press to confirm (the tile disarms itself after a few seconds).
// Extra keys: U = suspend, 1-5 = jump to the n-th tile.
Rectangle {
    id: card

    property string armed: ""
    property int sel: 0
    onArmedChanged: if (armed !== "") disarm.restart(); else disarm.stop()
    Timer { id: disarm; interval: Config.armTimeoutMs; onTriggered: card.armed = "" }
    onVisibleChanged: {
        armed = ""; sel = 0;
        if (visible && parent) parent.forceActiveFocus();     // keys go to the panel's key handler
    }

    readonly property var entries: [
        { key: "lock",     icon: Theme.icLock,   label: "Lock",      danger: false },
        { key: "suspend",  icon: Theme.icSuspend, label: "Suspend",  danger: false },
        { key: "logout",   icon: Theme.icLogout, label: "Log out",   danger: true },
        { key: "reboot",   icon: Theme.icReboot, label: "Reboot",    danger: true },
        { key: "shutdown", icon: Theme.icPower,  label: "Shut down", danger: true }
    ]

    function select(i) {
        if (i !== sel) armed = "";
        sel = i;
    }
    function move(d) { select((sel + d + entries.length) % entries.length); }
    function press(i) {
        const e = entries[i];
        if (e.danger && armed !== e.key) { armed = e.key; return; }
        if (e.key === "lock") Ui.lock();
        else if (e.key === "suspend") Ui.suspend();
        else if (e.key === "logout") Ui.logout();
        else if (e.key === "reboot") Ui.reboot();
        else Ui.shutdown();
    }
    function pressIndex(i) {
        if (i < 0 || i >= entries.length) return;
        select(i);
        press(i);
    }
    function pressKey(key) {
        const i = entries.findIndex(e => e.key === key);
        if (i < 0) return;
        select(i);
        press(i);
    }

    // opened from the bar icon: a dropdown list under it; from a key binding: centred tiles (see Ui.togglePower)
    readonly property bool list: Ui.anchorX >= 0

    width: col.implicitWidth + (list ? 20 : 40)
    height: col.implicitHeight + (list ? 20 : 36)
    radius: Theme.radius + 4
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    ColumnLayout {
        id: col
        anchors.centerIn: parent
        spacing: card.list ? 6 : 14

        Grid {
            Layout.alignment: Qt.AlignHCenter
            columns: card.list ? 1 : card.entries.length
            spacing: card.list ? 2 : 10

            Repeater {
                model: card.entries
                delegate: MouseArea {
                    id: tile
                    required property var modelData
                    required property int index
                    readonly property bool armed: card.armed === modelData.key
                    readonly property bool sel: card.sel === index

                    width: card.list ? 190 : 104
                    height: card.list ? 36 : 96
                    hoverEnabled: true
                    onPositionChanged: if (card.sel !== index) card.select(index)     // real pointer movement only
                    onClicked: card.press(index)

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radius + 2
                        color: tile.armed ? Theme.red : (tile.sel ? Theme.selected : "transparent")
                        Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        border.width: tile.sel && !tile.armed ? 1 : 0
                        border.color: Theme.accent
                    }
                    // dropdown list row: icon + label
                    Row {
                        visible: card.list
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        spacing: 10
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 22
                            horizontalAlignment: Text.AlignHCenter
                            text: tile.modelData.icon
                            color: tile.armed ? Theme.accentText : (tile.sel ? Theme.accent : Theme.accentLight)
                            font.family: Theme.font
                            font.pixelSize: Theme.iconSize
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: tile.armed ? "Confirm?" : tile.modelData.label
                            color: tile.armed ? Theme.accentText : Theme.fg
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize
                            font.bold: true
                        }
                    }
                    // centred tile: big icon over label
                    Column {
                        visible: !card.list
                        anchors.centerIn: parent
                        spacing: 8
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: tile.modelData.icon
                            color: tile.armed ? Theme.accentText : (tile.sel ? Theme.accent : Theme.accentLight)
                            font.family: Theme.font
                            font.pixelSize: 32
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: tile.armed ? "Confirm?" : tile.modelData.label
                            color: tile.armed ? Theme.accentText : Theme.fg
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize
                            font.bold: true
                        }
                    }
                }
            }
        }

        Text {
            visible: !card.list || card.armed !== ""
            Layout.alignment: Qt.AlignHCenter
            text: card.armed !== "" ? "press again (or click) to confirm" : "← →  select  ·  Enter  run  ·  L O U R S  jump  ·  Esc  close"
            color: card.armed !== "" ? Theme.yellow : Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 3
        }
    }
}
