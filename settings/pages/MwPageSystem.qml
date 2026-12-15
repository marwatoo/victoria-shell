import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../core"
import "../../services"
import ".."
import "../components"
import "../../themes"
import "../../wm"

MwPage {
    id: page

    property bool armShell: false
    property bool armMango: false
    Timer { id: disarm; interval: 4000; onTriggered: { page.armShell = false; page.armMango = false; } }

    // The bigscreen shell is another Quickshell config (~/.config/quickshell/bigscreen). Offered only when its shell.qml exists.
    property bool hasBigscreen: false
    FileView {
        id: bigscreenFile
        path: Quickshell.env("HOME") + "/.config/quickshell/bigscreen/shell.qml"
        printErrors: false
        onLoaded: page.hasBigscreen = true
        onLoadFailed: page.hasBigscreen = false
    }
    onVisibleChanged: if (visible) bigscreenFile.reload()
    // Starts bigscreen after this shell has exited (so the two never fight over notifications or the lock), then quits.
    function switchToBigscreen() {
        Quickshell.execDetached(["sh", "-c", "sleep 0.7; exec setsid qs -c bigscreen >/dev/null 2>&1"]);
        Qt.quit();
    }

    MwGroup {
        title: "Package updates"

        MwSwitchRow {
            title: "Check for updates"
            subtitle: "The bar shows a badge while updates are waiting"
            checked: Settings.updatesOn
            onToggled: v => Settings.set("updatesOn", v)
        }
        MwSegRow {
            visible: Settings.updatesOn
            title: "Check every"
            options: [{ v: 1, label: "1 h" }, { v: 3, label: "3 h" }, { v: 6, label: "6 h" }, { v: 12, label: "12 h" }, { v: 24, label: "24 h" }]
            current: Settings.updatesHours
            onPicked: v => Settings.set("updatesHours", v)
        }
        MwInfoRow {
            title: "Status"
            value: Updates.checking ? "Checking…"
                 : Updates.unsupported ? "No supported package manager"
                 : Updates.lastChecked === 0 ? "First check runs shortly after start-up"
                 : Updates.count + " update" + (Updates.count === 1 ? "" : "s") + " (" + Updates.manager + "), "
                   + Qt.formatDateTime(new Date(Updates.lastChecked), "HH:mm")
        }
        MwRow {
            title: "Now"
            MwButton { text: "Check"; icon: Theme.icRefresh; onClicked: Updates.check() }
            MwButton { text: "Update"; icon: Theme.icDownload; kind: "suggested"; enabled: Updates.count > 0; onClicked: Updates.upgrade() }
        }
    }

    MwGroup {
        visible: Wm.isMango
        title: "MangoWC configuration"
        description: "Options changed in this window are saved in marwatu.conf and loaded after everything else in config.conf. Your own file is never rewritten, apart from the one source= line that “Link” adds."

        MwInfoRow { title: "mango version"; value: MangoTheme.version !== "" ? MangoTheme.version : "unknown" }
        MwInfoRow { title: "Option names"; subtitle: "Chosen from the mango version"; value: MangoTheme.style === "modern" ? "0.18 and newer" : "before 0.18" }
        MwInfoRow { title: "mmsg"; subtitle: "Chosen by trying the mango it talks to"
                    value: Mango.ipc === "json" ? "mmsg watch / dispatch" : Mango.ipc === "legacy" ? "mmsg -w / -d (older mango)" : "detecting..." }
        MwInfoRow { title: "Main config"; value: MangoConf.confPath; valueColor: MangoConf.missing ? Theme.red : Theme.dim }
        MwInfoRow { title: "MARWATU options"; value: MangoConf.overridePath }
        MwRow {
            title: "Loaded by config.conf"
            subtitle: MangoConf.linked ? "Yes" : "No: the changes have no effect until the file is linked"
            MwButton { visible: !MangoConf.linked; text: "Link"; kind: "suggested"; onClicked: MangoConf.link() }
            Text {
                visible: MangoConf.linked
                text: Theme.icCheck
                color: Theme.green
                font.family: Theme.font; font.pixelSize: Theme.iconSize + 2
            }
        }
        MwRow {
            title: "Apply"
            MwButton { text: "Reload mango"; onClicked: MangoConf.reload() }
            MwButton { text: "Read config again"; onClicked: MangoConf.refresh() }
            MwButton { text: "Edit config.conf"; onClicked: Quickshell.execDetached(["xdg-open", MangoConf.confPath]) }
        }
    }

    MwGroup {
        visible: Wm.isDwm
        title: "dwm and picom"
        description: "dwm's shortcuts, rules and layouts are compiled in (config.h): shown here, changed by editing config.h and rebuilding. picom is edited in place."
        MwInfoRow { title: "dwm-msg"; value: Dwm.online ? "answering (" + Config.dwmSocket + ")" : "not answering"; valueColor: Dwm.online ? Theme.green : Theme.red }
        MwInfoRow { title: "config.h"; value: DwmKeys.path !== "" ? DwmKeys.path : "not found"; valueColor: DwmKeys.missing ? Theme.red : Theme.dim }
        MwInfoRow { title: "start.sh"; value: Startup.file }
        MwInfoRow { title: "picom config"; value: Picom.conf; valueColor: Picom.missing ? Theme.yellow : Theme.dim }
        MwRow {
            title: "Apply"
            MwButton { text: "Read everything again"; onClicked: { Dwm.reloadStatic(); Dwm.refresh(); DwmKeys.reload(); Picom.refresh(); Startup.refresh(); } }
            MwButton { text: "Reload picom"; onClicked: Picom.reloadPicom() }
        }
    }

    MwGroup {
        title: "Diagnostics"
        description: "What the shell found at start-up. Install hints use the package manager of this machine (apt, dnf or pacman)."

        MwInfoRow {
            title: "Status"
            value: !Deps.checked ? "Checking…"
                 : (Deps.missing.length === 0 && !Deps.noLocker) ? "All required programs found"
                 : Deps.missing.length + " required program" + (Deps.missing.length === 1 ? "" : "s") + " missing"
            valueColor: !Deps.checked ? Theme.dim : (Deps.missing.length === 0 && !Deps.noLocker ? Theme.green : Theme.red)
        }
        Repeater {
            model: Deps.missing
            delegate: MwInfoRow {
                required property string modelData
                title: modelData
                subtitle: "Required"
                value: Deps.installHint(modelData)
                valueColor: Theme.red
            }
        }
        Repeater {
            model: Deps.missingOptional
            delegate: MwInfoRow {
                required property string modelData
                title: modelData
                subtitle: "Optional"
                value: Deps.installHint(modelData)
            }
        }
        MwRow {
            visible: Deps.missing.length > 0 || Deps.missingOptional.length > 0
            title: "Install"
            subtitle: "Copies one " + (Deps.manager === "dnf" ? "dnf" : Deps.manager === "pacman" ? "pacman" : "apt") + " command to the clipboard"
            MwButton {
                visible: Deps.missing.length > 0
                text: "Required"
                kind: "suggested"
                onClicked: Clip.copy(Deps.installCommand(Deps.missing))
            }
            MwButton {
                visible: Deps.missingOptional.length > 0
                text: "Everything"
                onClicked: Clip.copy(Deps.installCommand(Deps.missing.concat(Deps.missingOptional)))
            }
        }
        MwRow {
            title: "Check again"
            MwButton { text: "Check"; icon: Theme.icRefresh; onClicked: Deps.recheck() }
        }
    }

    MwGroup {
        title: "Programs"
        description: "The shell checks at start-up which programs it can use."

        MwInfoRow {
            title: "Missing (needed)"
            value: Deps.missing.length ? Deps.missing.join(", ") : "none"
            valueColor: Deps.missing.length ? Theme.red : Theme.green
        }
        MwInfoRow { title: "Not installed (optional)"; subtitle: Deps.missingOptional.length ? Deps.missingOptional.join(", ") : ""; value: Deps.missingOptional.length ? "" : "none" }
        MwInfoRow { visible: Deps.noLocker; title: "No screen locker found"; subtitle: "The built-in lock screen is off: install swaylock, gtklock, hyprlock or waylock, or turn it on in Power & Battery"; valueColor: Theme.red }
    }

    MwGroup {
        title: "Files"

        MwInfoRow { title: "Shell settings"; value: Store.dir + "/settings.json" }
        MwRow {
            title: "State folder"
            subtitle: "Clipboard, notifications, night light and these settings"
            MwButton { text: "Open"; onClicked: Quickshell.execDetached(["xdg-open", Store.dir]) }
        }
        MwRow {
            title: "Reload the shell"
            MwButton { text: "Reload"; onClicked: Quickshell.reload(false) }
            MwButton { text: "Full restart"; onClicked: Quickshell.reload(true) }
        }
    }

    MwGroup {
        title: "Backup"
        description: Wm.isMango ? "Copies settings.json (the shell) and marwatu.conf (MangoWC options) to a folder, so you can try themes and come back." : "Copies settings.json (the shell settings) to a folder, so you can try themes and come back."

        MwRow {
            title: "Export"
            subtitle: "Saves a dated copy in " + SettingsBackup.baseDir
            MwButton { text: "Export now"; kind: "suggested"; enabled: !SettingsBackup.busy; onClicked: SettingsBackup.exportNow() }
        }
        MwEntryRow {
            title: "Import from"
            subtitle: Wm.isMango ? "A folder with settings.json and / or marwatu.conf. Type it, press Enter, then Import" : "A folder with settings.json. Type it, press Enter, then Import"
            text: SettingsBackup.importDir
            placeholder: "~/marwatu-backup/latest"
            commitOnFocusOut: false
            onAccepted: v => SettingsBackup.importDir = v.trim()
            MwButton { text: "Import"; enabled: !SettingsBackup.busy; onClicked: SettingsBackup.importNow() }
        }
        MwInfoRow {
            visible: SettingsBackup.message !== ""
            title: SettingsBackup.ok ? "Done" : "Problem"
            value: SettingsBackup.message
            valueColor: SettingsBackup.ok ? Theme.green : Theme.red
        }
    }

    MwGroup {
        title: "Reset"

        MwRow {
            visible: page.hasBigscreen
            title: "Switch to bigscreen"
            subtitle: "Closes this shell and starts  qs -c bigscreen"
            MwButton { text: "Switch"; kind: "suggested"; onClicked: page.switchToBigscreen() }
        }

        MwRow {
            title: "Reset shell settings"
            subtitle: page.armShell ? "Click again to confirm" : "Theme, bar modules, clock, notifications ... back to the defaults"
            danger: page.armShell
            MwButton {
                text: page.armShell ? "Confirm" : "Reset"
                kind: "destructive"
                onClicked: {
                    if (page.armShell) { Settings.resetAll(); page.armShell = false; }
                    else { page.armShell = true; disarm.restart(); }
                }
            }
        }
        MwRow {
            visible: Wm.isMango
            title: "Reset MangoWC options"
            subtitle: page.armMango ? "Click again to confirm" : "Empties marwatu.conf: mango uses config.conf alone again"
            danger: page.armMango
            MwButton {
                text: page.armMango ? "Confirm" : "Reset"
                kind: "destructive"
                onClicked: {
                    if (page.armMango) { MangoConf.resetAll(); page.armMango = false; }
                    else { page.armMango = true; disarm.restart(); }
                }
            }
        }
    }
}
