import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../core"
import "../dock"
import "../wm"

// Right-click menu of a dock icon (placed by Panels.qml at Ui.freeX / freeY when Ui.panel === "dockmenu").
Rectangle {
    id: card

    readonly property bool isApplet: Ui.dockMenuKey.indexOf("applet:") === 0
    readonly property var appletParts: isApplet ? Ui.dockMenuKey.slice(7).split(":") : []      // "applet:<type>:<position>"
    readonly property string appletType: appletParts.length > 0 ? appletParts[0] : ""
    readonly property int appletIndex: appletParts.length > 1 ? parseInt(appletParts[1]) : -1
    readonly property var app: isApplet ? null : Dock.itemByKey(Ui.dockMenuKey)
    readonly property var actions: app && app.entry && app.entry.actions ? app.entry.actions : []
    readonly property int pinIndex: {
        const l = Settings.dockPinned || [];
        for (let i = 0; i < l.length; i++) if (String(l[i]).toLowerCase() === Ui.dockMenuKey) return i;
        return -1;
    }

    // the app is gone (last window closed, not pinned): nothing left to show
    onAppChanged: if (!app && !isApplet && visible) Ui.close()

    width: 250
    height: col.implicitHeight + 16
    radius: Theme.radius + 2
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    MouseArea { anchors.fill: parent }

    component Entry: MouseArea {
        id: e
        property string label: ""
        property string glyph: ""
        property bool danger: false
        Layout.fillWidth: true
        Layout.preferredHeight: 30
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        Rectangle { anchors.fill: parent; radius: Theme.radius; color: e.containsMouse ? Theme.hoverBg : "transparent" }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8; anchors.rightMargin: 8
            spacing: 8
            Text {
                Layout.preferredWidth: Theme.iconSize + 2
                horizontalAlignment: Text.AlignHCenter
                text: e.glyph
                color: e.danger ? Theme.red : Theme.accentLight
                font.family: Theme.font; font.pixelSize: Theme.iconSize
            }
            Text {
                Layout.fillWidth: true
                text: e.label
                elide: Text.ElideRight
                color: e.danger ? Theme.red : Theme.fg
                font.family: Theme.font; font.pixelSize: Theme.fontSize
            }
        }
    }

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 8
        spacing: 2

        // ---- applet menus
        Entry {
            visible: card.appletType === "trash"
            glyph: Theme.icFolder
            label: "Open trash"
            onClicked: { Ui.close(); Dock.openTrash(); }
        }
        Entry {
            visible: card.appletType === "trash"
            glyph: Theme.icTrashAll
            danger: true
            enabled: Dock.trashFull
            opacity: enabled ? 1 : 0.4
            label: "Empty trash"
            onClicked: { Ui.close(); Dock.emptyTrash(); }
        }
        Entry {
            visible: card.appletType === "clock"
            glyph: Theme.icCalendar
            label: "Calendar"
            onClicked: { Ui.close(); Ui.toggleNamed("clock"); }
        }
        Entry {
            visible: card.appletType === "clock"
            glyph: Theme.icClock
            label: Settings.dockClockStyle === "digital" ? "Show analogue clock" : "Show digital clock"
            onClicked: Settings.set("dockClockStyle", Settings.dockClockStyle === "digital" ? "analog" : "digital")
        }
        Rectangle { visible: card.isApplet; Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border; opacity: 0.6 }
        Entry {
            visible: card.isApplet
            glyph: Theme.icClose
            label: "Remove from dock"
            onClicked: { Ui.close(); Dock.removeApplet(card.appletIndex); }
        }

        // header
        RowLayout {
            visible: !card.isApplet
            Layout.fillWidth: true
            Layout.leftMargin: 6; Layout.rightMargin: 6; Layout.bottomMargin: 4
            spacing: 10
            IconImage {
                implicitSize: 28
                source: card.app ? Icons.path(card.app.icon, "application-x-executable") : ""
            }
            Text {
                Layout.fillWidth: true
                text: card.app ? card.app.name : ""
                elide: Text.ElideRight
                color: Theme.white
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 1; font.bold: true
            }
        }

        // the open windows (click one to bring it forward)
        Repeater {
            model: card.app ? card.app.windows.slice(0, 8) : []
            delegate: Entry {
                required property var modelData
                glyph: modelData.activated ? Theme.icCheck : Theme.icApps
                label: modelData.title || "Window"
                onClicked: { Toplevels.activate(modelData); Ui.close(); }
            }
        }
        Rectangle { visible: card.app !== null && card.app.count > 0; Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border; opacity: 0.6 }

        Entry {
            visible: card.app !== null && card.app.entry !== null
            glyph: Theme.icPlay
            label: card.app && card.app.count > 0 ? "New window" : "Open"
            onClicked: { const a = card.app; Ui.close(); Dock.newWindow(a); }
        }
        Repeater {
            model: card.actions
            delegate: Entry {
                required property var modelData
                glyph: Theme.icChevR
                label: modelData.name
                onClicked: { modelData.execute(); Ui.close(); }
            }
        }
        Entry {
            visible: card.app !== null && card.app.count > 0
            glyph: Theme.icClose
            danger: true
            label: card.app && card.app.count > 1 ? "Close all windows" : "Close window"
            onClicked: { const a = card.app; Ui.close(); Dock.closeWindows(a); }
        }

        Rectangle { visible: !card.isApplet; Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border; opacity: 0.6 }

        Entry {
            visible: card.app !== null && card.app.pinned
            glyph: Theme.icPinOff
            label: "Remove from dock"
            onClicked: { Dock.unpin(Ui.dockMenuKey); Ui.close(); }
        }
        Entry {
            visible: card.app !== null && !card.app.pinned && card.app.entry !== null
            glyph: Theme.icPin
            label: "Keep in dock"
            onClicked: { Dock.pin(card.app.id); Ui.close(); }
        }
        Entry {
            visible: card.pinIndex > 0
            glyph: Theme.icChevL
            label: "Move earlier"
            onClicked: Dock.movePinned(Ui.dockMenuKey, -1)
        }
        Entry {
            visible: card.pinIndex >= 0 && card.pinIndex < (Settings.dockPinned || []).length - 1
            glyph: Theme.icChevR
            label: "Move later"
            onClicked: Dock.movePinned(Ui.dockMenuKey, 1)
        }
        Entry {
            visible: card.app !== null && !card.app.pinned && card.app.entry === null
            glyph: Theme.icPin
            label: "No launcher entry: cannot be kept"
            opacity: 0.5
            enabled: false
        }
    }
}
