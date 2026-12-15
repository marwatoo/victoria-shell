import QtQuick
import QtQuick.Layouts
import Quickshell
import "../components"
import "../../wm"

// picom: window animations. Pick a style and a speed and press Apply: the `animations = ( ... )` list of the picom file is replaced
// (a copy of the original file is kept once as <file>.marwatu-bak). Per-app animations inside rules are not touched.
MwPage {
    id: page

    // what the file has now
    readonly property var anims: Picom.animations
    readonly property bool hasGeo: anims.some(a => a.triggers.indexOf("geometry") >= 0)
    readonly property string currentStyle: {
        const open = anims.find(a => a.triggers.indexOf("open") >= 0 || a.triggers.indexOf("show") >= 0);
        if (!open) return "none";
        if (open.preset === "appear") return "zoom";
        return open.props.indexOf("offset-y") >= 0 ? "slide" : "fade";
    }

    property string style: ""
    property real seconds: 0.28
    property int geo: -1
    readonly property string shownStyle: style !== "" ? style : currentStyle
    readonly property bool shownGeo: geo >= 0 ? geo === 1 : hasGeo

    Component.onCompleted: Picom.refresh()

    MwGroup {
        title: "Open and close"
        description: "How windows appear and disappear."
        MwSegRow {
            title: "Style"
            options: [{ v: "slide", label: "Slide" }, { v: "fade", label: "Fade" }, { v: "zoom", label: "Zoom" }, { v: "none", label: "None" }]
            current: page.shownStyle
            onPicked: v => page.style = v
        }
        MwSliderRow {
            visible: page.shownStyle !== "none"
            title: "Duration"
            from: 0.1; to: 0.8; step: 0.02; decimals: 2; unit: " s"
            value: page.seconds
            onMoved: v => page.seconds = v
        }
        MwSwitchRow {
            visible: page.shownStyle !== "none"
            title: "Slide when changing tag"
            subtitle: "dwm does not map or unmap windows on a tag change: it moves them off screen and back, which picom sees as a position change"
            checked: page.shownGeo
            onToggled: v => page.geo = v ? 1 : 0
        }
        MwRow {
            title: "Apply"
            subtitle: "Replaces the animations list of " + Picom.conf
            MwButton {
                text: "Apply"
                kind: "suggested"
                enabled: !Picom.busy
                onClicked: { Picom.animPreset(page.shownStyle, page.seconds, page.shownGeo); page.style = ""; page.geo = -1; }
            }
        }
    }

    MwGroup {
        title: "In the file now"
        MwInfoRow { visible: page.anims.length === 0; title: "No animations" }
        Repeater {
            model: page.anims
            delegate: MwInfoRow {
                required property var modelData
                title: modelData.triggers.join(", ")
                value: modelData.preset !== "" ? "preset " + modelData.preset : modelData.props.join(", ")
            }
        }
    }
}
