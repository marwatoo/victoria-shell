import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../core"

// One notification (used by the center and by the toasts).
Rectangle {
    id: root

    property string app: ""
    property string summary: ""
    property string body: ""
    property string tag: ""            // e.g. the phone's name
    property real ts: 0                // ms since epoch, 0 = unknown
    property bool critical: false
    property bool closable: true
    property bool unread: false
    property string icon: ""           // icon name / path / url sent by the app ("" = none)
    property int count: 1              // identical notifications folded together
    property int progress: -1          // 0..100 from the app's "value" hint, -1 = none
    property var actions: []           // [{idx, id, text}] buttons sent by the app ("default" is the click itself)
    property bool canReply: false      // the app accepts an inline reply
    property string replyHint: ""
    signal replySent(string text)
    signal actionClicked(int idx)
    signal closeClicked()
    signal activated(int button)

    function ago(t) {
        if (!t) return "";
        const s = Math.max(0, Math.floor((Date.now() - t) / 1000));
        if (s < 60) return "now";
        if (s < 3600) return Math.floor(s / 60) + "m";
        if (s < 86400) return Math.floor(s / 3600) + "h";
        return Math.floor(s / 86400) + "d";
    }

    implicitHeight: content.implicitHeight + 12
    radius: Theme.radius
    color: Theme.alt
    border.width: critical ? 1 : 0
    border.color: Theme.red

    function iconSource(ic) {
        if (ic === "") return "";
        if (ic.startsWith("image:") || ic.startsWith("http")) return ic;
        if (ic.startsWith("file:")) {                    // file:///path or file:/path -> a plain path (an svg is converted when needed)
            let f = ic.replace(/^file:\/*/, "/");
            try { f = decodeURIComponent(f); } catch (e) {}
            return Icons.path(f, "dialog-information");
        }
        return Icons.path(ic, "dialog-information");
    }
    readonly property var buttons: actions.filter(a => a.id !== "default" && a.text !== "")

    property alias hovering: bgArea.containsMouse
    MouseArea {
        id: bgArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: mouse => root.activated(mouse.button)
    }

    RowLayout {
        id: content
        anchors.fill: parent
        anchors.leftMargin: 10; anchors.rightMargin: 4; anchors.topMargin: 6; anchors.bottomMargin: 6
        spacing: 6

        Rectangle {                      // unread dot
            visible: root.unread
            Layout.alignment: Qt.AlignTop
            Layout.topMargin: 4
            width: 6; height: 6; radius: 3
            color: Theme.accent
        }

        IconImage {
            visible: root.icon !== ""
            Layout.alignment: Qt.AlignTop
            Layout.topMargin: 2
            implicitSize: 32
            source: root.iconSource(root.icon)
        }

        Column {
            Layout.fillWidth: true
            spacing: 1

            Text {
                width: parent.width
                visible: text !== ""
                text: [root.app + (root.count > 1 ? "  ×" + root.count : ""), root.tag, root.ago(root.ts)].filter(s => s.trim() !== "").join("  ·  ")
                elide: Text.ElideRight
                color: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 4; font.bold: true
            }
            Text {
                width: parent.width
                visible: root.summary !== ""
                text: root.summary
                elide: Text.ElideRight
                color: Theme.fg
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 2; font.bold: true
            }
            Text {
                width: parent.width
                visible: root.body !== ""
                text: root.body
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
            }
            Rectangle {                  // progress bar
                visible: root.progress >= 0
                width: parent.width; height: 4; radius: 2
                color: Theme.border
                Rectangle { width: parent.width * Math.max(0, Math.min(100, root.progress)) / 100
                            height: parent.height; radius: 2; color: Theme.accent }
            }
            Rectangle {                  // inline reply
                visible: root.canReply
                width: parent.width; height: 28; radius: Theme.radius
                color: Theme.bg
                border.width: 1; border.color: replyInput.activeFocus ? Theme.accent : Theme.border
                TextInput {
                    id: replyInput
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    color: Theme.fg
                    selectionColor: Theme.accent
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                    onAccepted: { if (text.trim() !== "") { root.replySent(text); text = ""; } }
                    Text {
                        visible: !replyInput.text && !replyInput.activeFocus
                        anchors.fill: parent; verticalAlignment: Text.AlignVCenter
                        text: root.replyHint !== "" ? root.replyHint : "Reply…"
                        elide: Text.ElideRight
                        color: Theme.dim
                        font: replyInput.font
                    }
                }
            }
            Flow {
                visible: root.buttons.length > 0
                width: parent.width
                topPadding: 4
                spacing: 6
                Repeater {
                    model: root.buttons
                    delegate: MouseArea {
                        id: btn
                        required property var modelData
                        width: Math.min(label.implicitWidth + 16, 140)
                        height: 24
                        hoverEnabled: true
                        onClicked: root.actionClicked(modelData.idx)
                        Rectangle {
                            anchors.fill: parent; radius: Theme.radius
                            color: btn.containsMouse ? Theme.accent : Theme.border
                        }
                        Text {
                            id: label
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, btn.width - 12)
                            elide: Text.ElideRight
                            horizontalAlignment: Text.AlignHCenter
                            text: btn.modelData.text
                            color: btn.containsMouse ? Theme.accentText : Theme.white
                            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3; font.bold: true
                        }
                    }
                }
            }
        }

        MouseArea {
            visible: root.closable
            Layout.alignment: Qt.AlignTop
            Layout.preferredWidth: 24; Layout.preferredHeight: 24
            hoverEnabled: true
            onClicked: root.closeClicked()
            Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.border : "transparent" }
            Text { anchors.centerIn: parent; text: Theme.icClose; color: Theme.dim
                   font.family: Theme.font; font.pixelSize: Theme.iconSize - 3 }
        }
    }
}
