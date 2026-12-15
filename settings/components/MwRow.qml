import QtQuick
import QtQuick.Layouts
import "../../core"

// One row of a group: icon, title + subtitle on the left, anything you put inside on the right.
Item {
    id: root

    property string title: ""
    property string subtitle: ""
    property string icon: ""
    property bool clickable: false
    property bool chevron: false
    property bool danger: false
    default property alias control: ctrl.data
    signal clicked()

    Layout.fillWidth: true
    implicitHeight: Math.max(Marwatu.rowMinH, textCol.implicitHeight + 22)

    // hover
    Rectangle {
        anchors.fill: parent
        color: Theme.white
        opacity: ma.containsMouse && root.clickable ? 0.05 : 0
        Behavior on opacity { NumberAnimation { duration: 100 } }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        enabled: root.clickable
        hoverEnabled: true
        cursorShape: root.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }
    // line above every row except the first one of its group
    Rectangle {
        visible: root.y > 0.5
        anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
        height: 1
        color: Theme.border
        opacity: 0.7
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Marwatu.pad
        anchors.rightMargin: Marwatu.pad
        spacing: 12

        Text {
            visible: root.icon !== ""
            text: root.icon
            color: root.danger ? Theme.red : Theme.accentLight
            font.family: Theme.font; font.pixelSize: Theme.iconSize + 3
            Layout.alignment: Qt.AlignVCenter
        }
        ColumnLayout {
            id: textCol
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 2
            Text {
                Layout.fillWidth: true
                text: root.title
                elide: Text.ElideRight
                color: root.danger ? Theme.red : Theme.fg
                font.family: Theme.font; font.pixelSize: Theme.fontSize
            }
            Text {
                visible: root.subtitle !== ""
                Layout.fillWidth: true
                text: root.subtitle
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
            }
        }
        RowLayout {
            id: ctrl
            spacing: 8
            Layout.alignment: Qt.AlignVCenter
        }
        Text {
            visible: root.chevron
            text: Theme.icChevR
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.iconSize
        }
    }
}
