import QtQuick
import "../../wm"
// segmented choice bound to a mango option; numeric: true when the option values are numbers
MwSegRow {
    property string key: ""
    property var def
    property bool numeric: false
    current: numeric ? MangoConf.num(key, def) : MangoConf.get(key, def)
    onPicked: v => MangoConf.set(key, v)
}
