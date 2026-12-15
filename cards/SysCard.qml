import QtQuick
import QtQuick.Layouts
import Quickshell
import "../bar"
import "../core"
import "../services"
import "../settings/components"

// System monitor popup (bar module "sysmon", `qs ipc call panel toggle sysmon`): CPU, memory, temperature, disk, network, uptime.
Rectangle {
    id: card

    width: 340
    height: col.implicitHeight + 24
    radius: Theme.radius + 2
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    function pct(v) { return Math.round(v * 100) + "%"; }

    component Title: Text {
        color: Theme.accent
        font.family: Theme.font; font.pixelSize: Theme.fontSize + 1; font.bold: true
    }
    component Val: Text {
        color: Theme.fg
        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
    }

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        Title { text: "System" }

        // ---- CPU
        RowLayout {
            Layout.fillWidth: true
            Val { text: Theme.icChip + "  CPU"; color: Theme.accentLight; Layout.fillWidth: true }
            Val { text: SysInfo.cpu + "%"; font.bold: true }
            Val { visible: SysInfo.temp >= 0; text: "   " + SysInfo.temp + "°C"; color: SysInfo.temp >= 85 ? Theme.red : (SysInfo.temp >= 70 ? Theme.yellow : Theme.dim) }
        }
        Spark { Layout.fillWidth: true; values: SysInfo.cpuHist; scale: 1; color: Theme.accent }
        Val { text: "Load  " + SysInfo.load1.toFixed(2) + "   " + SysInfo.load5.toFixed(2) + "   " + SysInfo.load15.toFixed(2); color: Theme.dim }

        // ---- memory
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            Val { text: Theme.glyph(0xf035b) + "  Memory"; color: Theme.accentLight; Layout.fillWidth: true }
            Val { text: SysInfo.memUsedGb.toFixed(1) + " / " + SysInfo.memTotalGb.toFixed(1) + " GB"; font.bold: true }
        }
        Spark { Layout.fillWidth: true; values: SysInfo.memHist; scale: 1; color: Theme.accentLight }
        Val { visible: SysInfo.swapTotalGb > 0; text: "Swap  " + SysInfo.swapUsedGb.toFixed(1) + " / " + SysInfo.swapTotalGb.toFixed(1) + " GB"; color: Theme.dim }

        // ---- disk
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            Val { text: Theme.glyph(0xf02ca) + "  Disk  /"; color: Theme.accentLight; Layout.fillWidth: true }
            Val { text: SysInfo.diskUsedGb.toFixed(0) + " / " + SysInfo.diskTotalGb.toFixed(0) + " GB  (" + SysInfo.diskPercent + "%)"; font.bold: true }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 6
            radius: 3
            color: Theme.border
            Rectangle {
                width: parent.width * Math.min(1, SysInfo.diskPercent / 100)
                height: parent.height; radius: 3
                color: SysInfo.diskPercent >= 90 ? Theme.red : Theme.accent
            }
        }

        // ---- network
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            Val { text: Theme.glyph(0xf05a9) + "  Network"; color: Theme.accentLight; Layout.fillWidth: true }
            Val { text: "↓ " + SysInfo.rate(SysInfo.rxBps, Settings.netspeedBits) + "   ↑ " + SysInfo.rate(SysInfo.txBps, Settings.netspeedBits); font.bold: true }
        }
        Spark { Layout.fillWidth: true; values: SysInfo.rxHist; scale: SysInfo.rxPeak; color: Theme.green }
        Spark { Layout.fillWidth: true; values: SysInfo.txHist; scale: SysInfo.txPeak; color: Theme.yellow }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            Val { text: "Up  " + SysInfo.uptime; color: Theme.dim; Layout.fillWidth: true }
            MwButton { text: "btop"; icon: Theme.icChip; onClicked: { Ui.close(); Quickshell.execDetached(Config.terminal.concat(["btop"])); } }
        }
    }
}
