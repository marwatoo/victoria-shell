import QtQuick
import QtQuick.Layouts
import Quickshell
import "../core"

// Clock popup (right click on the clock): time, full date, week / day of year, month calendar.
Rectangle {
    id: card

    width: 300
    height: col.implicitHeight + 24
    radius: Theme.radius + 2
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    SystemClock { id: sec; precision: SystemClock.Seconds; enabled: card.visible }

    // month being displayed (first of the month)
    property date shown: new Date(sec.date.getFullYear(), sec.date.getMonth(), 1)
    onVisibleChanged: if (visible) shown = new Date(sec.date.getFullYear(), sec.date.getMonth(), 1)

    function today() { shown = new Date(sec.date.getFullYear(), sec.date.getMonth(), 1); }
    function shiftMonth(n) { shown = new Date(shown.getFullYear(), shown.getMonth() + n, 1); }

    // ISO 8601 week number
    function isoWeek(d) {
        const t = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()));
        const day = t.getUTCDay() || 7;
        t.setUTCDate(t.getUTCDate() + 4 - day);
        const y0 = new Date(Date.UTC(t.getUTCFullYear(), 0, 1));
        return Math.ceil(((t - y0) / 86400000 + 1) / 7);
    }
    function dayOfYear(d) {
        return Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate())
                         - new Date(d.getFullYear(), 0, 0)) / 86400000);
    }
    function utcOffset(d) {
        const m = -d.getTimezoneOffset();
        const s = m < 0 ? "-" : "+";
        const a = Math.abs(m);
        return "UTC" + s + Math.floor(a / 60) + (a % 60 ? ":" + String(a % 60).padStart(2, "0") : "");
    }

    // 42 cells, Monday first
    readonly property var cells: {
        const first = shown;
        const lead = Settings.weekStart === "sun" ? first.getDay() : (first.getDay() + 6) % 7;
        const start = new Date(first.getFullYear(), first.getMonth(), 1 - lead);
        const now = sec.date;
        const out = [];
        for (let i = 0; i < 42; i++) {
            const d = new Date(start.getFullYear(), start.getMonth(), start.getDate() + i);
            out.push({
                day: d.getDate(),
                inMonth: d.getMonth() === first.getMonth(),
                today: d.getFullYear() === now.getFullYear() && d.getMonth() === now.getMonth()
                       && d.getDate() === now.getDate(),
                weekend: d.getDay() === 0 || d.getDay() === 6
            });
        }
        return out;
    }

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        // time + date
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: Qt.formatDateTime(sec.date, "HH:mm:ss")
            color: Theme.white
            font.family: Theme.font; font.pixelSize: 30; font.bold: true
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: Qt.formatDateTime(sec.date, "dddd, d MMMM yyyy")
            color: Theme.accentLight
            font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true
        }
        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: "week " + card.isoWeek(sec.date) + "  ·  day " + card.dayOfYear(sec.date)
                  + "  ·  " + card.utcOffset(sec.date) + " (" + Qt.formatDateTime(sec.date, "t") + ")"
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 2
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.border }

        // month navigation
        RowLayout {
            Layout.fillWidth: true
            MouseArea {
                Layout.preferredWidth: 28; Layout.preferredHeight: 24
                hoverEnabled: true
                onClicked: card.shiftMonth(-1)
                Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
                Text { anchors.centerIn: parent; text: "‹"; color: Theme.accentLight
                       font.family: Theme.font; font.pixelSize: Theme.fontSize + 4; font.bold: true }
            }
            MouseArea {
                Layout.fillWidth: true; Layout.preferredHeight: 24
                hoverEnabled: true
                onClicked: card.shown = new Date(sec.date.getFullYear(), sec.date.getMonth(), 1)   // back to today
                Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
                Text { anchors.centerIn: parent; text: Qt.formatDateTime(card.shown, "MMMM yyyy")
                       color: Theme.fg
                       font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true }
            }
            MouseArea {
                Layout.preferredWidth: 28; Layout.preferredHeight: 24
                hoverEnabled: true
                onClicked: card.shiftMonth(1)
                Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
                Text { anchors.centerIn: parent; text: "›"; color: Theme.accentLight
                       font.family: Theme.font; font.pixelSize: Theme.fontSize + 4; font.bold: true }
            }
        }

        // weekday header
        GridLayout {
            Layout.fillWidth: true
            columns: 7
            columnSpacing: 0
            rowSpacing: 0
            Repeater {
                model: Settings.weekStart === "sun" ? ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"] : ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                delegate: Text {
                    required property string modelData
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    Layout.preferredWidth: 1
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData
                    color: Theme.dim
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 3; font.bold: true
                }
            }
        }

        // days
        GridLayout {
            Layout.fillWidth: true
            columns: 7
            columnSpacing: 0
            rowSpacing: 2
            Repeater {
                model: card.cells
                delegate: Item {
                    id: cell
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 28

                    Rectangle {
                        anchors.centerIn: parent
                        width: 28; height: 26
                        radius: Theme.radius
                        color: cell.modelData.today ? Theme.accent : "transparent"
                    }
                    Text {
                        anchors.centerIn: parent
                        text: cell.modelData.day
                        color: cell.modelData.today ? Theme.accentText
                             : !cell.modelData.inMonth ? Theme.border
                             : cell.modelData.weekend ? Theme.accentLight : Theme.fg
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                        font.bold: cell.modelData.today
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: "right click on the bar: date / time  ·  ←→ month  ·  T today"
            color: Theme.border
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }
    }
}
