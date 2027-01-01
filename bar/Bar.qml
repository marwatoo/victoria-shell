import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import Quickshell.Services.SystemTray
import "../core"
import "../lock"
import "../services"
import "../settings"
import "../wm"

PanelWindow {
    id: bar

    required property var modelData
    screen: modelData
    visible: Wm.barVisible && !Lock.hideShell      // X11 only: hidden under the lock screen (window titles, tray ...); Wayland: the compositor covers it

    anchors { top: true; left: true; right: true }
    margins { top: 6; left: 12; right: 12 }
    implicitHeight: Theme.barHeight
    color: "transparent"

    // "keep awake" (coffee icon). Wayland: hold an idle inhibitor while it is on (this window is what holds it).
    // dwm (X11): nothing to load here, Caffeine.qml switches the screen saver off with xset.
    Loader {
        active: Session.wayland
        source: "../services/Inhibitor.qml"
        onLoaded: item.window = bar
    }

    // ---------------------------------------------------------------- state
    readonly property var mon: Wm.forOutput(screen.name)
    readonly property string title: mon.title !== "" ? mon.title : mon.appid

    // audio (see Audio.qml)
    readonly property real vol: Audio.vol
    readonly property bool muted: Audio.muted

    // battery level of the connected bluetooth headset, when it is the default output (-1 = none)
    readonly property int btBattery: {
        const n = Audio.sink ? (Audio.sink.name || "") : "";
        if (!/^bluez/.test(n)) return -1;
        const devs = Bluetooth.devices ? Bluetooth.devices.values : [];
        for (let i = 0; i < devs.length; i++) {
            const d = devs[i];
            if (d.connected && d.batteryAvailable && n.indexOf(String(d.address).replace(/:/g, "_")) >= 0)
                return Math.round(d.battery * 100);
        }
        return -1;
    }

    // number of connected bluetooth devices
    readonly property int btCount: {
        const devs = Bluetooth.devices ? Bluetooth.devices.values : [];
        let n = 0;
        for (let i = 0; i < devs.length; i++) if (devs[i].connected) n++;
        return n;
    }
    readonly property bool btOn: !!Bluetooth.defaultAdapter && Bluetooth.defaultAdapter.enabled

    // x (screen coordinates) of a module's centre, for popups hanging under it
    function centerOf(item) { return bar.margins.left + item.mapToItem(null, 0, 0).x + item.width / 2; }
    // battery
    readonly property var bat: UPower.displayDevice
    readonly property bool hasBat: !!(bat && bat.ready && bat.isLaptopBattery)
    readonly property int batPct: hasBat ? Math.round(bat.percentage * 100) : 0
    readonly property bool batCharging: hasBat && (bat.state === UPowerDeviceState.Charging
                                                  || bat.state === UPowerDeviceState.FullyCharged)

    // the occasional modules show when unfolded, or always when the fold chevron is disabled in Config.modules
    readonly property bool extras: Ui.extrasOpen || !Config.has("extras")

    // popups opened from a key binding hang under the real module: tell Ui where each one is
    readonly property var anchorItems: ({ launcher: launcherItem, layout: layoutItem, media: mediaItem, shot: shotItem, clip: clipItem, notifs: notifItem,
                                           kdc: kdcItem, localsend: lsItem, brightness: briItem, audio: volItem, bt: btItem, clock: clockItem, battery: batItem,
                                           wifi: netItem, power: powerItem, nightlight: nightItem, quick: quickItem, qr: qrItem,
                                           keyboard: kbItem, settings: settingsItem, updates: updatesItem, sysmon: sysItem, weather: weatherItem })
    function registerAnchors() {
        for (const k in anchorItems) Ui.anchors[k + "@" + screen.name] = { item: anchorItems[k], left: bar.margins.left };
    }
    Component.onCompleted: registerAnchors()

    // A module that opens a popup which another module also opens (the network speed opens the system monitor popup):
    // the popup must hang under the module that was clicked, not under the other one.
    property Item followItem: null
    property string followPanel: ""
    function openUnder(name, item) {
        followItem = item;
        followPanel = name;
        Ui.toggleAt(name, bar.centerOf(item), bar.screen.name);
    }
    Connections {
        target: Ui
        function onPanelChanged() { if (Ui.panel !== bar.followPanel) bar.followPanel = ""; }
    }
    // The bar re-flows while a popup is open (a label grows, a module shows up or folds away, the clock ticks over):
    // keep the popup centred under its module instead of leaving it where the module used to be.
    Timer {
        interval: 120
        repeat: true
        running: Ui.panel !== "" && Ui.screenName === bar.screen.name && Ui.anchorX >= 0
        onTriggered: {
            const it = (bar.followPanel === Ui.panel && bar.followItem) ? bar.followItem : bar.anchorItems[Ui.panel];
            if (!it || !it.visible) return;
            const x = bar.centerOf(it);
            if (Math.abs(x - Ui.anchorX) > 0.5) Ui.anchorX = x;
        }
    }

    SystemClock { id: clock; precision: Settings.clockSeconds ? SystemClock.Seconds : SystemClock.Minutes }

    // scroll over the tags = previous / next tag (wraps around 1..9)
    property real wheelAcc: 0
    function stepTag(dir) {
        let cur = 0;
        const t = mon.tags;
        const n = Config.tagCount;
        for (let i = 0; i < n; i++) if (t[i] && (t[i].state & 1)) { cur = i; break; }
        // mango wraps only while its tag_carousel option is on (Settings > Layouts > Tags wrap around); dwm always wraps
        const wrap = Wm.isMango ? MangoConf.bool("tag_carousel", true) : true;
        Wm.view((wrap ? (cur + dir + n) % n : Math.max(0, Math.min(n - 1, cur + dir))) + 1);
    }

    // ------------------------------------------------------------------ bar
    // Settings > Top bar > "Translucent bar": only the background and its edge fade, the icons and text stay solid.
    readonly property real bgAlpha: Theme.barAlpha
    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, bar.bgAlpha)
        border.width: 1
        border.color: Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, Math.min(1, bar.bgAlpha + 0.25))
    }

    // ============================== LEFT: tags + layout
    MouseArea {
        anchors.fill: left
        acceptedButtons: Qt.NoButton
        onWheel: wheel => {
            bar.wheelAcc += wheel.angleDelta.y;
            if (Math.abs(bar.wheelAcc) >= 120) {
                bar.stepTag(bar.wheelAcc > 0 ? -1 : 1);
                bar.wheelAcc = 0;
            }
        }
    }
    RowLayout {
        id: left
        anchors.left: parent.left
        anchors.leftMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        // application launcher (also: SUPER+q -> qs ipc call launcher toggle)
        BarItem {
            id: launcherItem
            icon: Theme.icApps
            iconColor: Theme.accent
            Layout.rightMargin: 4
            onClicked: Ui.toggle("launcher", bar.screen.name)
        }

        Repeater {
            model: Config.tagCount
            delegate: MouseArea {
                id: tag
                required property int index

                readonly property var info: bar.mon.tags[index] || ({ state: 0, clients: 0 })
                readonly property bool sel: (info.state & 1) !== 0
                readonly property bool urg: (info.state & 2) !== 0
                readonly property bool occ: info.clients > 0
                readonly property bool shown: sel || occ

                // what the tag shows (Settings > Top bar > Workspaces; Config.tagLabels still works when nothing is customised)
                readonly property string icon: Theme.tagIcon(index)
                readonly property string tname: Theme.tagName(index)
                readonly property string mode: Settings.tagDisplay
                readonly property string label: {
                    if (mode === "icon") return icon;
                    if (mode === "name") return tname !== "" ? tname : String(index + 1);
                    if (mode === "both") return shown ? (tname !== "" ? icon + " " + tname : icon) : (tname !== "" ? tname : String(index + 1));
                    // auto
                    if (Config.tagLabels.length > index && Theme.customTagIcon(index) === "") return Config.tagLabels[index];
                    return shown ? icon : String(index + 1);
                }
                // the bare icon is drawn bigger than text
                readonly property bool iconOnly: label === icon

                Layout.preferredWidth: Math.max(34, tagText.implicitWidth + 16)
                Layout.preferredHeight: 28
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton) Wm.moveToTag(index + 1);
                    else Wm.view(index + 1);
                }

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.radius
                    color: tag.urg ? Theme.red : (tag.sel ? Theme.selected : (tag.containsMouse ? Theme.hoverBg : "transparent"))
                    Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
                }

                Text {
                    id: tagText
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -1
                    text: tag.label
                    font.family: Theme.font
                    font.pixelSize: tag.iconOnly ? Theme.iconSize : Theme.fontSize
                    font.bold: true
                    color: tag.urg ? Theme.accentText
                         : tag.sel ? Theme.accent
                         : tag.occ ? Theme.accentLight
                         : Theme.dim
                    Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
                }

                // underline: selected = blue, occupied = grey
                Rectangle {
                    visible: tag.shown
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 1
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width - 12
                    height: 2
                    radius: 1
                    color: tag.urg ? Theme.accentText : (tag.sel ? Theme.accent : Theme.dim)
                    Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }
                }
            }
        }

        // layout switcher: click = layout menu, right click / scroll = next layout
        BarItem {
            id: layoutItem
            visible: !Wm.isLabwc          // labwc has no layouts
            Layout.leftMargin: 6
            label: "[" + (bar.mon.layout || "?") + "]"
            textColor: Theme.accentLight
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) Wm.cycleLayout();
                else Ui.toggleAt("layout", bar.centerOf(layoutItem), bar.screen.name);
            }
            onWheeled: delta => Wm.cycleLayout()
        }
    }

    // ============================== CENTER: focused window title
    // Centred on the bar. If that would run into the tags (left) or the modules (right), it
    // slides into the free gap, and is elided only when it does not fit there at all.
    TextMetrics {
        id: titleMetrics
        text: bar.title
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
        font.bold: true
    }
    Text {
        id: titleText
        readonly property real gap: 10
        readonly property real minX: left.x + left.width + gap
        readonly property real maxX: right.x - gap
        readonly property real free: Math.max(0, maxX - minX)

        // +4: TextMetrics and Text can differ by a pixel or two, which would cut a title that does fit
        width: Math.min(Math.ceil(titleMetrics.width) + 4, free)
        x: Math.round(Math.max(minX, Math.min((bar.width - width) / 2, maxX - width)))
        anchors.verticalCenter: parent.verticalCenter
        text: bar.title
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignHCenter
        color: Theme.accent
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
        font.bold: true
    }

    // ============================== RIGHT: status modules
    RowLayout {
        id: right
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        // music bar: animated bars while any player (music, or a video in a browser) is playing; look = settings popup
        Equalizer {
            id: eqItem
            visible: Settings.musicBar && Config.has("media") && Media.anyPlaying
            bars: Settings.musicBars
            speed: Settings.musicSpeed
            mode: Settings.musicColor
            onClicked: bar.openUnder("media", eqItem)
        }

        // media (MPRIS): click = player panel, right click = play / pause, middle = next, wheel = next / previous
        BarItem {
            id: mediaItem
            visible: Config.has("media") && Media.active !== null
            icon: Media.playing ? Theme.icPlay : Theme.icPause
            label: Media.active ? (Media.active.trackTitle || Media.active.identity) : ""
            // a long window title gets the room first: the track name shrinks (the title measures itself, so no layout loop)
            maxLabelWidth: titleMetrics.width > bar.width * 0.3 ? 90 : 150
            iconColor: Media.playing ? Theme.accentLight : Theme.dim
            textColor: Media.playing ? Theme.fg : Theme.dim
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) Media.toggle();
                else if (mouse.button === Qt.MiddleButton) Media.next();
                else Ui.toggleAt("media", bar.centerOf(mediaItem), bar.screen.name);
            }
            onWheeled: delta => { if (delta > 0) Media.prev(); else Media.next(); }
        }

        // fold / unfold the occasional modules (they stay visible while they have something to say)
        BarItem {
            visible: Config.has("extras")
            icon: Ui.extrasOpen ? Theme.icChevR : Theme.icChevL
            iconColor: Theme.dim
            onClicked: Ui.extrasOpen = !Ui.extrasOpen
        }

        // screen recording in progress: click = stop
        BarItem {
            visible: Screenshot.recording
            icon: Theme.icRecord
            label: "REC"
            pill: Theme.red
            onClicked: Screenshot.record()
        }

        // privacy: shows only while an app uses the microphone, a camera or a screen share
        // (red = camera / screen, amber = microphone only). Click = which apps, right click = same
        BarItem {
            id: privacyItem
            visible: Config.has("privacy") && Privacy.active
            icon: Privacy.icons
            label: Privacy.label
            maxLabelWidth: 110
            pill: Privacy.serious ? Theme.red : Theme.amber
            onClicked: Privacy.notifyDetails()
        }

        // keep awake: click = on / off (stays visible while on)
        BarItem {
            visible: Config.has("caffeine") && (bar.extras || Caffeine.on)
            icon: Theme.icCoffee
            iconColor: Caffeine.on ? Theme.yellow : Theme.dim
            onClicked: Caffeine.toggle()
        }

        // screenshot: click = options, right click = region shot right away
        BarItem {
            id: shotItem
            visible: Config.has("shot") && (bar.extras || Screenshot.busy)
            icon: Theme.icCamera
            iconColor: Screenshot.busy ? Theme.yellow : Theme.accentLight
            onClicked: mouse => {
                if (Screenshot.busy) Screenshot.cancel();            // yellow = running: click to cancel
                else if (mouse.button === Qt.RightButton) Screenshot.region();
                else Ui.toggle("shot", bar.screen.name);
            }
        }

        // clipboard history: click = open, right click = pause / resume recording
        BarItem {
            id: clipItem
            visible: Config.has("clip") && (bar.extras || Clip.paused)
            icon: Clip.paused ? Theme.icEyeOff : Theme.icClipboard
            iconColor: Clip.paused ? Theme.yellow : Theme.accentLight
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) Clip.togglePause();
                else Ui.toggle("clip", bar.screen.name);
            }
        }

        // night light (folded with the other occasional modules; stays visible while it is forced on / off or broken):
        // click = popup (auto / on / off, warmth), right click = switch on / off (a switch that matches the schedule goes back to auto), wheel = warmer / cooler
        BarItem {
            id: nightItem
            visible: Config.has("nightlight") && (bar.extras || NightLight.mode !== "auto" || NightLight.error !== "")
            icon: NightLight.active ? Theme.icNight : Theme.icDay
            iconColor: NightLight.mode !== "auto" ? Theme.yellow : (NightLight.active ? Theme.accentLight : Theme.dim)
            pill: NightLight.error !== "" ? Theme.red : "transparent"     // red = wlsunset failed to start
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) NightLight.toggle();
                else Ui.toggle("nightlight", bar.screen.name);
            }
            onWheeled: delta => NightLight.adjustTemp(delta > 0 ? 250 : -250)     // wheel = how warm
        }

        // notification center: click = open, right click = do not disturb
        BarItem {
            id: notifItem
            visible: Config.has("notifs")
            icon: Notifs.quiet ? Theme.icBellOff : Theme.icBell
            label: Notifs.unread > 0 ? String(Notifs.unread) : ""
            iconColor: Notifs.quiet ? Theme.yellow : (Notifs.unread > 0 ? Theme.white : Theme.accentLight)
            pill: Notifs.unread > 0 && !Notifs.quiet ? Theme.accent : "transparent"
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) Notifs.toggleDnd();
                else Ui.toggle("notifs", bar.screen.name);
            }
        }

        // package updates: shows only while updates are waiting. Click = list, right click = check again
        BarItem {
            id: updatesItem
            visible: Config.has("updates") && Settings.updatesOn && Updates.count > 0
            icon: Theme.icDownload
            label: String(Updates.count)
            iconColor: Theme.yellow
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) Updates.check();
                else Ui.toggle("updates", bar.screen.name);
            }
        }

        // KDE Connect (kdc.py): click = phone panel, right click = send clipboard to the phone(s)
        BarItem {
            id: kdcItem
            visible: Config.has("kdc") && Config.kdcEnabled
            icon: Kdc.icon
            label: Kdc.label
            maxLabelWidth: 110
            iconColor: Kdc.fatal !== "" || Kdc.lowBattery ? Theme.yellow : (Kdc.online.length > 0 ? Theme.accentLight : Theme.dim)
            pill: Kdc.pairRequests > 0 ? Theme.amber : "transparent"
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) Kdc.sendClipboard("");
                else Ui.toggle("kdc", bar.screen.name);
            }
        }

        // LocalSend (localsend.py): click = popup (devices, incoming requests, progress), right click = look for devices again.
        // Shown while Settings > LocalSend > "Enable LocalSend" is on
        BarItem {
            id: lsItem
            visible: Config.has("localsend") && Config.localsendEnabled
            icon: LocalSend.icon
            label: LocalSend.label
            maxLabelWidth: 80
            iconColor: LocalSend.fatal !== "" ? Theme.yellow : (LocalSend.up ? Theme.accentLight : Theme.dim)
            pill: LocalSend.pending > 0 || LocalSend.needPin > 0 ? Theme.amber : "transparent"
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) LocalSend.refresh();
                else Ui.toggle("localsend", bar.screen.name);
            }
        }

        // system monitor (off until switched on in Settings > Top bar): CPU, RAM and temperature.
        // click = popup with graphs, disk and network, right click = btop in the terminal
        BarItem {
            id: sysItem
            visible: Config.has("sysmon")
            icon: Theme.icChip
            label: SysInfo.cpu + "%  " + SysInfo.memPercent + "%" + (SysInfo.temp >= 0 ? "  " + SysInfo.temp + "°" : "")
            iconColor: SysInfo.cpu >= 90 || SysInfo.temp >= 85 ? Theme.yellow : Theme.accentLight
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) Quickshell.execDetached(Config.terminal.concat(["btop"]));
                else Ui.toggle("sysmon", bar.screen.name);
            }
        }

        // network speed (off until switched on): download / upload, click = the same popup as the system monitor
        BarItem {
            id: netspeedItem
            visible: Config.has("netspeed")
            icon: Theme.glyph(0xf05a9)
            label: "↓" + SysInfo.rate(SysInfo.rxBps, Settings.netspeedBits) + " ↑" + SysInfo.rate(SysInfo.txBps, Settings.netspeedBits)
            maxLabelWidth: 150
            onClicked: bar.openUnder("sysmon", netspeedItem)
        }

        // VPN: shows only while a VPN / WireGuard / tailscale tunnel is up. Click = network settings
        BarItem {
            visible: Config.has("vpn") && Vpn.active
            icon: Theme.glyph(0xf0582)
            label: Vpn.label
            maxLabelWidth: 100
            pill: Theme.green
            onClicked: SettingsApp.show("network")
        }

        // brightness (only when the machine has a backlight): click = slider, wheel = +/-5%
        BarItem {
            id: briItem
            visible: Config.has("brightness") && Brightness.available
            icon: Theme.icBrightness
            label: Brightness.percent + "%"
            onClicked: Ui.toggleAt("brightness", bar.centerOf(briItem), bar.screen.name)
            onWheeled: delta => Brightness.step((delta > 0 ? 1 : -1) * Settings.briStep / 100)
        }

        // volume: click = sound panel (volume, mic), right click = mute, middle click = mute mic, wheel = +/-5%
        BarItem {
            id: volItem
            visible: Config.has("volume")
            icon: bar.muted ? Theme.icVolMute
                : bar.vol < 0.34 ? Theme.icVolLow
                : bar.vol < 0.67 ? Theme.icVolMed : Theme.icVolHigh
            label: Math.round(bar.vol * 100) + "%"
                   + (bar.btBattery >= 0 ? "  " + Theme.icHeadset + " " + bar.btBattery + "%" : "")
                   + (Audio.mic && Audio.micMuted ? "  " + Theme.icMicOff : "")
            iconColor: bar.muted ? Theme.dim : Theme.accentLight
            textColor: bar.muted ? Theme.dim : Theme.fg
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) Audio.toggleMute();
                else if (mouse.button === Qt.MiddleButton) Audio.toggleMicMute();
                else Ui.toggleAt("audio", bar.centerOf(volItem), bar.screen.name);
            }
            onWheeled: delta => Audio.setVolume(bar.vol + (delta > 0 ? 0.05 : -0.05))
        }

        // bluetooth: click = devices, right click = on / off
        BarItem {
            id: btItem
            visible: Config.has("bluetooth") && !!Bluetooth.defaultAdapter
            icon: !bar.btOn ? Theme.icBtOff : (bar.btCount > 0 ? Theme.icBtOn : Theme.icBt)
            label: bar.btCount > 0 ? String(bar.btCount) : ""
            iconColor: !bar.btOn ? Theme.dim : (bar.btCount > 0 ? Theme.accent : Theme.accentLight)
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled;
                else Ui.toggle("bt", bar.screen.name);
            }
        }

        // keyboard layout (fr / ma): click = popup with the layouts, right click / wheel = next layout
        BarItem {
            id: kbItem
            visible: Config.has("keyboard") && (Wm.isMango || (Wm.isLabwc ? Labwc.kbName : XKb.name) !== "")
            icon: Theme.icKeyboard
            label: Wm.kbCode
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) Wm.switchKeyboard();
                else Ui.toggle("keyboard", bar.screen.name);
            }
            onWheeled: delta => Wm.switchKeyboard()
        }

        // weather (off until switched on; city and units in Settings > Top bar): click = details, right click = refresh
        BarItem {
            id: weatherItem
            visible: Config.has("weather")
            icon: Weather.icon
            label: Weather.label
            maxLabelWidth: 80
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) Weather.refresh();
                else Ui.toggle("weather", bar.screen.name);
            }
        }

        // clock: click = calendar and details, right click = switch time / date
        BarItem {
            id: clockItem
            visible: Config.has("clock")
            icon: Ui.clockDate ? Theme.icCalendar : Theme.icClock
            label: Ui.clockDate ? Qt.formatDateTime(clock.date, Settings.dateFormat) : Qt.formatDateTime(clock.date, Settings.timeFormat)
            iconColor: Theme.yellow
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) Ui.clockDate = !Ui.clockDate;
                else Ui.toggleAt("clock", bar.centerOf(clockItem), bar.screen.name);
            }
        }

        // battery: click = details (time left, power draw, health, power profile), right click = next power profile
        BarItem {
            id: batItem
            visible: Config.has("battery") && bar.hasBat
            icon: bar.batCharging ? Theme.icBatCharge : Theme.icBat[Math.min(10, Math.round(bar.batPct / 10))]
            label: bar.batPct + "%"
            pill: bar.batCharging ? Theme.green : (bar.batPct <= 15 ? Theme.red : "transparent")
            iconColor: bar.batPct <= 30 ? Theme.yellow : Theme.accentLight
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) {
                    const order = PowerProfiles.hasPerformanceProfile
                        ? [PowerProfile.PowerSaver, PowerProfile.Balanced, PowerProfile.Performance]
                        : [PowerProfile.PowerSaver, PowerProfile.Balanced];
                    PowerProfiles.profile = order[(order.indexOf(PowerProfiles.profile) + 1) % order.length];
                } else Ui.toggleAt("battery", bar.centerOf(batItem), bar.screen.name);
            }
        }

        // network (icon only): click = Wi-Fi panel, right click = Wi-Fi on / off
        BarItem {
            id: netItem
            visible: Config.has("network")
            icon: Net.icon
            iconColor: Net.kind === "none" ? Theme.dim : Theme.accentLight
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) Net.setRadio(!Net.radio);
                else Ui.toggle("wifi", bar.screen.name);
            }
        }

        // system tray
        Repeater {
            model: Config.has("tray") ? SystemTray.items : []
            delegate: MouseArea {
                id: trayItem
                required property var modelData

                Layout.preferredWidth: 26
                Layout.preferredHeight: 28
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                // click = the item's menu, right click = activate (open the app), middle = secondary action
                onClicked: mouse => {
                    if (mouse.button === Qt.MiddleButton) {
                        modelData.secondaryActivate();
                    } else if (mouse.button === Qt.RightButton) {
                        if (!modelData.onlyMenu) modelData.activate();
                        else if (modelData.hasMenu) openMenu();
                    } else if (modelData.hasMenu) {
                        openMenu();
                    } else {
                        modelData.activate();
                    }
                }
                function openMenu() {
                    // the menu is drawn by TrayMenu.qml in the panel overlay (full-screen, so
                    // x is in screen coordinates: the bar window starts at its left margin)
                    const p = trayItem.mapToItem(null, 0, 0);
                    Ui.openTray(modelData, bar.margins.left + p.x + trayItem.width / 2, bar.screen.name);
                }

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.radius
                    color: trayItem.containsMouse ? Theme.alt : "transparent"
                }
                IconImage {
                    anchors.centerIn: parent
                    implicitSize: 18
                    source: Icons.tray(trayItem.modelData.icon)
                }
            }
        }

        // settings: click = the MARWATU settings window, right click = reload the config
        BarItem {
            id: settingsItem
            visible: Config.has("settings")
            icon: Theme.icSettings
            iconColor: Theme.accentLight
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) Quickshell.reload(false);
                else SettingsApp.toggle();
            }
        }

        // quick settings (off until switched on): Wi-Fi, Bluetooth, do not disturb, night light, caffeine, volume, brightness, power profile
        BarItem {
            id: quickItem
            visible: Config.has("quick")
            icon: Theme.icQuick
            iconColor: Theme.accentLight
            onClicked: Ui.toggle("quick", bar.screen.name)
        }

        // QR code generator (off until switched on): click = popup (text or Wi-Fi), right click = the Wi-Fi network in use
        BarItem {
            id: qrItem
            visible: Config.has("qr")
            icon: Theme.icQr
            iconColor: Theme.accentLight
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) Qr.openWifi("");
                else bar.openUnder("qr", qrItem);
            }
        }

        // lock the screen (off until switched on; the power menu has it too)
        BarItem {
            visible: Config.has("lock")
            icon: Theme.icLock
            iconColor: Theme.accentLight
            onClicked: Ui.lock()
        }

        // power menu (lock / log out / reboot / shut down)
        BarItem {
            id: powerItem
            visible: Config.has("power")
            icon: Theme.icPower
            iconColor: Theme.accent
            onClicked: Ui.toggle("power", bar.screen.name)
        }
    }
}
