import QtQuick
import "../core"
import "../services"

// One line of the file manager (a column entry). `current` columns also show the size.
Item {
    id: row

    property var entry: null
    property bool current: false         // the middle column
    property bool atCursor: false
    property bool picked: false          // selected with Space
    property string clipMode: ""         // "copy" | "cut" when this file is on the file clipboard

    height: 26

    readonly property color nameColor: {
        if (!entry) return Theme.fg;
        if (picked) return Theme.yellow;
        if (entry.broken) return "#E06C75";
        if (entry.isDir) return Theme.accentLight;
        if (entry.isLink) return "#56B6C2";
        if (entry.isExe) return "#7FD99A";
        return Theme.fg;
    }

    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: 2; anchors.rightMargin: 2
        radius: 4
        color: row.atCursor ? (row.current ? Theme.accent : Theme.alt) : "transparent"
        opacity: row.atCursor && row.current ? 0.35 : 1
    }
    // marks: selected = yellow bar, copied = green, cut = red
    Rectangle {
        visible: row.picked || row.clipMode !== ""
        width: 3; height: parent.height - 8
        anchors.verticalCenter: parent.verticalCenter
        x: 2
        radius: 1
        color: row.picked ? Theme.yellow : (row.clipMode === "copy" ? "#7FD99A" : "#E06C75")
    }
    Text {
        id: ic
        x: 10
        anchors.verticalCenter: parent.verticalCenter
        text: row.entry ? Files.iconOf(row.entry) : ""
        color: row.nameColor
        font.family: Theme.font; font.pixelSize: Theme.fontSize
    }
    Text {
        id: sz
        visible: row.current && row.entry !== null && !row.entry.isDir
        anchors.right: parent.right; anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: row.entry ? Files.human(row.entry.size) : ""
        color: Theme.dim
        font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
    }
    Text {
        anchors.left: ic.right; anchors.leftMargin: 8
        anchors.right: sz.visible ? sz.left : parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: row.entry ? row.entry.name : ""
        elide: Text.ElideRight
        color: row.nameColor
        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
        font.bold: row.entry !== null && row.entry.isDir
    }
}
