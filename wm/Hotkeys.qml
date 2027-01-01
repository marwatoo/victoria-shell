pragma Singleton
import QtQuick
import Quickshell
import "../core"

// The shortcut cheat sheet (HotkeysCard.qml), whichever window manager this is:
//   dwm   -> DwmHotkeys.qml / DwmKeys.qml  (read from config.h)
//   mango -> MangoHotkeys.qml              (read from config.conf, `source=` files followed)
Singleton {
    readonly property bool loaded: Session.isDwm ? DwmHotkeys.loaded : Session.isLabwc ? LabwcHotkeys.loaded : MangoHotkeys.loaded
    readonly property var sections: Session.isDwm ? DwmHotkeys.sections : Session.isLabwc ? LabwcHotkeys.sections : MangoHotkeys.sections
    readonly property bool missing: Session.isDwm ? DwmHotkeys.missing : Session.isLabwc ? LabwcHotkeys.missing : MangoHotkeys.missing

    function reload() { if (Session.isDwm) DwmHotkeys.reload(); else if (Session.isLabwc) LabwcHotkeys.reload(); else MangoHotkeys.reload(); }
    function capLabel(c) { return Session.isDwm ? DwmHotkeys.capLabel(c) : Session.isLabwc ? LabwcHotkeys.capLabel(c) : MangoHotkeys.capLabel(c); }
}
