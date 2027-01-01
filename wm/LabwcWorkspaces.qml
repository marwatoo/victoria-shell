import QtQuick
import Quickshell.WindowManager

// ext-workspace-v1 (Quickshell 0.3+). Loaded only in a labwc session, so older Quickshell still runs dwm / mango.
QtObject {
    // in the compositor's order
    readonly property var list: WindowManager.windowsets.filter(w => w.shouldDisplay)
}
