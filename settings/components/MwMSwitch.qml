import QtQuick
import "../../wm"
// switch bound to a 0/1 mango option
MwSwitchRow {
    property string key: ""
    property bool def: false
    checked: MangoConf.bool(key, def)
    onToggled: v => MangoConf.setBool(key, v)
}
