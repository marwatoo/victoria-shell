pragma Singleton
import QtQuick
import Quickshell
import "../core"

// Light / dark theme by the sun. Uses the night light schedule (NightLight.scheduleNight: sunrise / sunset from the
// location, or the fixed day / night times), so both always change together.
// The theme only changes when the schedule crosses sunrise or sunset (or when the setting or one of the two
// themes is changed): picking another theme by hand in between stays until the next change.
Singleton {
    id: root

    readonly property bool active: Settings.loaded && Settings.themeAuto
    readonly property bool night: NightLight.scheduleNight
    readonly property string wanted: night ? Settings.themeNight : Settings.themeDay

    // shown under the switch in Settings > Appearance
    readonly property string nextText: {
        const sc = NightLight.schedule;
        if (sc.polar !== "") return sc.polar === "night" ? "Polar night: the night theme stays on" : "Midnight sun: the day theme stays on";
        return night ? "Day theme at " + NightLight.hhmm(sc.day) : "Night theme at " + NightLight.hhmm(sc.night);
    }

    function apply() {
        if (active && Theme.themes[wanted] !== undefined && Settings.theme !== wanted) Settings.set("theme", wanted);
    }
    onActiveChanged: apply()
    onNightChanged: apply()
    Connections {
        target: Settings
        function onThemeDayChanged()   { root.apply(); }
        function onThemeNightChanged() { root.apply(); }
    }
}
