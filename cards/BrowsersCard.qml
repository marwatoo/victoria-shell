import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../core"
import "../services"

// Web browser launcher (shown when Ui.panel === "browsers"), like browsers.py.
// Type to filter. Type or paste an address (example.com, https://...) to open it in the browser you pick.
// Enter = launch, Ctrl+P = private window, Ctrl+D = make default, Alt+1..9 = launch that row, Esc = close.
Rectangle {
    id: card

    width: 560
    height: col.implicitHeight + 24
    radius: Theme.radius + 4
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    property int sel: 0
    property string msg: ""
    property string msgKind: "dim"
    readonly property string text: input.text
    readonly property bool urlMode: Browsers.looksUrl(text)
    readonly property string url: urlMode ? text.trim() : ""
    readonly property var results: {
        const all = Browsers.list;
        const q = urlMode ? "" : text.trim().toLowerCase();
        if (q === "") return all;
        return all.filter(b => (b.name + " " + b.comment + " " + b.exec).toLowerCase().indexOf(q) >= 0);
    }
    readonly property var current: (results.length > 0 && sel >= 0 && sel < results.length) ? results[sel] : null

    onResultsChanged: sel = Math.max(0, Math.min(sel, results.length - 1))
    onVisibleChanged: {
        if (!visible) return;
        Browsers.refresh();
        input.text = Browsers.pendingUrl;
        Browsers.pendingUrl = "";
        sel = 0; msg = "";
        Qt.callLater(() => input.forceActiveFocus());
    }

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    function say(t, kind) { msg = t; msgKind = kind || "dim"; msgTimer.restart(); }
    Timer { id: msgTimer; interval: 5000; onTriggered: card.msg = "" }

    function move(d) {
        const n = results.length;
        if (n === 0) return;
        if (Math.abs(d) === 1) sel = (sel + d + n) % n;
        else sel = Math.max(0, Math.min(n - 1, sel + d));
        list.positionViewAtIndex(sel, ListView.Contain);
    }
    function launch(b, priv) {
        if (Ui.panel !== "browsers" || !b) return;
        const err = Browsers.launch(b, url, priv);
        if (err !== "") { say(err, "red"); return; }
        Ui.close();
    }

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: Theme.glyph(0xf059f) + "  Web Browsers"      // md-web
                color: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
                Layout.fillWidth: true
                wrapMode: Text.Wrap
            }
            Text {
                text: Browsers.list.length + (Browsers.list.length === 1 ? " browser" : " browsers") + " found"
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
            }
        }

        // search / address box
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            radius: Theme.radius
            color: Theme.alt
            border.width: 1
            border.color: Theme.accent

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12; anchors.rightMargin: 12
                spacing: 10
                Text {
                    text: card.urlMode ? Theme.icLink : Theme.icFind
                    color: Theme.accent
                    font.family: Theme.font; font.pixelSize: Theme.iconSize
                }
                TextInput {
                    id: input
                    Layout.fillWidth: true
                    verticalAlignment: TextInput.AlignVCenter
                    color: card.urlMode ? Theme.yellow : Theme.white
                    selectionColor: Theme.accent
                    font.family: Theme.font; font.pixelSize: Theme.fontSize + 1
                    clip: true
                    onAccepted: card.launch(card.current, false)

                    Keys.onPressed: event => {
                        const k = event.key;
                        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
                        const alt = (event.modifiers & Qt.AltModifier) !== 0;
                        let used = true;
                        if (k === Qt.Key_Down || k === Qt.Key_Tab) card.move(1);
                        else if (k === Qt.Key_Up || k === Qt.Key_Backtab) card.move(-1);
                        else if (k === Qt.Key_PageDown) card.move(8);
                        else if (k === Qt.Key_PageUp) card.move(-8);
                        else if (ctrl && k === Qt.Key_P) card.launch(card.current, true);
                        else if (ctrl && k === Qt.Key_D) { if (card.current) { Browsers.setDefault(card.current); card.say("setting default…", "dim"); } }
                        else if (ctrl && k === Qt.Key_U) input.text = "";
                        else if (alt && k >= Qt.Key_1 && k <= Qt.Key_9) {
                            const i = k - Qt.Key_1;
                            if (i < card.results.length) { card.sel = i; card.launch(card.results[i], false); }
                        }
                        else if (k === Qt.Key_Escape) { if (input.text !== "") input.text = ""; else Ui.close(); }
                        else used = false;
                        event.accepted = used;
                    }

                    Text {
                        visible: input.text === ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Filter browsers…   (or type an address to open)"
                        color: Theme.dim
                        font: input.font
                    }
                }
            }
        }

        Text {
            visible: card.urlMode
            Layout.fillWidth: true
            elide: Text.ElideMiddle
            text: "open  " + Browsers.normaliseUrl(card.url)
            color: Theme.yellow
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
        }

        // results
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 7 * 48)
            visible: card.results.length > 0
            clip: true
            spacing: 0
            model: card.results
            currentIndex: card.sel
            boundsBehavior: Flickable.StopAtBounds

            delegate: MouseArea {
                id: row
                required property var modelData
                required property int index
                width: ListView.view.width
                height: 48
                hoverEnabled: true
                onPositionChanged: card.sel = index
                onClicked: card.launch(modelData, false)

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.radius
                    color: card.sel === row.index ? Theme.selected : "transparent"
                    border.width: card.sel === row.index ? 1 : 0
                    border.color: Theme.border
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10; anchors.rightMargin: 10
                    spacing: 10
                    Text {
                        Layout.preferredWidth: 14
                        text: row.index < 9 ? (row.index + 1) : ""
                        color: Theme.border
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
                    }
                    IconImage {
                        implicitSize: 30
                        source: Launcher.iconFor({ icon: row.modelData.icon !== "" ? row.modelData.icon : "web-browser" })
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            Layout.fillWidth: true
                            text: row.modelData.name
                            elide: Text.ElideRight
                            color: card.sel === row.index ? Theme.white : Theme.fg
                            font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true
                        }
                        Text {
                            Layout.fillWidth: true
                            visible: text !== ""
                            text: row.modelData.comment
                            elide: Text.ElideRight
                            color: Theme.dim
                            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                        }
                    }
                    // tags
                    Repeater {
                        model: {
                            const t = [];
                            if (row.modelData.isDefault) t.push({ t: "default", c: Theme.accentLight });
                            if (row.index === 0 && row.modelData.last > 0) t.push({ t: "last used", c: Theme.yellow });
                            if (row.modelData.privateExec !== "") t.push({ t: "private", c: Theme.dim });
                            if (row.modelData.terminal) t.push({ t: "terminal", c: Theme.dim });
                            return t;
                        }
                        delegate: Text {
                            required property var modelData
                            text: modelData.t
                            color: modelData.c
                            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                        }
                    }
                }
            }
        }

        Text {
            visible: card.results.length === 0
            Layout.fillWidth: true
            Layout.topMargin: 8; Layout.bottomMargin: 8
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: Browsers.list.length === 0 ? "No web browsers found.\nInstall one, or add its binary name to Browsers.known." : "No matching browser"
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize
        }

        // the command that Enter would run
        Text {
            visible: card.current !== null
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: card.current ? "$ " + Browsers.command(card.current, card.url, false).join(" ") : ""
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }
        Text {
            visible: text !== ""
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: card.msg !== "" ? card.msg : Browsers.status
            color: card.msgKind === "red" ? Theme.yellow : Theme.accentLight
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }
        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: "↑↓ select  ·  Enter launch  ·  ^P private  ·  ^D make default  ·  Alt+1-9  ·  Esc"
            color: Theme.border
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }
    }
}
