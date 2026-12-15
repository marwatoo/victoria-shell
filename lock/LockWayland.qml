import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"

// The Wayland half of the lock screen (loaded by Lock.qml only under a Wayland session):
//  * the screen is locked through the ext-session-lock-v1 protocol (mango supports it, like swaylock does): the compositor shows
//    ONLY our surfaces (LockSurfaceWayland.qml) and gives them the keyboard. If this program crashes the screen stays locked -
//    nothing can be seen or typed into. Start `qs -c victoria-shell` again (from a TTY if needed): it notices the lock marker and
//    shows the lock screen so you can unlock.
//  * idle time comes from the compositor (ext-idle-notify); the coffee cup / idle inhibitors stop it.
//
// Every lock gets a NEW WlSessionLock object (see lockComp / setLocked). ext-session-lock-v1 objects are one-shot: after
// unlock_and_destroy the protocol object is gone, and a lock that was finished by the compositor cannot be asked again either.
// Re-using one WlSessionLock for the next lock is what made locking right after an unlock do nothing on mango.
Item {
    id: root

    readonly property bool locked: loader.item ? loader.item.locked : false
    signal lockedGone()          // the compositor ended the lock

    function setLocked(v) {
        console.log("[lock] wayland setLocked(" + v + ") item=" + (loader.item ? "yes, locked=" + loader.item.locked : "none"));
        if (v) {
            // fresh lock object: drop the old one first (it is already unlocked, so destroying it is safe)
            cleanup.stop();
            if (loader.item && loader.item.locked) return;      // already locked
            loader.active = false;
            loader.active = true;
        } else if (loader.item) {
            loader.item.locked = false;
            cleanup.restart();
        }
    }

    Component {
        id: lockComp
        WlSessionLock {
            id: lock
            locked: true
            LockSurfaceWayland {}
            onLockedChanged: {
                console.log("[lock] wayland WlSessionLock.locked -> " + locked);
                if (!locked) { root.lockedGone(); cleanup.restart(); }
            }
        }
    }

    Loader {
        id: loader
        active: false
        sourceComponent: lockComp
    }

    // once the lock has ended, throw the object away (a lock denied or ended by the compositor ends up here too, so the next try starts clean)
    Timer {
        id: cleanup
        interval: 400
        onTriggered: if (loader.item && !loader.item.locked) loader.active = false
    }

    IdleMonitor {
        enabled: Settings.lockBuiltin && Settings.lockIdleMin > 0 && !root.locked
        timeout: Settings.lockIdleMin * 60
        respectInhibitors: true
        onIsIdleChanged: if (isIdle) Lock.lockNow()
    }
}
