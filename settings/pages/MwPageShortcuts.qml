import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../core"
import "../components"
import "../../wm"

// Shortcuts: every key binding of your mango config can be changed here.
//  * "Change" asks for the new keys (typed, or captured by pressing them) and shows which shortcut already uses them
//    BEFORE anything is written. With a conflict you choose: cancel, or use the keys and switch the other shortcut off.
//  * The line is changed in the file it lives in (a copy of the original is kept once as <file>.marwatu-bak).
MwPage {
    id: page

    property string query: ""

    // ---- the shortcut being changed
    property var editing: null                // an entry of Binds.entries
    property var editMods: []
    property string editKey: ""
    property bool capturing: false
    readonly property var conflicts: editing ? Binds.conflictsFor(editMods, editKey, editing) : []

    // ---- a new shortcut
    property var newMods: ["Super"]
    property string newKey: ""
    property string newCmd: ""
    readonly property var newConflicts: Binds.conflictsFor(newMods, newKey, null)

    readonly property var modList: ["Super", "Ctrl", "Alt", "Shift"]

    Component.onCompleted: { MangoHotkeys.reload(); Binds.clearMessage(); }

    function has(list, m) { return list.indexOf(m) >= 0; }
    function toggled(list, m) { return has(list, m) ? list.filter(x => x !== m) : list.concat([m]); }
    function detail(e) {
        if (e.func.toLowerCase().indexOf("spawn") === 0) return e.args;
        return e.func + (e.args !== "" ? "," + e.args : "");
    }
    function names(list) { return list.map(e => e.label).join(", "); }

    function startEdit(e) {
        Binds.clearMessage();
        editing = e;
        editMods = e.mods.slice();
        editKey = e.key;
        capturing = false;
    }
    function cancelEdit() { editing = null; capturing = false; }
    function save() {
        if (!editing) return;
        Binds.change(editing, editMods, editKey, conflicts);
        if (!Binds.failed) cancelEdit();
    }
    function addNew() {
        if (newKey.trim() === "" || newCmd.trim() === "") return;
        const line = "bind=" + Binds.modsToConf(newMods) + "," + newKey.trim() + ",spawn_shell," + newCmd.trim();
        if (!Binds.validKey(newKey)) { Binds.fail("“" + newKey + "” is not a key name (letters, digits, F5, Return, space, code:38 ...)"); return; }
        Binds.addNew(line, newConflicts);
        newKey = ""; newCmd = "";
    }

    MwMangoNotice {}

    // ---------------------------------------------------------------- result of the last change
    MwGroup {
        visible: Binds.message !== "" || Binds.busy
        MwRow {
            title: Binds.busy ? "Writing the config…" : Binds.message
            icon: Binds.failed ? Theme.glyph(0xf02fd) : Theme.icCheck
            danger: Binds.failed
            MwButton { visible: !Binds.busy; text: "OK"; kind: "flat"; onClicked: Binds.clearMessage() }
        }
    }

    // ---------------------------------------------------------------- change one shortcut
    MwGroup {
        visible: page.editing !== null
        title: page.editing ? "Change “" + page.editing.label + "”" : ""
        description: "Nothing is written until you press Save. If another shortcut already uses the keys, it is shown here first."

        MwRow {
            title: "Now"
            subtitle: page.editing ? page.detail(page.editing) : ""
            Text {
                text: page.editing ? Binds.capsOf(page.editing.mods, page.editing.key) : ""
                color: Theme.dim
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
            }
        }
        MwRow {
            title: "Modifiers"
            Repeater {
                model: page.modList
                delegate: MwButton {
                    required property string modelData
                    text: modelData
                    kind: page.has(page.editMods, modelData) ? "suggested" : "default"
                    onClicked: page.editMods = page.toggled(page.editMods, modelData)
                }
            }
        }
        MwEntryRow {
            title: "Key"
            subtitle: "xkb name: p, Return, space, F5, XF86AudioPlay … or code:38 for a physical key"
            fieldWidth: 200
            text: page.editKey
            placeholder: "p"
            commitOnFocusOut: true
            onAccepted: v => page.editKey = v.trim()
        }
        MwRow {
            title: "Or press the keys"
            subtitle: page.capturing ? "Press the new shortcut now…  (Esc stops)"
                                     : "A combination that mango already uses never reaches this window: type its key name above instead"
            MwButton {
                id: capBtn
                text: page.capturing ? "Listening…" : "Capture"
                kind: page.capturing ? "suggested" : "default"
                onClicked: { page.capturing = true; capBtn.forceActiveFocus(); }
                onActiveFocusChanged: if (!activeFocus) page.capturing = false
                Keys.onPressed: event => {
                    if (!page.capturing) return;
                    if (event.key === Qt.Key_Escape && event.modifiers === Qt.NoModifier) { page.capturing = false; event.accepted = true; return; }
                    const r = Binds.fromEvent(event.key, event.modifiers, event.text, event.nativeScanCode);
                    if (r) { page.editMods = r.mods; page.editKey = r.key; page.capturing = false; }
                    event.accepted = true;
                }
            }
        }
        MwRow {
            title: "New keys"
            Text {
                text: Binds.capsOf(page.editMods, page.editKey)
                color: Theme.accentLight
                font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true
            }
        }
        MwRow {
            visible: page.conflicts.length > 0
            danger: true
            title: "These keys are already used"
            subtitle: page.names(page.conflicts) + (page.conflicts.length > 0 ? "   —   " + page.detail(page.conflicts[0]) : "")
            icon: Theme.glyph(0xf02fd)
        }
        MwRow {
            title: page.conflicts.length > 0 ? "What now?" : "Apply"
            subtitle: page.conflicts.length > 0 ? "Use the keys and switch the other shortcut off (you can restore it below), or cancel" : ""
            MwButton { text: "Cancel"; onClicked: page.cancelEdit() }
            MwButton {
                text: page.conflicts.length > 0 ? "Use them, disable the other" : "Save"
                kind: page.conflicts.length > 0 ? "destructive" : "suggested"
                enabled: page.editKey.trim() !== "" && !Binds.busy
                onClicked: page.save()
            }
        }
    }

    // ---------------------------------------------------------------- add
    MwGroup {
        title: "Add a shortcut"
        description: "Starts a command. It is saved in marwatu.conf. Key names are the xkb names: p, Return, space, F5, XF86AudioPlay … or code:38 for a physical key."

        MwRow {
            title: "Modifiers"
            Repeater {
                model: page.modList
                delegate: MwButton {
                    required property string modelData
                    text: modelData
                    kind: page.has(page.newMods, modelData) ? "suggested" : "default"
                    onClicked: page.newMods = page.toggled(page.newMods, modelData)
                }
            }
        }
        MwEntryRow { title: "Key"; fieldWidth: 160; text: page.newKey; placeholder: "p"; onAccepted: v => page.newKey = v.trim() }
        MwEntryRow { title: "Command"; fieldWidth: 300; text: page.newCmd; placeholder: "firefox --private-window"; onAccepted: v => page.newCmd = v }
        MwRow {
            visible: page.newConflicts.length > 0
            danger: true
            icon: Theme.glyph(0xf02fd)
            title: "These keys are already used"
            subtitle: page.newConflicts.length > 0 ? page.names(page.newConflicts) + "   —   " + page.detail(page.newConflicts[0]) : ""
        }
        MwRow {
            title: page.newKey.trim() === "" ? "Shortcut" : Binds.capsOf(page.newMods, page.newKey)
            subtitle: page.newKey.trim() === "" ? "Fill in the key" : "bind=" + Binds.modsToConf(page.newMods) + "," + page.newKey.trim() + ",spawn_shell," + page.newCmd.trim()
            MwButton {
                text: page.newConflicts.length > 0 ? "Add, disable the other" : "Add shortcut"
                kind: page.newConflicts.length > 0 ? "destructive" : "suggested"
                enabled: page.newKey.trim() !== "" && page.newCmd.trim() !== "" && !Binds.busy
                onClicked: page.addNew()
            }
        }
    }

    // ---------------------------------------------------------------- all shortcuts
    MwGroup {
        title: "Your shortcuts"
        description: "Read from config.conf and the files it loads. “Change” edits that one line in place; “Off” comments it out (restorable below). A copy of every file you change is kept as <name>.marwatu-bak."

        MwEntryRow {
            title: "Search"
            fieldWidth: 260
            text: page.query
            placeholder: "name, key or command…"
            commitOnFocusOut: true
            onAccepted: v => page.query = v.trim().toLowerCase()
        }
        MwRow {
            title: "Edit config.conf by hand"
            MwButton { text: "Open"; onClicked: Quickshell.execDetached(["xdg-open", MangoConf.confPath]) }
            MwButton { text: "Reload mango"; onClicked: MangoConf.reload() }
            MwButton { text: "Read again"; onClicked: { MangoConf.refresh(); MangoHotkeys.reload(); } }
        }
    }

    Repeater {
        model: Binds.grouped(page.query)
        delegate: MwGroup {
            id: sec
            required property var modelData
            title: modelData.title

            Repeater {
                model: sec.modelData.rows
                delegate: MwRow {
                    id: row
                    required property var modelData
                    title: modelData.label
                    subtitle: page.detail(modelData)
                    Text {
                        text: modelData.caps.map(c => MangoHotkeys.capLabel(c)).join("  +  ")
                        color: page.editing && page.editing.id === modelData.id ? Theme.yellow : Theme.accentLight
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                    }
                    MwButton { text: "Change"; onClicked: page.startEdit(row.modelData) }
                    MwButton { text: row.modelData.isExtra ? "Remove" : "Off"; kind: "flat"; enabled: !Binds.busy; onClicked: Binds.disable(row.modelData) }
                }
            }
        }
    }

    MwGroup {
        visible: Binds.disabledEntries.length > 0
        title: "Switched off here"
        description: "Comes back with Restore, unless another shortcut uses the same keys by now."

        Repeater {
            model: Binds.disabledEntries
            delegate: MwRow {
                id: drow
                required property var modelData
                readonly property var clash: Binds.conflictsFor(modelData.mods, modelData.key, null)
                title: modelData.label
                subtitle: drow.clash.length > 0 ? "Its keys are now used by: " + page.names(drow.clash) : page.detail(modelData)
                danger: drow.clash.length > 0
                Text {
                    text: modelData.caps.map(c => MangoHotkeys.capLabel(c)).join("  +  ")
                    color: Theme.dim
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                }
                MwButton { text: "Restore"; enabled: drow.clash.length === 0 && !Binds.busy; onClicked: Binds.enable(drow.modelData) }
            }
        }
    }

    Repeater {
        model: MangoHotkeys.sections.filter(s => s.title === "Mouse")
        delegate: MwGroup {
            id: msec
            required property var modelData
            title: "Mouse and touchpad"
            description: "Read only for now: edit these lines in config.conf."

            Repeater {
                model: msec.modelData.rows
                delegate: MwRow {
                    required property var modelData
                    title: modelData.label
                    Text {
                        text: modelData.caps.map(c => MangoHotkeys.capLabel(c)).join("  +  ")
                        color: Theme.accentLight
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                    }
                }
            }
        }
    }
}
