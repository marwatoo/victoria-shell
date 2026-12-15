import QtQuick
import "../../core"

// Horizontal slider from..to in steps of `step`. Emits moved(v); the owner applies the value and feeds it back.
Item {
    id: root

    property real from: 0
    property real to: 1
    property real step: 0.01
    property real value: 0
    signal moved(real v)

    implicitWidth: 200
    implicitHeight: 26

    readonly property real frac: to > from ? Math.max(0, Math.min(1, (value - from) / (to - from))) : 0

    function snap(f) {
        const raw = from + Math.max(0, Math.min(1, f)) * (to - from);
        const s = step > 0 ? Math.round(raw / step) * step : raw;
        return Math.max(from, Math.min(to, Math.round(s * 1e6) / 1e6));
    }

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width; height: 6; radius: 3
        color: Theme.track
        Rectangle { width: parent.width * root.frac; height: parent.height; radius: 3; color: Theme.accent }
    }
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: (root.width - width) * root.frac
        width: 16; height: 16; radius: 8
        color: Theme.accentText
        border.width: 1; border.color: Theme.knobEdge
    }
    MouseArea {
        anchors.fill: parent
        preventStealing: true
        cursorShape: Qt.PointingHandCursor
        onPressed: mouse => root.moved(root.snap(mouse.x / width))
        onPositionChanged: mouse => { if (pressed) root.moved(root.snap(mouse.x / width)); }
    }
}
