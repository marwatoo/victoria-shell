import QtQuick
import QtQuick.Layouts
import Quickshell
import "../core"
import "../services"

// YouTube downloader + converter popup (shown when Ui.panel === "ytdl"), the GTK yt.py as a bar panel.
// Fields: link | format | folder | file name. Enter starts, Esc closes (a running job carries on in the background:
// YtDl.qml owns it and sends a notification at the end). The keys are listed in the footer.
Rectangle {
    id: card

    property real availW: 1020      // the screen size (set by Panels.qml)
    property real availH: 760
    width: Math.min(580, availW - 40)
    height: col.implicitHeight + 28
    radius: Theme.radius + 4
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    // 0 = link, 1 = format, 2 = folder, 3 = file name
    property int fi: 0
    readonly property var fieldItems: [urlIn, fmtSink, folderIn, nameIn]
    readonly property bool busy: YtDl.busy

    function focusField(i) {
        fi = (i + 4) % 4;
        card.fieldItems[fi].forceActiveFocus();
    }
    function cycleFormat(d) {
        const n = YtDl.formats.length;
        YtDl.fmtIndex = (YtDl.fmtIndex + d + n) % n;
    }
    // newest YouTube link in the bar's clipboard history
    function pasteLink() {
        for (const c of Clip.items) {
            const m = c.text.match(YtList.linkRe);
            if (m) { YtDl.url = m[0].replace(/[).,;!?]+$/, ""); urlIn.text = YtDl.url; YtDl.message = ""; return true; }
        }
        YtDl.say("no YouTube link in the clipboard history", true);
        return false;
    }

    onVisibleChanged: {
        if (!visible) return;
        urlIn.text = YtDl.url;
        folderIn.text = YtDl.folder;
        nameIn.text = YtDl.name;
        // a link in the clipboard history is filled in for you (only when no job is running and the field is empty)
        if (!YtDl.busy && YtDl.url === "") pasteLinkQuiet();
        Qt.callLater(() => card.focusField(0));
    }
    function pasteLinkQuiet() {
        for (const c of Clip.items) {
            const m = c.text.match(YtList.linkRe);
            if (m) { YtDl.url = m[0].replace(/[).,;!?]+$/, ""); urlIn.text = YtDl.url; return; }
        }
    }

    function handleKey(event) {
        const k = event.key, t = event.text;
        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;

        if (k === Qt.Key_Escape) { Ui.close(); event.accepted = true; return; }
        if (k === Qt.Key_Return || k === Qt.Key_Enter) { YtDl.start(); event.accepted = true; return; }
        if (k === Qt.Key_Tab || k === Qt.Key_Down) { focusField(fi + 1); event.accepted = true; return; }
        if (k === Qt.Key_Backtab || k === Qt.Key_Up) { focusField(fi - 1); event.accepted = true; return; }
        if (ctrl && k === Qt.Key_K) { YtDl.cancel(); event.accepted = true; return; }
        if (ctrl && k === Qt.Key_O) { YtDl.reveal(); event.accepted = true; return; }
        if (ctrl && k === Qt.Key_L) { if (!busy) { pasteLink(); focusField(0); } event.accepted = true; return; }

        if (fi === 1) {                                   // the format row has no text: arrows / vim keys / digits
            event.accepted = true;
            if (k === Qt.Key_Left || t === "h") cycleFormat(-1);
            else if (k === Qt.Key_Right || t === "l" || k === Qt.Key_Space) cycleFormat(1);
            else if (t >= "1" && t <= String(YtDl.formats.length)) YtDl.fmtIndex = parseInt(t) - 1;
            else if (t === "j") focusField(2);
            else if (t === "k") focusField(0);
            else if (t === "q") Ui.close();
            else event.accepted = false;
            return;
        }
        event.accepted = false;                           // text fields: the TextInput edits
    }

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    // one label + value row of the form
    component FieldFrame: Rectangle {
        property int idx: 0
        property string label: ""
        default property alias content: slot.data
        Layout.fillWidth: true
        Layout.preferredHeight: 44
        radius: Theme.radius
        color: Theme.alt
        border.width: 1
        border.color: card.fi === idx ? Theme.accent : Theme.border
        MouseArea {
            anchors.fill: parent
            onClicked: card.focusField(idx)
        }
        Text {
            x: 10; y: 4
            text: label
            color: card.fi === idx ? Theme.accentLight : Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 5
        }
        Item {
            id: slot
            anchors.fill: parent
            anchors.leftMargin: 10; anchors.rightMargin: 10
            anchors.topMargin: 18; anchors.bottomMargin: 3
        }
    }

    // one progress row (download / convert)
    component ProgressRow: Rectangle {
        property string title: ""
        property string status: ""
        property real frac: 0
        Layout.fillWidth: true
        Layout.preferredHeight: 46
        radius: Theme.radius
        color: Theme.alt
        Column {
            anchors.left: parent.left; anchors.leftMargin: 10
            anchors.right: bar.left; anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1
            Text { text: title; color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.fontSize - 1 }
            Text {
                width: parent.width
                text: status
                elide: Text.ElideRight
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 4
            }
        }
        Rectangle {
            id: bar
            anchors.right: parent.right; anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(200, parent.width * 0.4); height: 18
            radius: 9
            color: Theme.border
            clip: true
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, frac)); height: parent.height
                radius: 9
                color: frac >= 1 ? Theme.green : Theme.accent
                Behavior on width { NumberAnimation { duration: 120 } }
            }
            Text {
                anchors.centerIn: parent
                text: Math.round(frac * 100) + "%"
                color: Theme.white
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 5; font.bold: true
            }
        }
    }

    component PillButton: Rectangle {
        id: pb
        property string label: ""
        property bool primary: false
        signal clicked()
        implicitWidth: lt.implicitWidth + 28
        implicitHeight: 32
        radius: 16
        opacity: enabled ? 1 : 0.4
        color: primary ? Theme.accent : (ma.containsMouse && enabled ? Theme.border : Theme.alt)
        border.width: primary ? 0 : 1
        border.color: Theme.border
        Text {
            id: lt
            anchors.centerIn: parent
            text: pb.label
            color: pb.primary ? Theme.accentText : Theme.white
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 2; font.bold: pb.primary
        }
        MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; enabled: pb.enabled; onClicked: pb.clicked() }
    }

    ColumnLayout {
        id: col
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
        anchors.margins: 14
        spacing: 8

        // header
        RowLayout {
            Layout.fillWidth: true
            Text {
                text: Theme.glyph(0xf01da) + "  YouTube download"          // md-download
                color: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
                Layout.fillWidth: true
            }
            Text {
                text: "yt-dlp + ffmpeg"
                color: Theme.border
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
            }
        }

        // ---- source
        FieldFrame {
            idx: 0; label: "YouTube link"
            TextInput {
                id: urlIn
                anchors.fill: parent
                verticalAlignment: TextInput.AlignVCenter
                readOnly: card.busy
                clip: true
                color: Theme.white
                selectionColor: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                onTextChanged: YtDl.url = text
                Keys.onPressed: event => card.handleKey(event)
                Text {
                    visible: urlIn.text === ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: "paste a link  (Ctrl+L = newest one from the clipboard history)"
                    color: Theme.border
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
                }
            }
        }

        // ---- output
        FieldFrame {
            idx: 1; label: "Output format   ( ← → / 1-" + YtDl.formats.length + " )"
            Item {
                id: fmtSink
                anchors.fill: parent
                Keys.onPressed: event => card.handleKey(event)
                RowLayout {
                    anchors.fill: parent
                    spacing: 8
                    Text {
                        text: Theme.icChevL
                        color: Theme.dim
                        font.family: Theme.font; font.pixelSize: Theme.iconSize
                        MouseArea { anchors.fill: parent; enabled: !card.busy; onClicked: { card.focusField(1); card.cycleFormat(-1); } }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: YtDl.formats[YtDl.fmtIndex].label
                        color: Theme.white
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                    }
                    Text {
                        text: Theme.icChevR
                        color: Theme.dim
                        font.family: Theme.font; font.pixelSize: Theme.iconSize
                        MouseArea { anchors.fill: parent; enabled: !card.busy; onClicked: { card.focusField(1); card.cycleFormat(1); } }
                    }
                }
            }
        }
        FieldFrame {
            idx: 2; label: "Save to folder"
            TextInput {
                id: folderIn
                anchors.fill: parent
                verticalAlignment: TextInput.AlignVCenter
                readOnly: card.busy
                clip: true
                color: Theme.white
                selectionColor: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                onTextChanged: YtDl.folder = text
                Keys.onPressed: event => card.handleKey(event)
            }
        }
        FieldFrame {
            idx: 3; label: "File name (optional, without extension)"
            TextInput {
                id: nameIn
                anchors.fill: parent
                verticalAlignment: TextInput.AlignVCenter
                readOnly: card.busy
                clip: true
                color: Theme.white
                selectionColor: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                onTextChanged: YtDl.name = text
                Keys.onPressed: event => card.handleKey(event)
            }
        }

        // ---- progress
        ProgressRow { title: "1. Download"; status: YtDl.dlStatus; frac: YtDl.dlFrac }
        ProgressRow { title: "2. Convert";  status: YtDl.cvStatus; frac: YtDl.cvFrac }

        // ---- result line
        Text {
            Layout.fillWidth: true
            visible: YtDl.message !== ""
            text: YtDl.message
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
            color: YtDl.messageIsError ? "#E06C75" : "#7FD99A"
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
        }

        // ---- buttons
        RowLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignHCenter
            spacing: 10
            Item { Layout.fillWidth: true }
            PillButton { label: "Download & Convert"; primary: true; enabled: !card.busy; onClicked: YtDl.start() }
            PillButton { label: "Cancel"; enabled: card.busy; onClicked: YtDl.cancel() }
            PillButton { label: "Show in Files"; visible: YtDl.lastOutput !== ""; onClicked: YtDl.reveal() }
            Item { Layout.fillWidth: true }
        }

        // ---- footer
        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            text: "Tab / ↑↓ field · Enter start · Ctrl+K cancel · Ctrl+O show file · Esc close (a running job continues)"
            color: Theme.border
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 4
        }
    }
}
