import QtQuick
import QtQuick.Layouts
import "../../core"

// title ........ (swatch) #rrggbb
MwRow {
    id: row

    property string value: "#000000"
    signal picked(string hex)

    Rectangle {
        Layout.preferredWidth: 28; Layout.preferredHeight: 28
        radius: 8
        color: row.value
        border.width: 1; border.color: Theme.border
    }
    Rectangle {
        Layout.preferredWidth: 104; Layout.preferredHeight: 32
        radius: 9
        color: Theme.field
        border.width: 1
        border.color: hex.activeFocus ? Theme.accent : Theme.border
        TextInput {
            id: hex
            anchors.fill: parent
            anchors.leftMargin: 10; anchors.rightMargin: 10
            verticalAlignment: TextInput.AlignVCenter
            selectByMouse: true
            maximumLength: 7
            text: row.value
            color: Theme.fg
            selectionColor: Theme.accent
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
            onEditingFinished: {
                const t = text.trim().replace("#", "");
                if (/^[0-9a-fA-F]{6}$/.test(t)) row.picked("#" + t.toLowerCase());
                else text = row.value;
            }
        }
    }
}
