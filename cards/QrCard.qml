import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../core"
import "../services"
import "../settings/components"
import "../widgets"

// QR code generator popup (placed by Panels.qml when Ui.panel === "qr"; bar module "qr", or  qs ipc call panel toggle qr).
//   Text tab:  anything you type or paste (a link, a note, a phone number...).
//   Wi-Fi tab: pick a saved network (the password is read from NetworkManager) or type a name and a password by hand.
//              A phone camera then joins the network with one tap.
// Nothing is stored: close the popup and the text, the password and the picture are gone.
Rectangle {
    id: card

    width: 380
    height: col.implicitHeight + 24
    radius: Theme.radius + 2
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    clip: true                           // nothing may draw outside the card
    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    // ---------------------------------------------------------------- state
    property string mode: "text"             // text | wifi
    property string textIn: ""
    property string ssid: ""
    property string pass: ""
    property string secType: "WPA"           // WPA | SAE | WEP | nopass
    property bool hidden: false
    property bool blocked: false             // a network type that cannot be shared (enterprise)
    property string chosen: ""               // uuid of the saved network picked in the list
    property string note: ""                 // a problem with the picked network
    property string status: ""               // result of the last button
    property bool wantSelect: false
    property string wantKey: ""

    readonly property bool isWifi: mode === "wifi"
    readonly property bool sensitive: isWifi && secType !== "nopass" && pass !== ""
    readonly property string rawPayload: isWifi ? (ssid !== "" && !blocked ? Qr.wifi(ssid, pass, secType, hidden) : "") : textIn
    // the code is drawn a moment after you stop typing
    property string payload: ""
    onRawPayloadChanged: debounce.restart()
    Timer { id: debounce; interval: 120; onTriggered: card.payload = card.rawPayload }

    onModeChanged: {
        Qr.lastMode = mode;
        status = "";
        if (mode === "wifi" && ssid === "" && chosen === "") { wantKey = ""; wantSelect = true; if (Qr.saved.length > 0) selectWanted(); }
        Qt.callLater(focusFirst);
    }
    function focusFirst() {
        if (!isWifi) edit.forceActiveFocus();
        else if (ssid === "" && chosen === "") ssidField.focusField();
        else if (pass === "" && secType !== "nopass") passField.focusField();
    }
    onVisibleChanged: if (visible) Qt.callLater(focusFirst)

    // ---------------------------------------------------------------- opening
    Component.onCompleted: {
        Qr.refreshSaved();
        if (Qr.presetMode !== "") { applyPreset(); return; }
        mode = Qr.lastMode;
        if (mode === "wifi") { wantKey = ""; wantSelect = true; }
    }
    function applyPreset() {
        const m = Qr.presetMode;
        Qr.presetMode = "";
        status = "";
        if (m === "text") { mode = "text"; edit.text = Qr.presetText; payload = edit.text; }
        else if (m === "clipboard") { mode = "text"; Qr.readClipboard(); }
        else if (m === "wifi") {
            mode = "wifi";
            wantKey = Qr.presetNet;
            wantSelect = true;
            if (Qr.saved.length > 0) selectWanted();
        }
    }
    Connections {
        target: Qr
        function onPresetSeqChanged() { card.applyPreset(); }
        function onSavedChanged() { if (card.wantSelect) card.selectWanted(); }
        function onClipboardText(t) { if (card.mode === "text") { edit.text = t; card.payload = t; } }
        function onLoaded(info) {
            if (info.uuid !== card.chosen) return;
            if (info.ssid !== "") card.ssid = info.ssid;
            card.hidden = info.hidden;
            card.blocked = info.type === "eap";
            card.secType = (info.type === "eap" || info.type === "") ? "WPA" : info.type;
            card.pass = info.pass;
            card.note = info.note;
            card.payload = card.rawPayload;
        }
    }

    // the network named by the preset, or the one in use
    function selectWanted() {
        wantSelect = false;
        const want = wantKey !== "" ? wantKey : (Net.kind === "wifi" ? Net.name : "");
        const hit = want === "" ? null : Qr.saved.find(n => n.uuid === want || n.name === want);
        if (hit) pickNetwork(hit);
        else if (want !== "") {
            chosen = ""; ssid = want; pass = ""; secType = "WPA"; blocked = false;
            note = "Not a saved network here: type its password.";
        }
        Qt.callLater(focusFirst);
    }
    function pickNetwork(n) {
        chosen = n.uuid;
        ssid = n.name;
        pass = "";
        blocked = false;
        note = "Reading the network…";
        status = "";
        Qr.loadNetwork(n.uuid);
    }

    // ---------------------------------------------------------------- buttons
    function copyImage() {
        qr.save(Qr.imageTmp, 4, good => {
            if (good) { Qr.copyImageFile(card.sensitive); card.status = "Picture copied"; }
            else card.status = "Could not make the picture";
        });
    }
    function copyPayload() {
        Qr.copyText(card.payload, card.sensitive);
        status = "Text copied";
    }
    property string savePath: ""
    function savePng() {
        const dir = Quickshell.env("HOME") + "/Pictures";
        savePath = dir + "/qr-" + Qt.formatDateTime(new Date(), "yyyyMMdd-HHmmss") + ".png";
        mkdir.command = ["mkdir", "-p", dir];
        mkdir.running = true;
    }
    Process {
        id: mkdir
        onExited: qr.save(card.savePath, 4, good => {
            card.status = good ? "Saved " + card.savePath.replace(Quickshell.env("HOME"), "~") : "Could not save the picture";
            if (good) Quickshell.execDetached(["notify-send", "-a", "victoria-shell", "QR code saved", card.savePath]);
        })
    }

    // ---------------------------------------------------------------- small controls
    component Seg: Rectangle {
        id: seg
        property var options: []
        property var current
        signal picked(var value)
        implicitWidth: segRow.implicitWidth + 6
        implicitHeight: 30
        radius: 9
        color: Theme.field
        border.width: 1
        border.color: Theme.border
        Row {
            id: segRow
            anchors.centerIn: parent
            spacing: 2
            Repeater {
                model: seg.options
                delegate: MouseArea {
                    id: s
                    required property var modelData
                    readonly property bool cur: seg.current === modelData.v
                    width: lbl.implicitWidth + 18
                    height: 24
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: seg.picked(modelData.v)
                    Rectangle {
                        anchors.fill: parent; radius: 7
                        color: s.cur ? Theme.accent : (s.containsMouse ? Theme.hoverBg : "transparent")
                    }
                    Text {
                        id: lbl
                        anchors.centerIn: parent
                        text: s.modelData.label
                        color: s.cur ? Theme.accentText : Theme.fg
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 2; font.bold: true
                    }
                }
            }
        }
    }

    component Field: Rectangle {
        id: f
        property string text: ""
        property string placeholder: ""
        property bool secret: false
        property bool showSecret: false
        signal edited(string value)
        function focusField() { input.forceActiveFocus(); }

        implicitHeight: 32
        radius: 9
        color: Theme.field
        border.width: 1
        border.color: input.activeFocus ? Theme.accent : Theme.border

        TextInput {
            id: input
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: f.secret ? 38 : 10
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            selectByMouse: true
            echoMode: f.secret && !f.showSecret ? TextInput.Password : TextInput.Normal
            text: f.text
            color: Theme.fg
            selectionColor: Theme.accent
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
            onTextEdited: f.edited(input.text)
        }
        Text {
            visible: input.text === ""
            anchors.left: parent.left; anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: f.placeholder
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
        }
        MouseArea {
            visible: f.secret
            anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
            width: 34
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: { f.showSecret = !f.showSecret; input.forceActiveFocus(); }
            Text {
                anchors.centerIn: parent
                text: f.showSecret ? Theme.icEyeOff : Theme.icEye
                color: parent.containsMouse || f.showSecret ? Theme.accentLight : Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.iconSize
            }
        }
    }

    // ---------------------------------------------------------------- layout
    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: "QR code"
                color: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
            }
            Seg {
                options: [{ v: "text", label: "Text" }, { v: "wifi", label: "Wi-Fi" }]
                current: card.mode
                onPicked: v => card.mode = v
            }
        }

        // ---------------------------------------------------------- text tab
        Rectangle {
            visible: !card.isWifi
            Layout.fillWidth: true
            Layout.preferredHeight: 88
            radius: 9
            color: Theme.field
            border.width: 1
            border.color: edit.activeFocus ? Theme.accent : Theme.border

            Flickable {
                id: textFlick
                anchors.fill: parent
                anchors.margins: 8
                contentWidth: width
                contentHeight: edit.paintedHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                TextEdit {
                    id: edit
                    width: textFlick.width
                    wrapMode: TextEdit.Wrap
                    selectByMouse: true
                    color: Theme.fg
                    selectionColor: Theme.accent
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                    onTextChanged: card.textIn = text
                    // keep the cursor in view while typing
                    onCursorRectangleChanged: {
                        const r = cursorRectangle;
                        if (r.y < textFlick.contentY) textFlick.contentY = r.y;
                        else if (r.y + r.height > textFlick.contentY + textFlick.height) textFlick.contentY = r.y + r.height - textFlick.height;
                    }
                }
            }
            Text {
                visible: edit.text === ""
                anchors.left: parent.left; anchors.leftMargin: 8
                anchors.top: parent.top; anchors.topMargin: 8
                text: "Type or paste a link, a note, a number…"
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
            }
        }
        RowLayout {
            visible: !card.isWifi
            Layout.fillWidth: true
            spacing: 4
            MwButton { text: "Paste"; icon: Theme.icPaste; kind: "flat"; onClicked: Qr.readClipboard() }
            MwButton { text: "Clear"; kind: "flat"; enabled: edit.text !== ""; onClicked: { edit.text = ""; edit.forceActiveFocus(); } }
            Item { Layout.fillWidth: true }
            Text {
                text: edit.text === "" ? "" : Math.round(card.textIn.length) + " characters"
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
            }
        }

        // ---------------------------------------------------------- Wi-Fi tab
        Text {
            visible: card.isWifi && Qr.saved.length > 0
            text: "Saved networks"
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
        }
        ListView {
            id: netList
            visible: card.isWifi && Qr.saved.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 3 * 34)
            clip: true
            spacing: 2
            model: Qr.saved
            boundsBehavior: Flickable.StopAtBounds

            delegate: MouseArea {
                id: nrow
                required property var modelData
                width: ListView.view.width
                height: 32
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: card.pickNetwork(nrow.modelData)
                Rectangle {
                    anchors.fill: parent; radius: Theme.radius
                    color: card.chosen === nrow.modelData.uuid ? Theme.selected : (nrow.containsMouse ? Theme.hoverBg : "transparent")
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8; anchors.rightMargin: 8
                    spacing: 8
                    Text {
                        text: Theme.icWifi[3]
                        color: nrow.modelData.active ? Theme.accent : Theme.accentLight
                        font.family: Theme.font; font.pixelSize: Theme.iconSize
                    }
                    Text {
                        Layout.fillWidth: true
                        text: nrow.modelData.name
                        elide: Text.ElideRight
                        color: nrow.modelData.active ? Theme.white : Theme.fg
                        font.family: Theme.font; font.pixelSize: Theme.fontSize
                        font.bold: nrow.modelData.active
                    }
                    Text {
                        visible: nrow.modelData.active
                        text: "in use"
                        color: Theme.dim
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                    }
                }
            }
        }

        Field {
            id: ssidField
            visible: card.isWifi
            Layout.fillWidth: true
            placeholder: "Network name (SSID)"
            text: card.ssid
            onEdited: v => { card.ssid = v; card.chosen = ""; card.note = ""; card.blocked = false; }
        }
        Field {
            id: passField
            visible: card.isWifi && card.secType !== "nopass"
            Layout.fillWidth: true
            secret: true
            placeholder: "Password"
            text: card.pass
            onEdited: v => card.pass = v
        }
        // security type and "hidden" get a row each: together they are wider than the card
        RowLayout {
            visible: card.isWifi
            Layout.fillWidth: true
            spacing: 8
            Text {
                text: "Security"
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
            }
            Item { Layout.fillWidth: true }
            Seg {
                options: [{ v: "WPA", label: "WPA/WPA2" }, { v: "SAE", label: "WPA3" }, { v: "WEP", label: "WEP" }, { v: "nopass", label: "Open" }]
                current: card.secType
                onPicked: v => card.secType = v
            }
        }
        RowLayout {
            visible: card.isWifi
            Layout.fillWidth: true
            spacing: 8
            Text {
                Layout.fillWidth: true
                text: "Hidden network"
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
            }
            MwSwitch { checked: card.hidden; onToggled: v => card.hidden = v }
        }

        // ---------------------------------------------------------- the code
        Item {
            id: stage
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: qr.ok ? qr.width : Math.min(220, card.width - 2 * col.anchors.margins)
            implicitHeight: qr.ok ? qr.height : 220

            QrView { id: qr; visible: ok; text: card.payload; side: card.width - 2 * col.anchors.margins - 20 }

            Rectangle {
                visible: !qr.ok
                anchors.fill: parent
                radius: Theme.radius
                color: Theme.alt
                border.width: 1
                border.color: Theme.border
                Text {
                    anchors.fill: parent
                    anchors.margins: 16
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    wrapMode: Text.Wrap
                    text: qr.error !== "" ? qr.error
                        : card.blocked ? "This network type cannot be shared with a QR code"
                        : card.isWifi ? "Pick a saved network, or type a name" : "The code appears as you type"
                    color: Theme.dim
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                }
            }
        }

        Text {
            visible: text !== ""
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: card.note !== "" ? card.note
                : qr.ok && qr.version >= 14 ? "Long text makes a dense code. A shorter text is easier to scan."
                : card.sensitive && qr.ok ? "Anyone who can see this code can join the network. Scan it with the phone camera."
                : ""
            color: card.note !== "" ? Theme.yellow : Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
        }

        Flow {
            Layout.fillWidth: true
            Layout.preferredHeight: childrenRect.height
            spacing: 6
            MwButton { text: "Copy picture"; icon: Theme.icImage; enabled: qr.ok; onClicked: card.copyImage() }
            MwButton { text: "Save PNG"; icon: Theme.icDownload; enabled: qr.ok; onClicked: card.savePng() }
            MwButton { text: "Copy text"; icon: Theme.icClipboard; enabled: qr.ok; onClicked: card.copyPayload() }
        }
        Text {
            visible: card.status !== ""
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: card.status
            color: Theme.accentLight
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
        }
    }
}
