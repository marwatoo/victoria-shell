import QtQuick
import "../core"

// Little animated "music bars". Shown by the bar while a media player is playing (settings popup: Music bar).
MouseArea {
    id: eq

    property int bars: 4
    property real speed: 1
    property bool running: true
    property string mode: "accent"          // accent | light | yellow | rainbow
    property real maxH: 16

    implicitWidth: bars * 5 + 12
    implicitHeight: 28
    hoverEnabled: true

    function colorFor(i) {
        if (mode === "rainbow") return Qt.hsla((i / Math.max(1, bars)) * 0.75, 0.65, 0.65, 1);
        if (mode === "light") return Theme.accentLight;
        if (mode === "yellow") return Theme.yellow;
        return Theme.accent;
    }

    Row {
        anchors.centerIn: parent
        spacing: 2
        Repeater {
            model: eq.bars
            delegate: Item {
                id: slot
                required property int index
                width: 3
                height: eq.maxH
                readonly property real hi: eq.maxH * (0.6 + 0.4 * (((index * 7 + 3) % 5) / 4))
                readonly property real lo: eq.maxH * (0.15 + 0.2 * ((index * 3) % 4) / 3)

                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    radius: 1.5
                    height: slot.lo
                    color: eq.colorFor(slot.index)
                    SequentialAnimation on height {
                        running: eq.running && eq.visible
                        loops: Animation.Infinite
                        NumberAnimation { to: slot.hi; duration: Math.round((240 + slot.index * 53) / eq.speed); easing.type: Easing.InOutSine }
                        NumberAnimation { to: slot.lo; duration: Math.round((300 + slot.index * 41) / eq.speed); easing.type: Easing.InOutSine }
                    }
                }
            }
        }
    }
}
