import QtQuick
import "../../wm"
// number stepper bound to a mango option
MwSpinRow {
    property string key: ""
    property real def: 0
    value: MangoConf.num(key, def)
    onMoved: v => MangoConf.set(key, v)
}
