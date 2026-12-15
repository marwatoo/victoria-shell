import QtQuick
import QtQuick.Layouts
import "../core"
import "../services"
import "../settings/components"
import "../widgets"

// LocalSend popup card (placed by Panels.qml, shown when Ui.panel === "localsend").
// Requests waiting for you, running transfers and the devices around you. Everything that came from another
// device (names, file names, messages) is drawn as plain text, never as rich text.
Rectangle {
    id: card

    width: 400
    height: Math.min(col.implicitHeight, 600) + 24
    radius: Theme.radius + 2
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    property string textTarget: ""     // device id whose "send text" box is open
    onVisibleChanged: textTarget = ""
    // the device whose text box is open went away: close the box (the other rows stay as they are)
    Connections {
        target: LocalSend
        function onPeerIdsChanged() {
            if (card.textTarget !== "" && LocalSend.peerIds.indexOf(card.textTarget) < 0) card.textTarget = "";
        }
    }

    function typeIcon(t) {
        return t === "mobile" ? Theme.icPhone : t === "web" ? Theme.icLaptop : Theme.icDesktop;
    }
    function logColor(k) {
        return k === "red" ? Theme.red : k === "amber" ? Theme.yellow
             : k === "green" || k === "blue" ? Theme.accentLight : Theme.dim;
    }
    function stateText(t) {
        switch (t.state) {
        case "pending": return "waiting for you";
        case "waiting": return "waiting for " + t.peerName;
        case "pin":     return "PIN needed";
        case "active":  return t.total > 0 ? Math.round(100 * t.done / t.total) + "%" : "…";
        case "done":    return "done";
        case "rejected": return "declined";
        case "cancelled": return "cancelled";
        default:        return "failed";
        }
    }
    // "192.168.1.20" or "192.168.1.20:53317" or a host name
    function addByAddress(v) {
        v = v.trim();
        if (v === "") return;
        const m = v.match(/^(.*?)(?::(\d{1,5}))?$/);
        LocalSend.addPeer(m[1], m[2] ? parseInt(m[2]) : 0);
    }

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    MwFlick {
        id: flick
        anchors.fill: parent
        anchors.margins: 12
        contentWidth: width
        contentHeight: col.implicitHeight
        clip: true
        wheelStep: 60

        ColumnLayout {
            id: col
            width: flick.width
            spacing: 8

            // ---------------------------------------------------------------- header
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "LocalSend"
                    color: Theme.accent
                    font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
                }
                Text {
                    Layout.fillWidth: true
                    visible: LocalSend.up
                    text: "as " + LocalSend.selfName
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.dim
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
                }
                Item { Layout.fillWidth: true; visible: !LocalSend.up }
                MouseArea {
                    Layout.preferredWidth: 28; Layout.preferredHeight: 28
                    hoverEnabled: true
                    onClicked: LocalSend.refresh()
                    Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
                    Text { anchors.centerIn: parent; text: Theme.icRefresh; color: Theme.accentLight
                           font.family: Theme.font; font.pixelSize: Theme.iconSize }
                }
            }

            // ------------------------------------------------------------ daemon down
            RowLayout {
                visible: LocalSend.fatal !== ""
                Layout.fillWidth: true
                spacing: 8
                Text {
                    Layout.fillWidth: true
                    text: LocalSend.fatal
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Theme.yellow
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
                }
                KdcButton {
                    wide: true
                    Layout.fillWidth: false
                    Layout.preferredWidth: 70
                    label: "Retry"
                    onClicked: LocalSend.restart(true)
                }
            }
            Text {
                visible: LocalSend.fatal === "" && !LocalSend.up
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: "Starting…"
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize
            }

            // -------------------------------------------------------------- transfers
            RowLayout {
                visible: LocalSend.transferIds.length > 0
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: Theme.icShare + "  Transfers"
                    color: Theme.dim
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                }
                MouseArea {
                    Layout.preferredWidth: clearTxt.implicitWidth + 12
                    Layout.preferredHeight: 20
                    hoverEnabled: true
                    onClicked: LocalSend.clear()
                    Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
                    Text {
                        id: clearTxt
                        anchors.centerIn: parent
                        text: "clear finished"
                        color: Theme.accentLight
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                    }
                }
            }

            Repeater {
                model: LocalSend.transferModel
                delegate: Rectangle {
                    id: tr
                    required property string rid
                    readonly property var t: LocalSend.transferById[rid] || ({ state: "", dir: "", text: "", names: [] })
                    readonly property bool live: t.state === "pending" || t.state === "waiting" || t.state === "pin" || t.state === "active"
                    readonly property bool recv: t.dir === "recv"

                    Layout.fillWidth: true
                    implicitHeight: trCol.implicitHeight + 16
                    radius: Theme.radius
                    color: Theme.alt
                    border.width: t.state === "pending" || t.state === "pin" ? 1 : 0
                    border.color: Theme.yellow

                    ColumnLayout {
                        id: trCol
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                        anchors.margins: 8
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Text {
                                text: tr.recv ? Theme.icDownload : Theme.icFileSend
                                color: tr.t.state === "failed" || tr.t.state === "rejected" ? Theme.red : Theme.accentLight
                                font.family: Theme.font; font.pixelSize: Theme.iconSize + 2
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                Text {
                                    Layout.fillWidth: true
                                    text: (tr.recv ? "From " : "To ") + tr.t.peerName
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    color: Theme.white
                                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 1; font.bold: true
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: tr.t.text !== "" ? "Message" : tr.t.name + (tr.t.total > 0 ? "  ·  " + LocalSend.fmtSize(tr.t.total) : "")
                                    textFormat: Text.PlainText
                                    elide: Text.ElideMiddle
                                    color: Theme.dim
                                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                                }
                            }
                            Text {
                                text: card.stateText(tr.t)
                                color: tr.t.state === "pending" || tr.t.state === "pin" ? Theme.yellow
                                     : tr.t.state === "failed" || tr.t.state === "rejected" ? Theme.red
                                     : tr.t.state === "done" ? Theme.accentLight : Theme.dim
                                font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                            }
                            // running: cancel it; finished (done, failed, declined...): remove it from the list
                            MouseArea {
                                visible: tr.t.state !== "pending"
                                Layout.preferredWidth: 24; Layout.preferredHeight: 24
                                hoverEnabled: true
                                onClicked: tr.live ? LocalSend.cancel(tr.rid) : LocalSend.dismiss(tr.rid)
                                Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.border : "transparent" }
                                Text { anchors.centerIn: parent; text: Theme.icClose; color: Theme.dim
                                       font.family: Theme.font; font.pixelSize: Theme.iconSize - 3 }
                            }
                        }

                        // a message (waiting for you, or already shown)
                        Text {
                            visible: tr.t.text !== "" && (tr.t.state === "pending" || tr.t.state === "done")
                            Layout.fillWidth: true
                            text: tr.t.text
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            maximumLineCount: 6
                            elide: Text.ElideRight
                            color: Theme.fg
                            font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                        }
                        // several files: the first names
                        Text {
                            visible: tr.t.count > 1 && tr.t.text === "" && (tr.t.names || []).length > 0
                            Layout.fillWidth: true
                            text: (tr.t.names || []).join("\n") + (tr.t.count > (tr.t.names || []).length ? "\n+" + (tr.t.count - (tr.t.names || []).length) + " more" : "")
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            maximumLineCount: 5
                            color: Theme.dim
                            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                        }

                        // accept / decline
                        RowLayout {
                            visible: tr.t.state === "pending"
                            Layout.fillWidth: true
                            spacing: 6
                            KdcButton { wide: true; icon: Theme.icCheck; label: "Accept"; onClicked: LocalSend.accept(tr.rid) }
                            KdcButton { wide: true; icon: Theme.icClose; label: "Decline"; onClicked: LocalSend.reject(tr.rid) }
                        }

                        // the other device wants its PIN
                        ColumnLayout {
                            visible: tr.t.state === "pin"
                            Layout.fillWidth: true
                            spacing: 3
                            Text {
                                visible: tr.t.pinWrong
                                text: "Wrong PIN, try again"
                                color: Theme.red
                                font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                radius: Theme.radius
                                color: Theme.field
                                border.width: 1
                                border.color: pinIn.activeFocus ? Theme.accent : Theme.border
                                TextInput {
                                    id: pinIn
                                    anchors.fill: parent
                                    anchors.leftMargin: 10; anchors.rightMargin: 10
                                    verticalAlignment: TextInput.AlignVCenter
                                    echoMode: TextInput.Password
                                    color: Theme.white
                                    selectionColor: Theme.accent
                                    font.family: Theme.font; font.pixelSize: Theme.fontSize
                                    clip: true
                                    onAccepted: { LocalSend.retry(tr.rid, text); text = ""; }
                                    onVisibleChanged: if (visible) { text = ""; forceActiveFocus(); }
                                    Text {
                                        visible: pinIn.text === ""
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: tr.t.peerName + " asks for a PIN — Enter to send"
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        width: parent.width
                                        color: Theme.dim
                                        font: pinIn.font
                                    }
                                }
                            }
                        }

                        // progress
                        Rectangle {
                            visible: tr.t.state === "active" && tr.t.total > 0
                            Layout.fillWidth: true
                            Layout.preferredHeight: 4
                            radius: 2; color: Theme.border
                            Rectangle {
                                height: parent.height; radius: 2; color: Theme.accent
                                width: tr.t.total > 0 ? parent.width * Math.min(1, tr.t.done / tr.t.total) : 0
                            }
                        }

                        // what went wrong
                        Text {
                            visible: (tr.t.state === "failed" || tr.t.state === "rejected") && tr.t.error !== ""
                            Layout.fillWidth: true
                            text: tr.t.error
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            color: Theme.red
                            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                        }

                        // after receiving
                        RowLayout {
                            visible: tr.recv && tr.t.state === "done"
                            Layout.fillWidth: true
                            spacing: 6
                            KdcButton {
                                visible: tr.t.text !== ""
                                wide: true; icon: Theme.icClipSend; label: "Copy"
                                onClicked: LocalSend.copy(tr.t.text)
                            }
                            KdcButton {
                                visible: tr.t.text === ""
                                wide: true; icon: Theme.icFind; label: "Open folder"
                                onClicked: LocalSend.openDir()
                            }
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: Theme.border; visible: LocalSend.transferIds.length > 0 && LocalSend.up }

            // ---------------------------------------------------------------- devices
            Text {
                visible: LocalSend.up
                Layout.fillWidth: true
                text: Theme.icPhoneLink + "  Nearby devices" + (LocalSend.peerIds.length > 0 ? " (" + LocalSend.peerIds.length + ")" : "")
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
            }
            Text {
                visible: LocalSend.up && LocalSend.peerIds.length === 0
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: "No device found yet.\nOpen LocalSend on it (same network), then press refresh.\nIf the network blocks discovery, add it by its IP address below."
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
            }

            Repeater {
                model: LocalSend.peerModel
                delegate: ColumnLayout {
                    id: dev
                    required property string rid
                    readonly property var d: LocalSend.peerById[rid] || ({})
                    Layout.fillWidth: true
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 28
                        spacing: 8
                        Text {
                            text: card.typeIcon(dev.d.deviceType)
                            color: Theme.accent
                            font.family: Theme.font; font.pixelSize: Theme.iconSize + 3
                        }
                        Text {
                            Layout.fillWidth: true
                            text: dev.d.alias || ""
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: Theme.white
                            font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true
                        }
                        Text {
                            text: (dev.d.deviceModel ? dev.d.deviceModel + "  ·  " : "") + (dev.d.ip || "")
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            Layout.maximumWidth: 170
                            color: Theme.dim
                            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        KdcButton { icon: Theme.icFileSend; label: "Files"; onClicked: LocalSend.pickFiles(dev.rid, false) }
                        KdcButton { icon: Theme.icDesktop; label: "Folder"; onClicked: LocalSend.pickFiles(dev.rid, true) }
                        KdcButton { icon: Theme.icClipSend; label: "Clipboard"; onClicked: LocalSend.sendClipboard(dev.rid) }
                        KdcButton { icon: Theme.icText; label: "Text"
                                    onClicked: card.textTarget = (card.textTarget === dev.rid ? "" : dev.rid) }
                    }
                    Rectangle {
                        visible: card.textTarget === dev.rid
                        Layout.fillWidth: true
                        Layout.preferredHeight: visible ? 34 : 0
                        radius: Theme.radius
                        color: Theme.alt
                        border.width: 1
                        border.color: Theme.accent
                        TextInput {
                            id: txt
                            anchors.fill: parent
                            anchors.leftMargin: 10; anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.white
                            selectionColor: Theme.accent
                            font.family: Theme.font; font.pixelSize: Theme.fontSize
                            clip: true
                            onAccepted: {
                                LocalSend.sendText(dev.rid, text);
                                text = "";
                                card.textTarget = "";
                            }
                            onVisibleChanged: if (visible) { text = ""; forceActiveFocus(); }
                            Text {
                                visible: txt.text === ""
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Text for " + (dev.d.alias || "") + " — Enter to send"
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                width: parent.width
                                color: Theme.dim
                                font: txt.font
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------------- add by address
            Rectangle {
                visible: LocalSend.up
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                radius: Theme.radius
                color: Theme.alt
                border.width: 1
                border.color: addIn.activeFocus ? Theme.accent : "transparent"
                TextInput {
                    id: addIn
                    anchors.fill: parent
                    anchors.leftMargin: 10; anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.white
                    selectionColor: Theme.accent
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                    clip: true
                    onAccepted: { card.addByAddress(text); text = ""; }
                    Text {
                        visible: addIn.text === "" && !addIn.activeFocus
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Add a device by IP address (192.168.1.20) — Enter"
                        color: Theme.dim
                        font: addIn.font
                    }
                }
            }

            // ----------------------------------------------------------------- footer
            Rectangle { Layout.fillWidth: true; height: 1; color: Theme.border; visible: LocalSend.up }
            Text {
                visible: LocalSend.up
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: (Settings.localsendAccept === "auto" ? "Saves what is sent to you without asking" : "Asks before saving what is sent to you")
                      + (Settings.localsendPin !== "" ? " · PIN on" : " · no PIN")
                      + (LocalSend.secure ? "" : " · plain HTTP")
                      + "\n" + (LocalSend.ips.length > 0 ? LocalSend.ips[0] + ":" + LocalSend.port + "  ·  " : "") + "saving to " + LocalSend.downloadDir
                textFormat: Text.PlainText
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
            }
            Text {
                visible: LocalSend.log !== null && LocalSend.log !== undefined
                Layout.fillWidth: true
                text: LocalSend.log ? LocalSend.log.msg : ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: LocalSend.log ? card.logColor(LocalSend.log.kind) : Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
            }
        }
    }
}
