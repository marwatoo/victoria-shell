import QtQuick
import QtQuick.Layouts
import Quickshell
import "../core"
import "../lock"
import "../services"
import "../widgets"

// The content of the popup toasts for new notifications (window: ToastsWindowX11.qml / ToastsWindowWayland.qml), top right under the bar. Left click = run the app's default
// action, or just hide the toast (it stays in the center); right click = discard it; middle click = mute the app.
Item {
    id: win

    required property var screen

    // one set of toasts only: on the first monitor
    readonly property bool primary: Quickshell.screens.length > 0 && screen.name === Quickshell.screens[0].name
    readonly property bool wanted: primary && Notifs.toasts.length > 0 && Ui.panel !== "notifs" && !Lock.hideShell   // X11 only: no message popups over the lock screen (Wayland: the compositor covers them)
    readonly property real wantH: Math.max(1, stack.implicitHeight)

    // keys of the toasts shown, kept in step with Notifs.toasts (see the delegate)
    ListModel { id: toastKeys }
    function sync() {
        const want = Notifs.toasts.map(t => t.key);
        for (let i = toastKeys.count - 1; i >= 0; i--)
            if (want.indexOf(toastKeys.get(i).key) < 0) toastKeys.remove(i);
        for (let w = 0; w < want.length; w++) {
            if (w < toastKeys.count && toastKeys.get(w).key === want[w]) continue;
            let found = -1;
            for (let j = w + 1; j < toastKeys.count; j++) if (toastKeys.get(j).key === want[w]) { found = j; break; }
            if (found >= 0) toastKeys.move(found, w, 1);
            else toastKeys.insert(w, { key: want[w] });
        }
    }
    Connections { target: Notifs; function onToastsChanged() { win.sync(); } }
    Component.onCompleted: sync()

    Column {
        id: stack
        width: parent.width
        spacing: 6

        // (the slide-in lives in the delegate: a Column "add" transition is cut short when another toast
        // arrives a moment later and pushes this one down, which left the first toast half transparent)
        move: Transition { NumberAnimation { properties: "y"; duration: 220; easing.type: Easing.OutCubic } }

        Repeater {
            model: toastKeys
            delegate: NotifRow {
                id: row
                required property var key        // a number: do not declare it as string (it would never match the key in Notifs.toasts)
                // the data of this toast (looked up by key: the toast list is rebuilt on every change, the delegates are not)
                readonly property var d: {
                    const t = Notifs.toasts;
                    for (let i = 0; i < t.length; i++) if (t[i].key == key) return t[i];
                    return ({});
                }
                width: stack.width
                transform: Translate { id: slideIn }
                NumberAnimation { target: row; property: "opacity"; from: 0; to: 1; duration: 200; easing.type: Easing.OutCubic; running: true }
                NumberAnimation { target: slideIn; property: "x"; from: 48; to: 0; duration: 260; easing.type: Easing.OutQuart; running: true }
                app: d.app || ""
                summary: d.summary || ""
                body: d.body || ""
                critical: d.urgency === 2
                closable: true
                icon: d.icon || ""
                actions: d.actions || []
                count: d.count || 1
                progress: d.progress !== undefined ? d.progress : -1
                onHoveringChanged: Notifs.hovered = hovering
                Component.onDestruction: Notifs.hovered = false
                onActionClicked: idx => { if (Notifs.invoke(key, idx)) Notifs.remove(key); }
                // same translucency as the popup cards (Settings > Top bar > Card opacity: follow the bar / solid / custom)
                color: Theme.cardBg
                border.width: 1
                border.color: critical ? Theme.red : Theme.cardBorder
                onCloseClicked: Notifs.dismissToast(key)
                onActivated: button => {
                    if (button === Qt.RightButton) Notifs.remove(key);
                    else if (button === Qt.MiddleButton) Notifs.muteApp(d.app);
                    else Notifs.activate(d);
                }
            }
        }
    }
}
