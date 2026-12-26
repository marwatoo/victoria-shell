import QtQuick
import "../core"

// themed slider: value 0..1
Item {
    id: s
    property real value: 0
    signal moved(real v)
    implicitHeight: 24; implicitWidth: 100
    Rectangle {
        width: parent.width; height: 6; radius: 3; color: Theme.track; anchors.verticalCenter: parent.verticalCenter
        Rectangle { width: parent.width * s.value; height: 6; radius: 3; color: Theme.accent }
    }
    Rectangle {
        x: (s.width - width) * s.value; anchors.verticalCenter: parent.verticalCenter
        width: 14; height: 14; radius: 7; color: Theme.accent
    }
    MouseArea {
        anchors.fill: parent; preventStealing: true
        function at(x) { s.moved(Math.max(0, Math.min(1, x / width))); }
        onPressed: e => at(e.x)
        onPositionChanged: e => { if (pressed) at(e.x); }
    }
}
