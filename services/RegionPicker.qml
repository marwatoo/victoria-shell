import QtQuick
import Quickshell
import Quickshell.Wayland

// Region selector, one per monitor (replaces slurp). Gives "x,y WxH" in the form grim -g takes.
// Drag to select; Esc or right click cancels.
PanelWindow {
    id: win
    required property var modelData
    signal picked(string geo)
    signal cancelled()

    screen: modelData
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "selection"          // same name as slurp: the mango layer rule applies
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    property point start
    property rect sel: Qt.rect(0, 0, 0, 0)
    readonly property color dim: "#40000000"      // #AARRGGBB: a little dimmer

    // dim everything around the selection
    Rectangle { color: win.dim; x: 0; y: 0; width: parent.width; height: win.sel.y }
    Rectangle { color: win.dim; x: 0; y: win.sel.y + win.sel.height; width: parent.width; height: parent.height - y }
    Rectangle { color: win.dim; x: 0; y: win.sel.y; width: win.sel.x; height: win.sel.height }
    Rectangle { color: win.dim; x: win.sel.x + win.sel.width; y: win.sel.y; width: parent.width - x; height: win.sel.height }
    Rectangle {
        visible: win.sel.width > 0 && win.sel.height > 0
        x: win.sel.x - 1; y: win.sel.y - 1
        width: win.sel.width + 2; height: win.sel.height + 2
        color: "transparent"
        border { width: 1; color: "white" }
    }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: win.cancelled()

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.CrossCursor
            onPressed: mouse => {
                if (mouse.button === Qt.RightButton) { win.cancelled(); return; }
                win.start = Qt.point(mouse.x, mouse.y);
                win.sel = Qt.rect(mouse.x, mouse.y, 0, 0);
            }
            onPositionChanged: mouse => {
                if (!(pressedButtons & Qt.LeftButton)) return;
                const x = Math.max(0, Math.min(width, mouse.x)), y = Math.max(0, Math.min(height, mouse.y));
                win.sel = Qt.rect(Math.min(x, win.start.x), Math.min(y, win.start.y),
                                  Math.abs(x - win.start.x), Math.abs(y - win.start.y));
            }
            onReleased: mouse => {
                const w = Math.round(win.sel.width), h = Math.round(win.sel.height);
                if (mouse.button !== Qt.LeftButton || w < 2 || h < 2) return;
                win.picked(Math.round(win.screen.x + win.sel.x) + "," + Math.round(win.screen.y + win.sel.y) + " " + w + "x" + h);
            }
        }
    }
}
