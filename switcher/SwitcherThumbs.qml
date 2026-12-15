import QtQuick
import Quickshell.Widgets
import "../core"

// Style "thumbnails": a grid of cards, one per stop: big app icon, app name, window title. Selected = accent frame.
// (No window pictures: mango cannot hand them out.)
Item {
    id: st

    required property real maxWidth
    required property real maxHeight
    implicitWidth: panel.width
    implicitHeight: panel.height

    readonly property int pad: 20
    readonly property int gap: 14
    readonly property int n: Math.max(1, Switcher.entries.length)

    // the biggest card width (up to Settings.switcherThumbW) at which every card fits on the screen
    readonly property real cardW: {
        const aw = maxWidth - 2 * pad, ah = maxHeight - 2 * pad;
        for (let w = Settings.switcherThumbW; w > 96; w -= 8) {
            const h = w * 0.78;
            const per = Math.max(1, Math.floor((aw + gap) / (w + gap)));
            if (Math.ceil(n / per) * (h + gap) - gap <= ah) return w;
        }
        return 96;
    }
    readonly property real cardH: cardW * 0.78
    readonly property int perRow: Math.max(1, Math.floor((maxWidth - 2 * pad + gap) / (cardW + gap)))
    readonly property int rows: Math.ceil(n / perRow)

    Rectangle {
        id: panel
        width: Math.min(st.maxWidth, Math.min(st.n, st.perRow) * (st.cardW + st.gap) - st.gap + 2 * st.pad)
        height: st.rows * (st.cardH + st.gap) - st.gap + 2 * st.pad
        radius: Theme.radius + 12
        color: Theme.cardBg
        border.width: 1
        border.color: Theme.cardBorder

        Flow {
            x: st.pad; y: st.pad
            width: panel.width - 2 * st.pad
            spacing: st.gap
            Repeater {
                model: Switcher.entries
                delegate: Rectangle {
                    id: card
                    required property var modelData
                    required property int index
                    readonly property bool sel: index === Switcher.index
                    width: st.cardW; height: st.cardH
                    radius: Theme.radius + 6
                    color: sel ? Theme.selected : (ma.containsMouse ? Theme.hoverBg : Theme.alt)
                    border.width: sel ? 2 : 1
                    border.color: sel ? Theme.accent : Theme.border
                    Behavior on color { ColorAnimation { duration: 90 } }

                    IconImage {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: Math.round(parent.height * 0.12)
                        implicitSize: Math.round(parent.height * 0.46)
                        source: Icons.path(card.modelData.icon, "application-x-executable")
                    }
                    Column {
                        anchors.left: parent.left; anchors.right: parent.right
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 10
                        anchors.leftMargin: 10; anchors.rightMargin: 10
                        spacing: 1
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: card.modelData.name
                            color: card.sel ? Theme.white : Theme.fg
                            font.family: Theme.font; font.pixelSize: Theme.fontSize - 1; font.bold: true
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: card.modelData.title
                            color: Theme.dim
                            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                        }
                    }
                    Rectangle {
                        visible: card.modelData.count > 1
                        anchors.right: parent.right; anchors.top: parent.top
                        anchors.rightMargin: 8; anchors.topMargin: 8
                        width: Math.max(20, cnt.implicitWidth + 10); height: 20; radius: 10
                        color: Theme.accent
                        Text { id: cnt; anchors.centerIn: parent; text: card.modelData.count; color: Theme.accentText; font.family: Theme.font; font.pixelSize: 11; font.bold: true }
                    }
                    MouseArea {
                        id: ma
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPositionChanged: Switcher.select(card.index)
                        onClicked: { Switcher.select(card.index); Switcher.commit(); }
                    }
                }
            }
        }
    }
}
