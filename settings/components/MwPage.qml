import QtQuick
import QtQuick.Layouts
import "../../core"

// A scrolling settings page: put MwGroup items inside.
Item {
    id: root

    default property alias content: col.data
    function toTop() { flick.contentY = 0; }

    MwFlick {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: col.implicitHeight + 56
        clip: true

        ColumnLayout {
            id: col
            y: 24
            width: Math.min(flick.width - 56, Marwatu.pageMaxW)
            x: (flick.width - width) / 2
            spacing: 24
        }
    }
    // scroll indicator
    Rectangle {
        visible: flick.contentHeight > flick.height + 1
        anchors.right: parent.right
        anchors.rightMargin: 3
        width: 5; radius: 3
        color: Theme.dim
        opacity: 0.45
        y: flick.height * flick.visibleArea.yPosition
        height: Math.max(28, flick.height * flick.visibleArea.heightRatio)
    }
}
