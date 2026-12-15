import QtQuick
import "../services"

// A QR code: black squares on white with the 4-square quiet zone the standard asks for. It stays black on white in every theme,
// phones cannot read light-on-dark codes reliably. Built from plain rectangles (one per run of dark squares), no Canvas.
//   text       what the code holds (any text, sent as UTF-8)
//   side       the largest it may get in pixels; squares are whole pixels, so it is a little smaller than this
//   ok         false while there is nothing to draw (empty text, too long: see `error`)
Item {
    id: view

    property string text: ""
    property string ecl: "M"                 // L | M | Q | H (raised on its own when that does not make the code bigger)
    property int side: 240

    readonly property var result: Qr.encode(text, ecl)
    readonly property bool ok: result.ok === true
    readonly property string error: ok ? "" : (result.error === "too long" ? "Too long for a QR code (" + Qr.maxBytes + " bytes at most)" : "")
    readonly property int version: ok ? result.version : 0
    readonly property int cells: ok ? result.size + 8 : 0
    readonly property int cell: ok ? Math.max(1, Math.floor(side / cells)) : 0
    readonly property var runs: ok ? Qr.runs(result) : []

    implicitWidth: ok ? cell * cells : side
    implicitHeight: implicitWidth

    Rectangle { anchors.fill: parent; color: "#ffffff" }

    Repeater {
        model: view.runs
        delegate: Rectangle {
            required property var modelData
            x: (modelData.x + 4) * view.cell
            y: (modelData.y + 4) * view.cell
            width: modelData.w * view.cell
            height: view.cell
            color: "#000000"
            antialiasing: false
        }
    }

    // save a picture of the code. `scale` times its size on screen (a whole number keeps the squares sharp).
    // done(true | false) is called when the file is written.
    function save(file, scale, done) {
        if (!ok) { if (done) done(false); return; }
        view.grabToImage(function (grab) { const good = grab.saveToFile(file); if (done) done(good); },
                         Qt.size(Math.round(width * scale), Math.round(height * scale)));
    }
}
