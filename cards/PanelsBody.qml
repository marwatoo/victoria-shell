import QtQuick
import QtQuick.Layouts
import Quickshell
import "../core"
import "../services"
import "../wm"

// The content of the full-screen overlay (click outside = close) holding the popup cards. The window around it is
// PanelsWindowX11.qml (dwm) or PanelsWindowWayland.qml (mango); this item fills it. `win` keeps its old name so the cards
// (CardSlot.qml) still read win.active / win.under() / win.width.
Item {
    id: win

    required property var screen

    readonly property bool active: Ui.panel !== "" && Ui.screenName === screen.name
    readonly property bool shown: Ui.shown !== "" && Ui.screenName === screen.name

    // x for a popup of width w centred on screen x `cx`, kept on screen
    function clampX(cx, w) { return Math.max(12, Math.min(cx - w / 2, width - w - 12)); }
    // every popup hangs under the bar module that opened it (centred under the bar when it has none)
    function under(w) { return Ui.anchorX >= 0 ? clampX(Ui.anchorX, w) : Math.round((width - w) / 2); }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: Ui.close()
    }

    FocusScope {
        id: content
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Ui.close()

        // soft entrance whenever a panel opens or changes: fades in, slides down a little and grows out
        // from the point under its bar icon (centred under the bar when it has none)
        transform: [
            Translate { id: slide },
            Scale {
                id: grow
                origin.x: Ui.anchorX >= 0 ? Ui.anchorX : content.width / 2
                origin.y: Ui.panel === "launcher" ? content.height / 2 : Ui.panel === "dockmenu" ? Ui.freeY : Theme.barHeight
            }
        ]
        ParallelAnimation {
            id: openAnim
            NumberAnimation { target: content; property: "opacity"; from: 0; to: 1; duration: 170; easing.type: Easing.OutCubic }
            NumberAnimation { target: slide; property: "y"; from: -10; to: 0; duration: 240; easing.type: Easing.OutQuart }
            NumberAnimation { target: grow; property: "xScale"; from: 0.96; to: 1; duration: 240; easing.type: Easing.OutQuart }
            NumberAnimation { target: grow; property: "yScale"; from: 0.96; to: 1; duration: 240; easing.type: Easing.OutQuart }
        }
        // fade-out when a panel closes (Ui.shown keeps the card drawn until it is over)
        ParallelAnimation {
            id: closeAnim
            NumberAnimation { target: content; property: "opacity"; to: 0; duration: 130; easing.type: Easing.InCubic }
            NumberAnimation { target: slide; property: "y"; to: -6; duration: 130; easing.type: Easing.InCubic }
            NumberAnimation { target: grow; property: "xScale"; to: 0.97; duration: 130; easing.type: Easing.InCubic }
            NumberAnimation { target: grow; property: "yScale"; to: 0.97; duration: 130; easing.type: Easing.InCubic }
        }
        // Neutral key target. content.forceActiveFocus() is NOT enough: a FocusScope hands the focus to the
        // child that had it last, i.e. the hidden TextInput of a panel used earlier (launcher, clipboard, wifi
        // password...). Enter would then trigger that hidden field (e.g. launch the top app) instead of this
        // handler. Key events not handled by keySink bubble up to content's Keys.onPressed below.
        Item { id: keySink }
        function takeKeys() { keySink.forceActiveFocus(); }

        Connections {
            target: Ui
            function onPanelChanged() {
                if (Ui.panel === "") { openAnim.stop(); closeAnim.restart(); return; }
                closeAnim.stop();
                openAnim.restart();
                // panels without a text field of their own: take the focus from any stale field
                // (launcher / clipboard / kdc grab it themselves when they become visible)
                if (Ui.panel !== "" && ["launcher", "clip", "emoji", "browsers", "hotkeys", "files", "yt", "ytdl", "kdc", "localsend", "qr"].indexOf(Ui.panel) < 0) {
                    content.takeKeys();
                    Qt.callLater(content.takeKeys);
                }
            }
        }

        // keyboard: arrows / Enter inside the popups (Esc closes, handled above)
        Keys.onPressed: event => {
            const k = event.key, p = Ui.panel;
            const up = k === Qt.Key_Up, down = k === Qt.Key_Down;
            const lf = k === Qt.Key_Left, rt = k === Qt.Key_Right;
            const enter = k === Qt.Key_Return || k === Qt.Key_Enter;
            let used = true;

            // the cards only exist while shown: take the one this panel uses (a re-open is briefly without it)
            const slots = { power: powerSlot, wifi: wifiSlot, bt: btSlot, tray: traySlot, clock: clockSlot, keyboard: kbSlot, layout: layoutSlot, wallpaper: wallSlot };
            const c = slots[p] ? slots[p].item : null;
            if (slots[p] && !c) { event.accepted = true; return; }

            // a held key must never arm AND confirm a power action
            if (p === "power" && event.isAutoRepeat) { event.accepted = true; return; }

            if (p === "power") {
                if (lf || up || k === Qt.Key_Backtab) c.move(-1);
                else if (rt || down || k === Qt.Key_Tab) c.move(1);
                else if (enter || k === Qt.Key_Space) c.press(c.sel);
                else if (k === Qt.Key_L) c.pressKey("lock");
                else if (k === Qt.Key_O) c.pressKey("logout");
                else if (k === Qt.Key_R) c.pressKey("reboot");
                else if (k === Qt.Key_S) c.pressKey("shutdown");
                else if (k === Qt.Key_U) c.pressKey("suspend");
                else if (k >= Qt.Key_1 && k <= Qt.Key_9) c.pressIndex(k - Qt.Key_1);
                else used = false;
            } else if (p === "wifi" && Net.pending === "") {
                if (up) c.move(-1);
                else if (down) c.move(1);
                else if (enter && c.sel >= 0 && c.sel < Net.aps.length) c.activate(Net.aps[c.sel], false);
                else used = false;
            } else if (p === "bt") {
                if (up) c.move(-1);
                else if (down) c.move(1);
                else if (enter && c.sel >= 0) c.activate(c.sel);
                else if (k === Qt.Key_S) c.toggleScan();
                else used = false;
            } else if (p === "tray") {
                if (up) c.move(-1);
                else if (down) c.move(1);
                else if (enter) c.activate(false);
                else if (rt) c.activate(true);
                else if (lf && Ui.trayStack.length > 0) Ui.trayBack();
                else used = false;
            } else if (p === "audio") {
                if (up) Audio.setVolume(Audio.vol + 0.05);
                else if (down) Audio.setVolume(Audio.vol - 0.05);
                else if (rt) Audio.setMicVolume(Audio.micVol + 0.05);
                else if (lf) Audio.setMicVolume(Audio.micVol - 0.05);
                else if (k === Qt.Key_M) Audio.toggleMute();
                else if (k === Qt.Key_N) Audio.toggleMicMute();
                else used = false;
            } else if (p === "clock") {
                if (lf) c.shiftMonth(-1);
                else if (rt) c.shiftMonth(1);
                else if (k === Qt.Key_Home || k === Qt.Key_T) c.today();
                else used = false;
            } else if (p === "brightness") {
                if (up || rt) Brightness.step(Settings.briStep / 100);
                else if (down || lf) Brightness.step(-Settings.briStep / 100);
                else used = false;
            } else if (p === "nightlight") {
                if (rt) NightLight.adjustTemp(250);
                else if (lf) NightLight.adjustTemp(-250);
                else if (k === Qt.Key_A) NightLight.setMode("auto");
                else if (k === Qt.Key_O) NightLight.setMode("on");
                else if (k === Qt.Key_F) NightLight.setMode("off");
                else used = false;
            } else if (p === "keyboard") {
                if (up) c.move(-1);
                else if (down) c.move(1);
                else if (enter && c.sel >= 0) c.press(c.sel);
                else if (k >= Qt.Key_1 && k <= Qt.Key_9) c.press(k - Qt.Key_1);
                else used = false;
            } else if (p === "layout") {
                if (up) c.move(-1);
                else if (down) c.move(1);
                else if (enter && c.sel >= 0) c.press(c.sel);
                else used = false;
            } else if (p === "wallpaper") {
                if (lf) c.move(-1, 0);
                else if (rt) c.move(1, 0);
                else if (up) c.move(0, -1);
                else if (down) c.move(0, 1);
                else if (enter) c.enter();
                else if (k === Qt.Key_R) c.random();
                else used = false;
            } else if (p === "updates") {
                if (k === Qt.Key_R) Updates.check();
                else if (k === Qt.Key_U) Updates.upgrade();
                else used = false;
            } else if (p === "media") {
                if (k === Qt.Key_Space) Media.toggle();
                else if (lf) Media.prev();
                else if (rt) Media.next();
                else used = false;
            } else {
                used = false;
            }
            event.accepted = used;
        }

        // ================================================================ WIFI
        // ================================================================ WIFI
        CardSlot {
            id: wifiSlot
            panelWin: win; name: "wifi"
            sourceComponent: Component {
        Rectangle {
            id: wifiCard
            property int sel: -1
            onVisibleChanged: sel = -1
            function activate(ap, secondary) {
                if (secondary) {
                    if (ap.saved) Net.forget(ap.ssid);       // right click = forget
                } else if (ap.active) {
                    Net.disconnect();
                } else if (ap.secure && !ap.saved) {
                    Net.pending = (Net.pending === ap.ssid) ? "" : ap.ssid;
                } else {
                    Net.connect(ap.ssid, "");
                }
            }
            function move(d) {
                const n = Net.aps.length;
                if (n === 0) return;
                sel = sel < 0 ? (d > 0 ? 0 : n - 1) : (sel + d + n) % n;
                list.positionViewAtIndex(sel, ListView.Contain);
            }
            width: 360
            height: wifiCol.implicitHeight + 24
            radius: Theme.radius + 2
            color: Theme.cardBg
            border.width: 1
            border.color: Theme.cardBorder

            MouseArea { anchors.fill: parent }   // swallow clicks inside the card

            ColumnLayout {
                id: wifiCol
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "Wi-Fi"
                        color: Theme.accent
                        font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                    }
                    // rescan
                    MouseArea {
                        Layout.preferredWidth: 28; Layout.preferredHeight: 28
                        hoverEnabled: true
                        onClicked: Net.rescan()
                        Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
                        Text { anchors.centerIn: parent; text: Theme.icRefresh; color: Theme.accentLight
                               font.family: Theme.font; font.pixelSize: Theme.iconSize }
                    }
                    // radio on/off switch
                    MouseArea {
                        Layout.preferredWidth: 40; Layout.preferredHeight: 22
                        onClicked: Net.setRadio(!Net.radio)
                        Rectangle {
                            anchors.fill: parent; radius: height / 2
                            color: Net.radio ? Theme.accent : Theme.track
                            border.width: 1; border.color: Net.radio ? Theme.accent : Theme.knobEdge
                            Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            Rectangle {
                                width: 16; height: 16; radius: 8; color: Net.radio ? Theme.accentText : Theme.knobOff
                                anchors.verticalCenter: parent.verticalCenter
                                x: Net.radio ? parent.width - width - 3 : 3
                                Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            }
                        }
                    }
                }

                Text {
                    visible: Net.message !== ""
                    Layout.fillWidth: true
                    text: Net.message
                    wrapMode: Text.Wrap
                    color: Net.busy ? Theme.accentLight : Theme.dim
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
                }

                Text {
                    visible: Net.aps.length === 0
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                    text: Net.radio ? "Scanning…" : "Wi-Fi is off"
                    color: Theme.dim
                    font.family: Theme.font; font.pixelSize: Theme.fontSize
                }

                ListView {
                    id: list
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(contentHeight, 320)
                    visible: Net.aps.length > 0
                    clip: true
                    spacing: 2
                    model: Net.aps
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Column {
                        id: item
                        required property var modelData
                        required property int index
                        width: ListView.view.width
                        spacing: 2

                        MouseArea {
                            id: row
                            width: parent.width
                            height: 36
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => wifiCard.activate(item.modelData, mouse.button === Qt.RightButton)
                            Rectangle {
                                anchors.fill: parent; radius: Theme.radius
                                color: wifiCard.sel === item.index ? Theme.selected
                                     : (item.modelData.active ? Theme.selected : (row.containsMouse ? Theme.hoverBg : "transparent"))
                            }
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8; anchors.rightMargin: 8
                                spacing: 8
                                Text {
                                    text: Net.signalIcon(item.modelData.signal)
                                    color: item.modelData.active ? Theme.accent : Theme.accentLight
                                    font.family: Theme.font; font.pixelSize: Theme.iconSize
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: item.modelData.ssid
                                    elide: Text.ElideRight
                                    color: item.modelData.active ? Theme.white : Theme.fg
                                    font.family: Theme.font; font.pixelSize: Theme.fontSize
                                    font.bold: item.modelData.active
                                }
                                Text {
                                    visible: item.modelData.saved && !item.modelData.active
                                    text: "saved"
                                    color: Theme.dim
                                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                                }
                                Text {
                                    visible: item.modelData.secure
                                    text: Theme.icLock
                                    color: Theme.dim
                                    font.family: Theme.font; font.pixelSize: Theme.fontSize
                                }
                                Text {
                                    visible: item.modelData.active
                                    text: Theme.icCheck
                                    color: Theme.accent
                                    font.family: Theme.font; font.pixelSize: Theme.iconSize
                                }
                            }
                        }

                        // inline password prompt
                        Rectangle {
                            visible: Net.pending === item.modelData.ssid
                            width: parent.width
                            height: visible ? 36 : 0
                            radius: Theme.radius
                            color: Theme.alt
                            border.width: 1
                            border.color: Theme.accent
                            property bool reveal: false          // show the password while typing
                            onVisibleChanged: reveal = false

                            // eye button: show / hide the password
                            MouseArea {
                                id: eye
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: 34
                                hoverEnabled: true
                                onClicked: { parent.reveal = !parent.reveal; pw.forceActiveFocus(); }
                                Text {
                                    anchors.centerIn: parent
                                    text: parent.parent.reveal ? Theme.icEyeOff : Theme.icEye
                                    color: parent.containsMouse || parent.parent.reveal ? Theme.accentLight : Theme.dim
                                    font.family: Theme.font; font.pixelSize: Theme.iconSize
                                }
                            }

                            TextInput {
                                id: pw
                                anchors.fill: parent
                                anchors.leftMargin: 10; anchors.rightMargin: 40
                                verticalAlignment: TextInput.AlignVCenter
                                echoMode: parent.reveal ? TextInput.Normal : TextInput.Password
                                color: Theme.white
                                selectionColor: Theme.accent
                                font.family: Theme.font; font.pixelSize: Theme.fontSize
                                clip: true
                                onAccepted: if (text !== "") Net.connect(item.modelData.ssid, text)
                                onVisibleChanged: if (visible) { text = ""; forceActiveFocus(); }
                                Text {
                                    visible: pw.text === ""
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Password — Enter to connect"
                                    color: Theme.dim
                                    font: pw.font
                                }
                            }
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: "click: connect / disconnect  ·  right click: forget"
                    color: Theme.border
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                }
            }
        }
            }
        }

        // ========================================================== SCREENSHOT
        CardSlot { panelWin: win; name: "shot"; sourceComponent: Component { ScreenshotCard {} } }

        // ============================================================ TRAY MENU
        CardSlot {
            id: traySlot
            panelWin: win; name: "tray"
            // centred under the icon, kept on screen
            x: win.clampX(Ui.trayX, width)
            sourceComponent: Component { TrayMenu { maxHeight: Math.max(120, win.height - Theme.barHeight - 40) } }
        }

        // ================================================= NOTIFICATIONS / CLIPBOARD
        CardSlot { panelWin: win; name: "notifs"; sourceComponent: Component { NotifCard {} } }
        CardSlot { panelWin: win; name: "clip"; sourceComponent: Component { ClipCard {} } }

        CardSlot { panelWin: win; name: "emoji"; sourceComponent: Component { EmojiCard {} } }
        CardSlot { panelWin: win; name: "browsers"; place: "launcher"; sourceComponent: Component { BrowsersCard {} } }     // same place as the launcher
        CardSlot { panelWin: win; name: "hotkeys"; sourceComponent: Component { HotkeysCard { availH: win.height } } }
        CardSlot { panelWin: win; name: "files"; sourceComponent: Component { FilesCard { availW: win.width; availH: win.height } } }
        CardSlot { panelWin: win; name: "yt"; sourceComponent: Component { YtCard { availW: win.width; availH: win.height } } }
        CardSlot { panelWin: win; name: "ytdl"; sourceComponent: Component { YtDlCard { availW: win.width; availH: win.height } } }

        // ================================== AUDIO / CLOCK / BATTERY (under their bar module)
        CardSlot { panelWin: win; name: "audio"; sourceComponent: Component { AudioCard {} } }
        CardSlot { id: clockSlot; panelWin: win; name: "clock"; sourceComponent: Component { ClockCard {} } }
        CardSlot { panelWin: win; name: "battery"; sourceComponent: Component { BatteryCard {} } }
        CardSlot { panelWin: win; name: "launcher"; place: "center"; sourceComponent: Component { LauncherCard {} } }       // centred on the screen
        CardSlot { panelWin: win; name: "brightness"; sourceComponent: Component { BrightnessCard {} } }
        CardSlot {
            id: layoutSlot
            panelWin: win; name: "layout"
            sourceComponent: Component {
                LayoutCard {
                    current: Wm.forOutput(Ui.screenName).layout
                    layoutName: Wm.forOutput(Ui.screenName).layoutName
                }
            }
        }
        CardSlot { panelWin: win; name: "quick"; sourceComponent: Component { QuickCard {} } }
        CardSlot { panelWin: win; name: "nightlight"; sourceComponent: Component { NightLightCard {} } }
        CardSlot { id: kbSlot; panelWin: win; name: "keyboard"; sourceComponent: Component { KeyboardCard {} } }
        CardSlot { panelWin: win; name: "media"; sourceComponent: Component { MediaCard {} } }
        CardSlot { panelWin: win; name: "updates"; sourceComponent: Component { UpdatesCard {} } }
        CardSlot { panelWin: win; name: "sysmon"; sourceComponent: Component { SysCard {} } }
        CardSlot { panelWin: win; name: "weather"; sourceComponent: Component { WeatherCard {} } }
        CardSlot { id: wallSlot; panelWin: win; name: "wallpaper"; place: "launcher"; sourceComponent: Component { WallpaperCard { availW: win.width; availH: win.height } } }

        // ============================================================ BLUETOOTH
        CardSlot { id: btSlot; panelWin: win; name: "bt"; sourceComponent: Component { BluetoothCard {} } }

        // ========================================================== KDE CONNECT
        CardSlot { panelWin: win; name: "kdc"; sourceComponent: Component { KdcCard {} } }

        // =============================================================== LOCALSEND
        CardSlot { panelWin: win; name: "localsend"; sourceComponent: Component { LocalSendCard {} } }

        // ============================================================ QR CODE / DOCK MENU
        CardSlot { panelWin: win; name: "qr"; sourceComponent: Component { QrCard {} } }
        CardSlot { panelWin: win; name: "dockmenu"; place: "free"; sourceComponent: Component { DockMenuCard {} } }

        // =============================================================== POWER
        // from the bar icon: a dropdown list under it; from a key binding (qs ipc call power toggle): centred tiles, screen dimmed
        Rectangle {
            visible: Ui.shown === "power" && Ui.anchorX < 0
            anchors.fill: parent
            color: "#99000000"
        }
        CardSlot { id: powerSlot; panelWin: win; name: "power"; place: "power"; sourceComponent: Component { PowerCard {} } }
    }
}
