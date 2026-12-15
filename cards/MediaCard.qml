import QtQuick
import QtQuick.Layouts
import Quickshell
import "../core"
import "../services"
import "../widgets"

// Now playing (left click on the media module): cover, title, seek bar, previous / play / next.
Rectangle {
    id: card

    readonly property var p: Media.active

    width: 340
    height: col.implicitHeight + 24
    radius: Theme.radius + 2
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    // MPRIS does not push the position: ask for it once a second while it is visible and playing
    Timer {
        interval: 1000
        repeat: true
        running: card.visible && card.p !== null && card.p.isPlaying
        onTriggered: if (card.p) card.p.positionChanged()
    }

    function fmt(sec) {
        if (!(sec > 0)) return "0:00";
        const s = Math.floor(sec);
        const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), r = s % 60;
        return (h > 0 ? h + ":" + String(m).padStart(2, "0") : m) + ":" + String(r).padStart(2, "0");
    }

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        Text {
            visible: card.p === null
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            text: "No media player"
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize
        }

        RowLayout {
            visible: card.p !== null
            Layout.fillWidth: true
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 76; Layout.preferredHeight: 76
                radius: Theme.radius
                color: Theme.alt
                clip: true
                Text { anchors.centerIn: parent; text: Theme.icMusic; color: Theme.dim
                       font.family: Theme.font; font.pixelSize: 30 }
                Image {
                    anchors.fill: parent
                    source: card.p ? card.p.trackArtUrl : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize.width: 256        // do not keep a full-size cover in memory
                    sourceSize.height: 256
                    visible: status === Image.Ready
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    text: card.p ? (card.p.trackTitle || "Unknown title") : ""
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: Theme.white
                    font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true
                }
                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: card.p ? (card.p.trackArtist || "") : ""
                    elide: Text.ElideRight
                    color: Theme.accentLight
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                }
                // several players: click to switch
                MouseArea {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 20
                    hoverEnabled: true
                    enabled: Media.players.length > 1
                    onClicked: Media.cycle()
                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        text: (card.p ? card.p.identity : "")
                              + (Media.players.length > 1 ? "  ·  " + Media.players.length + " players, click to switch" : "")
                        color: parent.containsMouse && parent.enabled ? Theme.fg : Theme.dim
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                    }
                }
            }
        }

        // seek bar
        ColumnLayout {
            visible: card.p !== null && card.p.lengthSupported && card.p.length > 0
            Layout.fillWidth: true
            spacing: 0
            VolSlider {
                Layout.fillWidth: true
                enabled: card.p !== null && card.p.canSeek
                value: card.p && card.p.length > 0 ? card.p.position / card.p.length : 0
                onMoved: v => { if (card.p && card.p.canSeek) card.p.position = v * card.p.length; }
            }
            RowLayout {
                Layout.fillWidth: true
                Text { text: card.p ? card.fmt(card.p.position) : ""; color: Theme.dim
                       font.family: Theme.font; font.pixelSize: Theme.fontSize - 3 }
                Item { Layout.fillWidth: true }
                Text { text: card.p ? card.fmt(card.p.length) : ""; color: Theme.dim
                       font.family: Theme.font; font.pixelSize: Theme.fontSize - 3 }
            }
        }

        // controls
        RowLayout {
            visible: card.p !== null
            Layout.fillWidth: true
            spacing: 6
            Item { Layout.fillWidth: true }
            MouseArea {
                Layout.preferredWidth: 40; Layout.preferredHeight: 36
                hoverEnabled: true
                enabled: card.p !== null && card.p.canGoPrevious
                opacity: enabled ? 1 : 0.35
                onClicked: Media.prev()
                Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
                Text { anchors.centerIn: parent; text: Theme.icSkipPrev; color: Theme.accentLight
                       font.family: Theme.font; font.pixelSize: Theme.iconSize + 3 }
            }
            MouseArea {
                Layout.preferredWidth: 52; Layout.preferredHeight: 36
                hoverEnabled: true
                enabled: card.p !== null && card.p.canTogglePlaying
                opacity: enabled ? 1 : 0.35
                onClicked: Media.toggle()
                Rectangle { anchors.fill: parent; radius: Theme.radius; color: Theme.accent }
                Text { anchors.centerIn: parent; text: Media.playing ? Theme.icPause : Theme.icPlay; color: Theme.accentText
                       font.family: Theme.font; font.pixelSize: Theme.iconSize + 4 }
            }
            MouseArea {
                Layout.preferredWidth: 40; Layout.preferredHeight: 36
                hoverEnabled: true
                enabled: card.p !== null && card.p.canGoNext
                opacity: enabled ? 1 : 0.35
                onClicked: Media.next()
                Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
                Text { anchors.centerIn: parent; text: Theme.icSkipNext; color: Theme.accentLight
                       font.family: Theme.font; font.pixelSize: Theme.iconSize + 3 }
            }
            Item { Layout.fillWidth: true }
        }

        Text {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: "keys: space play / pause  ·  ←→ previous / next"
            color: Theme.border
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }
    }
}
