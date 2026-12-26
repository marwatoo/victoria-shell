import QtQuick
import Quickshell
import Quickshell.Services.UPower
import "../core"

// Battery messages (thresholds in Config.qml), sent through notify-send so they land in the
// notification center; the critical one is sticky. One instance, created in shell.qml.
//   batteryWarn      "Battery low"
//   batteryCritical  "Battery critically low"
//   batterySuspend   suspends the machine by itself (0 = never)
//   chargeNotify     "Charged to N%" while charging (0 = off; handy if you cap charging at 80)
Scope {
    id: root

    readonly property var bat: UPower.displayDevice
    readonly property bool ok: !!(bat && bat.ready && bat.isLaptopBattery)
    readonly property int pct: ok ? Math.round(bat.percentage * 100) : 100
    readonly property bool discharging: ok && bat.state === UPowerDeviceState.Discharging
    readonly property bool charging: ok && (bat.state === UPowerDeviceState.Charging
                                            || bat.state === UPowerDeviceState.FullyCharged)

    property int warned: 100     // lowest threshold already announced during this discharge
    property bool chargeTold: false

    function notify(title, body, urgency) {
        Quickshell.execDetached(["notify-send", "-a", "Battery", "-u", urgency,
                                 "-i", "battery-caution", title, body]);
    }

    function check() {
        if (!ok) return;
        if (charging) {
            warned = 100;                                              // charger plugged: arm again
            if (Config.chargeNotify > 0 && pct >= Config.chargeNotify && !chargeTold) {
                chargeTold = true;
                Quickshell.execDetached(["notify-send", "-a", "Battery", "-i", "battery-full-charged",
                                         "Charged to " + pct + "%", "You can unplug the charger"]);
            }
            return;
        }
        chargeTold = false;
        if (!discharging) return;
        if (Config.batterySuspend > 0 && pct <= Config.batterySuspend && warned > Config.batterySuspend) {
            warned = Config.batterySuspend;
            notify("Battery empty", pct + "% left - suspending now", "critical");
            Ui.suspend();
        } else if (pct <= Config.batteryCritical && warned > Config.batteryCritical) {
            warned = Config.batteryCritical;
            notify("Battery critically low", pct + "% left - plug in the charger now", "critical");
        } else if (pct <= Config.batteryWarn && warned > Config.batteryWarn) {
            warned = Config.batteryWarn;
            notify("Battery low", pct + "% left", "normal");
        }
    }

    onPctChanged: check()
    onChargingChanged: check()
    onDischargingChanged: check()
    onOkChanged: check()
    Component.onCompleted: check()
}
