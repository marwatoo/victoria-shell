import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import "../../core"
import "../../services"
import "../components"

MwPage {
    id: page

    // "Browse…" for the lock screen picture: whichever file dialog is installed
    Process {
        id: pick
        command: ["sh", "-c",
            'if command -v zenity >/dev/null 2>&1; then zenity --file-selection --title="Lock screen picture" --file-filter="Pictures | *.png *.jpg *.jpeg *.webp *.bmp *.gif" 2>/dev/null; '
            + 'elif command -v kdialog >/dev/null 2>&1; then kdialog --getopenfilename "$HOME" "image/*" 2>/dev/null; '
            + 'elif command -v yad >/dev/null 2>&1; then yad --file --title="Lock screen picture" 2>/dev/null; fi']
        stdout: StdioCollector {
            onStreamFinished: { const t = text.trim(); if (t !== "") Settings.set("lockImage", t); }
        }
    }

    readonly property var bat: UPower.displayDevice
    readonly property bool hasBat: !!(bat && bat.ready && bat.isLaptopBattery)

    readonly property var profileOptions: {
        const o = [{ v: PowerProfile.PowerSaver, label: "Power saver" }, { v: PowerProfile.Balanced, label: "Balanced" }];
        if (PowerProfiles.hasPerformanceProfile) o.push({ v: PowerProfile.Performance, label: "Performance" });
        return o;
    }

    MwGroup {
        title: "Power mode"
        description: "Needs power-profiles-daemon."

        MwSegRow {
            title: "Profile now"
            subtitle: "A profile picked here stays until the charger changes (with the automatic mode below)"
            icon: Theme.icChip
            options: page.profileOptions
            current: PowerProfiles.profile
            onPicked: v => { PowerProfiles.profile = v; }
        }
        MwSwitchRow {
            title: "Follow the charger automatically"
            subtitle: "One profile while plugged in, another on battery"
            checked: Settings.powerAuto
            onToggled: v => Settings.set("powerAuto", v)
        }
        MwSegRow {
            visible: Settings.powerAuto
            title: "Plugged in"
            options: [{ v: "balanced", label: "Balanced" }, { v: "performance", label: "Performance" }]
            current: Settings.powerPlugged
            onPicked: v => Settings.set("powerPlugged", v)
        }
        MwSegRow {
            visible: Settings.powerAuto
            title: "On battery"
            options: [{ v: "balanced", label: "Balanced" }, { v: "power-saver", label: "Saver" }]
            current: Settings.powerBattery
            onPicked: v => Settings.set("powerBattery", v)
        }
        MwSegRow {
            visible: Settings.powerAuto
            title: "Power saver at or below"
            options: [{ v: 0, label: "Off" }, { v: 10, label: "10%" }, { v: 20, label: "20%" }, { v: 30, label: "30%" }]
            current: Settings.powerLow
            onPicked: v => Settings.set("powerLow", v)
        }
    }

    MwGroup {
        visible: page.hasBat
        title: "Battery"
        description: "Messages come through the notification center. Set a value to 0 to switch it off."

        MwInfoRow {
            title: "Charge"
            icon: Theme.icBat[Math.min(10, Math.round(page.bat.percentage * 10))]
            value: Math.round(page.bat.percentage * 100) + "%"
        }
        MwSpinRow { title: "“Battery low” at";             from: 0; to: 50; step: 1; unit: "%"; value: Settings.batteryWarn;     onMoved: v => Settings.set("batteryWarn", v) }
        MwSpinRow { title: "“Critically low” at";          from: 0; to: 30; step: 1; unit: "%"; value: Settings.batteryCritical; onMoved: v => Settings.set("batteryCritical", v) }
        MwSpinRow { title: "Suspend by itself at";         from: 0; to: 15; step: 1; unit: "%"; value: Settings.batterySuspend;  onMoved: v => Settings.set("batterySuspend", v) }
        MwSpinRow {
            title: "Tell me when charging reaches"
            subtitle: "Handy if you stop the charge at 80%"
            from: 0; to: 100; step: 5; unit: "%"
            value: Settings.chargeNotify
            onMoved: v => Settings.set("chargeNotify", v)
        }
    }

    MwGroup {
        title: "Lock screen"
        description: Session.isDwm ? "Victoria Shell has its own lock screen. The password is checked by PAM. Under dwm (X11) it covers every monitor with a window and takes the whole keyboard (marwatu-xlock.py), which is as strong as i3lock / slock, not as strong as a Wayland session lock. If you switch it off, xfce4-screensaver / i3lock / slock is used instead. Remove xfce4-screensaver from start.sh when you use the built-in one, or the screen is locked twice."
                              : "Victoria Shell has its own lock screen. The password is checked by PAM (like swaylock) and the screen is locked with the ext-session-lock protocol, so nothing can be seen or typed into while it is locked. If you switch it off, swaylock / gtklock / hyprlock / waylock is used instead. Remove swayidle / gtklock from your autostart when you use the built-in one."

        MwSwitchRow {
            title: "Use the built-in lock screen"
            icon: Theme.icLock
            checked: Settings.lockBuiltin
            onToggled: v => Settings.set("lockBuiltin", v)
        }
        MwSegRow {
            visible: Settings.lockBuiltin
            title: "Lock when idle for"
            subtitle: "Playing video or the coffee cup in the bar stops it from locking"
            options: [{ v: 0, label: "Never" }, { v: 1, label: "1 min" }, { v: 2, label: "2 min" }, { v: 5, label: "5 min" },
                      { v: 10, label: "10 min" }, { v: 15, label: "15 min" }, { v: 30, label: "30 min" }]
            current: Settings.lockIdleMin
            onPicked: v => Settings.set("lockIdleMin", v)
        }
        MwSwitchRow {
            visible: Settings.lockBuiltin
            title: "Lock on suspend, lid close and “loginctl lock-session”"
            subtitle: "Listens to logind (needs dbus-monitor and systemd-inhibit)"
            checked: Settings.lockOnLogind
            onToggled: v => Settings.set("lockOnLogind", v)
        }
        MwRow {
            title: "Lock now"
            subtitle: "Key binding:  qs -c victoria-shell ipc call lock lock"
            MwButton { text: "Lock"; kind: "suggested"; onClicked: Ui.lock() }
        }
    }

    MwGroup {
        visible: Settings.lockBuiltin
        title: "Lock screen: background"
        description: "A picture behind the clock, blurred and tinted. Without a picture the screen is the plain tint colour."

        MwSwitchRow {
            title: "Show a picture"
            subtitle: "Your own picture below, or the wallpaper picked in Appearance"
            checked: Settings.lockWallpaper
            onToggled: v => Settings.set("lockWallpaper", v)
        }
        MwEntryRow {
            visible: Settings.lockWallpaper
            title: "Picture"
            subtitle: "Empty = the current wallpaper"
            text: Settings.lockImage
            placeholder: "~/Pictures/lock.jpg"
            fieldWidth: 220
            onAccepted: v => Settings.set("lockImage", v.trim())
            MwButton { text: "Browse…"; onClicked: pick.running = true }
            MwButton { text: "Wallpaper"; kind: "flat"; visible: Settings.lockImage !== ""; onClicked: Settings.set("lockImage", "") }
        }
        MwSwitchRow {
            visible: Settings.lockWallpaper
            title: "Blur the picture"
            checked: Settings.lockBlur
            onToggled: v => Settings.set("lockBlur", v)
        }
        MwSliderRow {
            visible: Settings.lockWallpaper && Settings.lockBlur
            title: "Blur strength"
            from: 0; to: 100; step: 5; unit: "%"
            value: Settings.lockBlurAmount
            onMoved: v => Settings.set("lockBlurAmount", v)
        }
        MwSliderRow {
            visible: Settings.lockWallpaper
            title: "Tint over the picture"
            subtitle: "0% shows the picture as it is, 100% hides it"
            from: 0; to: 100; step: 5; unit: "%"
            value: Settings.lockDim
            onMoved: v => Settings.set("lockDim", v)
        }
        MwColorRow {
            title: "Tint / background colour"
            subtitle: "Empty = the theme background"
            value: Settings.lockTint !== "" ? Settings.lockTint : String(Theme.bg)
            onPicked: hex => Settings.set("lockTint", hex)
            MwButton { text: "Theme"; kind: "flat"; visible: Settings.lockTint !== ""; onClicked: Settings.set("lockTint", "") }
        }
    }

    MwGroup {
        visible: Settings.lockBuiltin
        title: "Lock screen: text and picture"
        description: "The account picture is read from  ~/.face.icon  (then  ~/.face  and the AccountsService picture). Without one, the first letter of your user name is shown."

        MwSwitchRow {
            title: "Show the clock"
            checked: Settings.lockShowClock
            onToggled: v => Settings.set("lockShowClock", v)
        }
        MwSliderRow {
            visible: Settings.lockShowClock
            title: "Clock size"
            from: 40; to: 200; step: 4; unit: " px"
            value: Settings.lockClockSize
            onMoved: v => Settings.set("lockClockSize", v)
        }
        MwSwitchRow {
            visible: Settings.lockShowClock
            title: "Bold clock"
            checked: Settings.lockClockBold
            onToggled: v => Settings.set("lockClockBold", v)
        }
        MwSwitchRow {
            visible: Settings.lockShowClock
            title: "Show seconds"
            checked: Settings.lockClockSeconds
            onToggled: v => Settings.set("lockClockSeconds", v)
        }
        MwColorRow {
            visible: Settings.lockShowClock
            title: "Clock colour"
            subtitle: "Empty = the theme's strong text colour"
            value: Settings.lockClockColor !== "" ? Settings.lockClockColor : String(Theme.white)
            onPicked: hex => Settings.set("lockClockColor", hex)
            MwButton { text: "Theme"; kind: "flat"; visible: Settings.lockClockColor !== ""; onClicked: Settings.set("lockClockColor", "") }
        }
        MwSwitchRow {
            title: "Show the date"
            checked: Settings.lockShowDate
            onToggled: v => Settings.set("lockShowDate", v)
        }
        MwEntryRow {
            visible: Settings.lockShowDate
            title: "Date format"
            subtitle: "Qt format: dddd = weekday, d = day, MMMM = month, yyyy = year"
            text: Settings.lockDateFormat
            placeholder: "dddd, d MMMM"
            onAccepted: v => Settings.set("lockDateFormat", v.trim() !== "" ? v.trim() : "dddd, d MMMM")
        }
        MwColorRow {
            title: "Text colour"
            subtitle: "Date, user name, hints and the buttons at the bottom. Empty = the theme text colour"
            value: Settings.lockTextColor !== "" ? Settings.lockTextColor : String(Theme.fg)
            onPicked: hex => Settings.set("lockTextColor", hex)
            MwButton { text: "Theme"; kind: "flat"; visible: Settings.lockTextColor !== ""; onClicked: Settings.set("lockTextColor", "") }
        }
        MwSwitchRow {
            title: "Show the account picture"
            checked: Settings.lockShowAvatar
            onToggled: v => Settings.set("lockShowAvatar", v)
        }
        MwSliderRow {
            visible: Settings.lockShowAvatar
            title: "Picture size"
            from: 48; to: 180; step: 4; unit: " px"
            value: Settings.lockAvatarSize
            onMoved: v => Settings.set("lockAvatarSize", v)
        }
        MwSwitchRow {
            title: "Show the user name"
            checked: Settings.lockShowUser
            onToggled: v => Settings.set("lockShowUser", v)
        }
        MwEntryRow {
            title: "Password field text"
            subtitle: "What the empty field says"
            text: Settings.lockHint
            placeholder: "Password"
            onAccepted: v => Settings.set("lockHint", v.trim())
        }
        MwSwitchRow {
            title: "Show keyboard, battery and power buttons"
            subtitle: "The row at the bottom of the screen"
            checked: Settings.lockShowBottom
            onToggled: v => Settings.set("lockShowBottom", v)
        }
        MwSwitchRow {
            visible: Settings.lockShowBottom
            title: "Show the battery level"
            checked: Settings.lockShowBattery
            onToggled: v => Settings.set("lockShowBattery", v)
        }
        MwSwitchRow {
            title: "Show media controls"
            subtitle: "Previous, play / pause and next, with the title, while a player is open"
            checked: Settings.lockShowMedia
            onToggled: v => Settings.set("lockShowMedia", v)
        }
        MwSwitchRow {
            title: "Show unread notifications"
            subtitle: "How many are waiting. The text of a message is never shown on the lock screen"
            checked: Settings.lockNotifs
            onToggled: v => Settings.set("lockNotifs", v)
        }
        MwSwitchRow {
            visible: Settings.lockNotifs
            title: "Include the app names"
            subtitle: "Off: only the number is shown"
            checked: Settings.lockNotifNames
            onToggled: v => Settings.set("lockNotifNames", v)
        }
    }

    MwGroup {
        title: "Sleep and lock"

        MwSwitchRow {
            title: "Keep the screen awake"
            subtitle: "Same as the coffee cup in the bar"
            icon: Theme.icCoffee
            checked: Caffeine.on
            onToggled: v => Caffeine.on = v
        }
        MwSwitchRow {
            title: "Lock the screen before suspend"
            subtitle: "So the session is locked when the computer wakes up"
            checked: Settings.lockBeforeSuspend
            onToggled: v => Settings.set("lockBeforeSuspend", v)
        }
    }
}
