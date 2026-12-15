import QtQuick
import QtQuick.Layouts
import "../core"
import "../services"
import "../widgets"

// Notification center (placed by Panels.qml, shown when Ui.panel === "notifs").
Rectangle {
    id: card

    width: 380
    height: col.implicitHeight + 24
    radius: Theme.radius + 2
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    // ---- what the list shows: the history as it is, or (Settings > Notifications > Group by app) one heading per app
    property var folded: ({})            // app -> true while its group is folded
    readonly property var rows: {
        const items = Notifs.items;
        if (!Settings.notifGroup) return items.map(i => ({ kind: "item", item: i }));
        const order = [], by = {};
        for (const i of items) {                      // items are newest first, so apps come out ordered by their newest message
            const a = i.app || "";
            if (!by[a]) { by[a] = []; order.push(a); }
            by[a].push(i);
        }
        const out = [];
        for (const a of order) {
            const g = by[a];
            out.push({ kind: "group", app: a, count: g.length, unread: g.filter(x => !x.read).length, folded: !!folded[a] });
            if (!folded[a]) for (const i of g) out.push({ kind: "item", item: i });
        }
        return out;
    }
    function toggleFold(app) { const f = Object.assign({}, folded); f[app] = !f[app]; folded = f; }
    function clearApp(app) { for (const i of Notifs.items.filter(x => (x.app || "") === app)) Notifs.remove(i.key); }

    Component {
        id: groupHead
        MouseArea {
            // one app's heading: click folds / unfolds, x clears the app
            readonly property var g: parent && parent.modelData ? parent.modelData : ({})
            width: parent ? parent.width : 0
            height: 26
            hoverEnabled: true
            onClicked: card.toggleFold(g.app)
            Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 2
                spacing: 6
                Text {
                    text: g.folded ? Theme.glyph(0xf0142) : Theme.glyph(0xf0140)     // chevron right / down
                    color: Theme.dim
                    font.family: Theme.font; font.pixelSize: Theme.iconSize - 2
                }
                Text {
                    Layout.fillWidth: true
                    text: (g.app !== "" ? g.app : "Other") + "  ·  " + g.count
                    elide: Text.ElideRight
                    color: g.unread > 0 ? Theme.accent : Theme.dim
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 2; font.bold: true
                }
                MouseArea {
                    Layout.preferredWidth: 22; Layout.preferredHeight: 22
                    hoverEnabled: true
                    onClicked: card.clearApp(g.app)
                    Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.border : "transparent" }
                    Text { anchors.centerIn: parent; text: Theme.icClose; color: Theme.dim
                           font.family: Theme.font; font.pixelSize: Theme.iconSize - 4 }
                }
            }
        }
    }
    Component {
        id: itemRow
        NotifRow {
            readonly property var modelData: parent && parent.modelData ? parent.modelData.item : ({})
            width: parent ? parent.width : 0
            app: modelData.app || ""
            summary: modelData.summary || ""
            body: modelData.body || ""
            ts: modelData.ts || 0
            count: modelData.count || 1
            progress: modelData.progress !== undefined ? modelData.progress : -1
            critical: modelData.urgency === 2      // NotificationUrgency.Critical
            unread: !modelData.read
            icon: modelData.icon || ""
            actions: modelData.actions || []
            canReply: !!modelData.canReply
            replyHint: modelData.replyHint || ""
            onReplySent: text => { if (Notifs.reply(modelData.key, text)) Notifs.remove(modelData.key); }
            onActionClicked: idx => { if (Notifs.invoke(modelData.key, idx)) Notifs.remove(modelData.key); }
            onCloseClicked: Notifs.remove(modelData.key)
            onActivated: button => {
                if (button === Qt.RightButton) Notifs.remove(modelData.key);
                else if (button === Qt.MiddleButton) Notifs.muteApp(modelData.app);
                else if (Notifs.defaultIdx(modelData) >= 0) Notifs.activate(modelData);
            }
        }
    }

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            Text {
                text: "Notifications"
                color: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
                Layout.fillWidth: true
                wrapMode: Text.Wrap
            }
            // do not disturb
            MouseArea {
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                hoverEnabled: true
                onClicked: Notifs.toggleDnd()
                Rectangle { anchors.fill: parent; radius: Theme.radius
                            color: Notifs.quiet ? Theme.amber : (parent.containsMouse ? Theme.alt : "transparent") }
                Text { anchors.centerIn: parent
                       text: Notifs.quiet ? Theme.icBellOff : Theme.icBell
                       color: Notifs.quiet ? Theme.accentText : Theme.accentLight
                       font.family: Theme.font; font.pixelSize: Theme.iconSize }
            }
            // clear all
            MouseArea {
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                enabled: Notifs.items.length > 0
                opacity: enabled ? 1 : 0.35
                hoverEnabled: true
                onClicked: Notifs.clear()
                Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
                Text { anchors.centerIn: parent; text: Theme.icClearAll; color: Theme.accentLight
                       font.family: Theme.font; font.pixelSize: Theme.iconSize }
            }
        }

        Text {
            visible: Notifs.quiet
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: Notifs.dnd ? "Do not disturb: no popups (critical ones still show)"
                             : "Quiet hours until " + Settings.dndTo + ": no popups (critical ones still show)"
            color: Theme.yellow
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }

        Text {
            visible: Notifs.items.length === 0
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            Layout.topMargin: 8; Layout.bottomMargin: 8
            horizontalAlignment: Text.AlignHCenter
            text: "No notifications"
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 480)
            visible: Notifs.items.length > 0
            clip: true
            spacing: 4
            model: card.rows
            boundsBehavior: Flickable.StopAtBounds

            delegate: Loader {
                id: ld
                required property var modelData
                width: ListView.view.width
                sourceComponent: modelData.kind === "group" ? groupHead : itemRow
            }
        }

        Text {
            visible: Notifs.items.length > 0
            Layout.fillWidth: true
            text: "x or right click: dismiss  ·  middle click: mute app"
                  + (Notifs.mutedApps.length > 0 ? "  (muted: " + Notifs.mutedApps.join(", ") + ")" : "")
            wrapMode: Text.Wrap
            color: Theme.border
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }
    }
}
