import QtQuick
import "../core"

// Horizontal slider 0..1: click / drag / wheel. Emits moved(v); the owner applies it.
Item {
    id: root

    property real value: 0
    property bool dimmed: false
    signal moved(real v)

    implicitHeight: 22

    function clamp(v) { return Math.max(0, Math.min(1, v)); }

    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 6
        radius: 3
        color: Theme.track

        Rectangle {
            width: parent.width * root.clamp(root.value)
            height: parent.height
            radius: 3
            color: root.dimmed ? Theme.dim : Theme.accent
        }
    }
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: (root.width - width) * root.clamp(root.value)
        width: 14; height: 14; radius: 7
        color: root.dimmed ? Theme.dim : Theme.accentText
        border.width: 1; border.color: Theme.knobEdge
    }

    MouseArea {
        anchors.fill: parent
        onPressed: mouse => root.moved(root.clamp(mouse.x / width))
        onPositionChanged: mouse => { if (pressed) root.moved(root.clamp(mouse.x / width)); }
        onWheel: wheel => root.moved(root.clamp(root.value + (wheel.angleDelta.y > 0 ? 0.05 : -0.05)))
    }
}
