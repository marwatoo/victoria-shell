import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../../services"
import "../../themes"
import "../components"

MwPage {
    id: page

    readonly property var colorKeys: MangoTheme.keys[MangoTheme.style === "modern" ? "modern" : "legacy"]
    readonly property var mangoColors: [
        { k: page.colorKeys.root,       label: "Background (root)", def: "0x282a36ff" },
        { k: page.colorKeys.border,     label: "Window border",     def: "0x44475aff" },
        { k: page.colorKeys.focus,      label: "Focused border",    def: "0x8a63d2ff" },
        { k: page.colorKeys.scratchpad, label: "Scratchpad border", def: "0xbd93f9ff" },
        { k: page.colorKeys.urgent,     label: "Urgent border",     def: "0xc73b4bff" }
    ]
    readonly property var transitions: ["fade", "simple", "wipe", "grow", "center", "outer", "any", "random", "none"]

    MwMangoNotice {}

    // ------------------------------------------------------------ theme
    Repeater {
        model: [
            { title: "Dark themes",  ids: Theme.darkIds,  note: "Applied at once to the bar, the popups, the lock screen and this window." },
            { title: "Light themes", ids: Theme.lightIds, note: "Light palettes keep text readable on coloured pills: icons and labels switch to darker shades." }
        ]
        delegate: MwGroup {
            id: tg
            required property var modelData
            title: tg.modelData.title
            description: tg.modelData.note

            Item {
                Layout.fillWidth: true
                implicitHeight: flow.implicitHeight + 28

                Flow {
                    id: flow
                    x: 14; y: 14
                    width: parent.width - 28
                    spacing: 10

                    Repeater {
                        model: tg.modelData.ids
                        delegate: MouseArea {
                            id: sw
                            required property string modelData
                            readonly property var p: Theme.themes[modelData]
                            readonly property bool cur: Settings.theme === modelData
                            width: Math.floor((flow.width - 20) / 3)
                            height: 62
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Settings.set("theme", modelData)

                            Rectangle {
                                anchors.fill: parent
                                radius: 12
                                color: sw.p.bg
                                border.width: sw.cur ? 2 : 1
                                border.color: sw.cur ? sw.p.accent : (sw.containsMouse ? sw.p.dim : sw.p.border)
                                Behavior on border.color { ColorAnimation { duration: 120 } }
                                Column {
                                    anchors.centerIn: parent
                                    spacing: 8
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: sw.p.name
                                        color: sw.p.fg
                                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 2; font.bold: true
                                    }
                                    Row {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        spacing: 5
                                        Repeater {
                                            model: [sw.p.accent, sw.p.accentLight, sw.p.yellow, sw.p.red, sw.p.green]
                                            delegate: Rectangle { required property var modelData; width: 12; height: 12; radius: 6; color: modelData }
                                        }
                                    }
                                }
                                Text {
                                    visible: sw.cur
                                    anchors.right: parent.right; anchors.top: parent.top
                                    anchors.margins: 6
                                    text: Theme.icCheck
                                    color: sw.p.accent
                                    font.family: Theme.font; font.pixelSize: Theme.iconSize - 2
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------ automatic light / dark
    MwGroup {
        title: "Light and dark by the sun"
        description: "Switches the theme at sunrise and sunset. It uses the same times as the night light (Display & Night light: your location, or the fixed times)."

        MwSwitchRow {
            title: "Switch themes automatically"
            subtitle: ThemeSchedule.nextText
            checked: Settings.themeAuto
            onToggled: v => Settings.set("themeAuto", v)
        }
        MwChoiceRow {
            visible: Settings.themeAuto
            title: "Daytime theme"
            options: Theme.lightIds.concat(Theme.darkIds).map(id => ({ v: id, label: Theme.themes[id].name }))
            current: Settings.themeDay
            onPicked: v => Settings.set("themeDay", v)
        }
        MwChoiceRow {
            visible: Settings.themeAuto
            title: "Night theme"
            options: Theme.darkIds.concat(Theme.lightIds).map(id => ({ v: id, label: Theme.themes[id].name }))
            current: Settings.themeNight
            onPicked: v => Settings.set("themeNight", v)
        }
    }

    // ------------------------------------------------------------ mango colours
    MwGroup {
        visible: Session.isMango
        title: "MangoWC colours"
        description: "Window borders and the background colour are written to ~/.config/mango/theme.conf whenever the theme changes."

        MwSwitchRow {
            title: "Follow the shell theme"
            subtitle: "Turn off to choose the colours yourself (saved in marwatu.conf)"
            checked: Settings.mangoFollowTheme
            onToggled: v => Settings.set("mangoFollowTheme", v)
        }
        Repeater {
            model: Settings.mangoFollowTheme ? [] : page.mangoColors
            delegate: MwMColor {
                required property var modelData
                title: modelData.label
                key: modelData.k
                def: modelData.def
            }
        }
    }

    // ------------------------------------------------------------ foot terminal
    MwGroup {
        title: "Foot terminal"
        description: "Colours are written to ~/.config/foot/theme.ini whenever the theme changes (foot.ini gets an include= line once), so new windows start with the active theme and open ones are recoloured at once."

        MwSwitchRow {
            title: "Follow the shell theme"
            subtitle: "Turn off to use the colours of your own foot.ini again"
            checked: Settings.footFollowTheme
            onToggled: v => Settings.set("footFollowTheme", v)
        }
        MwSwitchRow {
            title: "Recolour open terminals"
            subtitle: "Applies the theme at once to windows that are already open"
            enabled: Settings.footFollowTheme
            checked: Settings.footLive
            onToggled: v => Settings.set("footLive", v)
        }
    }

    // ------------------------------------------------------------ st terminal
    MwGroup {
        title: "st terminal"
        description: "Needs st built with the mango-theme patch. Colours are written to $XDG_RUNTIME_DIR/st-theme whenever the theme changes, and every open st window follows at once."

        MwSwitchRow {
            title: "Follow the shell theme"
            subtitle: "Turn off to go back to the colours compiled into st (the file is removed)"
            checked: Settings.stFollowTheme
            onToggled: v => Settings.set("stFollowTheme", v)
        }
    }

    // ------------------------------------------------------------ micro editor
    MwGroup {
        title: "micro editor"
        description: "Colours are written to ~/.config/micro/colorschemes/mango.micro whenever the theme changes (settings.json gets \"colorscheme\": \"mango\" once). New micro windows start with it and one that is already open reloads it by itself within a second."

        MwSwitchRow {
            title: "Follow the shell theme"
            subtitle: "Turn off to get your previous colour scheme back"
            checked: Settings.microFollowTheme
            onToggled: v => Settings.set("microFollowTheme", v)
        }
    }

    // ------------------------------------------------------------ typography + shape
    MwGroup {
        title: "Text and shape"

        MwEntryRow {
            title: "Font"
            subtitle: "Has to be a Nerd Font: every icon is drawn with it. Empty = JetBrainsMonoNL NFP"
            text: Settings.fontFamily
            placeholder: "JetBrainsMonoNL NFP"
            onAccepted: v => Settings.set("fontFamily", v.trim())
        }
        MwSpinRow {
            title: "Font size"
            from: 10; to: 20; unit: " px"
            value: Settings.fontSize
            onMoved: v => Settings.set("fontSize", v)
        }
        MwSpinRow {
            title: "Corner radius"
            from: 0; to: 16; unit: " px"
            value: Settings.radius
            onMoved: v => Settings.set("radius", v)
        }
        MwSpinRow {
            title: "Bar height"
            from: 28; to: 52; step: 2; unit: " px"
            value: Settings.barHeight
            onMoved: v => Settings.set("barHeight", v)
        }
    }

    // ------------------------------------------------------------ cursor
    MwGroup {
        visible: Session.isMango
        title: "Mouse pointer"
        description: "Read by mango when a window gets the pointer; some programs need a restart to notice."

        MwMEntry { title: "Cursor theme"; subtitle: "A folder name from ~/.icons or /usr/share/icons"; key: "cursor_theme"; def: "default" }
        MwMSpin  { title: "Cursor size"; key: "cursor_size"; def: 24; from: 16; to: 64; step: 4; unit: " px" }
    }

    // ------------------------------------------------------------ wallpaper
    MwGroup {
        title: "Wallpaper"

        MwRow {
            title: "Picture"
            subtitle: Settings.wallpaper !== "" ? Settings.wallpaper : "Nothing picked yet"
            icon: Theme.icImage
            MwButton { text: "Choose…"; onClicked: Ui.toggleNamed("wallpaper") }
            MwButton { icon: Theme.icShuffle; onClicked: Wallpaper.random() }
        }
        MwEntryRow {
            title: "Folder"
            subtitle: "Pictures are searched three levels deep. Empty = ~/Pictures/Wallpapers"
            text: Settings.wallpaperDir
            placeholder: "~/Pictures/Wallpapers"
            onAccepted: v => { Settings.set("wallpaperDir", v.trim()); Wallpaper.refresh(); }
        }
        MwChoiceRow {
            visible: Session.wayland
            title: "Transition"
            subtitle: "Only awww / swww can cross-fade"
            options: page.transitions.map(t => ({ v: t, label: t.charAt(0).toUpperCase() + t.slice(1) }))
            current: Settings.wallpaperTransition
            onPicked: v => Settings.set("wallpaperTransition", v)
        }
        MwSpinRow {
            visible: Session.wayland
            title: "Transition time"
            from: 0.2; to: 5; step: 0.2; decimals: 1; unit: " s"
            value: Settings.wallpaperDuration
            onMoved: v => Settings.set("wallpaperDuration", v)
        }
    }
}
