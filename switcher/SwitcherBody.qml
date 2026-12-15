import QtQuick
import "../core"

// The content of the switcher overlay (one per monitor; only the focused monitor shows it). The window around it is
// SwitcherWindowWayland.qml (mangowc). It holds the keyboard while open, so:
//   Tab / arrows step, Shift+Tab goes back, ` steps in the other direction, Enter / Space picks, Esc cancels,
//   letting go of Alt (or Super / Ctrl, whatever the binding uses) picks the selected one.
Item {
    id: body

    required property string screenName

    readonly property bool wanted: Switcher.open && Switcher.screenName === screenName
    readonly property string style: Settings.switcherStyle

    // click outside the stops = cancel
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: Switcher.cancel()
    }

    FocusScope {
        id: keys
        anchors.fill: parent
        focus: true
        // drawn only once Settings.switcherDelay has passed; the window is already up (and has the keyboard) before that, so a
        // quick Alt+Tab, released at once, is still seen
        opacity: Switcher.revealed ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 110 } }

        Connections {
            target: Switcher
            function onOpenChanged() { if (Switcher.open) { keys.forceActiveFocus(); Qt.callLater(keys.forceActiveFocus); } }
        }

        Keys.onPressed: event => {
            const k = event.key;
            if (k === Qt.Key_Tab) Switcher.step((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
            else if (k === Qt.Key_Backtab) Switcher.step(-1);
            else if (k === Qt.Key_Right || k === Qt.Key_Down) Switcher.step(1);
            else if (k === Qt.Key_Left || k === Qt.Key_Up) Switcher.step(-1);
            else if (k === Qt.Key_QuoteLeft || k === Qt.Key_AsciiTilde) Switcher.step(k === Qt.Key_AsciiTilde ? -1 : 1);
            else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) Switcher.commit();
            else if (k === Qt.Key_Escape) Switcher.cancel();
            else return;
            event.accepted = true;
        }
        Keys.onReleased: event => {
            const k = event.key;
            if (event.isAutoRepeat) return;
            if (k === Qt.Key_Alt || k === Qt.Key_AltGr || k === Qt.Key_Meta || k === Qt.Key_Super_L || k === Qt.Key_Super_R || k === Qt.Key_Control) {
                Switcher.commit();
                event.accepted = true;
            }
        }

        // dims what is behind
        Rectangle { anchors.fill: parent; color: "black"; opacity: 0.30 }

        Loader {
            anchors.centerIn: parent
            active: body.wanted
            sourceComponent: body.style === "icons" ? compIcons : compThumbs
        }
        Component { id: compIcons; SwitcherIcons { maxWidth: body.width * 0.9 } }
        Component { id: compThumbs; SwitcherThumbs { maxWidth: body.width * 0.92; maxHeight: body.height * 0.82 } }
    }
}
