import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../../services"
import "../components"

MwPage {
    id: page

    property string zoneFilter: ""
    property string manual: ""
    readonly property var zoneMatches: {
        const f = zoneFilter.trim().toLowerCase().replace(/ /g, "_");
        const all = TimeCtl.zones;
        if (f === "") return all.slice(0, 40);
        const out = [];
        for (let i = 0; i < all.length && out.length < 40; i++)
            if (all[i].toLowerCase().indexOf(f) >= 0) out.push(all[i]);
        return out;
    }

    SystemClock { id: clk; precision: SystemClock.Seconds }
    Component.onCompleted: TimeCtl.refresh()

    // big live clock
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 128
        radius: Marwatu.cardRadius
        color: Theme.alt
        border.width: 1; border.color: Theme.border
        Column {
            anchors.centerIn: parent
            spacing: 6
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDateTime(clk.date, Settings.clock24 ? "HH:mm:ss" : "h:mm:ss AP")
                color: Theme.white
                font.family: Theme.font; font.pixelSize: 40; font.bold: true
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDateTime(clk.date, "dddd, d MMMM yyyy") + (TimeCtl.timezone !== "" ? "  ·  " + TimeCtl.timezone : "")
                color: Theme.accentLight
                font.family: Theme.font; font.pixelSize: Theme.fontSize
            }
        }
    }

    MwGroup {
        title: "Bar clock"
        description: "How the clock in the bar and the calendar popup look."

        MwSwitchRow {
            title: "24-hour time"
            subtitle: Settings.clock24 ? "13:45" : "1:45 PM"
            checked: Settings.clock24
            onToggled: v => Settings.set("clock24", v)
        }
        MwSwitchRow {
            title: "Show seconds"
            checked: Settings.clockSeconds
            onToggled: v => Settings.set("clockSeconds", v)
        }
        MwChoiceRow {
            title: "Date format"
            subtitle: "Shown after a right click on the clock"
            options: [
                { v: "ddd d MMM",   label: Qt.formatDateTime(clk.date, "ddd d MMM") },
                { v: "ddd dd/MM",   label: Qt.formatDateTime(clk.date, "ddd dd/MM") },
                { v: "d MMMM",      label: Qt.formatDateTime(clk.date, "d MMMM") },
                { v: "dd/MM/yyyy",  label: Qt.formatDateTime(clk.date, "dd/MM/yyyy") },
                { v: "yyyy-MM-dd",  label: Qt.formatDateTime(clk.date, "yyyy-MM-dd") },
                { v: "MMM d",       label: Qt.formatDateTime(clk.date, "MMM d") }
            ]
            current: Settings.dateFormat
            onPicked: v => Settings.set("dateFormat", v)
        }
        MwSegRow {
            title: "Week starts on"
            options: [{ v: "mon", label: "Monday" }, { v: "sun", label: "Sunday" }]
            current: Settings.weekStart
            onPicked: v => Settings.set("weekStart", v)
        }
    }

    MwGroup {
        title: "System time"
        description: TimeCtl.message !== "" ? TimeCtl.message
                   : "Changing the time zone or the time asks for permission through polkit, so a polkit agent has to be running."

        MwSwitchRow {
            title: "Set the time automatically"
            subtitle: "Uses network time (NTP)"
            visible: TimeCtl.ntpKnown
            checked: TimeCtl.ntp
            onToggled: v => TimeCtl.setNtp(v)
        }
        MwInfoRow { title: "Time zone"; value: TimeCtl.timezone !== "" ? TimeCtl.timezone : "unknown" }
        MwBlock {
            MwEntryRow {
                title: "Change the time zone"
                subtitle: "Type part of a city or region, for example  casa  or  Paris"
                text: page.zoneFilter
                commitOnFocusOut: false
                placeholder: "Search…"
                onAccepted: v => page.zoneFilter = v
            }
            Rectangle {
                visible: page.zoneFilter.trim() !== ""
                Layout.fillWidth: true
                implicitHeight: zlist.implicitHeight + 12
                color: Theme.field
                ColumnLayout {
                    id: zlist
                    anchors.left: parent.left; anchors.right: parent.right
                    anchors.top: parent.top; anchors.topMargin: 6
                    spacing: 0
                    Text {
                        visible: page.zoneMatches.length === 0
                        Layout.margins: 12
                        text: "No time zone matches"
                        color: Theme.dim
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                    }
                    Repeater {
                        model: page.zoneMatches
                        delegate: MouseArea {
                            id: z
                            required property string modelData
                            Layout.fillWidth: true
                            implicitHeight: 32
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { TimeCtl.setZone(modelData); page.zoneFilter = ""; }
                            Rectangle { anchors.fill: parent; color: Theme.white; opacity: z.containsMouse ? 0.06 : 0 }
                            Text {
                                anchors.left: parent.left; anchors.leftMargin: Marwatu.pad + 4
                                anchors.verticalCenter: parent.verticalCenter
                                text: z.modelData
                                color: z.modelData === TimeCtl.timezone ? Theme.accentLight : Theme.fg
                                font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                            }
                        }
                    }
                }
            }
        }
        MwEntryRow {
            title: "Set the time by hand"
            subtitle: TimeCtl.ntp ? "Switch off automatic time first" : "Format:  2026-11-22 18:30:00  (Enter to apply)"
            enabled: !TimeCtl.ntp
            opacity: enabled ? 1 : 0.5
            fieldWidth: 220
            text: page.manual
            commitOnFocusOut: false
            placeholder: "YYYY-MM-DD HH:MM:SS"
            onAccepted: v => {
                if (/^\d{4}-\d{2}-\d{2}( \d{2}:\d{2}(:\d{2})?)?$/.test(v.trim())) { TimeCtl.setTime(v.trim()); page.manual = ""; }
                else TimeCtl.message = "Use the format YYYY-MM-DD HH:MM:SS";
            }
        }
    }
}
