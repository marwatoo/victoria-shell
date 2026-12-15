import QtQuick
import QtQuick.Layouts
import "../../core"

// Several rows that count as ONE row of a group (a row plus an expanding part below it).
Item {
    id: root

    default property alias rows: inner.data

    Layout.fillWidth: true
    implicitHeight: inner.implicitHeight

    Rectangle {
        visible: root.y > 0.5
        anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
        height: 1
        color: Theme.border
        opacity: 0.7
        z: 2
    }
    ColumnLayout {
        id: inner
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 0
    }
}
