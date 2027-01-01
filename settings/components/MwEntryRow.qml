import QtQuick
import QtQuick.Layouts
import "../../core"

// title ........ [text field]       accepted(value) on Enter (and when the field loses focus, unless commitOnFocusOut is false)
MwRow {
    id: row

    property string text: ""
    property string placeholder: ""
    property int fieldWidth: 240
    property bool password: false
    property bool commitOnFocusOut: true
    property bool autoFocus: false
    signal accepted(string value)
    signal edited(string value)          // on every keystroke

    function focusField() { input.forceActiveFocus(); }
    function clear() { input.text = ""; }
    onVisibleChanged: if (visible && autoFocus) Qt.callLater(row.focusField)

    Rectangle {
        Layout.preferredWidth: row.fieldWidth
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
            echoMode: row.password ? TextInput.Password : TextInput.Normal
            text: row.text
            color: Theme.fg
            selectionColor: Theme.accent
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
            onTextEdited: row.edited(text)
            onAccepted: if (!row.commitOnFocusOut) row.accepted(text)
            onEditingFinished: if (row.commitOnFocusOut && text !== row.text) row.accepted(text)
        }
        Text {
            visible: input.text === "" && !input.activeFocus
            anchors.left: parent.left; anchors.leftMargin: 10
            anchors.right: parent.right; anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: row.placeholder
            elide: Text.ElideRight
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
        }
    }
}
