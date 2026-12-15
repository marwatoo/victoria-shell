import QtQuick
import QtQuick.Layouts
import "../core"
import "../wm"

// Keyboard layout popup (click on the keyboard module). Layouts come from Config.keyboardLayouts.
// Keys (Panels.qml): up / down select, Enter apply, 1-9 jump. The current layout is marked.
Rectangle {
    id: card

    property int sel: -1
    onVisibleChanged: sel = -1

    readonly property var entries: Config.keyboardLayouts

    function isCurrent(i) { return Wm.kbCode === entries[i].code; }
    function move(d) {
        const n = entries.length;
        if (n === 0) return;
        sel = sel < 0 ? (d > 0 ? 0 : n - 1) : (sel + d + n) % n;
    }
    function press(i) {
        if (i < 0 || i >= entries.length) return;
        Wm.setKeyboard(entries[i].code);
        Ui.close();
    }

    width: 300
    height: col.implicitHeight + 24
    radius: Theme.radius + 2
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 6

        Text {
            text: Theme.icKeyboard + "  Keyboard layout"
            color: Theme.accent
            font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
            Layout.fillWidth: true
            elide: Text.ElideRight
        }

        Repeater {
            model: card.entries
            delegate: MouseArea {
                id: row
                required property var modelData
                required property int index
                readonly property bool cur: card.isCurrent(index)

                Layout.fillWidth: true
                Layout.preferredHeight: 52
                hoverEnabled: true
                onClicked: card.press(index)

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.radius + 2
                    color: row.cur || card.sel === row.index ? Theme.selected : (row.containsMouse ? Theme.hoverBg : "transparent")
                    border.width: card.sel === row.index || row.cur ? 1 : 0
                    border.color: card.sel === row.index ? Theme.accent : Theme.border
                    Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10; anchors.rightMargin: 10
                    spacing: 10

                    // code badge
                    Rectangle {
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 28
                        radius: Theme.radius
                        color: row.cur ? Theme.accent : Theme.track
                        Text {
                            anchors.centerIn: parent
                            text: row.modelData.code
                            color: row.cur ? Theme.accentText : Theme.white
                            font.family: Theme.font; font.pixelSize: Theme.fontSize - 1; font.bold: true
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            Layout.fillWidth: true
                            text: row.modelData.name
                            elide: Text.ElideRight
                            color: row.cur ? Theme.white : Theme.fg
                            font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: row.cur
                        }
                        Text {
                            Layout.fillWidth: true
                            visible: text !== ""
                            text: row.modelData.sample || ""
                            elide: Text.ElideRight
                            color: Theme.dim
                            font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
                        }
                    }
                    Text {
                        visible: row.cur
                        text: Theme.icCheck
                        color: Theme.accent
                        font.family: Theme.font; font.pixelSize: Theme.iconSize
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: "switch anywhere with " + Config.keyboardShortcut + "  ·  keys: ↑↓ select, Enter apply"
            color: Theme.border
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }
    }
}
