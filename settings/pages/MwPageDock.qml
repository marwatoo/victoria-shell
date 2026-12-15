import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../../core"
import "../../dock"
import "../../services"
import "../components"
import "../../wm"

// Settings > Shell > Dock
MwPage {
    id: page

    property string query: ""
    readonly property var pins: Settings.dockPinned || []
    readonly property var found: {
        if (query.trim() === "") return [];
        const out = [];
        for (const e of Launcher.search(query)) {
            if (String(e.id).indexOf("#") >= 0) continue;          // desktop actions of an app
            if (Dock.isPinned(e.id)) continue;
            out.push(e);
            if (out.length >= 6) break;
        }
        return out;
    }

    MwGroup {
        title: "Dock"
        description: "A dock like Plank: your pinned apps, the apps that are running (with a dot), icons that grow under the pointer. "
                     + "Right click an icon for its menu. Key binding: qs ipc call dock toggle"

        MwSwitchRow {
            title: "Show the dock"
            icon: Theme.icApps
            checked: Settings.dockEnabled
            onToggled: v => Settings.set("dockEnabled", v)
        }
        MwSegRow {
            title: "Screens"
            subtitle: "Which monitors get a dock"
            options: [{ v: "all", label: "All" }, { v: "primary", label: "First one" }, { v: "focused", label: "Focused one" }]
            current: Settings.dockMonitors
            onPicked: v => Settings.set("dockMonitors", v)
        }
        MwSegRow {
            title: "Edge"
            options: [{ v: "bottom", label: "Bottom" }, { v: "left", label: "Left" }, { v: "right", label: "Right" }]
            current: Settings.dockPosition
            onPicked: v => Settings.set("dockPosition", v)
        }
        MwSegRow {
            title: "Alignment"
            subtitle: "Along that edge"
            options: [{ v: "start", label: "Start" }, { v: "center", label: "Center" }, { v: "end", label: "End" }]
            current: Settings.dockAlign
            onPicked: v => Settings.set("dockAlign", v)
        }
        MwSegRow {
            title: "Hiding"
            subtitle: "Auto-hide: it slides away until the pointer touches the screen edge. "
                      + "When a window is open: it hides while the tags you look at have windows"
            options: [{ v: "never", label: "Never" }, { v: "auto", label: "Auto-hide" }, { v: "dodge", label: "When a window is open" }]
            current: Settings.dockHide
            onPicked: v => Settings.set("dockHide", v)
        }
        MwSwitchRow {
            visible: Settings.dockHide === "never"
            title: "Keep windows clear of it"
            subtitle: Wm.isDwm ? "Asks dwm to keep the tiles clear of the dock. Only works if your dwm build reads struts from windows other than the bar" : "Windows tile around the dock instead of going under it"
            checked: Settings.dockReserve
            onToggled: v => Settings.set("dockReserve", v)
        }
        MwSpinRow {
            visible: Settings.dockHide !== "never"
            title: "Show after"
            subtitle: "How long the pointer rests on the edge before the dock slides in"
            from: 0; to: 2000; step: 50
            value: Settings.dockShowDelay
            unit: " ms"
            onMoved: v => Settings.set("dockShowDelay", v)
        }
        MwSpinRow {
            visible: Settings.dockHide !== "never"
            title: "Hide after"
            subtitle: "How long after the pointer leaves"
            from: 0; to: 3000; step: 100
            value: Settings.dockHideDelay
            unit: " ms"
            onMoved: v => Settings.set("dockHideDelay", v)
        }
    }

    MwGroup {
        title: "Look"

        MwSliderRow {
            title: "Icon size"
            from: 24; to: 96; step: 4
            value: Settings.dockIconSize
            unit: " px"
            onMoved: v => Settings.set("dockIconSize", v)
        }
        MwSwitchRow {
            title: "Zoom under the pointer"
            checked: Settings.dockZoom
            onToggled: v => Settings.set("dockZoom", v)
        }
        MwSliderRow {
            visible: Settings.dockZoom
            title: "Zoom"
            subtitle: "Size of the icon right under the pointer"
            from: 110; to: 220; step: 10
            value: Settings.dockZoomPct
            unit: " %"
            onMoved: v => Settings.set("dockZoomPct", v)
        }
        MwSpinRow {
            title: "Space between icons"
            from: 0; to: 24; step: 2
            value: Settings.dockSpacing
            unit: " px"
            onMoved: v => Settings.set("dockSpacing", v)
        }
        MwSpinRow {
            title: "Gap to the screen edge"
            from: 0; to: 48; step: 2
            value: Settings.dockMargin
            unit: " px"
            onMoved: v => Settings.set("dockMargin", v)
        }
        MwSliderRow {
            title: "Panel opacity"
            from: 0; to: 100; step: 5
            value: Settings.dockOpacity
            unit: " %"
            onMoved: v => Settings.set("dockOpacity", v)
        }
    }

    MwGroup {
        title: "Behavior"

        MwSwitchRow {
            title: "Apps button"
            subtitle: "First icon of the dock, opens the launcher"
            checked: Settings.dockLauncher
            onToggled: v => Settings.set("dockLauncher", v)
        }
        MwSwitchRow {
            title: "Show apps that are not pinned"
            subtitle: "Running apps get an icon while they run"
            checked: Settings.dockShowRunning
            onToggled: v => Settings.set("dockShowRunning", v)
        }
        MwSwitchRow {
            title: "Dot under running apps"
            subtitle: "One dot per window (three at most), the focused one is brighter"
            checked: Settings.dockIndicators
            onToggled: v => Settings.set("dockIndicators", v)
        }
        MwSwitchRow {
            title: "App names"
            subtitle: "A label above the icon under the pointer"
            checked: Settings.dockLabels
            onToggled: v => Settings.set("dockLabels", v)
        }
        MwSwitchRow {
            title: "Bounce while an app starts"
            checked: Settings.dockBounce
            onToggled: v => Settings.set("dockBounce", v)
        }
        MwInfoRow {
            title: "Window list"
            subtitle: Wm.isDwm ? "The dots and the focusing of windows come from dwm (dwm-msg) and xprop" : "The dots and the focusing of windows need the compositor to report its windows"
            value: Toplevels.list.length > 0 ? Toplevels.list.length + " windows seen" : "No windows reported"
        }
    }

    MwGroup {
        title: "Applets"
        description: "Small extras at the end of the dock, after the apps: a trash can, a clock, and separators to space things out. "
                     + "Right click one in the dock for its menu."

        MwInfoRow { visible: Dock.applets.length === 0; title: "No applets"; subtitle: "Add one below" }
        Repeater {
            model: Dock.applets
            delegate: MwRow {
                id: arow
                required property var modelData
                required property int index
                title: Dock.appletNames[modelData] || String(modelData)
                subtitle: modelData === "clock" ? (Settings.dockClockStyle === "digital" ? "Digital" : "Analogue")
                        : modelData === "trash" ? "Click opens the trash, right click empties it" : ""
                MwButton { kind: "flat"; icon: Theme.icChevU; enabled: arow.index > 0; onClicked: Dock.moveApplet(arow.index, -1) }
                MwButton { kind: "flat"; icon: Theme.icChevD; enabled: arow.index < Dock.applets.length - 1; onClicked: Dock.moveApplet(arow.index, 1) }
                MwButton { kind: "flat"; icon: Theme.icClose; onClicked: Dock.removeApplet(arow.index) }
            }
        }
        MwRow {
            title: "Add"
            MwButton { text: "Trash"; icon: Theme.icTrashAll; enabled: !Dock.hasApplet("trash"); onClicked: Dock.addApplet("trash") }
            MwButton { text: "Clock"; icon: Theme.icClock; enabled: !Dock.hasApplet("clock"); onClicked: Dock.addApplet("clock") }
            MwButton { text: "Separator"; onClicked: Dock.addApplet("separator") }
        }
        MwSegRow {
            visible: Dock.hasApplet("clock")
            title: "Clock style"
            subtitle: "Uses the 12 / 24 hour and seconds settings of Date & time"
            options: [{ v: "analog", label: "Analogue" }, { v: "digital", label: "Digital" }]
            current: Settings.dockClockStyle
            onPicked: v => Settings.set("dockClockStyle", v)
        }
    }

    MwGroup {
        title: "Pinned apps"
        description: "They stay in the dock when closed. Use the arrows to change the order."

        MwInfoRow { visible: page.pins.length === 0; title: "Nothing pinned"; subtitle: "Search an app below" }
        Repeater {
            model: page.pins
            delegate: MwRow {
                id: prow
                required property var modelData
                required property int index
                readonly property var entry: Dock.entryById(modelData)
                title: entry ? entry.name : String(modelData)
                subtitle: entry ? "" : "Not installed"
                IconImage {
                    visible: prow.entry !== null
                    implicitSize: 26
                    source: prow.entry ? Icons.path(prow.entry.icon, "application-x-executable") : ""
                }
                MwButton { kind: "flat"; icon: Theme.icChevU; enabled: prow.index > 0; onClicked: Dock.movePinned(String(prow.modelData).toLowerCase(), -1) }
                MwButton { kind: "flat"; icon: Theme.icChevD; enabled: prow.index < page.pins.length - 1; onClicked: Dock.movePinned(String(prow.modelData).toLowerCase(), 1) }
                MwButton { kind: "flat"; icon: Theme.icClose; onClicked: Dock.unpin(String(prow.modelData)) }
            }
        }
    }

    MwGroup {
        title: "Add an app"

        MwBlock {
            MwRow {
                title: "Search installed apps"
                Rectangle {
                    implicitWidth: 240
                    implicitHeight: 32
                    radius: 9
                    color: Theme.field
                    border.width: 1
                    border.color: search.activeFocus ? Theme.accent : Theme.border
                    TextInput {
                        id: search
                        anchors.fill: parent
                        anchors.leftMargin: 10; anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        selectByMouse: true
                        color: Theme.fg
                        selectionColor: Theme.accent
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                        onTextChanged: page.query = text
                    }
                    Text {
                        visible: search.text === ""
                        anchors.left: parent.left; anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Name of an app"
                        color: Theme.dim
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                    }
                }
            }
            Repeater {
                model: page.found
                delegate: MwRow {
                    id: frow
                    required property var modelData
                    title: modelData.name
                    subtitle: modelData.comment || modelData.genericName || ""
                    IconImage {
                        implicitSize: 26
                        source: Icons.path(frow.modelData.icon, "application-x-executable")
                    }
                    MwButton { text: "Pin"; icon: Theme.icPin; onClicked: Dock.pin(String(frow.modelData.id)) }
                }
            }
        }
    }
}
