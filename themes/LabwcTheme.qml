pragma Singleton
import QtQuick
import Quickshell
import "../core"
import "../wm"

// Writes the shell's colours into a marked block of ~/.config/labwc/themerc-override.
Singleton {
    id: root

    readonly property bool ready: true
    function hex(c) {
        const h = v => Math.round(v * 255).toString(16).padStart(2, "0");
        return "#" + h(c.r) + h(c.g) + h(c.b);
    }
    readonly property string wanted: {
        if (!Session.isLabwc || !Settings.loaded) return "";
        if (!Settings.labwcFollowTheme) return "off";
        return [
            "window.active.border.color=" + hex(Theme.accent),
            "window.inactive.border.color=" + hex(Theme.border),
            "window.active.title.bg.color=" + hex(Theme.alt),
            "window.inactive.title.bg.color=" + hex(Theme.bg),
            "window.active.label.text.color=" + hex(Theme.fg),
            "window.inactive.label.text.color=" + hex(Theme.dim),
            "window.active.button.unpressed.image.color=" + hex(Theme.fg),
            "window.inactive.button.unpressed.image.color=" + hex(Theme.dim),
            "menu.items.bg.color=" + hex(Theme.bg),
            "menu.items.text.color=" + hex(Theme.fg),
            "menu.items.active.bg.color=" + hex(Theme.accent),
            "menu.items.active.text.color=" + hex(Theme.accentText),
            "osd.bg.color=" + hex(Theme.bg),
            "osd.label.text.color=" + hex(Theme.fg),
            "osd.border.color=" + hex(Theme.border)
        ].join("\n");
    }
    function apply() {
        if (wanted !== "") LabwcConf.run(["theme"].concat(wanted === "off" ? [] : wanted.split("\n")));
    }
    onWantedChanged: Qt.callLater(root.apply)
    Component.onCompleted: Qt.callLater(root.apply)
}
