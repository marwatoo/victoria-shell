import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../components"

// Settings > Shell > Alt+Tab
MwPage {
    id: page

    MwGroup {
        title: "Alt+Tab"
        description: "A window switcher for Alt+Tab. Hold Alt and press Tab to step through the windows, let go of Alt to switch. "
                     + "Shift goes backwards, Esc cancels, a click picks. The key bindings are in your "
                     + "mango config (see mango/config.example.conf)."

        MwSwitchRow {
            title: "Use the Alt+Tab switcher"
            icon: Theme.glyph(0xf0570)
            checked: Settings.switcherEnabled
            onToggled: v => Settings.set("switcherEnabled", v)
        }
    }

    MwGroup {
        title: "Look"

        MwSegRow {
            title: "Style"
            subtitle: "Icons only, or cards with the app icon, name and window title"
            options: [{ v: "icons", label: "Icons" }, { v: "thumbs", label: "Thumbnails" }]
            current: Settings.switcherStyle
            onPicked: v => Settings.set("switcherStyle", v)
        }
        MwSpinRow {
            visible: Settings.switcherStyle === "thumbs"
            title: "Card width"
            from: 120; to: 360; step: 20
            value: Settings.switcherThumbW
            unit: " px"
            onMoved: v => Settings.set("switcherThumbW", v)
        }
        MwSpinRow {
            title: "Show after"
            subtitle: "A quick Alt+Tab that is let go before this just flips to the last window, without drawing anything"
            from: 0; to: 1000; step: 50
            value: Settings.switcherDelay
            unit: " ms"
            onMoved: v => Settings.set("switcherDelay", v)
        }
    }

    MwGroup {
        title: "What it steps through"

        MwSegRow {
            title: "Cycle between"
            subtitle: "Apps: one stop per app, it raises that app's last used window. Alt+` then steps through the windows of the app you are in"
            options: [{ v: "windows", label: "Windows" }, { v: "apps", label: "Apps" }]
            current: Settings.switcherCycle
            onPicked: v => Settings.set("switcherCycle", v)
        }
        MwSwitchRow {
            visible: Settings.switcherCycle === "windows"
            title: "Group windows by app"
            subtitle: "Windows of the same app sit next to each other instead of in last-used order"
            checked: Settings.switcherGroup
            onToggled: v => Settings.set("switcherGroup", v)
        }
    }
}
