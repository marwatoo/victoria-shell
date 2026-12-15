import QtQuick
import "../../core"

// title ........ [a][b][c]    options = [{ v: value, label: "text" }, ...]
MwRow {
    id: row

    property var options: []
    property var current
    signal picked(var value)

    Rectangle {
        implicitWidth: seg.implicitWidth + 6
        implicitHeight: 32
        radius: 9
        color: Theme.field
        border.width: 1
        border.color: Theme.border

        Row {
            id: seg
            anchors.centerIn: parent
            spacing: 2
            Repeater {
                model: row.options
                delegate: MouseArea {
                    id: s
                    required property var modelData
                    readonly property bool cur: row.current === modelData.v
                    width: lbl.implicitWidth + 20
                    height: 26
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: row.picked(modelData.v)
                    Rectangle {
                        anchors.fill: parent; radius: 7
                        color: s.cur ? Theme.accent : (s.containsMouse ? Theme.hoverBg : "transparent")
                        Behavior on color { ColorAnimation { duration: 120 } }
                    }
                    Text {
                        id: lbl
                        anchors.centerIn: parent
                        text: s.modelData.label
                        color: s.cur ? Theme.accentText : Theme.fg
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 2; font.bold: true
                    }
                }
            }
        }
    }
}
