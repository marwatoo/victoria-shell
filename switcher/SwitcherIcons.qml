import QtQuick
import Quickshell.Widgets
import "../core"

// Style "icons": a bar of app icons, the selected one highlighted, its name and window title underneath.
Item {
    id: st

    required property real maxWidth
    implicitWidth: panel.width
    implicitHeight: panel.height

    readonly property int cell: 88
    readonly property int pad: 18
    readonly property int gap: 10
    readonly property int perRow: Math.max(1, Math.floor((maxWidth - 2 * pad + gap) / (cell + gap)))
    readonly property int rows: Math.max(1, Math.ceil(Switcher.entries.length / perRow))

    Rectangle {
        id: panel
        width: Math.min(st.maxWidth, Switcher.entries.length * (st.cell + st.gap) - st.gap + 2 * st.pad + groups.extra)
        height: st.rows * (st.cell + st.gap) - st.gap + 2 * st.pad + label.height + 8
        radius: Theme.radius + 10
        color: Theme.cardBg
        border.width: 1
        border.color: Theme.cardBorder

        // room added by the gaps between app groups
        QtObject {
            id: groups
            readonly property real extra: {
                let n = 0;
                for (const e of Switcher.entries) if (e.groupStart) n++;
                return n * 14;
            }
        }

        Flow {
            id: flow
            x: st.pad; y: st.pad
            width: panel.width - 2 * st.pad
            spacing: st.gap
            Repeater {
                model: Switcher.entries
                delegate: Item {
                    id: cellItem
                    required property var modelData
                    required property int index
                    readonly property bool sel: index === Switcher.index
                    width: st.cell + (modelData.groupStart ? 14 : 0)
                    height: st.cell

                    Rectangle {
                        x: cellItem.modelData.groupStart ? 14 : 0
                        width: st.cell; height: st.cell
                        radius: Theme.radius + 6
                        color: cellItem.sel ? Theme.selected : (ma.containsMouse ? Theme.hoverBg : "transparent")
                        border.width: cellItem.sel ? 2 : 0
                        border.color: Theme.accent
                        Behavior on color { ColorAnimation { duration: 90 } }

                        IconImage {
                            anchors.centerIn: parent
                            implicitSize: cellItem.sel ? 60 : 54
                            source: Icons.path(cellItem.modelData.icon, "application-x-executable")
                            Behavior on implicitSize { NumberAnimation { duration: 90 } }
                        }
                        // how many windows the app has
                        Rectangle {
                            visible: cellItem.modelData.count > 1
                            anchors.right: parent.right; anchors.top: parent.top
                            anchors.rightMargin: 6; anchors.topMargin: 6
                            width: Math.max(18, badge.implicitWidth + 8); height: 18; radius: 9
                            color: Theme.accent
                            Text {
                                id: badge
                                anchors.centerIn: parent
                                text: cellItem.modelData.count
                                color: Theme.accentText
                                font.family: Theme.font; font.pixelSize: 11; font.bold: true
                            }
                        }
                        MouseArea {
                            id: ma
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPositionChanged: Switcher.select(cellItem.index)
                            onClicked: { Switcher.select(cellItem.index); Switcher.commit(); }
                        }
                    }
                }
            }
        }

        Column {
            id: label
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 12
            width: parent.width - 2 * st.pad
            spacing: 2
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: Switcher.current ? Switcher.current.name : ""
                color: Theme.white
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 1; font.bold: true
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: Switcher.current ? Switcher.current.title : ""
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
            }
        }
    }
}
