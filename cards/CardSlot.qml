import QtQuick
import "../core"

// Holds one popup card of Panels.qml and creates it only while that popup is shown on this monitor
// (before, all ~20 cards - lists, grids, icons - were built for every monitor and kept in memory all the time).
// The loader sits at the popup's place; the card is at 0,0 inside it and the loader takes the card's size.
Loader {
    id: slot

    required property var panelWin           // the Panels window
    required property string name       // panel name (Ui.panel)
    property string place: "under"      // "under" = hangs under its bar module, "launcher" = centred, upper third, "center" = exactly centred on the screen (the app launcher), "power" = dropdown or centred tiles, "free" = at Ui.freeX / freeY (dock menu)

    active: Ui.shown === name && Ui.screenName === panelWin.screen.name

    x: place === "free" ? (Ui.freeEdge === "left" ? Math.min(Ui.freeX, panelWin.width - width - 12)
                         : Ui.freeEdge === "right" ? Math.max(12, Ui.freeX - width) : panelWin.clampX(Ui.freeX, width))
     : (place === "launcher" || place === "center") ? Math.round((panelWin.width - width) / 2)
     : place === "power" ? (Ui.anchorX >= 0 ? panelWin.under(width) : Math.round((panelWin.width - width) / 2))
     : panelWin.under(width)
    // "center": the whole card is centred on the screen (it re-centres when the result list grows or shrinks)
    y: place === "free" ? (Ui.freeEdge === "bottom" ? Math.max(12, Ui.freeY - height)
                         : Math.max(12, Math.min(Ui.freeY - height / 2, panelWin.height - height - 12)))
     : place === "center" ? Math.round((panelWin.height - height) / 2)
     : place === "launcher" ? Math.max(Theme.barHeight + 20, panelWin.height * 0.16)
     : place === "power" ? (Ui.anchorX >= 0 ? Theme.barHeight + 12 : Math.round((panelWin.height - height) / 2))
     : Theme.barHeight + 12

    // The cards reset themselves in onVisibleChanged (search box, selection, focus...). A card that is
    // created already visible never emits it, so flip it once.
    onLoaded: { item.visible = false; item.visible = true; }
}
