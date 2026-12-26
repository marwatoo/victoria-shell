import QtQuick
import "../core"

Rectangle {
    id: b
    property int code: 0          // nerd font glyph
    property string label: ""
    signal clicked()
    implicitWidth: t.implicitWidth + 20; implicitHeight: 32; radius: 9
    color: m.containsMouse ? Theme.hoverBg : Theme.field
    border.width: 1; border.color: m.containsMouse ? Theme.accent : Theme.border
    Text {
        id: t
        anchors.centerIn: parent
        text: (b.code ? String.fromCodePoint(b.code) : "") + (b.code && b.label ? " " : "") + b.label
        color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.fontSize
    }
    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
}
