import QtQuick
import "../../wm"
// colour bound to a mango option (0xRRGGBBAA; the alpha byte is kept)
MwColorRow {
    property string key: ""
    property string def: "0x000000ff"
    value: MangoConf.colorHex(key, def)
    onPicked: hex => MangoConf.setColor(key, hex, def)
}
