import QtQuick
import "../../wm"
// text field bound to a mango option
MwEntryRow {
    property string key: ""
    property string def: ""
    text: MangoConf.get(key, def)
    onAccepted: v => { if (v.trim() === "") MangoConf.unset(key); else MangoConf.set(key, v.trim()); }
}
