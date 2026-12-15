import QtQuick
import Quickshell
import Quickshell.Widgets
import "../core"

// One icon of the dock (made by DockWindow.qml). `app` is an entry of Dock.items; the apps button at the start has no app.
// Click = start / bring forward, middle click = new window, right click = menu.
Item {
    id: item

    required property var dock
    property int slot: 0
    property bool isApps: false
    property var app: null
    property string applet: ""                          // "trash" | "clock" | "separator" for the extras at the end of the dock
    readonly property bool isSep: applet === "separator"

    // where this icon sits, from the zoom layout of the window
    readonly property real st: dock.lay.starts[slot] !== undefined ? dock.lay.starts[slot] : 0
    readonly property real sl: dock.lay.sizes[slot] !== undefined ? dock.lay.sizes[slot] : dock.pitch
    readonly property real sc: dock.lay.scales[slot] !== undefined ? dock.lay.scales[slot] : 1
    readonly property real px: dock.icon * sc                   // picture size
    readonly property bool hovered: ma.containsMouse
    readonly property string key: app ? app.key : "apps"
    readonly property bool bouncing: Settings.dockBounce && app !== null && Dock.isLaunching(app.key) && app.count === 0

    // the slot covers the whole thickness of the window, so a zoomed icon keeps the pointer
    x: dock.horizontal ? st : 0
    y: dock.horizontal ? 0 : st
    width: dock.horizontal ? sl : dock.crossSize
    height: dock.horizontal ? dock.crossSize : sl
    visible: isApps || app !== null || applet !== ""

    property real bounce: 0
    SequentialAnimation {
        running: item.bouncing
        loops: Animation.Infinite
        onRunningChanged: if (!running) item.bounce = 0
        NumberAnimation { target: item; property: "bounce"; to: dock.icon * 0.3; duration: 260; easing.type: Easing.OutQuad }
        NumberAnimation { target: item; property: "bounce"; to: 0; duration: 260; easing.type: Easing.InQuad }
    }

    // ---------------------------------------------------------------- the picture
    Item {
        id: ico
        width: item.px
        height: item.px
        // along the dock: centred in the slot. across: standing on the inside edge of the panel, growing outwards
        x: dock.horizontal ? (item.width - width) / 2
         : dock.pos === "left" ? dock.crossPos + dock.padCross
         : dock.crossPos + dock.thick - dock.padCross - width
        y: dock.horizontal ? dock.crossPos + dock.thick - dock.padCross - height : (item.height - height) / 2
        transform: Translate {
            x: dock.horizontal ? 0 : dock.popDir * item.bounce
            y: dock.horizontal ? dock.popDir * item.bounce : 0
        }
        opacity: ma.pressed ? 0.7 : 1

        IconImage {
            visible: item.app !== null
            anchors.fill: parent
            implicitSize: item.px
            source: item.app ? Icons.path(item.app.icon, "application-x-executable") : ""
        }
        // separator: a thin line across the dock
        Rectangle {
            visible: item.isSep
            readonly property real len: item.px * 0.7
            width: dock.horizontal ? 2 : len
            height: dock.horizontal ? len : 2
            x: (parent.width - width) / 2
            y: (parent.height - height) / 2
            radius: 1
            color: Theme.fg
            opacity: 0.35
        }
        // trash: the theme's can, a different picture when something is in it
        IconImage {
            visible: item.applet === "trash"
            anchors.fill: parent
            implicitSize: item.px
            source: item.applet === "trash" ? Icons.path(Dock.trashFull ? "user-trash-full" : "user-trash", "edit-delete") : ""
        }
        // clock, round: face, hour marks, hands
        Rectangle {
            id: face
            visible: item.applet === "clock" && Settings.dockClockStyle !== "digital"
            anchors.fill: parent
            radius: width / 2
            color: Theme.alt
            border.width: 1
            border.color: Theme.border
            readonly property real cx: width / 2
            readonly property real hrs: (clk.date.getHours() % 12) + clk.date.getMinutes() / 60
            readonly property real mins: clk.date.getMinutes() + clk.date.getSeconds() / 60
            Repeater {
                model: 12
                delegate: Rectangle {
                    id: tick
                    required property int index
                    width: index % 3 === 0 ? 2 : 1
                    height: index % 3 === 0 ? face.width * 0.09 : face.width * 0.045
                    x: face.cx - tick.width / 2
                    y: face.width * 0.06
                    color: Theme.fg
                    opacity: 0.6
                    transform: Rotation { origin.x: tick.width / 2; origin.y: face.cx - face.width * 0.06; angle: tick.index * 30 }
                }
            }
            Rectangle {      // hour hand
                id: hourHand
                width: Math.max(2, face.width * 0.06); height: face.width * 0.26
                x: face.cx - width / 2; y: face.cx - height
                radius: width / 2
                color: Theme.fg
                transform: Rotation { origin.x: hourHand.width / 2; origin.y: hourHand.height; angle: face.hrs * 30 }
            }
            Rectangle {      // minute hand
                id: minHand
                width: Math.max(2, face.width * 0.045); height: face.width * 0.38
                x: face.cx - width / 2; y: face.cx - height
                radius: width / 2
                color: Theme.accentLight
                transform: Rotation { origin.x: minHand.width / 2; origin.y: minHand.height; angle: face.mins * 6 }
            }
            Rectangle {      // second hand (only when the bar clock shows seconds too)
                id: secHand
                visible: Settings.clockSeconds
                width: 1; height: face.width * 0.42
                x: face.cx - width / 2; y: face.cx - height
                color: Theme.accent
                transform: Rotation { origin.x: secHand.width / 2; origin.y: secHand.height; angle: clk.date.getSeconds() * 6 }
            }
            Rectangle {      // cap
                width: Math.max(4, face.width * 0.08); height: width; radius: width / 2
                x: face.cx - width / 2; y: face.cx - height / 2
                color: Theme.accent
            }
        }
        // clock, digital: time and the day
        Rectangle {
            visible: item.applet === "clock" && Settings.dockClockStyle === "digital"
            anchors.fill: parent
            radius: Theme.radius + 4
            color: Theme.alt
            border.width: 1
            border.color: Theme.border
            Column {
                anchors.centerIn: parent
                spacing: 0
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDateTime(clk.date, Settings.clock24 ? "HH:mm" : "h:mm")
                    color: Theme.white
                    font.family: Theme.font; font.pixelSize: Math.max(8, item.px * 0.3); font.bold: true
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Settings.clock24 ? Qt.formatDateTime(clk.date, "ddd d") : Qt.formatDateTime(clk.date, "AP")
                    color: Theme.accentLight
                    font.family: Theme.font; font.pixelSize: Math.max(7, item.px * 0.2)
                }
            }
        }
        Rectangle {
            visible: item.isApps
            anchors.fill: parent
            radius: Theme.radius + 4
            color: ma.containsMouse ? Theme.selected : Theme.alt
            border.width: 1
            border.color: Theme.border
            Text {
                anchors.centerIn: parent
                text: Theme.icApps
                color: Theme.accentLight
                font.family: Theme.font
                font.pixelSize: item.px * 0.55
            }
        }
    }

    // ---------------------------------------------------------------- applets
    SystemClock {
        id: clk
        precision: Settings.clockSeconds ? SystemClock.Seconds : SystemClock.Minutes
        enabled: item.applet === "clock" && dock.visible
    }

    // ---------------------------------------------------------------- running dots: one per window (three at most), the focused one is long
    Item {
        id: dots
        visible: Settings.dockIndicators && item.app !== null && item.app.count > 0
        readonly property int n: item.app ? Math.min(3, item.app.count) : 0
        width: dock.horizontal ? n * 7 : 4
        height: dock.horizontal ? 4 : n * 7
        // in the panel padding on the screen-edge side of the icon
        x: dock.horizontal ? (item.width - width) / 2
         : dock.pos === "left" ? dock.crossPos + (dock.padCross - 4) / 2
         : dock.crossPos + dock.thick - (dock.padCross - 4) / 2 - 4
        y: dock.horizontal ? dock.crossPos + dock.thick - (dock.padCross - 4) / 2 - 4 : (item.height - height) / 2
        Repeater {
            model: dots.n
            delegate: Rectangle {
                required property int index
                readonly property bool lead: index === 0 && item.app !== null && item.app.active
                x: dock.horizontal ? index * 7 : 0
                y: dock.horizontal ? 0 : index * 7
                width: 4
                height: 4
                radius: 2
                color: lead ? Theme.accent : Theme.fg
                opacity: lead ? 1 : 0.55
            }
        }
    }

    // ---------------------------------------------------------------- name label
    // tell the window where the label is (main axis) so its mask includes it
    Binding { target: dock; property: "tipLo"; value: dock.horizontal ? item.x + tip.x - 4 : item.y + tip.y - 4; when: item.hovered }
    Binding { target: dock; property: "tipHi"; value: (dock.horizontal ? item.x + tip.x + tip.width : item.y + tip.y + tip.height) + 4; when: item.hovered }
    Rectangle {
        id: tip
        readonly property string label: item.isApps ? "Applications"
            : item.applet === "trash" ? (Dock.trashFull ? "Trash" : "Trash  ·  empty")
            : item.applet === "clock" ? Qt.formatDateTime(clk.date, Settings.dateFormat)
            : item.app ? item.app.name + (item.app.count > 1 ? "  ·  " + item.app.count + " windows" : "") : ""
        visible: opacity > 0
        opacity: item.hovered && label !== "" && Settings.dockLabels && dock.shown && !dock.menuHere ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
        z: 10
        width: tipText.implicitWidth + 20
        height: tipText.implicitHeight + 12
        radius: Theme.radius
        color: Theme.cardBg
        border.width: 1
        border.color: Theme.cardBorder
        x: dock.horizontal ? Math.max(4 - item.x, Math.min(dock.mainLen - width - 4 - item.x, (item.width - width) / 2))
         : dock.pos === "left" ? ico.x + ico.width + 10
         : ico.x - width - 10
        y: dock.horizontal ? ico.y - height - 8 : Math.max(4 - item.y, Math.min(dock.mainLen - height - 4 - item.y, (item.height - height) / 2))
        Text {
            id: tipText
            anchors.centerIn: parent
            text: tip.label
            color: Theme.fg
            font.family: Theme.font
            font.pixelSize: Theme.fontSize
        }
    }

    // ---------------------------------------------------------------- clicks
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: item.isSep ? Qt.ArrowCursor : Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: mouse => {
            const me = "applet:" + item.applet + ":" + (item.slot - dock.appletFrom);
            if (item.isSep) {
                if (mouse.button === Qt.RightButton) dock.openMenu(me, ico);
                return;
            }
            if (item.applet === "trash") {
                if (mouse.button === Qt.RightButton) dock.openMenu(me, ico);
                else if (mouse.button === Qt.LeftButton) Dock.openTrash();
                return;
            }
            if (item.applet === "clock") {
                if (mouse.button === Qt.RightButton) dock.openMenu(me, ico);
                else if (mouse.button === Qt.LeftButton) Ui.toggleNamed("clock");
                return;
            }
            if (item.isApps) {
                if (mouse.button === Qt.LeftButton) Ui.toggle("launcher", dock.screen.name);
                return;
            }
            if (!item.app) return;
            if (mouse.button === Qt.RightButton) dock.openMenu(item.app.key, ico);
            else if (mouse.button === Qt.MiddleButton) Dock.newWindow(item.app);
            else Dock.activate(item.app);
        }
    }
}
