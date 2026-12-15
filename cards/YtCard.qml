import QtQuick
import QtQuick.Layouts
import Quickshell
import "../core"
import "../services"

// YouTube picker (shown when Ui.panel === "yt", SUPER+CTRL+v), laid out like the file manager:
//   categories (Clipboard, Firefox, Zen, Brave ...) | links of that category (thumbnail, title, channel) | big preview.
// Enter plays the link in Celluloid (Yt.qml). Data and thumbnails: YtList.qml. Press ? inside for the key list.
Rectangle {
    id: card

    property real availW: 1020      // the screen size (set by Panels.qml)
    property real availH: 760
    width: Math.min(1000, availW - 40)
    height: Math.max(380, Math.min(600, availH - 2 * (Theme.barHeight + 30)))
    radius: Theme.radius + 4
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    readonly property int rowH: 60

    // ------------------------------------------------------------------ state
    property string gname: ""              // chosen category; "" = automatic (the first one that has links: clipboard wins)
    property int cur: 0
    property string filt: ""
    property string mode: ""               // "" | filter
    property bool pendingG: false
    property bool help: false
    property string msg: ""
    property string msgKind: "dim"

    readonly property var groups: YtList.groups
    readonly property int gi: {
        const i = groups.findIndex(g => g.name === gname);
        return i >= 0 ? i : firstNonEmpty(groups);
    }
    readonly property var group: groups.length > 0 ? groups[Math.max(0, Math.min(gi, groups.length - 1))] : null
    readonly property var view: filtered(group, filt)
    readonly property var current: (view.length > 0 && cur >= 0 && cur < view.length) ? view[cur] : null
    readonly property int rowsShown: Math.max(3, Math.floor(listCur.height / rowH))
    readonly property bool noSqlite: Deps.missingOptional.indexOf("sqlite3") >= 0

    function firstNonEmpty(gs) {
        for (let i = 0; i < gs.length; i++) if (gs[i].items.length > 0) return i;
        return 0;
    }
    function filtered(g, f) {
        if (!g) return [];
        const q = f.trim().toLowerCase();
        if (q === "") return g.items;
        return g.items.filter(it => (YtList.titleOf(it) + " " + YtList.channelOf(it) + " " + it.url).toLowerCase().indexOf(q) >= 0);
    }
    function msgColor() {
        return msgKind === "red" ? "#E06C75" : (msgKind === "green" ? "#7FD99A" : (msgKind === "yellow" ? Theme.yellow : Theme.dim));
    }
    function say(t, kind) { msg = t; msgKind = kind || "dim"; }

    onVisibleChanged: {
        YtList.active = visible;
        if (!visible) return;
        gname = ""; cur = 0; filt = ""; mode = ""; help = false; pendingG = false; msg = "";
        inp.text = "";
        YtList.refresh();
        Qt.callLater(() => inp.forceActiveFocus());
    }
    Component.onDestruction: YtList.active = false

    onFiltChanged: cur = 0
    onViewChanged: if (cur >= view.length) cur = Math.max(0, view.length - 1)
    onCurChanged: if (listCur) listCur.positionViewAtIndex(cur, ListView.Contain)

    // ------------------------------------------------------------------ actions
    function move(d) {
        const n = view.length;
        if (n === 0) return;
        cur = Math.max(0, Math.min(n - 1, cur + d));
    }
    function setGroup(i) {
        if (i < 0 || i >= groups.length) return;
        gname = groups[i].name;
        cur = 0;
    }
    function moveGroup(d) {
        const n = groups.length;
        if (n > 0) setGroup((gi + d + n) % n);
    }
    function play(it) {
        if (!it || Ui.panel !== "yt") return;
        Yt.open(it.url, YtList.titleOf(it));
        Ui.close();
    }
    // o = in the browser the link came from (clipboard links: the default browser), O = always the default browser
    function openBrowser(it, useDefault) {
        if (!it) return;
        if (!useDefault && it.src !== "Clipboard") {
            const q = it.src.toLowerCase();
            const b = Browsers.list.find(x => (x.name + " " + x.exec + " " + x.id).toLowerCase().indexOf(q) >= 0);
            if (b) {
                const err = Browsers.launch(b, it.url, false);
                if (err !== "") { say(err, "red"); return; }
                Ui.close();
                return;
            }
        }
        Quickshell.execDetached(["xdg-open", it.url]);
        Ui.close();
    }
    function copyLink(it) {
        if (!it) return;
        Clip.copy(it.url);
        say("copied " + it.url, "green");
    }
    function startFilter() {
        mode = "filter";
        inp.text = filt;
        inp.cursorPosition = inp.text.length;
    }
    function endFilter() { mode = ""; inp.text = ""; }

    // ------------------------------------------------------------------ keys
    function handleKey(event) {
        const k = event.key, t = event.text;
        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
        event.accepted = true;

        if (mode === "filter") {                          // typing the filter: let the TextInput edit
            if (k === Qt.Key_Escape) { filt = ""; endFilter(); }
            else if (k === Qt.Key_Return || k === Qt.Key_Enter) endFilter();
            else if (k === Qt.Key_Down) move(1);
            else if (k === Qt.Key_Up) move(-1);
            else event.accepted = false;
            return;
        }
        if (help) { help = false; return; }
        if (gname === "" && group) gname = group.name;    // the first key press pins the category
        if (pendingG) {
            pendingG = false; say("");
            if (t === "g") cur = 0;
            return;
        }
        say("");

        if (k === Qt.Key_Escape) { if (filt !== "") filt = ""; else Ui.close(); }
        else if (ctrl && k === Qt.Key_D) move(Math.floor(rowsShown / 2));
        else if (ctrl && k === Qt.Key_U) move(-Math.floor(rowsShown / 2));
        else if (ctrl) { /* other ctrl combos: ignore */ }
        else if (k === Qt.Key_Down) move(1);
        else if (k === Qt.Key_Up) move(-1);
        else if (k === Qt.Key_Left || k === Qt.Key_Backtab) moveGroup(-1);
        else if (k === Qt.Key_Right || k === Qt.Key_Tab) moveGroup(1);
        else if (k === Qt.Key_Return || k === Qt.Key_Enter) play(current);
        else if (k === Qt.Key_PageDown) move(rowsShown);
        else if (k === Qt.Key_PageUp) move(-rowsShown);
        else if (k === Qt.Key_Home) cur = 0;
        else if (k === Qt.Key_End) cur = Math.max(0, view.length - 1);
        else if (t === "j") move(1);
        else if (t === "k") move(-1);
        else if (t === "h") moveGroup(-1);
        else if (t === "l") moveGroup(1);
        else if (t === "g") { pendingG = true; say("g-", "yellow"); }
        else if (t === "G") cur = Math.max(0, view.length - 1);
        else if (t === "p") play(current);
        else if (t === "y") copyLink(current);
        else if (t === "o") openBrowser(current, false);
        else if (t === "O") openBrowser(current, true);
        else if (t === "r") { YtList.refresh(); say("reading the histories again…"); }
        else if (t === "/") startFilter();
        else if (t === "q") Ui.close();
        else if (t === "?") help = true;
        else if (t >= "1" && t <= "9") setGroup(parseInt(t) - 1);
    }

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    // ------------------------------------------------------------------ UI
    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 6

        // header
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Text {
                text: Theme.glyph(0xf05c3) + "  YouTube"                    // md-youtube
                color: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
                Layout.fillWidth: true
            }
            Text {
                visible: card.filt !== ""
                text: "/" + card.filt
                color: Theme.accentLight
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
            }
            Text {
                visible: YtList.loading
                text: "reading history…"
                color: Theme.yellow
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
            }
            Text {
                text: "? help"
                color: Theme.border
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
            }
        }

        // three columns: categories | links | preview
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // ---- categories
            ListView {
                id: listCat
                Layout.preferredWidth: (card.width - 24) * 0.19
                Layout.fillHeight: true
                clip: true
                model: card.groups
                boundsBehavior: Flickable.StopAtBounds
                delegate: MouseArea {
                    id: catRow
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    height: 30
                    onClicked: card.setGroup(index)

                    Rectangle {
                        anchors.fill: parent; anchors.margins: 1
                        radius: Theme.radius
                        color: card.gi === catRow.index ? Theme.alt : "transparent"
                        border.width: card.gi === catRow.index ? 1 : 0
                        border.color: Theme.border
                    }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8; anchors.rightMargin: 8
                        spacing: 6
                        Text {
                            text: catRow.modelData.kind === "clip" ? Theme.icClipboard : Theme.glyph(0xf059f)    // md-web
                            color: card.gi === catRow.index ? Theme.accent : Theme.accentLight
                            font.family: Theme.font; font.pixelSize: Theme.iconSize - 2
                        }
                        Text {
                            Layout.fillWidth: true
                            text: catRow.modelData.name
                            elide: Text.ElideRight
                            color: card.gi === catRow.index ? Theme.white : Theme.fg
                            font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                            font.bold: card.gi === catRow.index
                        }
                        Text {
                            text: catRow.modelData.items.length
                            color: Theme.dim
                            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                        }
                    }
                }
            }
            Rectangle { Layout.fillHeight: true; Layout.preferredWidth: 1; color: Theme.border }

            // ---- links of the chosen category
            ListView {
                id: listCur
                Layout.preferredWidth: (card.width - 24) * 0.45
                Layout.fillHeight: true
                clip: true
                model: card.view
                boundsBehavior: Flickable.StopAtBounds
                delegate: MouseArea {
                    id: linkRow
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    height: card.rowH
                    onClicked: card.cur = index
                    onDoubleClicked: { card.cur = index; card.play(modelData); }

                    Rectangle {
                        anchors.fill: parent; anchors.margins: 1
                        radius: Theme.radius
                        color: card.cur === linkRow.index ? Theme.selected : "transparent"
                        border.width: card.cur === linkRow.index ? 1 : 0
                        border.color: Theme.border
                    }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8; anchors.rightMargin: 8
                        spacing: 8

                        // thumbnail (16:9)
                        Rectangle {
                            Layout.preferredWidth: 80; Layout.preferredHeight: 45
                            Layout.alignment: Qt.AlignVCenter
                            radius: 4
                            color: Theme.border
                            clip: true
                            Text {
                                anchors.centerIn: parent
                                visible: !YtList.thumbs[linkRow.modelData.id]
                                text: Theme.icPlay
                                color: Theme.dim
                                font.family: Theme.font; font.pixelSize: Theme.iconSize
                            }
                            Image {
                                anchors.fill: parent
                                source: YtList.thumbUrl(linkRow.modelData.id)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: false
                                sourceSize.width: 160
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 2
                            Text {
                                Layout.fillWidth: true
                                text: YtList.titleOf(linkRow.modelData)
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                                color: card.cur === linkRow.index ? Theme.white : Theme.fg
                                font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
                            }
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: {
                                    const ch = YtList.channelOf(linkRow.modelData);
                                    return (ch !== "" ? ch + "  ·  " : "") + YtList.ago(linkRow.modelData.ts);
                                }
                                color: Theme.dim
                                font.family: Theme.font; font.pixelSize: Theme.fontSize - 4
                            }
                        }
                    }
                }
                Text {
                    visible: card.view.length === 0
                    x: 12; y: 6
                    width: parent.width - 24
                    wrapMode: Text.Wrap
                    text: card.noSqlite && card.group && card.group.kind === "browser" ? "sqlite3 is not installed: browser history is unavailable"
                        : card.filt !== "" ? "no match"
                        : YtList.loading ? "reading history…"
                        : card.group && card.group.kind === "clip" ? "no YouTube link in the clipboard history"
                        : "(empty)"
                    color: Theme.dim
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                }
            }
            Rectangle { Layout.fillHeight: true; Layout.preferredWidth: 1; color: Theme.border }

            // ---- preview
            Item {
                id: pane
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                ColumnLayout {
                    visible: card.current !== null
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.round((pane.width - 20) * 9 / 16)
                        radius: 6
                        color: Theme.border
                        clip: true
                        Text {
                            anchors.centerIn: parent
                            visible: !card.current || !YtList.thumbs[card.current.id]
                            text: Theme.icPlay
                            color: Theme.dim
                            font.family: Theme.font; font.pixelSize: 34
                        }
                        Image {
                            anchors.fill: parent
                            source: card.current ? YtList.thumbUrl(card.current.id) : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                            sourceSize.width: 480
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: card.current ? YtList.titleOf(card.current) : ""
                        wrapMode: Text.Wrap
                        maximumLineCount: 4
                        elide: Text.ElideRight
                        color: Theme.white
                        font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: text !== ""
                        text: card.current ? YtList.channelOf(card.current) : ""
                        elide: Text.ElideRight
                        color: Theme.accentLight
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                    }
                    Text {
                        Layout.fillWidth: true
                        text: card.current ? card.current.src + "  ·  " + YtList.ago(card.current.ts) : ""
                        elide: Text.ElideRight
                        color: Theme.dim
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                    }
                    Text {
                        Layout.fillWidth: true
                        text: card.current ? card.current.url : ""
                        wrapMode: Text.WrapAnywhere
                        maximumLineCount: 3
                        elide: Text.ElideRight
                        color: Theme.border
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 4
                    }
                    Item { Layout.fillHeight: true }
                }
            }
        }

        // status line
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 24
            radius: 4
            color: Theme.alt
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8; anchors.rightMargin: 8
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: card.current ? "Celluloid  ·  " + card.current.src + "  ·  " + YtList.ago(card.current.ts) : ""
                    color: Theme.dim
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                }
                Text {
                    text: (card.group ? card.group.name + "   " : "") + (card.view.length > 0 ? card.cur + 1 : 0) + "/" + card.view.length
                    color: Theme.accentLight
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                }
            }
        }

        // message / filter line
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 24
            spacing: 8
            Rectangle {
                visible: card.mode !== ""
                radius: 4; color: Theme.yellow
                implicitWidth: pl.implicitWidth + 12; implicitHeight: pl.implicitHeight + 4
                Text { id: pl; anchors.centerIn: parent; text: "filter"; color: "#101010"
                       font.family: Theme.font; font.pixelSize: Theme.fontSize - 2; font.bold: true }
            }
            TextInput {
                id: inp
                Layout.fillWidth: card.mode !== ""
                Layout.preferredWidth: card.mode !== "" ? -1 : 0
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.white
                selectionColor: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize
                clip: true
                cursorVisible: card.mode !== ""
                onTextChanged: if (card.mode === "filter") card.filt = text
                Keys.onPressed: event => card.handleKey(event)
            }
            Text {
                visible: card.mode === ""
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: card.msg !== "" ? card.msg : "j/k move · h/l category · Enter play · y copy link · o open in browser · / filter · ? help"
                color: card.msg !== "" ? card.msgColor() : Theme.border
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
            }
        }
    }

    // help overlay
    Rectangle {
        visible: card.help
        anchors.fill: parent
        radius: card.radius
        color: Theme.bg
        MouseArea { anchors.fill: parent; onClicked: card.help = false }
        Column {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 2
            Text { text: "YouTube picker keys"; color: Theme.accent
                   font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true }
            Item { width: 1; height: 6 }
            Repeater {
                model: [
                    ["j k  ↓ ↑", "move in the list"], ["h l  ← →  Tab", "previous / next category (Clipboard, browsers)"],
                    ["1 - 9", "jump to that category"], ["gg  G  Home  End", "top / bottom"], ["Ctrl-d  Ctrl-u", "half page down / up"],
                    ["Enter  p", "play in Celluloid (closes the picker)"], ["y", "copy the link to the clipboard"],
                    ["o  O", "open in the browser it came from / in the default browser"],
                    ["/", "filter (Enter keeps, Esc clears)"], ["r", "read the browser histories again"],
                    ["double click", "play"], ["Esc", "clear the filter, then close"], ["q", "close"]
                ]
                delegate: Row {
                    required property var modelData
                    spacing: 14
                    Text { width: 170; text: parent.modelData[0]; color: Theme.yellow
                           font.family: Theme.font; font.pixelSize: Theme.fontSize - 2; font.bold: true }
                    Text { text: parent.modelData[1]; color: Theme.fg
                           font.family: Theme.font; font.pixelSize: Theme.fontSize - 2 }
                }
            }
        }
    }
}
