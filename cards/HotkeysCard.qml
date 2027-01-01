import QtQuick
import QtQuick.Layouts
import Quickshell
import "../core"
import "../wm"

// Cheat sheet of your key bindings (shown when Ui.panel === "hotkeys"): dwm: read from config.h (DwmKeys.qml); mango: from config.conf (MangoHotkeys.qml).
// Type to filter. Up / Down / PgUp / PgDn / Home / End scroll. Esc clears the filter, then closes.
Rectangle {
    id: card

    width: 640
    property real availH: 800       // the screen height (set by Panels.qml)
    height: Math.min(col.implicitHeight + 24, Math.max(320, availH - 2 * (Theme.barHeight + 40)))
    radius: Theme.radius + 4
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    readonly property string needle: input.text.trim().toLowerCase()
    // flat list: section headers + rows
    readonly property var flat: {
        const out = [];
        for (const s of Hotkeys.sections) {
            const rows = needle === "" ? s.rows
                : s.rows.filter(r => (r.caps.join(" ") + " " + r.label + " " + s.title).toLowerCase().indexOf(needle) >= 0);
            if (rows.length === 0) continue;
            out.push({ hdr: true, title: s.title });
            for (const r of rows) out.push({ hdr: false, caps: r.caps, label: r.label });
        }
        return out;
    }
    readonly property int count: flat.filter(r => !r.hdr).length

    onVisibleChanged: {
        if (!visible) return;
        input.text = "";
        Hotkeys.reload();
        list.contentY = 0;
        Qt.callLater(() => input.forceActiveFocus());
    }
    onFlatChanged: list.contentY = 0

    function scrollBy(px) {
        const max = Math.max(0, list.contentHeight - list.height);
        list.contentY = Math.max(0, Math.min(max, list.contentY + px));
    }

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: Theme.icKeyboard + "  Hotkeys"
                color: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
                Layout.fillWidth: true
            }
            Text {
                text: card.count + (card.count === 1 ? " shortcut" : " shortcuts")
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
            }
        }
        Text {
            Layout.fillWidth: true
            elide: Text.ElideMiddle
            text: (Wm.isDwm ? (DwmKeys.path !== "" ? DwmKeys.path : Config.dwmConfigH) : Wm.isLabwc ? LabwcConf.data.dir + "/rc.xml" : Config.mangoConfig).replace(Quickshell.env("HOME"), "~")
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            radius: Theme.radius
            color: Theme.alt
            border.width: 1
            border.color: Theme.accent

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10; anchors.rightMargin: 10
                spacing: 8
                Text {
                    text: Theme.icFind
                    color: Theme.accent
                    font.family: Theme.font; font.pixelSize: Theme.iconSize
                }
                TextInput {
                    id: input
                    Layout.fillWidth: true
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.white
                    selectionColor: Theme.accent
                    font.family: Theme.font; font.pixelSize: Theme.fontSize + 1
                    clip: true

                    Keys.onPressed: event => {
                        const k = event.key;
                        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
                        const page = Math.max(40, list.height - 40);
                        let used = true;
                        if (k === Qt.Key_Down) card.scrollBy(32);
                        else if (k === Qt.Key_Up) card.scrollBy(-32);
                        else if (k === Qt.Key_PageDown) card.scrollBy(page);
                        else if (k === Qt.Key_PageUp) card.scrollBy(-page);
                        else if (k === Qt.Key_Home) list.contentY = 0;
                        else if (k === Qt.Key_End) card.scrollBy(list.contentHeight);
                        else if (ctrl && k === Qt.Key_U) input.text = "";
                        else if (k === Qt.Key_Escape) { if (input.text !== "") input.text = ""; else Ui.close(); }
                        else used = false;
                        event.accepted = used;
                    }

                    Text {
                        visible: input.text === ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Filter: key, app, action…"
                        color: Theme.dim
                        font: input.font
                    }
                }
            }
        }

        Text {
            visible: Hotkeys.missing || (Hotkeys.loaded && card.flat.length === 0)
            Layout.fillWidth: true
            Layout.topMargin: 8; Layout.bottomMargin: 8
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize
            text: Hotkeys.missing ? (Wm.isDwm ? "config.h not found.\nSet Config.dwmConfigH in Config.qml." : Wm.isLabwc ? LabwcConf.data.error : "Config file not found.\nSet Config.mangoConfig in Config.qml.")
                  : (card.needle !== "" ? "Nothing matches “" + card.needle + "”" : "No key bindings found in the config.")
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: Math.min(contentHeight, 520)
            Layout.minimumHeight: 120
            visible: card.flat.length > 0
            clip: true
            spacing: 0
            model: card.flat
            boundsBehavior: Flickable.StopAtBounds

            delegate: Item {
                id: row
                required property var modelData
                width: ListView.view.width
                height: modelData.hdr ? 36 : 30

                // section header
                Text {
                    visible: row.modelData.hdr
                    anchors.left: parent.left; anchors.leftMargin: 4
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                    text: "○ " + (row.modelData.title || "").toUpperCase()
                    color: Theme.accentLight
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 2; font.bold: true
                }

                // key caps + label
                RowLayout {
                    visible: !row.modelData.hdr
                    anchors.fill: parent
                    anchors.leftMargin: 4; anchors.rightMargin: 12
                    spacing: 14
                    Row {
                        Layout.preferredWidth: 270
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 4
                        Repeater {
                            model: row.modelData.hdr ? [] : row.modelData.caps
                            delegate: Row {
                                id: capRow
                                required property string modelData
                                required property int index
                                spacing: 4
                                Text {
                                    visible: capRow.index > 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "+"
                                    color: Theme.border
                                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                                }
                                Rectangle {
                                    readonly property bool last: capRow.index === row.modelData.caps.length - 1
                                    width: capText.implicitWidth + 14
                                    height: 22
                                    radius: 4
                                    color: last ? Theme.accent : Theme.border
                                    Text {
                                        id: capText
                                        anchors.centerIn: parent
                                        text: Hotkeys.capLabel(capRow.modelData)
                                        //color: last ? Theme.accentText : Theme.white
                                        color: Theme.white
                                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 3; font.bold: true
                                    }
                                }
                            }
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: row.modelData.hdr ? "" : row.modelData.label
                        elide: Text.ElideRight
                        color: Theme.fg
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: "type to filter  ·  ↑↓ PgUp PgDn scroll  ·  Esc clear / close"
            color: Theme.border
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }
    }
}
