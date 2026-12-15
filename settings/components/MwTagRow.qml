import QtQuick
import QtQuick.Layouts
import "../../core"

// "icon  Tag 3 ........ [icon] [name] (Reset)" - one workspace tag of Settings > Top bar > Workspaces.
MwRow {
    id: row

    property int tag: 0                  // 0..8
    property string iconText: ""
    property string nameText: ""
    signal iconAccepted(string value)
    signal nameAccepted(string value)

    title: "Tag " + (tag + 1)
    icon: Theme.tagIcon(tag)             // live preview of the icon the bar will draw

    component Field: Rectangle {
        id: f
        property string text: ""
        property string placeholder: ""
        property int boxWidth: 100
        signal accepted(string value)

        Layout.preferredWidth: boxWidth
        Layout.preferredHeight: 32
        radius: 9
        color: Theme.field
        border.width: 1
        border.color: input.activeFocus ? Theme.accent : Theme.border

        TextInput {
            id: input
            anchors.fill: parent
            anchors.leftMargin: 10; anchors.rightMargin: 10
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            selectByMouse: true
            text: f.text
            color: Theme.fg
            selectionColor: Theme.accent
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
            onEditingFinished: if (text !== f.text) f.accepted(text)
        }
        Text {
            visible: input.text === "" && !input.activeFocus
            anchors.left: parent.left; anchors.leftMargin: 10
            anchors.right: parent.right; anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: f.placeholder
            elide: Text.ElideRight
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
        }
    }

    Field { boxWidth: 110; text: row.iconText; placeholder: "icon / f0f94"; onAccepted: v => row.iconAccepted(v) }
    Field { boxWidth: 130; text: row.nameText; placeholder: "name"; onAccepted: v => row.nameAccepted(v) }
    MwButton {
        text: "Reset"
        kind: "flat"
        opacity: row.iconText !== "" || row.nameText !== "" ? 1 : 0.35
        enabled: row.iconText !== "" || row.nameText !== ""
        onClicked: { row.iconAccepted(""); row.nameAccepted(""); }
    }
}
