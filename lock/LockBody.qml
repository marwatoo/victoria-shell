import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.UPower
import "../core"
import "../services"
import "../wm"

// The content of one lock screen surface (one per monitor, created by Lock.qml). Every surface shows the same shared state
// (Lock.buffer / Lock.status), so typing on any monitor works. The window around it is
//   LockSurfaceX11.qml      dwm: a plain fullscreen window kept above the others, never focusable - the keys do not come to it,
//                           marwatu-xlock.py holds the keyboard and Lock.qml receives what is typed.
//   LockSurfaceWayland.qml  mango: a WlSessionLockSurface (ext-session-lock). The compositor decides which surface gets the keyboard,
//                           and the Keys item at the bottom of this file reads it.
Rectangle {
    id: surf

    required property var screen
    color: tint

    SystemClock { id: clk; precision: SystemClock.Seconds }

    // ---- look (Settings > Power & Battery > Lock screen)
    readonly property color tint: Settings.lockTint !== "" ? Settings.lockTint : Theme.bg
    readonly property color clockCol: Settings.lockClockColor !== "" ? Settings.lockClockColor : Theme.white
    readonly property color textCol: Settings.lockTextColor !== "" ? Settings.lockTextColor : Theme.fg
    readonly property color softCol: Settings.lockTextColor !== "" ? Settings.lockTextColor : Theme.dim
    readonly property string home: Quickshell.env("HOME") || ""
    // the picture: your own (a leading ~ is your home folder), else the wallpaper
    readonly property string picture: {
        if (!Settings.lockWallpaper) return "";
        const p = Settings.lockImage !== "" ? Settings.lockImage : Settings.wallpaper;
        return p.replace(/^~(?=\/|$)/, home);
    }
    readonly property bool blurWanted: Settings.lockBlur && Settings.lockBlurAmount > 0

    // account picture: ~/.face.icon, then ~/.face, then the one AccountsService keeps
    readonly property var faceFiles: [home + "/.face.icon", home + "/.face", "/var/lib/AccountsService/icons/" + user]
    property int faceTry: 0
    readonly property string faceSource: faceTry < faceFiles.length ? Store.fileUrl(faceFiles[faceTry]) : ""

    readonly property bool hasBat: !!(UPower.displayDevice && UPower.displayDevice.ready && UPower.displayDevice.isLaptopBattery)
    readonly property int batPct: hasBat ? Math.round(UPower.displayDevice.percentage * 100) : 0
    readonly property bool batCharging: hasBat && (UPower.displayDevice.state === UPowerDeviceState.Charging
                                                  || UPower.displayDevice.state === UPowerDeviceState.FullyCharged)
    readonly property string user: Quickshell.env("USER") || "user"

    // ---------------------------------------------------------------- background
    Item {
        id: stage
        anchors.fill: parent
        opacity: 0
        Component.onCompleted: fadeIn.start()
        NumberAnimation { id: fadeIn; target: stage; property: "opacity"; from: 0; to: 1; duration: 260; easing.type: Easing.OutCubic }

        // The picture: your own, or the wallpaper picked in the wallpaper popup. The blur is a real blur (LockBlur.qml:
        // the picture is drawn at full size and blurred on the GPU). The picture itself is hidden while the blur shows it.
        // Without QtQuick.Effects the blur cannot load: the picture is then decoded small and smoothed instead.
        Image {
            id: wall
            anchors.fill: parent
            // hidden while the blur shows it (and while the blur is still loading, so the sharp picture never flashes);
            // shown as it is when no blur is wanted, or when the blur could not load
            readonly property bool blurred: surf.blurWanted && blurLoader.status !== Loader.Error
            visible: surf.picture !== "" && status === Image.Ready && !blurred
            source: surf.picture !== "" ? Store.fileUrl(surf.picture) : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            smooth: true
            mipmap: true
            // decode at the real pixel size of the monitor (logical size x scale), never smaller; capped at 4K to keep memory sane
            readonly property real dpr: (surf.screen && surf.screen.devicePixelRatio) ? surf.screen.devicePixelRatio : 1
            sourceSize.width: Math.min(Math.max(Math.ceil(surf.width * dpr), 1920), 3840)
            sourceSize.height: Math.min(Math.max(Math.ceil(surf.height * dpr), 1080), 2160)
        }
        Loader {
            id: blurLoader
            anchors.fill: parent
            active: surf.blurWanted && surf.picture !== "" && wall.status === Image.Ready
            source: "LockBlur.qml"
            onLoaded: {
                item.source = wall;
                item.amount = Qt.binding(() => Settings.lockBlurAmount / 100);
            }
        }
        // tint over the picture (and the plain background when there is none)
        Rectangle {
            anchors.fill: parent
            color: surf.tint
            opacity: (surf.picture !== "" && wall.status === Image.Ready) ? Math.max(0, Math.min(1, Settings.lockDim / 100)) : 1
        }

        // ------------------------------------------------------------ centre
        ColumnLayout {
            id: centre
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -30
            spacing: 6

            Text {
                visible: Settings.lockShowClock
                Layout.alignment: Qt.AlignHCenter
                text: Qt.formatDateTime(clk.date, (Settings.clock24 ? "HH:mm" : "h:mm") + (Settings.lockClockSeconds ? ":ss" : ""))
                color: surf.clockCol
                font.family: Theme.font; font.pixelSize: Settings.lockClockSize; font.bold: Settings.lockClockBold
            }
            Text {
                visible: Settings.lockShowDate
                Layout.alignment: Qt.AlignHCenter
                text: Qt.formatDateTime(clk.date, Settings.lockDateFormat)
                color: surf.textCol
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 6
            }

            Item { Layout.preferredHeight: 26; visible: Settings.lockShowClock || Settings.lockShowDate }

            // account picture (~/.face.icon); the first letter of the user name when there is none
            Item {
                id: avatar
                visible: Settings.lockShowAvatar
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Settings.lockAvatarSize; Layout.preferredHeight: Settings.lockAvatarSize
                readonly property bool hasFace: faceLoader.status === Loader.Ready && faceLoader.item !== null
                                                && faceLoader.item.status === Image.Ready

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: Theme.accent
                    visible: !avatar.hasFace
                    Text {
                        anchors.centerIn: parent
                        text: surf.user.charAt(0).toUpperCase()
                        color: Theme.accentText
                        font.family: Theme.font; font.pixelSize: Math.round(avatar.height * 0.48); font.bold: true
                    }
                }
                Loader {
                    id: faceLoader
                    anchors.fill: parent
                    active: surf.faceSource !== ""
                    source: "../widgets/RoundImage.qml"
                    onLoaded: {
                        item.source = Qt.binding(() => surf.faceSource);
                        item.failed.connect(() => { surf.faceTry++; });      // not there: try the next place
                    }
                }
                // thin ring so the picture sits well on any background
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "transparent"
                    border.width: 2
                    border.color: Theme.accent
                    visible: avatar.hasFace
                }
            }
            Text {
                visible: Settings.lockShowUser
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 6
                text: surf.user
                color: surf.textCol
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 3
            }

            // password field
            Rectangle {
                id: field
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 10
                Layout.preferredWidth: 340; Layout.preferredHeight: 48
                radius: 24
                color: Theme.alt
                border.width: 2
                border.color: Lock.status === "wrong" || Lock.status === "error" ? Theme.red
                            : Lock.status === "checking" ? Theme.accentLight : Theme.accent
                Behavior on border.color { ColorAnimation { duration: 140 } }

                // dots
                Row {
                    anchors.centerIn: parent
                    spacing: 8
                    visible: Lock.buffer.length > 0
                    Repeater {
                        model: Math.min(Lock.buffer.length, 22)
                        delegate: Rectangle {
                            width: 10; height: 10; radius: 5
                            color: Theme.white
                            scale: 0
                            Component.onCompleted: scale = 1
                            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutBack } }
                        }
                    }
                }
                Text {
                    anchors.centerIn: parent
                    visible: Lock.buffer.length === 0
                    text: Lock.status === "checking" ? "Checking…" : (Settings.lockHint !== "" ? Settings.lockHint : "Password")
                    color: Theme.dim
                    font.family: Theme.font; font.pixelSize: Theme.fontSize + 1
                }

                transform: Translate { id: shk; x: 0 }
                SequentialAnimation {
                    id: shake
                    NumberAnimation { target: shk; property: "x"; to: -18; duration: 55 }
                    NumberAnimation { target: shk; property: "x"; to: 18; duration: 90 }
                    NumberAnimation { target: shk; property: "x"; to: -10; duration: 80 }
                    NumberAnimation { target: shk; property: "x"; to: 0; duration: 70 }
                }
                Connections {
                    target: Lock
                    function onFailuresChanged() { shake.restart(); }
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredHeight: Theme.fontSize + 6
                text: Lock.status === "wrong" ? "Wrong password" + (Lock.failures > 2 ? "  (" + Lock.failures + " tries)" : "")
                    : Lock.status === "error" ? (Lock.message !== "" ? Lock.message : "Authentication error")
                    : Lock.message
                color: Lock.status === "wrong" || Lock.status === "error" ? Theme.red : Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
            }
        }

        // ------------------------------------------------------------ extras: unread notifications, media controls
        // Notifications: the count, and (Settings > Power & Battery > Lock screen) the app names. The text of a message is never shown here.
        Column {
            id: extras
            readonly property var unreadApps: {
                const seen = [];
                for (const i of Notifs.items) if (!i.read && seen.indexOf(i.app || "Other") < 0) seen.push(i.app || "Other");
                return seen;
            }
            readonly property bool showNotifs: Settings.lockNotifs && Notifs.unread > 0
            readonly property bool showMedia: Settings.lockShowMedia && Media.active !== null
            visible: showNotifs || showMedia
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Settings.lockShowBottom ? 100 : 44
            spacing: 14

            Text {
                visible: extras.showNotifs
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(implicitWidth, 420)
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                text: Theme.icBell + "  " + Notifs.unread + (Notifs.unread === 1 ? " notification" : " notifications")
                      + (Settings.lockNotifNames
                         ? "  ·  " + extras.unreadApps.slice(0, 4).join(", ") + (extras.unreadApps.length > 4 ? " +" + (extras.unreadApps.length - 4) : "")
                         : "")
                color: surf.textCol
                font.family: Theme.font; font.pixelSize: Theme.fontSize
            }

            Row {
                visible: extras.showMedia
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 10

                component MediaBtn: MouseArea {
                    id: mb
                    property string glyph: ""
                    property bool on: true
                    width: 36; height: 36
                    enabled: on
                    opacity: on ? 1 : 0.35
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    Rectangle { anchors.fill: parent; radius: 18; color: mb.containsMouse ? Theme.alt : "transparent" }
                    Text { anchors.centerIn: parent; text: mb.glyph; color: surf.textCol
                           font.family: Theme.font; font.pixelSize: Theme.iconSize + 2 }
                }
                MediaBtn { glyph: Theme.icSkipPrev; on: Media.active ? Media.active.canGoPrevious : false; onClicked: Media.prev() }
                MediaBtn { glyph: Media.playing ? Theme.icPause : Theme.icPlay; on: Media.active ? Media.active.canTogglePlaying : false; onClicked: Media.toggle() }
                MediaBtn { glyph: Theme.icSkipNext; on: Media.active ? Media.active.canGoNext : false; onClicked: Media.next() }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 260
                    Text {
                        width: parent.width
                        text: Media.active ? (Media.active.trackTitle || "Unknown title") : ""
                        elide: Text.ElideRight
                        color: surf.textCol
                        font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true
                    }
                    Text {
                        width: parent.width
                        visible: text !== ""
                        text: Media.active ? (Media.active.trackArtist || "") : ""
                        elide: Text.ElideRight
                        color: surf.softCol
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
                    }
                }
            }
        }

        // ------------------------------------------------------------ bottom bar
        RowLayout {
            visible: Settings.lockShowBottom
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 34
            spacing: 22

            Text {
                text: Theme.icKeyboard + " " + Wm.kbCode
                color: surf.softCol
                font.family: Theme.font; font.pixelSize: Theme.fontSize
            }
            Text {
                visible: surf.hasBat && Settings.lockShowBattery
                text: (surf.batCharging ? Theme.icBatCharge : Theme.icBat[Math.min(10, Math.round(surf.batPct / 10))]) + " " + surf.batPct + "%"
                color: surf.batPct <= 15 && !surf.batCharging ? Theme.yellow : surf.softCol
                font.family: Theme.font; font.pixelSize: Theme.fontSize
            }
            Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 18; color: Theme.border }

            component PowerBtn: MouseArea {
                id: pb
                property string glyph: ""
                property string tip: ""
                property bool armed: false
                signal fired()
                Layout.preferredWidth: 40; Layout.preferredHeight: 40
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: pb.fired()
                Rectangle {
                    anchors.fill: parent; radius: 20
                    color: pb.armed ? Theme.red : (pb.containsMouse ? Theme.alt : "transparent")
                    Behavior on color { ColorAnimation { duration: 120 } }
                }
                Text {
                    anchors.centerIn: parent
                    text: pb.glyph
                    color: pb.armed ? Theme.accentText : surf.textCol
                    font.family: Theme.font; font.pixelSize: Theme.iconSize + 3
                }
            }

            PowerBtn { glyph: Theme.icSuspend; onFired: Lock.suspend() }
            PowerBtn { glyph: Theme.icReboot; armed: Lock.armed === "reboot"; onFired: Lock.arm("reboot") }
            PowerBtn { glyph: Theme.icPower; armed: Lock.armed === "shutdown"; onFired: Lock.arm("shutdown") }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 10
            visible: Lock.armed !== ""
            text: "Click again to " + (Lock.armed === "reboot" ? "restart" : "shut down")
            color: Theme.yellow
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
        }
    }

    // ---------------------------------------------------------------- keyboard (Wayland only; under X11 the helper sends the keys)
    Item {
        id: keys
        anchors.fill: parent
        focus: Session.wayland
        enabled: Session.wayland
        Component.onCompleted: if (Session.wayland) forceActiveFocus()
        onVisibleChanged: if (visible && Session.wayland) forceActiveFocus()

        Keys.onPressed: event => {
            const k = event.key;
            const mods = event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier);
            if (k === Qt.Key_Return || k === Qt.Key_Enter) { Lock.submit(); event.accepted = true; return; }
            if (k === Qt.Key_Escape) { Lock.clear(); event.accepted = true; return; }
            if (k === Qt.Key_Backspace) { Lock.backspace(); event.accepted = true; return; }
            if ((event.modifiers & Qt.ControlModifier) && (k === Qt.Key_U || k === Qt.Key_W)) { Lock.clear(); event.accepted = true; return; }
            if (mods === 0 && event.text.length > 0 && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127) {
                Lock.type(event.text);
                event.accepted = true;
            }
        }
    }
}
