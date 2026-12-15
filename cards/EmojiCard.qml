import QtQuick
import QtQuick.Layouts
import "../core"
import "../services"

// Emoji picker (placed by Panels.qml, shown when Ui.panel === "emoji"). Works like emoji_tui.py:
// type to search (always active), arrows move around the grid, Enter picks / unpicks (the picks survive
// new searches), Tab copies the picks (or the highlighted emoji) and closes, Ctrl+Y copies and stays open,
// Ctrl+X clears the picks. Mouse: click = pick, right click = copy and close.
Rectangle {
    id: card

    readonly property int cols: Math.max(4, Config.emojiCols)
    readonly property int cellW: 48
    readonly property int cellH: 46
    readonly property int gridW: cols * cellW

    width: gridW + 24 + 12
    height: col.implicitHeight + 24
    radius: Theme.radius + 4
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    // ---- state
    property var rows: []            // {kind: "hdr"|"row", h, title, count, color | start, count}
    property var rowY: []            // top of each row inside the list
    property var rowOf: []           // emoji index -> row index
    property var items: []           // flat list of the emojis shown
    property int cur: 0
    property int want: 0             // remembered column for up / down
    property var selected: []        // picked characters, in the order they were picked
    readonly property var selSet: { const o = {}; for (const c of selected) o[c] = true; return o; }
    property string msg: ""
    property bool flash: false
    readonly property string query: input.text.trim()
    readonly property var current: (items.length > 0 && cur >= 0 && cur < items.length) ? items[cur] : null

    // the emoji data is only loaded while this card is open (see Emoji.qml)
    property bool held: false
    Component.onDestruction: if (held) Emoji.release()
    onVisibleChanged: {
        if (visible && !held) { held = true; Emoji.acquire(); }
        else if (!visible && held) { held = false; Emoji.release(); }
        if (!visible) return;
        input.text = "";
        selected = [];
        msg = ""; flash = false;
        rebuild();
        Qt.callLater(() => input.forceActiveFocus());
    }
    Connections {
        target: Emoji
        function onAllChanged() { if (card.visible) card.rebuild(); }
    }

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    // ---- layout of the rows
    function rebuild() {
        const q = input.text.trim();
        const secs = q !== "" ? [{ title: "RESULTS", items: Emoji.search(q), kind: "results" }] : Emoji.sections();
        const rs = [], ys = [], ro = [], its = [];
        let y = 0;
        for (let si = 0; si < secs.length; si++) {
            const s = secs[si];
            if (s.items.length === 0) continue;
            const h = ys.length > 0 ? 36 : 28;
            rs.push({ kind: "hdr", h: h, title: s.title, count: s.items.length,
                      color: s.kind === "recent" ? Theme.yellow : (s.kind === "results" ? Theme.accent : Theme.accentLight) });
            ys.push(y); y += h;
            for (let k = 0; k < s.items.length; k += cols) {
                const n = Math.min(cols, s.items.length - k);
                rs.push({ kind: "row", h: cellH, start: its.length, count: n });
                ys.push(y); y += cellH;
                for (let j = 0; j < n; j++) { its.push(s.items[k + j]); ro.push(rs.length - 1); }
            }
        }
        rows = rs; rowY = ys; rowOf = ro; items = its;
        cur = 0; want = 0;
        list.contentY = 0;
    }

    // ---- movement
    function reveal() {
        if (items.length === 0) return;
        const r = rowOf[cur];
        const top = (r > 0 && rows[r - 1].kind === "hdr") ? rowY[r - 1] : rowY[r];
        const bottom = rowY[r] + rows[r].h;
        if (top < list.contentY) list.contentY = top;
        else if (bottom > list.contentY + list.height) list.contentY = bottom - list.height;
    }
    function moveCols(d) {
        if (items.length === 0) return;
        cur = Math.max(0, Math.min(items.length - 1, cur + d));
        want = cur - rows[rowOf[cur]].start;
        reveal();
    }
    function moveRows(n) {
        if (items.length === 0) return;
        let r = rowOf[cur];
        const step = n > 0 ? 1 : -1;
        for (let i = 0; i < Math.abs(n); i++) {
            let nr = r + step;
            while (nr >= 0 && nr < rows.length && rows[nr].kind !== "row") nr += step;
            if (nr < 0 || nr >= rows.length) break;
            r = nr;
        }
        cur = Math.min(rows[r].start + want, rows[r].start + rows[r].count - 1);
        reveal();
    }

    // ---- actions
    function toggle(e) {
        if (!e) return;
        const i = selected.indexOf(e.c);
        if (i >= 0) selected = selected.filter(c => c !== e.c);
        else selected = selected.concat([e.c]);
    }
    function say(t) { msg = t; msgTimer.restart(); }
    function copy(quit) {
        const chars = selected.length > 0 ? selected : (current ? [current.c] : []);
        if (chars.length === 0) { say("nothing to copy"); return; }
        Emoji.remember(chars);
        Emoji.copy(chars.join(""));
        if (quit) { Ui.close(); return; }
        flash = true; flashTimer.restart();
        say("copied " + chars.slice(0, 12).join(" "));
    }
    Timer { id: msgTimer; interval: 4000; onTriggered: card.msg = "" }
    Timer { id: flashTimer; interval: 2000; onTriggered: card.flash = false }

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        // ---- header
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Text {
                text: "🙂  Emoji Picker"
                color: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
                Layout.fillWidth: true
                wrapMode: Text.Wrap
            }
            Rectangle {
                visible: card.flash
                radius: 4; color: Theme.green
                implicitWidth: copiedText.implicitWidth + 12; implicitHeight: copiedText.implicitHeight + 4
                Text { id: copiedText; anchors.centerIn: parent; text: "COPIED"; color: Theme.accentText
                       font.family: Theme.font; font.pixelSize: Theme.fontSize - 3; font.bold: true }
            }
            Rectangle {
                visible: card.selected.length > 0
                radius: 4; color: Theme.accent
                implicitWidth: selText.implicitWidth + 12; implicitHeight: selText.implicitHeight + 4
                Text { id: selText; anchors.centerIn: parent; text: card.selected.length + " SELECTED"; color: Theme.accentText
                       font.family: Theme.font; font.pixelSize: Theme.fontSize - 3; font.bold: true }
            }
        }
        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
            text: card.query !== ""
                  ? card.items.length + (card.items.length === 1 ? " match" : " matches") + " for “" + card.query + "”"
                  : Emoji.all.length + " emojis  ·  just start typing to search"
        }

        // ---- search box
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
                    onTextChanged: if (card.visible) card.rebuild()
                    onAccepted: card.toggle(card.current)

                    Keys.onPressed: event => {
                        const k = event.key;
                        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
                        let used = true;
                        if (k === Qt.Key_Left) card.moveCols(-1);
                        else if (k === Qt.Key_Right) card.moveCols(1);
                        else if (k === Qt.Key_Up) card.moveRows(-1);
                        else if (k === Qt.Key_Down) card.moveRows(1);
                        else if (k === Qt.Key_PageUp) card.moveRows(-Math.max(1, Math.floor(list.height / card.cellH) - 1));
                        else if (k === Qt.Key_PageDown) card.moveRows(Math.max(1, Math.floor(list.height / card.cellH) - 1));
                        else if (k === Qt.Key_Home) card.moveCols(-card.items.length);
                        else if (k === Qt.Key_End) card.moveCols(card.items.length);
                        else if (k === Qt.Key_Tab) card.copy(true);
                        else if (ctrl && k === Qt.Key_Y) card.copy(false);
                        else if (ctrl && k === Qt.Key_X) { card.selected = []; card.say("selection cleared"); }
                        else if (ctrl && k === Qt.Key_U) input.text = "";
                        else if (ctrl && k === Qt.Key_W) input.text = input.text.replace(/\S*\s*$/, "");
                        else if (k === Qt.Key_Escape) { if (input.text !== "") input.text = ""; else Ui.close(); }
                        else used = false;
                        event.accepted = used;
                    }

                    Text {
                        visible: input.text === ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: "smile, heart, cat, flag morocco…"
                        color: Theme.dim
                        font: input.font
                    }
                }
                Text {
                    visible: card.query !== ""
                    text: card.items.length
                    color: Theme.dim
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
                }
            }
        }

        // ---- grid
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 6 * card.cellH + 4

            Text {
                visible: card.items.length === 0
                anchors.left: parent.left; anchors.right: parent.right
                anchors.top: parent.top; anchors.topMargin: 16
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize
                text: Emoji.error !== "" ? Emoji.error
                      : (!Emoji.ready ? "Loading…" : "No emojis match “" + card.query + "”\nTry a shorter word, a synonym, or fewer words.")
            }

            ListView {
                id: list
                anchors.fill: parent
                anchors.rightMargin: 12
                clip: true
                model: card.rows
                boundsBehavior: Flickable.StopAtBounds
                cacheBuffer: 400

                delegate: Item {
                    id: rowItem
                    required property var modelData
                    width: ListView.view.width
                    height: modelData.h

                    // section header
                    Row {
                        visible: rowItem.modelData.kind === "hdr"
                        anchors.left: parent.left; anchors.leftMargin: 4
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                        spacing: 6
                        Text {
                            text: "○ " + rowItem.modelData.title
                            color: rowItem.modelData.color
                            font.family: Theme.font; font.pixelSize: Theme.fontSize - 2; font.bold: true
                        }
                        Text {
                            text: rowItem.modelData.count
                            color: Theme.dim
                            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                        }
                    }

                    // one row of emojis
                    Row {
                        visible: rowItem.modelData.kind === "row"
                        Repeater {
                            model: rowItem.modelData.kind === "row" ? rowItem.modelData.count : 0
                            delegate: MouseArea {
                                id: cell
                                required property int index
                                readonly property int idx: rowItem.modelData.start + index
                                readonly property var e: card.items[idx]
                                readonly property bool isCur: idx === card.cur
                                readonly property bool isSel: e !== undefined && card.selSet[e.c] === true
                                width: card.cellW; height: card.cellH
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: mouse => {
                                    card.cur = idx;
                                    card.want = idx - rowItem.modelData.start;
                                    if (mouse.button === Qt.RightButton) card.copy(true);
                                    else card.toggle(e);
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: 2
                                    radius: Theme.radius
                                    color: cell.isSel ? Theme.green : (cell.isCur || cell.containsMouse ? Theme.alt : "transparent")
                                    border.width: cell.isCur ? 2 : 0
                                    border.color: Theme.accent
                                }
                                Text {
                                    anchors.centerIn: parent
                                    text: cell.e ? cell.e.c : ""
                                    font.family: Config.emojiFont
                                    font.pixelSize: 24
                                    color: Theme.fg
                                }
                            }
                        }
                    }
                }
            }

            // scrollbar
            Rectangle {
                visible: list.contentHeight > list.height
                anchors.right: parent.right
                width: 4; radius: 2
                color: Theme.accent
                height: Math.max(20, list.height * list.height / Math.max(list.contentHeight, 1))
                y: list.contentHeight > list.height
                   ? list.contentY / (list.contentHeight - list.height) * (list.height - height) : 0
            }
        }

        // ---- details of the highlighted emoji
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 52
            spacing: 12
            Text {
                text: card.current ? card.current.c : ""
                font.family: Config.emojiFont; font.pixelSize: 34
                color: Theme.fg
                Layout.preferredWidth: 48
                horizontalAlignment: Text.AlignHCenter
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: card.current ? card.current.n.charAt(0).toUpperCase() + card.current.n.slice(1) : ""
                    color: Theme.white
                    font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true
                }
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: card.current ? Emoji.codepoints(card.current.c) + "  ·  " + card.current.k
                                         + (card.current.v ? "  ·  Emoji " + card.current.v : "") : ""
                    color: Theme.dim
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                }
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    visible: text !== ""
                    text: card.current && card.current.a.length > 0 ? "also " + card.current.a.join(", ") : ""
                    color: Theme.fg
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                }
            }
        }

        // ---- selection tray
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Text {
                text: "▸"
                color: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize
            }
            Text {
                visible: card.selected.length === 0
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: "nothing picked yet  ·  Enter picks, Tab copies the highlighted one"
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
            }
            Text {
                visible: card.selected.length > 0
                text: "picked"
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
            }
            Text {
                visible: card.selected.length > 0
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: card.selected.join(" ")
                font.family: Config.emojiFont; font.pixelSize: 20
                color: Theme.fg
            }
        }

        // ---- toast / key hints
        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: card.msg !== "" ? card.msg
                  : "Enter pick  ·  Tab copy+quit  ·  ^Y copy  ·  ^X clear  ·  Esc back  ·  right click copy+quit"
            color: card.msg !== "" ? Theme.accentLight : Theme.border
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }
    }
}
