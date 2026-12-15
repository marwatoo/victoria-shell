import QtQuick
import QtQuick.Layouts
import "../core"
import "../services"

// Clipboard manager (placed by Panels.qml, shown when Ui.panel === "clip").
Rectangle {
    id: card

    width: 400
    height: col.implicitHeight + 24
    radius: Theme.radius + 2
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    readonly property string needle: search.text.trim().toLowerCase()
    // pinned first, then newest first (Clip.items is already newest first)
    readonly property var shown: {
        const all = Clip.items.filter(i => needle === "" || i.text.toLowerCase().indexOf(needle) >= 0);
        return all.filter(i => i.pinned).concat(all.filter(i => !i.pinned));
    }

    onVisibleChanged: if (visible) { search.text = ""; search.forceActiveFocus(); }

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            Text {
                text: "Clipboard"
                color: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
                Layout.fillWidth: true
                wrapMode: Text.Wrap
            }
            // pause recording (for passwords)
            MouseArea {
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                hoverEnabled: true
                onClicked: Clip.togglePause()
                Rectangle { anchors.fill: parent; radius: Theme.radius
                            color: Clip.paused ? Theme.amber : (parent.containsMouse ? Theme.alt : "transparent") }
                Text { anchors.centerIn: parent
                       text: Clip.paused ? Theme.icEyeOff : Theme.icPause
                       color: Clip.paused ? Theme.accentText : Theme.accentLight
                       font.family: Theme.font; font.pixelSize: Theme.iconSize }
            }
            // clear (pinned entries stay)
            MouseArea {
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                hoverEnabled: true
                onClicked: Clip.clear()
                Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
                Text { anchors.centerIn: parent; text: Theme.icTrashAll; color: Theme.accentLight
                       font.family: Theme.font; font.pixelSize: Theme.iconSize }
            }
        }

        Text {
            visible: Clip.paused
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: "Paused: new copies are not recorded"
            color: Theme.yellow
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }
        Text {
            visible: Clip.error !== ""
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: Clip.error
            color: Theme.yellow
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }

        // search box
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            radius: Theme.radius
            color: Theme.alt
            border.width: 1
            border.color: search.activeFocus ? Theme.accent : Theme.border

            TextInput {
                id: search
                anchors.fill: parent
                anchors.leftMargin: 10; anchors.rightMargin: 10
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.white
                selectionColor: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize
                clip: true
                // Enter = copy the first match
                onAccepted: if (card.shown.length > 0) { Clip.copyItem(card.shown[0]); Ui.close(); }
                // Ctrl+Enter = paste the first match as plain text (Ctrl+Shift+V), Shift+Enter = normal paste (Ctrl+V)
                Keys.onPressed: event => {
                    if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && card.shown.length > 0
                        && (event.modifiers & (Qt.ControlModifier | Qt.ShiftModifier))) {
                        Clip.paste(card.shown[0], (event.modifiers & Qt.ControlModifier) !== 0);
                        event.accepted = true;
                    }
                }
                Text {
                    visible: search.text === ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Search…"
                    color: Theme.dim
                    font: search.font
                }
            }
        }

        Text {
            visible: card.shown.length === 0
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            Layout.topMargin: 8; Layout.bottomMargin: 8
            horizontalAlignment: Text.AlignHCenter
            text: Clip.count === 0 ? "Nothing copied yet" : "No match"
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 440)
            visible: card.shown.length > 0
            clip: true
            spacing: 3
            model: card.shown
            boundsBehavior: Flickable.StopAtBounds

            delegate: MouseArea {
                id: row
                required property var modelData
                width: ListView.view.width
                height: modelData.image ? 66 : Math.max(40, preview.implicitHeight + 14)
                hoverEnabled: true
                onClicked: { Clip.copyItem(modelData); Ui.close(); }

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.radius
                    color: row.containsMouse ? Theme.border : Theme.alt
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10; anchors.rightMargin: 4
                    spacing: 6

                    // picture preview
                    Image {
                        visible: !!row.modelData.image
                        Layout.preferredWidth: visible ? 76 : 0
                        Layout.preferredHeight: 52
                        source: visible ? Store.fileUrl(row.modelData.image) : ""
                        asynchronous: true
                        cache: false
                        fillMode: Image.PreserveAspectFit
                        sourceSize.width: 160
                    }
                    Text {
                        visible: row.modelData.pinned
                        text: Theme.icPin
                        color: Theme.yellow
                        font.family: Theme.font; font.pixelSize: Theme.iconSize - 2
                    }
                    Text {
                        id: preview
                        Layout.fillWidth: true
                        // newlines shown as a return symbol, long clips cut to a preview
                        text: {
                            const t = row.modelData.text.length > 300
                                ? row.modelData.text.slice(0, 300) + "…" : row.modelData.text;
                            return t.trim().replace(/\s*\n\s*/g, " ↵ ");
                        }
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        color: Theme.fg
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
                    }
                    // paste as plain text (Ctrl+Shift+V) into the window you came from
                    MouseArea {
                        Layout.preferredWidth: 24; Layout.preferredHeight: 24
                        hoverEnabled: true
                        onClicked: Clip.paste(row.modelData, true)
                        Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.bg : "transparent" }
                        Text { anchors.centerIn: parent; text: Theme.icPaste; color: Theme.accentLight
                               font.family: Theme.font; font.pixelSize: Theme.iconSize - 2 }
                    }
                    // pin
                    MouseArea {
                        Layout.preferredWidth: 24; Layout.preferredHeight: 24
                        hoverEnabled: true
                        onClicked: Clip.togglePin(row.modelData.text)
                        Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.bg : "transparent" }
                        Text { anchors.centerIn: parent
                               text: row.modelData.pinned ? Theme.icPinOff : Theme.icPin
                               color: Theme.dim
                               font.family: Theme.font; font.pixelSize: Theme.iconSize - 2 }
                    }
                    // delete
                    MouseArea {
                        Layout.preferredWidth: 24; Layout.preferredHeight: 24
                        hoverEnabled: true
                        onClicked: Clip.remove(row.modelData.text)
                        Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.bg : "transparent" }
                        Text { anchors.centerIn: parent; text: Theme.icClose; color: Theme.dim
                               font.family: Theme.font; font.pixelSize: Theme.iconSize - 3 }
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            text: "click: copy  ·  Enter: copy first  ·  Ctrl+Enter: paste first as plain text  ·  Shift+Enter: paste"
            elide: Text.ElideRight
            color: Theme.border
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }
    }
}
