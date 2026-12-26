import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../core"
import "../services"

Rectangle {
    id: win
    color: Theme.bg
    radius: YtSubs.full ? 0 : Theme.radius + 8
    border.width: YtSubs.full ? 0 : 1; border.color: Theme.border
    focus: true
    Keys.onEscapePressed: YtSubs.full ? YtSubs.full = false : playing ? back() : YtSubs.open = false
        Keys.onPressed: e => {
        if (playing && player.item && player.item.key(e.key)) e.accepted = true;
        else if (!YtSubs.full && e.key === Qt.Key_Slash) { field.forceActiveFocus(); field.selectAll(); e.accepted = true; }
        else if (!YtSubs.full && e.matches(StandardKey.Paste)) { field.forceActiveFocus(); field.selectAll(); field.paste(); e.accepted = true; }
    }
    Component.onCompleted: { field.forceActiveFocus(); YtList.active = true; YtList.refresh(); }
    Component.onDestruction: { YtList.active = false; YtSubs.full = false; }

    property string section: "subs"       // subs | channel id | history group name
    property bool playing: false
    property var picked: null

    // the top field: a YouTube link is played, anything else searches the subscriptions
    readonly property string entry: field.text.trim()
    readonly property var link: linkOf(entry)          // { id, url } or null
    readonly property string query: link ? "" : entry.toLowerCase()

    readonly property var channels: query === "" ? YtSubs.channels
        : YtSubs.channels.filter(c => c.name.toLowerCase().indexOf(query) >= 0)
    readonly property var subs: Settings.ytHideShorts ? YtSubs.videos.filter(v => !v.short) : YtSubs.videos
    readonly property var list: {
        if (query !== "")
            return subs.filter(v => (v.title + " " + v.author).toLowerCase().indexOf(query) >= 0);
        if (section === "subs") return subs;
        const g = YtList.groups.find(x => x.name === section);
        if (g) return g.items.map(i => ({ id: i.id, title: YtList.titleOf(i), author: YtList.channelOf(i), date: YtList.ago(i.ts) }));
        return subs.filter(v => v.cid === section);
    }

    function linkOf(t) {
        if (!/^(https?:\/\/)?((www|m|music)\.)?(youtube\.com|youtu\.be)\/\S+$/i.test(t)) return null;
        const m = t.match(/(?:youtu\.be\/|[?&]v=|\/(?:shorts|live|embed)\/)([A-Za-z0-9_-]{11})(?![A-Za-z0-9_-])/);
        if (!m) return null;
        const full = /^https?:/i.test(t) ? t : "https://" + t;
        // keep the address as pasted (start time, ...) when the external players' check (Yt.qml) knows its form
        return { id: m[1], url: Yt.linkRe.test(full) ? full : "https://www.youtube.com/watch?v=" + m[1] };
    }
    function browserIcon(name) {
        const q = name.toLowerCase();
        const b = Browsers.list.find(x => (x.name + " " + x.exec + " " + x.id).toLowerCase().indexOf(q) >= 0);
        return Launcher.iconFor({ icon: b && b.icon !== "" ? b.icon : "web-browser" });
    }
    function url(v) { return v.url || "https://www.youtube.com/watch?v=" + v.id; }
    function internal(v) {
        forceActiveFocus();
        playing = true;
        if (player.item) player.item.load(url(v));
    }
    function open(v) { forceActiveFocus(); ["builtin", "web"].includes(Settings.ytPlayer) ? internal(v) : Yt.open(url(v), v.title); }
    function back() { YtSubs.full = false; if (player.item) player.item.stop(); playing = false; }
    function show(key) { back(); field.text = ""; section = key; forceActiveFocus(); }
    function submit() {
        if (link) open({ id: link.id, url: link.url, title: "" });
        else if (playing) back();               // show what the search found
    }

    // one line of the sidebar: a group header, or an entry with a picture / glyph
    component SideRow: Rectangle {
        id: row
        property string label: ""
        property bool header: false
        property bool expanded: false
        property bool selected: false
        property int glyph: 0
        property string icon: ""             // application icon
        property bool avatar: false          // channel: round picture, first letter until it is there
        property string picture: ""
        property int count: -1
        signal clicked()
        width: parent ? parent.width : 0
        height: header ? 34 : 32
        radius: 8
        color: selected ? Theme.selected : hover.hovered ? Theme.hoverBg : "transparent"
        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: row.clicked() }
        RowLayout {
            anchors.fill: parent; anchors.leftMargin: row.header ? 6 : 14; anchors.rightMargin: 8
            spacing: 8
            Text {
                visible: row.header
                text: String.fromCodePoint(row.expanded ? 0xf0140 : 0xf0142)      // chevron
                color: Theme.dim; font.family: Theme.font; font.pixelSize: Theme.fontSize
            }
            Text {
                visible: row.glyph > 0
                Layout.preferredWidth: 22; horizontalAlignment: Text.AlignHCenter
                text: row.glyph > 0 ? String.fromCodePoint(row.glyph) : ""
                color: Theme.accentLight; font.family: Theme.font; font.pixelSize: Theme.fontSize + 2
            }
            IconImage { visible: row.icon !== ""; implicitSize: 22; source: row.icon }
            ClippingRectangle {
                visible: row.avatar
                implicitWidth: 22; implicitHeight: 22; radius: 11
                color: Theme.border
                Text {
                    anchors.centerIn: parent
                    visible: face.status !== Image.Ready
                    text: row.label.charAt(0).toUpperCase()
                    color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.fontSize - 3; font.bold: true
                }
                Image {
                    id: face
                    anchors.fill: parent
                    source: row.picture !== "" ? "file://" + encodeURI(row.picture) : ""
                    sourceSize.width: 44; sourceSize.height: 44
                    asynchronous: true
                }
            }
            Text {
                Layout.fillWidth: true
                text: row.label; textFormat: Text.PlainText; elide: Text.ElideRight
                color: Theme.fg; font.family: Theme.font
                font.pixelSize: row.header ? Theme.fontSize : Theme.fontSize - 1; font.bold: row.header
            }
            Text {
                visible: row.count >= 0
                text: row.count
                color: Theme.dim; font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent; anchors.margins: 10; spacing: 10

        // ---- search / paste a link
        RowLayout {
            visible: !YtSubs.full
            spacing: 8
            YtButton { visible: win.playing; code: 0xf004d; label: "Back"; onClicked: { win.back(); win.forceActiveFocus(); } }
            Rectangle {
                Layout.fillWidth: true; implicitHeight: 36; radius: 9
                color: Theme.field
                border.width: 1; border.color: field.activeFocus ? Theme.accent : Theme.border
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 8
                    Text {
                        text: String.fromCodePoint(win.link ? 0xf0337 : 0xf0349)      // link / magnifier
                        color: Theme.dim; font.family: Theme.font; font.pixelSize: Theme.fontSize + 2
                    }
                    TextInput {
                        id: field
                        Layout.fillWidth: true; clip: true
                        color: Theme.fg; selectionColor: Theme.accent
                        font.family: Theme.font; font.pixelSize: Theme.fontSize
                        selectByMouse: true
                        onAccepted: win.submit()
                        // Esc empties the field first; when it is empty the window handles it
                        Keys.onEscapePressed: e => { if (text !== "") text = ""; else e.accepted = false; }
                        Text {
                            visible: field.text === ""
                            width: parent.width; elide: Text.ElideRight
                            text: "Search subscriptions or paste a YouTube link"
                            color: Theme.dim; font: field.font
                        }
                    }
                    Text {
                        visible: field.text !== ""
                        text: String.fromCodePoint(0xf0156)
                        color: Theme.dim; font.family: Theme.font; font.pixelSize: Theme.fontSize
                        TapHandler { onTapped: { field.text = ""; field.forceActiveFocus(); } }
                    }
                }
            }
            YtButton { visible: win.link !== null; code: 0xf040a; label: "Play"; onClicked: win.submit() }
            YtButton { code: 0xf0450; onClicked: { YtSubs.run(["feed"]); YtList.refresh(); } }
            YtButton { code: 0xf0156; onClicked: YtSubs.open = false }
        }

        RowLayout {
            spacing: 10

            // ---- sidebar: subscriptions, then browser history
            Flickable {
                visible: !YtSubs.full
                Layout.preferredWidth: 230; Layout.fillHeight: true; clip: true
                contentHeight: side.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                Column {
                    id: side
                    width: parent.width
                    spacing: 2
                    // while searching, the matching channels are always shown
                    readonly property bool subsOpen: Settings.ytSubsOpen || win.query !== ""
                    SideRow {
                        header: true; expanded: side.subsOpen
                        label: "Subscriptions"; count: win.channels.length
                        onClicked: Settings.set("ytSubsOpen", !Settings.ytSubsOpen)
                    }
                    SideRow {
                        visible: side.subsOpen && win.query === ""
                        label: "All videos"; glyph: 0xf05c3
                        selected: win.section === "subs"
                        onClicked: win.show("subs")
                    }
                    Repeater {
                        model: win.channels
                        SideRow {
                            required property var modelData
                            visible: side.subsOpen
                            label: modelData.name
                            avatar: true; picture: YtSubs.avatars[modelData.id] || ""
                            selected: win.query === "" && win.section === modelData.id
                            onClicked: win.show(modelData.id)
                        }
                    }
                    Item {
                        width: parent.width; height: 17
                        Rectangle { anchors.centerIn: parent; width: parent.width - 12; height: 1; color: Theme.border }
                    }
                    SideRow {
                        header: true; expanded: Settings.ytHistoryOpen
                        label: "History"
                        onClicked: Settings.set("ytHistoryOpen", !Settings.ytHistoryOpen)
                    }
                    Repeater {
                        model: YtList.groups
                        SideRow {
                            required property var modelData
                            visible: Settings.ytHistoryOpen
                            label: modelData.name
                            glyph: modelData.kind === "clip" ? Theme.icClipboard.codePointAt(0) : 0
                            icon: modelData.kind === "browser" ? win.browserIcon(modelData.name) : ""
                            count: modelData.items.length
                            selected: win.query === "" && win.section === modelData.name
                            onClicked: win.show(modelData.name)
                        }
                    }
                }
            }
            Rectangle { visible: !YtSubs.full; Layout.fillHeight: true; Layout.preferredWidth: 1; color: Theme.border }

            ColumnLayout {
            Text {
                visible: !YtSubs.full && text !== ""
                Layout.fillWidth: true; elide: Text.ElideRight
                text: YtSubs.busy ? "Loading…" : win.link ? "Press Enter to play this link" : YtSubs.msg
                textFormat: Text.PlainText
                color: Theme.dim; font.family: Theme.font
            }
            Loader {
                id: player
                visible: win.playing; active: true
                Layout.fillWidth: true; Layout.fillHeight: true
                source: "YtPlayer.qml"
                Text { anchors.centerIn: parent; visible: player.status === Loader.Error; color: Theme.red
                    text: "Built-in player needs the QtMultimedia QML module" }
            }
            GridView {
                id: grid
                visible: !win.playing; clip: true
                Layout.fillWidth: true; Layout.fillHeight: true
                readonly property int cols: Math.max(1, Math.floor(width / 240))
                cellWidth: width / cols; cellHeight: cellWidth * 9 / 16 + 62
                model: win.list
                ScrollBar.vertical: ScrollBar {}
                Text {
                    anchors.centerIn: parent
                    width: parent.width - 40; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                    visible: grid.count === 0 && !YtSubs.busy
                    text: win.query !== "" ? "No subscription video or channel title matches this search"
                        : YtSubs.channels.length === 0 && win.section === "subs" ? "Add channels in Settings > YouTube"
                        : "No videos here"
                    textFormat: Text.PlainText
                    color: Theme.dim; font.family: Theme.font; font.pixelSize: Theme.fontSize
                }
                delegate: Item {
                    id: tile
                    required property var modelData
                    width: grid.cellWidth; height: grid.cellHeight
                    Rectangle {
                        anchors.fill: parent; anchors.margins: 5; radius: Theme.radius
                        color: ma.containsMouse ? Theme.hoverBg : Theme.alt
                        Column {
                            anchors.fill: parent; anchors.margins: 6; spacing: 4
                            Image {
                                width: parent.width; height: width * 9 / 16
                                source: "https://i.ytimg.com/vi/" + tile.modelData.id + "/mqdefault.jpg"
                                fillMode: Image.PreserveAspectCrop; clip: true; asynchronous: true
                                Rectangle { anchors.bottom: parent.bottom; height: 4; color: Theme.accent; width: parent.width * YtSubs.fraction(tile.modelData.id) }
                            }
                            Text { width: parent.width; text: tile.modelData.title; textFormat: Text.PlainText
                                wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                                color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.fontSize - 2 }
                            Text { width: parent.width; text: tile.modelData.author + " · " + tile.modelData.date
                                textFormat: Text.PlainText; elide: Text.ElideRight
                                color: Theme.dim; font.family: Theme.font; font.pixelSize: Theme.fontSize - 3 }
                        }
                        MouseArea {
                            id: ma
                            anchors.fill: parent; hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: e => {
                                if (e.button === Qt.RightButton) { win.picked = tile.modelData; menu.popup(); }
                                else win.open(tile.modelData);
                            }
                        }
                    }
                }
            }
        }
        }
    }
    component ThemedItem: MenuItem {
        id: mi
        implicitWidth: 240; implicitHeight: 32
        leftPadding: 10; rightPadding: 10
        contentItem: Text {
            text: mi.text; textFormat: Text.PlainText; elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
            color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
        }
        background: Rectangle { radius: 7; color: mi.highlighted ? Theme.selected : "transparent" }
    }
    Menu {
        id: menu
        padding: 5
        background: Rectangle {
            implicitWidth: 250
            color: Theme.alt; radius: Theme.radius
            border.width: 1; border.color: Theme.border
        }
        ThemedItem { text: "Open"; onTriggered: win.open(win.picked) }
        ThemedItem { text: "Play in built-in player"; onTriggered: win.internal(win.picked) }
        Repeater {
            model: YtSubs.players
            ThemedItem { required property var modelData; text: "Play in " + modelData.name
                onTriggered: Yt.open(win.url(win.picked), win.picked.title, modelData.id) }
        }
        ThemedItem { text: "Copy link"; onTriggered: Quickshell.clipboardText = win.url(win.picked) }
        ThemedItem { text: "Open in browser"; onTriggered: Quickshell.execDetached(["xdg-open", win.url(win.picked)]) }
    }
}
