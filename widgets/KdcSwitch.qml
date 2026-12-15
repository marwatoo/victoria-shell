import QtQuick
import QtQuick.Layouts
import "../core"

// "label  [switch]" - same look as the Wi-Fi radio switch.
MouseArea {
    id: root

    property string label: ""
    property bool checked: false
    signal toggled(bool on)

    Layout.fillWidth: true
    Layout.preferredHeight: 26
    onClicked: root.toggled(!root.checked)

    RowLayout {
        anchors.fill: parent
        spacing: 8
        Rectangle {
            Layout.preferredWidth: 34
            Layout.preferredHeight: 18
            radius: height / 2
            color: root.checked ? Theme.accent : Theme.track
            border.width: 1; border.color: root.checked ? Theme.accent : Theme.knobEdge
            Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Rectangle {
                width: 12; height: 12; radius: 6; color: root.checked ? Theme.accentText : Theme.knobOff
                anchors.verticalCenter: parent.verticalCenter
                x: root.checked ? parent.width - width - 3 : 3
                Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            }
        }
        Text {
            Layout.fillWidth: true
            text: root.label
            elide: Text.ElideRight
            color: root.checked ? Theme.fg : Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 2
        }
    }
}
