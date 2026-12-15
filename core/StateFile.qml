import QtQuick
import Quickshell.Io

// A file in the state folder. Reading: onLoaded + text(). Writing: save(object) or saveText(string).
// Writes go through FileView (atomic, no shell, no argument-size limit, nothing visible in `ps`).
FileView {
    property string name: ""

    path: Store.ready ? Store.dir + "/" + name : ""
    printErrors: false
    atomicWrites: true

    function save(obj)      { setText(JSON.stringify(obj)); }
    function saveText(str)  { setText(str); }
}
