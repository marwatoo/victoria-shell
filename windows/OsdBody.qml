import QtQuick
import QtQuick.Layouts
import Quickshell
import "../core"
import "../services"

// The popup of Osd.qml, bottom centre of the focused monitor (one window per monitor, see shell.qml).
// fades + slides instead of popping, the window stays mapped until the fade-out is over,
// the bar glides to the new value, and the window ignores the pointer (clicks go to what is below it).
Item {
    id: win

    required property var screen

    readonly property bool wanted: (Osd.shown || card.opacity > 0.01) && screen.name === Ui.focusedScreen()

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: 280; height: 52
        radius: Theme.radius + 6
        color: Theme.bg
        border.width: 1
        border.color: Theme.border

        opacity: Osd.shown ? 1 : 0
        scale: Osd.shown ? 1 : 0.96
        transform: Translate { y: Osd.shown ? 0 : 8; Behavior on y { NumberAnimation { duration: Osd.shown ? 160 : 260; easing.type: Easing.OutCubic } } }
        Behavior on opacity { NumberAnimation { duration: Osd.shown ? 120 : 260; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Osd.shown ? 160 : 260; easing.type: Easing.OutCubic } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16; anchors.rightMargin: 16
            spacing: 12

            Text {
                text: Osd.icon
                color: Theme.accent
                Layout.preferredWidth: 28
                horizontalAlignment: Text.AlignHCenter
                font.family: Theme.font; font.pixelSize: 24
            }
            Rectangle {
                visible: Osd.bar
                Layout.fillWidth: true
                Layout.preferredHeight: 6
                radius: 3
                color: Theme.border
                Rectangle {
                    width: parent.width * Math.max(0, Math.min(1, Osd.value))
                    height: parent.height
                    radius: 3
                    color: Theme.accent
                    // glides to each new value; quick enough to follow a held key
                    Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                }
            }
            Text {
                Layout.fillWidth: !Osd.bar
                Layout.preferredWidth: Osd.bar ? 44 : -1
                horizontalAlignment: Osd.bar ? Text.AlignRight : Text.AlignLeft
                text: Osd.text
                color: Theme.fg
                font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true
            }
        }
    }
}
