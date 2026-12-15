import QtQuick
import "../../core"

// On/off switch
MouseArea {
    id: root

    property bool checked: false
    signal toggled(bool value)

    implicitWidth: 44
    implicitHeight: 24
    cursorShape: Qt.PointingHandCursor
    onClicked: root.toggled(!root.checked)

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.checked ? Theme.accent : Theme.track
        border.width: 1
        border.color: root.checked ? Theme.accent : Theme.knobEdge
        Behavior on border.color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Rectangle {
            width: 18; height: 18; radius: 9
            color: root.checked ? Theme.accentText : Theme.knobOff
            Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
            anchors.verticalCenter: parent.verticalCenter
            x: root.checked ? parent.width - width - 3 : 3
            Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        }
    }
}
