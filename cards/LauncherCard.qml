import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../core"
import "../services"

// Application launcher (shown when Ui.panel === "launcher"): type to search, arrows + Enter to start.
// A query starting with ">" runs it as a shell command instead.
Rectangle {
    id: card

    width: 560
    height: col.implicitHeight + 24
    radius: Theme.radius + 4
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    property int sel: 0
    readonly property bool cmdMode: input.text.startsWith(">")
    readonly property bool calcMode: input.text.startsWith("=")
    readonly property string calcResult: calcMode ? Launcher.calc(input.text.slice(1)) : ""
    // unit / currency conversion: "5 km to mi", "100 usd to mad" (also after "=")
    readonly property var conv: cmdMode ? null : Convert.parse(calcMode ? input.text.slice(1) : input.text)
    readonly property bool convOk: conv !== null && conv.ok === true
    // a conversion that cannot be answered yet is only explained after "=" (otherwise it may just be a search)
    readonly property bool convMsg: calcMode && conv !== null && conv.ok === false
    readonly property string webUrl: (cmdMode || calcMode || convOk) ? "" : Launcher.webUrl(input.text)
    readonly property bool special: cmdMode || calcMode
    readonly property var results: special ? [] : Launcher.search(input.text)

    onResultsChanged: sel = 0
    onVisibleChanged: {
        if (!visible) return;
        input.text = "";
        sel = 0;
        Convert.ensureRates();
        Qt.callLater(() => input.forceActiveFocus());
    }

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    function move(d) {
        const n = results.length;
        if (n === 0) return;
        if (Math.abs(d) === 1) sel = (sel + d + n) % n;            // wraps
        else sel = Math.max(0, Math.min(n - 1, sel + d));          // page up / down stops at the ends
        list.positionViewAtIndex(sel, ListView.Contain);
    }
    function accept() {
        if (Ui.panel !== "launcher") return;     // never launch from the hidden card (stale focus)
        if (cmdMode) Launcher.run(input.text.slice(1).trim());
        else if (calcMode) {
            if (convOk) { Clip.copy(conv.copy); Ui.close(); }
            else if (calcResult !== "") { Clip.copy(calcResult); Ui.close(); }
        }
        else if (convOk && results.length === 0) { Clip.copy(conv.copy); Ui.close(); }
        else if (webUrl !== "" && results.length === 0) Launcher.open(webUrl);
        else if (results.length > 0) Launcher.launch(results[sel]);
    }

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        // search box
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 44
            radius: Theme.radius
            color: Theme.alt
            border.width: 1
            border.color: Theme.accent

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12; anchors.rightMargin: 12
                spacing: 10
                Text {
                    text: card.cmdMode ? ">" : Theme.icFind
                    color: Theme.accent
                    font.family: Theme.font; font.pixelSize: Theme.iconSize + 1; font.bold: true
                }
                TextInput {
                    id: input
                    Layout.fillWidth: true
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.white
                    selectionColor: Theme.accent
                    font.family: Theme.font; font.pixelSize: Theme.fontSize + 2
                    clip: true
                    onAccepted: card.accept()

                    Keys.onPressed: event => {
                        const k = event.key;
                        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
                        if (k === Qt.Key_Down || k === Qt.Key_Tab || (ctrl && (k === Qt.Key_N || k === Qt.Key_J))) {
                            card.move(1); event.accepted = true;
                        } else if (k === Qt.Key_Up || k === Qt.Key_Backtab || (ctrl && (k === Qt.Key_P || k === Qt.Key_K))) {
                            card.move(-1); event.accepted = true;
                        } else if (k === Qt.Key_PageDown) {
                            card.move(8); event.accepted = true;
                        } else if (k === Qt.Key_PageUp) {
                            card.move(-8); event.accepted = true;
                        } else if (ctrl && k === Qt.Key_U) {
                            input.text = ""; event.accepted = true;
                        } else if (k === Qt.Key_Escape) {
                            Ui.close(); event.accepted = true;
                        }
                    }

                    Text {
                        visible: input.text === ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Search applications…   (> to run a command)"
                        color: Theme.dim
                        font: input.font
                    }
                }
            }
        }

        // results
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 8 * 48)
            visible: !card.special && card.results.length > 0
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
                onPositionChanged: card.sel = index          // moves, not just "is under the cursor"
                onClicked: Launcher.launch(modelData)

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
                    spacing: 12
                    IconImage {
                        implicitSize: 30
                        source: Launcher.iconFor(row.modelData)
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
                            text: row.modelData.comment || row.modelData.genericName || ""
                            elide: Text.ElideRight
                            color: Theme.dim
                            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                        }
                    }
                }
            }
        }

        Text {
            visible: !card.special && card.results.length === 0 && !card.convOk
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            text: card.webUrl !== "" ? "Enter: search the web" : "No matching application"
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize
        }
        // conversion result (after "=" or typed as is)
        Text {
            visible: card.convOk || card.convMsg
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: card.convOk ? card.conv.text + "     (Enter: copy " + card.conv.copy + ")" : (card.conv ? card.conv.msg : "")
            color: card.convOk ? Theme.yellow : Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
        }
        Text {
            visible: card.calcMode && !card.convOk && !card.convMsg
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: card.calcResult !== "" ? "= " + card.calcResult + "     (Enter: copy)" : "type a calculation or conversion, e.g. =12*(3+4)  or  =5 km to mi"
            color: card.calcResult !== "" ? Theme.yellow : Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
        }
        Text {
            visible: card.cmdMode
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: "Enter: run  " + input.text.slice(1).trim()
            color: Theme.accentLight
            font.family: Theme.font; font.pixelSize: Theme.fontSize
        }

        Text {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: "↑↓ / Tab select  ·  Enter launch  ·  > command  ·  = calculator  ·  5 km to mi / 100 usd to mad: convert  ·  g / yt / w + words: web  ·  Esc"
            color: Theme.border
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }
    }
}
