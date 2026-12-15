import QtQuick
import QtQuick.Layouts
import "../core"
import "../widgets"
import "../wm"

// Layout picker (placed by Panels.qml under the layout button, shown when Ui.panel === "layout").
// Keys: up / down select, Enter apply, Esc close.
Rectangle {
    id: card

    property string current: ""         // layout symbol of the focused monitor (set by Panels.qml)
    property string layoutName: ""
    property int sel: -1
    onVisibleChanged: sel = -1

    // dwm: the layouts dwm reports (dwm-msg get_layouts), each with its address for `setlayoutsafe`
    // mango: a fixed list; name = what `setlayout,<name>` takes, symbols = what mango shows in the bar for it (a guess until learned)
    readonly property var mangoEntries: [
        { name: "dwindle",  label: "Dwindle",  symbols: ["D", "DW", "DWL"] },
        { name: "tile",     label: "Tile",     symbols: ["T"] },
        { name: "scroller", label: "Scroller", symbols: ["S"] },
        { name: "monocle",  label: "Monocle",  symbols: ["M"] },
        { name: "grid",     label: "Grid",     symbols: ["G"] },
        { name: "deck",     label: "Deck",     symbols: ["K"] }
    ]
    readonly property var entries: Wm.isDwm ? Dwm.layoutList : mangoEntries

    // the symbol shown next to an entry
    function symbolOf(e) {
        if (Wm.isDwm) return e.symbol;
        return Mango.layoutSymbols[e.name] || e.symbols[0];
    }

    function isCurrent(i) {
        const e = entries[i];
        if (Wm.isDwm) return e.address === Wm.forOutput(Ui.screenName).layoutAddress;
        if (layoutName !== "") return layoutName === e.name;
        const learned = Mango.layoutSymbols[e.name];
        if (learned) return learned === current;
        // not learned yet: use the guess, unless that symbol is already known to belong to another layout
        for (const n in Mango.layoutSymbols) if (Mango.layoutSymbols[n] === current) return false;
        return e.symbols.indexOf(current) >= 0;
    }
    function move(d) {
        const n = entries.length;
        sel = sel < 0 ? (d > 0 ? 0 : n - 1) : (sel + d + n) % n;
    }
    function press(i) {
        if (Wm.isDwm) Dwm.setLayout(entries[i].address);
        else Mango.setLayout(entries[i].name);
        Ui.close();
    }

    width: 240
    height: col.implicitHeight + 16
    radius: Theme.radius + 2
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 8
        spacing: 2

        Repeater {
            model: card.entries
            delegate: MouseArea {
                id: row
                required property var modelData
                required property int index
                readonly property bool cur: card.isCurrent(index)

                Layout.fillWidth: true
                Layout.preferredHeight: 44
                hoverEnabled: true
                onClicked: card.press(index)

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.radius
                    color: card.sel === row.index ? Theme.selected : (row.containsMouse ? Theme.hoverBg : "transparent")
                    border.width: card.sel === row.index ? 1 : 0
                    border.color: Theme.accent
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10; anchors.rightMargin: 10
                    spacing: 10
                    LayoutIcon {
                        Layout.preferredWidth: 40
                        Layout.preferredHeight: 26
                        name: row.modelData.name
                        highlight: row.cur || row.containsMouse || card.sel === row.index
                    }
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: row.modelData.label + (Wm.isDwm ? "   " + card.symbolOf(row.modelData) : "   [" + card.symbolOf(row.modelData) + "]")
                        color: row.cur ? Theme.white : Theme.fg
                        font.family: Theme.font; font.pixelSize: Theme.fontSize
                        font.bold: row.cur
                    }
                    Text {
                        visible: row.cur
                        text: Theme.icCheck
                        color: Theme.accent
                        font.family: Theme.font; font.pixelSize: Theme.iconSize
                    }
                }
            }
        }
    }
}
