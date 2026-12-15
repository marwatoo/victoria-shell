import QtQuick
import QtQuick.Layouts
import "../../core"

// title ........ [-] 12 [+]
MwRow {
    id: row

    property real from: 0
    property real to: 100
    property real step: 1
    property real value: 0
    property int decimals: 0
    property string unit: ""
    signal moved(real v)

    function nudge(d) {
        const v = Math.max(from, Math.min(to, Math.round((value + d * step) * 1e6) / 1e6));
        if (v !== value) moved(v);
    }

    component StepBtn: MouseArea {
        id: b
        property string glyph: ""
        implicitWidth: 30
        implicitHeight: 30
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        Rectangle {
            anchors.fill: parent; radius: 9
            color: b.containsMouse ? Theme.track : Theme.field
            border.width: 1; border.color: Theme.border
        }
        Text {
            anchors.centerIn: parent
            text: b.glyph
            color: Theme.fg
            font.family: Theme.font; font.pixelSize: Theme.fontSize + 3; font.bold: true
        }
    }

    StepBtn { glyph: "−"; onClicked: row.nudge(-1) }
    Text {
        Layout.preferredWidth: 62
        horizontalAlignment: Text.AlignHCenter
        text: row.value.toFixed(row.decimals) + row.unit
        color: Theme.accentLight
        font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true
    }
    StepBtn { glyph: "+"; onClicked: row.nudge(1) }
}
