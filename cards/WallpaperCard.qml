import QtQuick
import QtQuick.Layouts
import "../core"
import "../services"

// Wallpaper picker (qs ipc call panel toggle wallpaper). Click = set it, double click / Enter = set it and close,
// arrows move, R = random, Esc closes. The folder is Config.wallpaperDir.
Rectangle {
    id: card

    property real availW: 1200
    property real availH: 800

    readonly property int cols: 4
    readonly property int cellW: 188
    readonly property int cellH: 118
    readonly property int count: Wallpaper.files.length
    readonly property int rowsShown: Math.max(1, Math.min(3, Math.ceil(count / cols)))
    property int sel: -1

    width: cols * cellW + 24
    height: count === 0 ? 150 : Math.min(rowsShown * cellH + 92, availH - Theme.barHeight - 40)
    radius: Theme.radius + 2
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    onVisibleChanged: if (visible) { sel = -1; Wallpaper.refresh(); }
    onCountChanged: if (sel < 0 && count > 0) sel = Math.max(0, Wallpaper.files.indexOf(Settings.wallpaper))

    function move(dx, dy) {
        if (count === 0) return;
        if (sel < 0) sel = 0;
        else sel = Math.max(0, Math.min(count - 1, sel + dx + dy * cols));
        grid.positionViewAtIndex(sel, GridView.Contain);
    }
    function activate(i, closeAfter) {
        if (i < 0 || i >= count) return;
        sel = i;
        Wallpaper.apply(Wallpaper.files[i], false);
        if (closeAfter) Ui.close();
    }
    function enter() { activate(sel < 0 ? 0 : sel, true); }
    function random() { Wallpaper.random(); }

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            Text {
                text: Theme.icImage + "  Wallpaper"
                color: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true
            }
            Text {
                Layout.fillWidth: true
                text: Wallpaper.dir
                elide: Text.ElideMiddle
                horizontalAlignment: Text.AlignRight
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
            }
            MouseArea {
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                hoverEnabled: true
                onClicked: card.random()
                Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
                Text { anchors.centerIn: parent; text: Theme.icShuffle; color: Theme.accentLight
                       font.family: Theme.font; font.pixelSize: Theme.iconSize }
            }
            MouseArea {
                Layout.preferredWidth: 28; Layout.preferredHeight: 28
                hoverEnabled: true
                onClicked: Wallpaper.refresh()
                Rectangle { anchors.fill: parent; radius: Theme.radius; color: parent.containsMouse ? Theme.alt : "transparent" }
                Text { anchors.centerIn: parent; text: Theme.icRefresh; color: Theme.accentLight
                       font.family: Theme.font; font.pixelSize: Theme.iconSize }
            }
        }

        Text {
            visible: card.count === 0
            Layout.fillWidth: true
            Layout.topMargin: 8
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            text: "No pictures in " + Wallpaper.dir + "\nPut some there (jpg, png, webp) or change Config.wallpaperDir."
            color: Theme.dim
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
        }

        GridView {
            id: grid
            visible: card.count > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            cellWidth: card.cellW
            cellHeight: card.cellH
            clip: true
            model: Wallpaper.files
            boundsBehavior: Flickable.StopAtBounds

            delegate: MouseArea {
                id: cell
                required property var modelData
                required property int index
                readonly property bool current: modelData === Settings.wallpaper
                width: grid.cellWidth
                height: grid.cellHeight
                hoverEnabled: true
                onClicked: card.activate(index, false)
                onDoubleClicked: card.activate(index, true)

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 4
                    radius: Theme.radius
                    color: Theme.alt
                    border.width: card.sel === cell.index || cell.current ? 2 : 1
                    border.color: card.sel === cell.index ? Theme.accent : (cell.current ? Theme.yellow : (cell.containsMouse ? Theme.dim : Theme.border))

                    Image {
                        anchors.fill: parent
                        anchors.margins: 3
                        source: Store.fileUrl(cell.modelData)
                        asynchronous: true
                        cache: false
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: 380
                    }
                    Rectangle {
                        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                        anchors.margins: 3
                        height: 18
                        color: "#99000000"
                        Text {
                            anchors.fill: parent
                            anchors.leftMargin: 6; anchors.rightMargin: 6
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideMiddle
                            text: cell.modelData.slice(cell.modelData.lastIndexOf("/") + 1)
                            color: "#FFFFFF"
                            font.family: Theme.font; font.pixelSize: Theme.fontSize - 4
                        }
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            text: "click: set  ·  double click / Enter: set and close  ·  arrows: move  ·  R: random"
            elide: Text.ElideRight
            color: Theme.border
            font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
        }
    }
}
