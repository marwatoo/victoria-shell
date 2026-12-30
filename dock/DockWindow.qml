import QtQuick
import Quickshell
import "../core"
import "../lock"
import "../wm"

// The dock on one monitor (shell.qml makes one per screen; Settings > Dock). Plank-style: a rounded translucent panel with the
// pinned and running apps; icons grow towards the pointer; it can hide until the pointer touches the screen edge.
//
// The window spans the whole screen edge but only the panel takes the pointer (mask, an X11 input shape), the rest of it is
// click-through. dwm never manages it (quickbarclass in config.h matches every Quickshell window) and picom draws the
// transparency, like the bar.
// "Main axis" = along the dock (x for a bottom dock, y for left / right), "cross axis" = across it.
PanelWindow {
    id: win

    required property var modelData
    screen: modelData

    // ---------------------------------------------------------------- settings
    readonly property string pos: Settings.dockPosition === "left" || Settings.dockPosition === "right" ? Settings.dockPosition : "bottom"
    readonly property bool horizontal: pos === "bottom"
    readonly property int icon: Settings.dockIconSize
    readonly property real maxZoom: Settings.dockZoom ? Math.max(1, Settings.dockZoomPct / 100) : 1
    readonly property int gap: Settings.dockSpacing
    readonly property int pitch: icon + gap                  // room one icon takes along the dock
    readonly property int padMain: 6                         // panel padding at the two ends
    readonly property int padCross: 8                        // panel padding at the icon sides (the running dots live here)
    readonly property int margin: Settings.dockMargin        // gap to the screen edge
    readonly property int thick: icon + 2 * padCross         // panel thickness
    readonly property int rise: Math.ceil(icon * (maxZoom - 1)) + 4      // how far a zoomed icon pops out of the panel
    // room for the name label: above a bottom dock, beside a left / right dock (the label is wider than tall)
    readonly property int labelRoom: Settings.dockLabels ? (horizontal ? 36 : 260) : 0
    property real tipLo: 0       // main-axis extent of the label being shown (set by the hovered DockItem), so the mask can include it
    property real tipHi: 0
    readonly property int crossLen: margin + thick + rise + labelRoom    // thickness of the window
    readonly property int lead: Settings.dockLauncher ? 1 : 0                       // the apps button
    readonly property int appletFrom: lead + Dock.items.length                       // slot of the first applet
    readonly property int count: appletFrom + Dock.applets.length
    readonly property int sepLen: 14                                                 // room a separator takes along the dock

    // ---------------------------------------------------------------- where it shows
    readonly property bool onThisScreen: {
        if (Settings.dockMonitors === "primary") return Quickshell.screens.length > 0 && screen.name === Quickshell.screens[0].name;
        if (Settings.dockMonitors === "focused") return Wm.activeOutput === "" || screen.name === Wm.activeOutput;
        return true;
    }
    visible: Settings.dockEnabled && onThisScreen && count > 0 && !Lock.hideShell      // X11 only: hidden under the lock screen (Wayland: the compositor covers it)
    color: "transparent"

    // X11 (dwm): no layer-shell. A dock-type window kept above the others that never takes the keyboard.
    aboveWindows: true
    focusable: false

    // Two anchors, and the size asked for explicitly (stretching by anchors is not applied reliably on X11, see Panels.qml):
    // bottom dock = bottom + left, as wide as the screen; left / right dock = top + left / right, as tall as the screen.
    anchors {
        bottom: win.horizontal
        top: !win.horizontal
        left: win.pos !== "right"
        right: win.pos === "right"
    }
    // a left / right dock is centred in the space under the bar
    readonly property int topGap: win.horizontal ? 0 : Theme.barHeight + 12
    margins { top: win.topGap }
    implicitWidth: win.horizontal ? screen.width : win.crossLen
    implicitHeight: win.horizontal ? win.crossLen : Math.max(1, screen.height - win.topGap)

    // Space is only reserved for an always-visible dock with "Keep windows clear of it" (a _NET_WM_STRUT_PARTIAL; dwm only
    // honours it when the build reads struts from more than the bar window). Auto-hide and "when a window is open"
    // never reserve anything (zone 0), however the reserve switch was left, so windows can use the whole screen.
    readonly property bool reserves: Settings.dockHide === "never" && Settings.dockReserve && win.shown
    exclusionMode: reserves ? ExclusionMode.Normal : ExclusionMode.Ignore
    exclusiveZone: reserves ? win.margin + win.thick : 0

    mask: Region { item: hit }

    // ---------------------------------------------------------------- hiding
    property bool revealed: false
    readonly property bool wantsHidden: Settings.dockHide === "auto" || (Settings.dockHide === "dodge" && Dock.busy(screen.name))
    readonly property bool menuHere: Ui.panel === "dockmenu" && Ui.screenName === screen.name
    readonly property bool shown: !wantsHidden || revealed || menuHere
    onWantsHiddenChanged: if (!wantsHidden) revealed = false

    Timer { id: showTimer; interval: Settings.dockShowDelay; onTriggered: win.revealed = true }
    Timer { id: hideTimer; interval: Settings.dockHideDelay; onTriggered: win.revealed = false }
    Connections {
        target: hh
        function onHoveredChanged() {
            if (!win.wantsHidden) return;
            if (hh.hovered) { hideTimer.stop(); if (!win.revealed) showTimer.restart(); }
            else { showTimer.stop(); hideTimer.restart(); }
        }
    }

    // ---------------------------------------------------------------- geometry (window coordinates)
    readonly property real mainLen: horizontal ? stage.width : stage.height
    readonly property real crossSize: horizontal ? stage.height : stage.width
    // where the panel starts across the dock (distance from the window's top / left edge)
    readonly property real crossPos: pos === "left" ? margin : crossSize - margin - thick
    // the way icons pop out: -1 = towards smaller x / y (bottom dock: up, right dock: left), +1 = larger (left dock: right)
    readonly property int popDir: pos === "left" ? 1 : -1

    // room of every slot along the dock (before zooming): icons take a pitch, a separator is narrow and does not zoom
    readonly property var slotLens: {
        const out = [];
        for (let i = 0; i < count; i++) out.push(i >= appletFrom && Dock.applets[i - appletFrom] === "separator" ? sepLen : pitch);
        return out;
    }
    readonly property var slotZoom: {
        const out = [];
        for (let i = 0; i < count; i++) out.push(!(i >= appletFrom && Dock.applets[i - appletFrom] === "separator"));
        return out;
    }
    readonly property real unzoomedLen: slotLens.reduce((a, b) => a + b, 0)
    readonly property real restLen: unzoomedLen + 2 * padMain
    readonly property real restStart: Math.round((mainLen - restLen) / 2)
    readonly property real contentStart: restStart + padMain

    // the pointer along the dock, and how much the icons are zoomed (eases in and out)
    readonly property real mouseMain: horizontal ? hh.point.position.x : hh.point.position.y
    property real zoomAmt: (hh.hovered && win.shown && win.maxZoom > 1) ? 1 : 0
    Behavior on zoomAmt { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

    // Zoom without the icon under the pointer running away: the point of the dock under the pointer stays where it is, the
    // icons around it grow and push their neighbours outwards. u = that point measured along the unzoomed dock.
    readonly property var lay: calc(slotLens, slotZoom, pitch, contentStart, padMain, maxZoom, zoomAmt, mouseMain, mainLen)
    function calc(W, canZoom, P, cs, pad, Z, amt, mouse, len) {
        const n = W.length;
        const offs = [];                       // where each slot starts along the unzoomed dock
        let total = 0;
        for (let i = 0; i < n; i++) { offs.push(total); total += W[i]; }
        const u = Math.max(0, Math.min(total, mouse - cs));
        const S = [];
        for (let i = 0; i < n; i++) {
            const t = Math.abs(offs[i] + W[i] / 2 - u) / (P * 2.6);
            S.push(canZoom[i] && amt > 0 && t < 1 ? 1 + (Z - 1) * amt * (Math.cos(Math.PI * t) + 1) / 2 : 1);
        }
        // offset of the unzoomed point v once the icons are zoomed
        function T(v) {
            let acc = u;
            if (v >= u) {
                let k = 0;
                while (k < n - 1 && offs[k] + W[k] <= u) k++;
                let pos = u;
                while (pos < v - 1e-9 && k < n) { const end = Math.min(v, offs[k] + W[k]); acc += (end - pos) * S[k]; pos = end; k++; }
            } else {
                let k = 0;
                while (k < n - 1 && offs[k + 1] < u) k++;
                let pos = u;
                while (pos > v + 1e-9 && k >= 0) { const st = Math.max(v, offs[k]); acc -= (pos - st) * S[k]; pos = st; k--; }
            }
            return acc;
        }
        // zooming must not push either end off the screen: shift the whole dock back inside
        const a = cs + T(0) - pad, b = cs + T(total) + pad;
        const lo = Math.min(12, cs - pad), hi = Math.max(len - 12, cs + total + pad);
        const d = a < lo ? lo - a : (b > hi ? Math.max(hi - b, lo - a) : 0);
        const starts = [], sizes = [];
        for (let i = 0; i < n; i++) { starts.push(cs + d + T(offs[i])); sizes.push(W[i] * S[i]); }
        return { starts: starts, sizes: sizes, scales: S, panelStart: a + d, panelEnd: b + d };
    }

    // window coordinates -> screen coordinates (for the context menu, which lives in the full-screen popup layer)
    function screenPoint(wx, wy) {
        if (pos === "bottom") return { x: wx, y: win.screen.height - win.height + wy };
        if (pos === "left") return { x: wx, y: win.margins.top + wy };
        return { x: win.screen.width - win.width + wx, y: win.margins.top + wy };
    }
    // open the context menu of a dock item; `key` is the app's key or "applet:<type>", `ico` is its picture (an Item inside the delegate)
    function openMenu(key, ico) {
        let p;
        if (horizontal) p = screenPoint(ico.mapToItem(stage, ico.width / 2, 0).x, ico.mapToItem(stage, 0, 0).y - 8);
        else if (pos === "left") p = screenPoint(ico.mapToItem(stage, ico.width + 8, 0).x, ico.mapToItem(stage, 0, ico.height / 2).y);
        else p = screenPoint(ico.mapToItem(stage, -8, 0).x, ico.mapToItem(stage, 0, ico.height / 2).y);
        Ui.openDockMenu(key, p.x, p.y, pos, screen.name);
    }

    // ---------------------------------------------------------------- the picture
    Item {
        id: stage
        anchors.fill: parent

        HoverHandler { id: hh }

        // what takes the pointer: hidden = a thin strip along the screen edge that wakes the dock; shown = the panel, and the room
        // zoomed icons pop out into while the pointer is over it
        // (a hiding dock's shown area is never narrower than the strip that woke it, or it would hide and show in a loop)
        Item {
            id: hit
            // the label of the hovered icon must be inside the mask too (a window mask clips what is drawn outside it, at least on X11)
            readonly property real lab: (hh.hovered && win.shown && Settings.dockLabels) ? win.labelRoom : 0
            readonly property real pop: (hh.hovered && win.maxZoom > 1) ? win.rise : 0
            readonly property real m0: !win.shown ? win.restStart - 24
                : Math.min(win.lay.panelStart, lab > 0 ? win.tipLo : win.lay.panelStart, win.wantsHidden ? win.restStart - 24 : win.lay.panelStart)
            readonly property real m1: !win.shown ? win.restStart + win.restLen + 24
                : Math.max(win.lay.panelEnd, lab > 0 ? win.tipHi : win.lay.panelEnd, win.wantsHidden ? win.restStart + win.restLen + 24 : win.lay.panelEnd)
            readonly property real c0: win.shown ? (win.pos === "left" ? 0 : win.crossPos - pop - lab) : (win.pos === "left" ? 0 : win.crossSize - 4)
            readonly property real cl: win.shown ? (win.pos === "left" ? win.crossPos + win.thick + pop + lab : win.crossSize - c0) : 4
            x: win.horizontal ? m0 : c0
            y: win.horizontal ? c0 : m0
            width: win.horizontal ? m1 - m0 : cl
            height: win.horizontal ? cl : m1 - m0
        }

        // everything visible slides off the screen edge when the dock hides
        Item {
            id: visual
            width: parent.width
            height: parent.height
            readonly property real away: win.thick + win.margin + win.rise + 8
            property real shift: win.shown ? 0 : away
            Behavior on shift { NumberAnimation { duration: 220; easing.type: Easing.InOutCubic } }
            x: win.horizontal ? 0 : (win.pos === "left" ? -shift : shift)       // towards the screen edge
            y: win.horizontal ? shift : 0
            opacity: win.shown ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 180 } }

            Rectangle {
                id: panel
                x: win.horizontal ? win.lay.panelStart : win.crossPos
                y: win.horizontal ? win.crossPos : win.lay.panelStart
                width: win.horizontal ? win.lay.panelEnd - win.lay.panelStart : win.thick
                height: win.horizontal ? win.thick : win.lay.panelEnd - win.lay.panelStart
                radius: Math.min(win.thick / 2, Theme.radius + 8)
                color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, Settings.dockOpacity / 100)
                border.width: 1
                border.color: Qt.rgba(Theme.border.r, Theme.border.g, Theme.border.b, Math.min(1, Settings.dockOpacity / 100 + 0.2))
            }

            Repeater {
                model: win.count
                delegate: DockItem {
                    required property int index
                    dock: win
                    slot: index
                    isApps: win.lead === 1 && index === 0
                    applet: index >= win.appletFrom ? Dock.applets[index - win.appletFrom] || "" : ""
                    app: isApps || applet !== "" ? null : Dock.items[index - win.lead] || null
                }
            }
        }
    }
}
