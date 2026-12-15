import QtQuick
import "../core"

// Tiny drawing of a tiling layout: one rectangle per window. name = what `setlayout,<name>` takes.
Item {
    id: root

    property string name: ""
    property bool highlight: false
    implicitWidth: 40
    implicitHeight: 26

    // [x, y, w, h] as fractions of the frame; the first one is the "master" / focused window
    function rects(n) {
        switch (n) {
        case "dwindle":  return [[0, 0, 0.5, 1], [0.5, 0, 0.5, 0.5], [0.5, 0.5, 0.25, 0.5], [0.75, 0.5, 0.25, 0.5]];
        case "tile":     return [[0, 0, 0.5, 1], [0.5, 0, 0.5, 1 / 3], [0.5, 1 / 3, 0.5, 1 / 3], [0.5, 2 / 3, 0.5, 1 / 3]];
        case "scroller": return [[0.27, 0, 0.46, 1], [0, 0, 0.23, 1], [0.77, 0, 0.23, 1]];
        case "monocle":  return [[0, 0.2, 1, 0.8], [0, 0, 0.32, 0.14], [0.34, 0, 0.32, 0.14], [0.68, 0, 0.32, 0.14]];
        case "grid":     return [[0, 0, 0.5, 0.5], [0.5, 0, 0.5, 0.5], [0, 0.5, 0.5, 0.5], [0.5, 0.5, 0.5, 0.5]];
        case "deck":     return [[0, 0, 0.5, 1], [0.5, 0, 0.5, 0.64], [0.54, 0.18, 0.46, 0.64], [0.58, 0.36, 0.42, 0.64]];
        case "floating": return [[0.05, 0.1, 0.5, 0.6], [0.35, 0.3, 0.55, 0.6], [0.2, 0.55, 0.4, 0.4]];
        case "spiral":   return [[0, 0, 0.5, 1], [0.5, 0, 0.5, 0.5], [0.75, 0.5, 0.25, 0.5], [0.5, 0.5, 0.25, 0.5]];
        case "i3":       return [[0, 0, 0.5, 1], [0.5, 0, 0.5, 0.5], [0.5, 0.5, 0.5, 0.5]];
        case "bstack":   return [[0, 0, 1, 0.5], [0, 0.5, 1 / 3, 0.5], [1 / 3, 0.5, 1 / 3, 0.5], [2 / 3, 0.5, 1 / 3, 0.5]];
        case "centered": return [[0.25, 0, 0.5, 1], [0, 0, 0.25, 0.5], [0, 0.5, 0.25, 0.5], [0.75, 0, 0.25, 1]];
        default:         return [[0, 0, 1, 1]];
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 3
        color: "transparent"
        border.width: 1
        border.color: root.highlight ? Theme.accent : Theme.border
    }
    Item {
        anchors.fill: parent
        anchors.margins: 3
        Repeater {
            model: root.rects(root.name)
            delegate: Rectangle {
                required property var modelData
                required property int index
                x: Math.round(modelData[0] * parent.width) + 1
                y: Math.round(modelData[1] * parent.height) + 1
                width: Math.max(2, Math.round(modelData[2] * parent.width) - 2)
                height: Math.max(2, Math.round(modelData[3] * parent.height) - 2)
                radius: 1
                color: index === 0 ? (root.highlight ? Theme.accent : Theme.accentLight) : (root.highlight ? Theme.accentLight : Theme.dim)
                opacity: index === 0 ? 1 : 0.75
            }
        }
    }
}
