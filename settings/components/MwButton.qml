import QtQuick
import "../../core"

// Pill button. kind: default | suggested | destructive | flat. Use `text` and / or `icon` (a Nerd Font glyph).
MouseArea {
    id: root

    property string text: ""
    property string icon: ""
    property string kind: "default"

    implicitWidth: lbl.implicitWidth + (root.text !== "" ? 26 : 18)
    implicitHeight: 32
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    opacity: enabled ? 1 : 0.4

    Rectangle {
        anchors.fill: parent
        radius: 9
        color: root.kind === "suggested" ? Theme.accent
             : root.kind === "destructive" ? Theme.red
             : root.kind === "flat" ? "transparent"
             : Theme.track
        opacity: root.containsMouse ? 1 : (root.kind === "flat" ? 1 : 0.85)
        Rectangle {
            anchors.fill: parent; radius: parent.radius
            color: Theme.white
            opacity: root.kind === "flat" && root.containsMouse ? 0.08 : 0
        }
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }
    Text {
        id: lbl
        anchors.centerIn: parent
        text: (root.icon !== "" ? root.icon + (root.text !== "" ? "  " : "") : "") + root.text
        color: (root.kind === "suggested" || root.kind === "destructive") ? Theme.accentText : Theme.fg
        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1; font.bold: true
    }
}
