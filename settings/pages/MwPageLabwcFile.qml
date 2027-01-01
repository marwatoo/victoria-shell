import QtQuick
import QtQuick.Layouts
import Quickshell
import "../components"
import "../../core"
import "../../wm"

// A whole labwc file (rc.xml or menu.xml) as text. Saving checks the XML first, keeps a backup and reconfigures labwc.
MwPage {
    id: page

    property string file: "rc.xml"
    property string help: ""
    readonly property var draft: LabwcConf.drafts[file]
    readonly property bool dirty: draft !== undefined
    readonly property string disk: LabwcConf.data.files[file] || ""
    readonly property bool changedOnDisk: dirty && disk !== draft.base
    readonly property string error: LabwcConf.data.saveError[file] || ""

    function load() { editor.text = dirty ? draft.text : disk; }
    function save() { if (dirty) LabwcConf.run(["file-save", file, editor.text]); }
    function revert() { LabwcConf.setDraft(file, null); load(); }

    onVisibleChanged: if (visible) LabwcConf.refresh()
    Component.onCompleted: { LabwcConf.refresh(); load(); }
    Connections {
        target: LabwcConf
        function onDataChanged() { if (!page.dirty) page.load(); }
    }

    MwGroup {
        title: page.file
        description: page.help + " Ctrl+S saves. The previous file is kept as " + page.file + ".bak."

        MwInfoRow {
            visible: page.error !== ""
            title: "Not saved"
            subtitle: page.error
        }
        MwInfoRow {
            visible: page.changedOnDisk
            title: "The file changed while you were editing"
            subtitle: "Saving replaces it with your text. Revert loads the new file"
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.margins: 10
            Layout.preferredHeight: 440
            radius: 9
            color: Theme.field
            border.width: 1
            border.color: editor.activeFocus ? Theme.accent : Theme.border

            MwFlick {
                id: flick
                anchors.fill: parent
                anchors.margins: 10
                clip: true
                contentWidth: editor.width
                contentHeight: editor.height

                function follow(r) {
                    if (r.y < contentY) contentY = r.y;
                    else if (r.y + r.height > contentY + height) contentY = r.y + r.height - height;
                    if (r.x < contentX) contentX = r.x;
                    else if (r.x + r.width > contentX + width) contentX = r.x + r.width - width;
                }

                TextEdit {
                    id: editor
                    width: Math.max(flick.width, implicitWidth)
                    height: Math.max(flick.height, implicitHeight)
                    textFormat: TextEdit.PlainText
                    selectByMouse: true
                    color: Theme.fg
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.accentText
                    font.family: "monospace"; font.pixelSize: Theme.fontSize - 2
                    onCursorRectangleChanged: flick.follow(cursorRectangle)
                    onTextChanged: {
                        if (LabwcConf.loaded) LabwcConf.setDraft(page.file, text);
                    }
                    Keys.onPressed: e => {
                        if (e.key === Qt.Key_S && (e.modifiers & Qt.ControlModifier)) { page.save(); e.accepted = true; }
                        else if (e.key === Qt.Key_Tab) { insert(cursorPosition, "  "); e.accepted = true; }
                    }
                }
            }
        }
        MwRow {
            title: page.dirty ? "Unsaved changes" : "No changes"
            MwButton { text: "Restore backup"; kind: "flat"; enabled: LabwcConf.data.backups[page.file] === true; onClicked: { page.revert(); LabwcConf.run(["file-restore", page.file]); } }
            MwButton { text: "Open in editor"; kind: "flat"; onClicked: Quickshell.execDetached(["xdg-open", LabwcConf.data.dir + "/" + page.file]) }
            MwButton { text: "Revert"; enabled: page.dirty; onClicked: page.revert() }
            MwButton { text: "Save"; kind: "suggested"; enabled: page.dirty; onClicked: page.save() }
        }
    }
}
