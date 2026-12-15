import QtQuick
import QtQuick.Layouts
import "../../core"

// title ........ value (read only)
MwRow {
    id: row

    property string value: ""
    property color valueColor: Theme.dim

    Text {
        visible: row.value !== ""
        Layout.maximumWidth: 340
        horizontalAlignment: Text.AlignRight
        text: row.value
        elide: Text.ElideMiddle
        color: row.valueColor
        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
    }
}
