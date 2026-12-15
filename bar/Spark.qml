import QtQuick
import "../core"

// A tiny bar graph of the last samples. values: numbers; scale: the value that fills the height (0 = 1.0, i.e. fractions).
Item {
    id: root

    property var values: []
    property real scale: 1
    property color color: Theme.accent
    property int count: 40

    implicitWidth: 220
    implicitHeight: 34

    Rectangle { anchors.fill: parent; radius: 6; color: Theme.alt }

    Row {
        anchors.fill: parent
        anchors.margins: 3
        spacing: 1
        // newest sample on the right; missing (not yet measured) samples stay empty on the left
        Repeater {
            model: root.count
            delegate: Item {
                required property int index
                readonly property int vi: index - (root.count - root.values.length)
                readonly property real v: vi >= 0 && vi < root.values.length ? root.values[vi] : 0
                width: (parent.width - (root.count - 1)) / root.count
                height: parent.height
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: Math.max(v > 0 ? 1 : 0, parent.height * Math.min(1, v / (root.scale > 0 ? root.scale : 1)))
                    radius: 1
                    color: root.color
                    opacity: 0.9
                }
            }
        }
    }
}
