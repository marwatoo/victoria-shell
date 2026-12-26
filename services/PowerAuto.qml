import QtQuick
import Quickshell
import Quickshell.Services.UPower
import "../core"

// Power profile follows the charger (settings popup): one profile while plugged in, another on battery,
// power saver once the battery is at or below Settings.powerLow. It only acts when something changes (plug / unplug,
// crossing the low level, changing the setting), so a profile you pick by hand stays until the next change.
Scope {
    id: root

    readonly property var bat: UPower.displayDevice
    readonly property bool ok: !!(bat && bat.ready && bat.isLaptopBattery)
    readonly property int pct: ok ? Math.round(bat.percentage * 100) : 100
    readonly property bool onBattery: ok && bat.state === UPowerDeviceState.Discharging
    readonly property bool low: onBattery && Settings.powerLow > 0 && pct <= Settings.powerLow

    readonly property string wanted: (!Settings.powerAuto || !ok) ? ""
        : onBattery ? (low ? "power-saver" : Settings.powerBattery) : Settings.powerPlugged

    function profileFor(name) {
        if (name === "performance") return PowerProfiles.hasPerformanceProfile ? PowerProfile.Performance : PowerProfile.Balanced;
        if (name === "power-saver") return PowerProfile.PowerSaver;
        return PowerProfile.Balanced;
    }
    function apply() { if (wanted !== "") PowerProfiles.profile = profileFor(wanted); }

    onWantedChanged: apply()
    onLowChanged: {
        if (low && Settings.powerAuto)
            Quickshell.execDetached(["notify-send", "-a", "Battery", "-u", "low", "Power saver on", "Battery at " + pct + "%"]);
    }
    Component.onCompleted: apply()
}
