import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../core"

// Context menu of a system tray icon, drawn inside the panel overlay (shown when Ui.panel === "tray").
// Built from the item's DBus menu with QsMenuOpener; submenus open in place with a "back" row.
Rectangle {
    id: card

    // x is set by Panels.qml (under the icon); the card is as wide as its longest label, within limits
    width: 260
    height: Math.min(flick.contentHeight, maxHeight) + 12
    property real maxHeight: 520
    radius: Theme.radius + 2
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    // the menu being shown: the item's root menu, or the submenu entry on top of the stack
    readonly property var current: Ui.trayStack.length > 0
        ? Ui.trayStack[Ui.trayStack.length - 1]
        : (Ui.trayItem ? Ui.trayItem.menu : null)
    readonly property bool inSub: Ui.trayStack.length > 0

    // keyboard selection (arrows / Enter, driven from Panels.qml)
    property int sel: -1
    onCurrentChanged: sel = -1
    onVisibleChanged: sel = -1
    readonly property var entries: opener.children ? opener.children.values : []

    function selectable(i) {
        const e = entries[i];
        return !!e && !e.isSeparator && e.enabled;
    }
    function move(d) {
        const n = entries.length;
        if (n === 0) return;
        let i = sel;
        for (let k = 0; k < n; k++) {
            i = i < 0 ? (d > 0 ? 0 : n - 1) : (i + d + n) % n;
            if (selectable(i)) { sel = i; break; }
        }
        Qt.callLater(reveal);
    }
    function reveal() {
        const it = rep.itemAt(sel);
        if (!it) return;
        if (it.y < flick.contentY) flick.contentY = it.y;
        else if (it.y + it.height > flick.contentY + flick.height) flick.contentY = it.y + it.height - flick.height;
    }
    // Enter = trigger / enter the submenu, Right = only enter a submenu
    function activate(subOnly) {
        if (!selectable(sel)) return;
        const e = entries[sel];
        if (e.hasChildren) Ui.trayEnter(e);
        else if (!subOnly) {
            e.triggered();
            Qt.callLater(() => Ui.close());
        }
    }

    // "_File" -> "File" (DBus menu mnemonics)
    function clean(t) { return (t || "").replace(/_([^_])/, "$1"); }

    QsMenuOpener {
        id: opener
        menu: card.current
    }

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    Flickable {
        id: flick
        anchors.fill: parent
        anchors.margins: 6
        contentHeight: col.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: col
            width: flick.width
            spacing: 1

            // back row (inside a submenu)
            MouseArea {
                visible: card.inSub
                width: parent.width
                height: visible ? 32 : 0
                hoverEnabled: true
                onClicked: Ui.trayBack()
                Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left; anchors.leftMargin: 10
                    spacing: 8
                    Text { text: "‹"; color: Theme.accent
                           font.family: Theme.font; font.pixelSize: Theme.fontSize + 4; font.bold: true }
                    Text { text: card.clean(card.current ? card.current.text : "")
                           width: Math.min(implicitWidth, card.width - 60)
                           elide: Text.ElideRight
                           color: Theme.accent
                           font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true
                           anchors.verticalCenter: parent.verticalCenter }
                }
            }

            Text {
                visible: opener.children.values.length === 0
                width: parent.width
                height: visible ? 32 : 0
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: "…"
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize
            }

            Repeater {
                id: rep
                model: opener.children
                delegate: Item {
                    id: ent
                    required property var modelData
                    required property int index
                    width: col.width
                    height: modelData.isSeparator ? 9 : 32

                    // separator
                    Rectangle {
                        visible: ent.modelData.isSeparator
                        anchors.verticalCenter: parent.verticalCenter
                        x: 8; width: parent.width - 16; height: 1
                        color: Theme.border
                    }

                    MouseArea {
                        id: ma
                        visible: !ent.modelData.isSeparator
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: ent.modelData.enabled
                        onClicked: {
                            if (ent.modelData.hasChildren) {
                                Ui.trayEnter(ent.modelData);
                            } else {
                                // QsMenuEntry.triggered() = "send a click to this entry" (emitting it is the call)
                                ent.modelData.triggered();
                                Qt.callLater(() => Ui.close());    // after the click went out, not while the entry is alive in the middle of it
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.radius
                            color: card.sel === ent.index ? Theme.selected : (ma.containsMouse ? Theme.hoverBg : "transparent")
                            border.width: card.sel === ent.index ? 1 : 0
                            border.color: Theme.accent
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10; anchors.rightMargin: 10
                            spacing: 8
                            opacity: ent.modelData.enabled ? 1 : 0.4

                            // check / radio state
                            Text {
                                visible: ent.modelData.buttonType !== 0      // QsMenuButtonType.None
                                text: ent.modelData.checkState === Qt.Checked ? Theme.icCheck : ""
                                Layout.preferredWidth: 16
                                color: Theme.accent
                                font.family: Theme.font; font.pixelSize: Theme.iconSize - 2
                            }
                            IconImage {
                                visible: ent.modelData.icon !== ""
                                implicitSize: 16
                                source: Icons.tray(ent.modelData.icon)
                            }
                            Text {
                                Layout.fillWidth: true
                                text: card.clean(ent.modelData.text)
                                elide: Text.ElideRight
                                color: Theme.fg
                                font.family: Theme.font; font.pixelSize: Theme.fontSize
                            }
                            Text {
                                visible: ent.modelData.hasChildren
                                text: "›"
                                color: Theme.dim
                                font.family: Theme.font; font.pixelSize: Theme.fontSize + 4
                            }
                        }
                    }
                }
            }
        }
    }
}
