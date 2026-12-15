import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../../services"
import "../components"

MwPage {
    id: page

    // keep the latitude / longitude fields while the person is typing, whatever the numbers are
    property bool locMode: NightLight.useLocation

    function validTime(s) { return /^([01]?\d|2[0-3]):[0-5]\d$/.test(s.trim()); }

    MwGroup {
        title: "Brightness"

        MwInfoRow { visible: !Brightness.available; title: "No backlight found"; subtitle: "Brightness control needs brightnessctl and a screen with a backlight" }
        MwSliderRow {
            visible: Brightness.available
            title: "Screen brightness"
            icon: Theme.icBrightness
            from: 2; to: 100; step: 1; unit: "%"
            value: Brightness.percent
            onMoved: v => Brightness.set(v / 100)
        }
        MwSwitchRow {
            visible: Brightness.available
            title: "Fade to the new brightness"
            subtitle: "The screen glides to the value instead of jumping (about 0.2 s)"
            checked: Settings.briSmooth
            onToggled: v => Settings.set("briSmooth", v)
        }
        MwSegRow {
            visible: Brightness.available
            title: "Step per key press"
            subtitle: "For  qs ipc call brightness up / down  and the mouse wheel over the bar"
            options: [{ v: 2, label: "2%" }, { v: 5, label: "5%" }, { v: 10, label: "10%" }]
            current: Settings.briStep
            onPicked: v => Settings.set("briStep", v)
        }
    }

    MwGroup {
        title: "Night light"
        description: Session.isDwm ? "Warms the screen colours in the evening (redshift, gammastep or xsct). The bar icon switches it on and off, the mouse wheel over it changes the warmth. The times are also used by Appearance > Light and dark by the sun."
                                   : "Warms the screen colours in the evening (wlsunset). The bar icon switches it on and off, the mouse wheel over it changes the warmth."

        MwSegRow {
            title: "Mode"
            subtitle: NightLight.error !== "" ? NightLight.error : NightLight.nextText
            icon: Theme.icNight
            options: [{ v: "auto", label: "Automatic" }, { v: "on", label: "Always on" }, { v: "off", label: "Off" }]
            current: NightLight.mode
            onPicked: v => NightLight.setMode(v)
        }
        MwSliderRow {
            title: "Night colour temperature"
            subtitle: "Lower = warmer"
            from: 2000; to: 5500; step: 50; unit: " K"
            value: NightLight.nightTemp
            onMoved: v => NightLight.setTemp(v)
        }
        MwSwitchRow {
            title: "Follow sunrise and sunset"
            subtitle: "Uses your coordinates instead of fixed times"
            checked: page.locMode
            onToggled: v => {
                page.locMode = v;
                if (v && !NightLight.useLocation) { Settings.set("nlLat", "33.57"); Settings.set("nlLon", "-7.59"); }
                if (!v) { Settings.set("nlLat", ""); Settings.set("nlLon", ""); }
            }
        }
        MwEntryRow {
            visible: page.locMode
            title: "Latitude"
            subtitle: "North is positive, for example 48.85"
            fieldWidth: 140
            text: Settings.nlLat
            onAccepted: v => Settings.set("nlLat", v.trim())
        }
        MwEntryRow {
            visible: page.locMode
            title: "Longitude"
            subtitle: "East is positive, for example 2.35"
            fieldWidth: 140
            text: Settings.nlLon
            onAccepted: v => Settings.set("nlLon", v.trim())
        }
        MwEntryRow {
            visible: !page.locMode
            title: "Night starts at"
            fieldWidth: 110
            text: Settings.nlNight
            placeholder: "19:30"
            onAccepted: v => { if (page.validTime(v)) Settings.set("nlNight", v.trim()); }
        }
        MwEntryRow {
            visible: !page.locMode
            title: "Night ends at"
            fieldWidth: 110
            text: Settings.nlDay
            placeholder: "07:00"
            onAccepted: v => { if (page.validTime(v)) Settings.set("nlDay", v.trim()); }
        }
        MwSpinRow {
            visible: Session.wayland          // wlsunset only
            title: "Fade time"
            subtitle: "How long the change between day and night takes"
            from: 0; to: 120; step: 5; unit: " min"
            value: Math.round(Settings.nlFade / 60)
            onMoved: v => Settings.set("nlFade", v * 60)
        }
    }

    MwGroup {
        title: "Screens"
        description: Session.isDwm ? "Resolution and position are set with xrandr (a line in start.sh)." : "Resolution and scale are set in your mango config (monitorrule, or monitor_rule on mango 0.18+)."

        Repeater {
            model: Quickshell.screens
            delegate: MwInfoRow {
                required property var modelData
                title: modelData.name
                subtitle: modelData.model || ""
                icon: Theme.icDesktop
                value: modelData.width + " × " + modelData.height
                       + (modelData.devicePixelRatio !== 1 ? "  @" + modelData.devicePixelRatio + "×" : "")
            }
        }
    }
}
