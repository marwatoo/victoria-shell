import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../core"
import "../services"
import "../widgets"

// Ranger-style file manager (shown when Ui.panel === "files"), same keys as fm.py:
// three columns (parent | current | preview), vim keys, multi-select, copy / cut / paste, rename, trash,
// filter, bookmarks. Press ? inside for the key list. Opening a file / a terminal closes the panel
// (the panel owns the keyboard, so a new window could not get it).
Rectangle {
    id: card

    property real availW: 1020      // the screen size (set by Panels.qml)
    property real availH: 760
    width: Math.min(980, availW - 40)
    height: Math.max(360, Math.min(580, availH - 2 * (Theme.barHeight + 30)))
    radius: Theme.radius + 4
    color: Theme.cardBg
    border.width: 1
    border.color: Theme.cardBorder

    // ------------------------------------------------------------------ state
    property string cwd: ""
    property string prevDir: ""
    property string fallbackDir: ""
    property bool hidden: Config.filesHidden
    property string sortKey: Config.filesSort
    property bool reverse: false
    property string filt: ""
    property int cur: 0
    property string keepName: ""
    property var cursors: ({})
    property var sel: ({})                 // path -> true
    property int selCount: 0
    property string clipMode: "copy"       // the file clipboard (y / x then p)
    property var clipPaths: []
    property string mode: ""               // "" | filter | rename | new | newdir | shell
    property string promptLabel: ""
    property var confirmJob: null
    property bool pendingG: false
    property bool help: false
    property string msg: ""
    property string msgKind: "dim"
    property string trashTool: ""

    property string previewPath: ""
    property string previewKind: ""        // "" | dir | image | pdf | text
    property string pdfImage: ""           // first page of the selected pdf, rendered to a png (kind "pdf")
    property string previewText: ""

    readonly property var view: Files.view(lMain.entries, hidden, sortKey, reverse, filt)
    readonly property var parentView: Files.view(lPar.entries, hidden, sortKey, reverse, "")
    readonly property var previewView: Files.view(lPre.entries, hidden, sortKey, reverse, "")
    readonly property var current: (view.length > 0 && cur >= 0 && cur < view.length) ? view[cur] : null
    readonly property int rowsShown: Math.max(4, Math.floor(listCur.height / 26))

    function msgColor() {
        return msgKind === "red" ? "#E06C75" : (msgKind === "green" ? "#7FD99A" : (msgKind === "yellow" ? Theme.yellow : Theme.dim));
    }
    function say(t, kind) { msg = t; msgKind = kind || "dim"; }

    onVisibleChanged: {
        if (!visible) return;
        mode = ""; help = false; confirmJob = null; pendingG = false; msg = "";
        inp.text = "";
        if (cwd === "") cwd = Files.expand(Config.filesStart);
        keepName = current ? current.name : "";
        loadAll();
        Qt.callLater(() => inp.forceActiveFocus());
    }
    Component.onCompleted: probe.running = true

    Process {
        id: probe
        command: ["sh", "-c", "command -v gio >/dev/null 2>&1 && echo gio || { command -v trash-put >/dev/null 2>&1 && echo trash-put; }"]
        stdout: StdioCollector { onStreamFinished: card.trashTool = text.trim() }
    }

    // ------------------------------------------------------------------ listing
    DirLister {
        id: lMain
        onFinished: code => card.listed(code)
    }
    DirLister { id: lPar }
    DirLister { id: lPre }

    function loadAll() {
        lMain.dir = cwd;
        lMain.refresh();
        lPar.dir = cwd === "/" ? "" : Files.dirname(cwd);
        lPar.refresh();
    }
    function listed(code) {
        if (code !== 0 && lMain.entries.length === 0 && fallbackDir !== "" && fallbackDir !== cwd) {
            say(lMain.error !== "" ? lMain.error : "cannot read " + cwd, "red");
            cwd = fallbackDir; fallbackDir = ""; keepName = "";
            loadAll();
            return;
        }
        fallbackDir = "";
        if (code !== 0 && lMain.error !== "") say(lMain.error, "red");
        if (keepName !== "") {
            const i = view.findIndex(e => e.name === keepName);
            cur = i >= 0 ? i : 0;
            keepName = "";
        } else cur = Math.max(0, Math.min(cur, view.length - 1));
        selPrune();
        listCur.positionViewAtIndex(cur, ListView.Contain);
        previewTimer.restart();
    }
    function reload(keep) {
        keepName = keep !== undefined ? keep : (current ? current.name : "");
        loadAll();
    }
    function chdir(path, keep) {
        if (path === cwd) { reload(keep); return; }
        if (cwd !== "" && current) cursors[cwd] = current.name;
        fallbackDir = cwd;
        if (cwd !== "") prevDir = cwd;
        cwd = path;
        filt = "";
        setSel({});
        keepName = (keep !== undefined && keep !== "") ? keep : (cursors[path] || "");
        loadAll();
    }
    function restoreAfter(fn) {                  // run fn (changes sort / hidden...) and keep the cursor on the same file
        const n = current ? current.name : "";
        fn();
        const i = view.findIndex(e => e.name === n);
        cur = i >= 0 ? i : Math.max(0, Math.min(cur, view.length - 1));
        listCur.positionViewAtIndex(cur, ListView.Contain);
    }
    onFiltChanged: { cur = 0; }
    onViewChanged: { if (cur >= view.length) cur = Math.max(0, view.length - 1); previewTimer.restart(); }
    onCurChanged: { previewTimer.restart(); if (listCur) listCur.positionViewAtIndex(cur, ListView.Contain); }
    onParentViewChanged: Qt.callLater(() => {
        const i = parentView.findIndex(e => e.path === cwd);
        if (i >= 0) listPar.positionViewAtIndex(i, ListView.Center);
    })

    // ------------------------------------------------------------------ selection
    function setSel(o) { sel = o; selCount = Object.keys(o).length; }
    function selPrune() {
        const have = {};
        for (const e of lMain.entries) have[e.path] = true;
        const o = {};
        for (const p in sel) if (have[p]) o[p] = true;
        if (Object.keys(o).length !== selCount) setSel(o);
    }
    function toggleSel(e) {
        const o = Object.assign({}, sel);
        if (o[e.path]) delete o[e.path]; else o[e.path] = true;
        setSel(o);
    }
    function targets() {
        if (selCount > 0) return Object.keys(sel).sort();
        return current ? [current.path] : [];
    }

    // ------------------------------------------------------------------ preview
    Timer {
        id: previewTimer
        interval: 120
        onTriggered: {
            const c = card.current;
            card.previewPath = c ? c.path : "";
            card.previewText = "";
            card.pdfImage = "";
            ptext.running = false;
            ppdf.running = false;
            if (!c) { card.previewKind = ""; return; }
            if (c.isDir) {
                card.previewKind = "dir";
                lPre.dir = c.path;
                lPre.refresh();
            } else if (Files.isImage(c.name)) {
                card.previewKind = "image";
            } else if (Files.isPdf(c.name)) {
                // never read the pdf as text: render page 1 only (pdftoppm, from poppler-utils), cached, with a time limit
                card.previewKind = "pdf";
                card.previewText = "PDF file\n\nloading preview…";
                ppdf.forPath = c.path;
                ppdf.command = ["sh", "-c", [
                    'f="$1"',
                    'd="${XDG_RUNTIME_DIR:-/tmp}/marwatu-pdfprev"; mkdir -p "$d"',
                    'command -v pdftoppm >/dev/null 2>&1 || { echo "@@notool"; exit 0; }',
                    'key=$(printf "%s %s" "$f" "$(stat -c "%Y %s" -- "$f" 2>/dev/null)" | md5sum | cut -d" " -f1)',
                    'out="$d/$key"',
                    '[ -s "$out.png" ] || timeout 8 pdftoppm -f 1 -l 1 -png -singlefile -scale-to 900 -- "$f" "$out" >/dev/null 2>&1',
                    '[ -s "$out.png" ] && echo "$out.png" || echo "@@fail"',
                    'ls -t "$d" 2>/dev/null | tail -n +41 | while read -r o; do rm -f -- "$d/$o"; done'      // keep the newest 40 previews
                ].join("\n"), "sh", c.path];
                ppdf.running = true;
            } else {
                card.previewKind = "text";
                ptext.forPath = c.path;
                ptext.command = ["sh", "-c", [
                    'f="$1"',
                    '[ -L "$f" ] && echo "→ $(readlink -- "$f")"',
                    'if [ ! -s "$f" ]; then echo "(empty file)"',
                    'elif [ "$(head -c5 -- "$f" 2>/dev/null)" = "%PDF-" ]; then echo "PDF file"',
                    'elif head -c 2048 -- "$f" 2>/dev/null | grep -qI . ; then head -c 20000 -- "$f" 2>&1 | head -n 200',
                    'else echo "binary file"; fi'
                ].join("\n"), "sh", c.path];
                ptext.running = true;
            }
        }
    }
    Process {
        id: ptext
        property string forPath: ""
        stdout: StdioCollector {
            onStreamFinished: if (ptext.forPath === card.previewPath) card.previewText = text
        }
    }
    // first page of a pdf: prints the png's path, or @@notool (pdftoppm missing) / @@fail (encrypted, damaged, too slow)
    Process {
        id: ppdf
        property string forPath: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (ppdf.forPath !== card.previewPath) return;
                const l = text.split("\n").filter(x => x !== "")[0] || "@@fail";
                if (l.charAt(0) === "/") card.pdfImage = l;
                else card.previewText = l === "@@notool"
                    ? "PDF file\n\n(install poppler-utils to see the first page here)"
                    : "PDF file\n\n(no preview: encrypted, damaged or too slow to render)";
            }
        }
    }

    // ------------------------------------------------------------------ jobs (copy / move / trash / ...)
    property var queue: []
    property var curJob: null
    function enqueue(script, args, ok, keep) {
        queue.push({ script: script, args: args, ok: ok || "", keep: keep });
        if (!ops.running) nextJob();
    }
    function nextJob() {
        if (queue.length === 0) { curJob = null; reload(); return; }
        curJob = queue.shift();
        ops.command = ["sh", "-c", 'exec 2>&1; sh -c "$0" sh "$@"; echo "@@$?"', curJob.script].concat(curJob.args);
        ops.running = true;
    }
    Process {
        id: ops
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(l => l !== "");
                let rc = 1;
                if (lines.length > 0 && /^@@\d+$/.test(lines[lines.length - 1])) rc = parseInt(lines.pop().slice(2));
                if (rc !== 0) card.say(lines.length > 0 ? lines[0] : "failed", "red");
                else if (card.curJob && card.curJob.ok !== "") card.say(card.curJob.ok, "green");
                if (card.curJob && card.curJob.keep !== undefined) card.keepName = card.curJob.keep;
                card.nextJob();
            }
        }
    }

    readonly property string pasteScript: [
        'd=$1; m=$2; shift 2',
        'for src; do',
        '  n=$(basename -- "$src"); t="$d/$n"; i=1',
        '  base=${n%.*}; ext=""',
        '  case "$n" in *.*) [ -n "$base" ] && ext=".${n##*.}";; esac',
        '  [ -z "$base" ] && base=$n',
        '  while [ -e "$t" ] || [ -L "$t" ]; do t="$d/$base ($i)$ext"; i=$((i+1)); done',
        '  if [ "$m" = copy ]; then cp -a -- "$src" "$t" || exit 1; else mv -- "$src" "$t" || exit 1; fi',
        'done'
    ].join("\n")

    function doPaste() {
        if (clipPaths.length === 0) { say("clipboard is empty", "red"); return; }
        enqueue(pasteScript, [cwd, clipMode].concat(clipPaths),
                (clipMode === "copy" ? "pasted " : "moved ") + clipPaths.length + " item(s)");
        if (clipMode === "cut") { clipPaths = []; clipMode = "copy"; }
        setSel({});
    }
    function quote(s) { return "'" + s.replace(/'/g, "'\\''") + "'"; }

    function askDelete(permanent) {
        const t = targets();
        if (t.length === 0) return;
        const label = t.length === 1 ? Files.basename(t[0]) : t.length + " items";
        const useTrash = !permanent && trashTool !== "";
        const job = useTrash
            ? () => { enqueue('if command -v gio >/dev/null 2>&1; then gio trash -- "$@"; else trash-put -- "$@"; fi', t, "trashed " + t.length + " item(s)"); setSel({}); }
            : () => { enqueue('rm -rf -- "$@"', t, "deleted " + t.length + " item(s)"); setSel({}); };
        confirmJob = { run: job };
        say((useTrash ? "Trash " + label + "?" : "DELETE " + label + " permanently" + (permanent ? "" : " (no trash tool found)") + "?") + "  [y/N]", "red");
    }

    // ------------------------------------------------------------------ external programs (close the panel first)
    readonly property var textExt: ["txt", "md", "markdown", "rst", "py", "sh", "bash", "zsh", "fish", "c", "h", "cpp", "hpp", "cc",
        "rs", "go", "js", "ts", "jsx", "tsx", "json", "yaml", "yml", "toml", "ini", "cfg", "conf", "lua", "vim", "css", "html",
        "xml", "csv", "log", "diff", "patch", "mk", "service", "desktop", "tex", "sql", "java", "kt", "rb", "php", "pl", "el",
        "org", "nix", "make", "env", "qml", "mango"]
    function editFile(path) {
        Ui.close();
        Quickshell.execDetached({
            command: Config.terminal.concat(["sh", "-c",
                'e=${VISUAL:-$EDITOR}; if [ -z "$e" ]; then for c in nvim vim nano micro vi; do command -v $c >/dev/null 2>&1 && e=$c && break; done; fi; exec $e "$1"',
                "sh", path]),
            workingDirectory: cwd
        });
    }
    function openExternal(path) { Ui.close(); Quickshell.execDetached(["xdg-open", path]); }
    function openEntry(e) {
        if (!e) return;
        if (e.isDir) { chdir(e.path, ""); return; }
        const x = Files.ext(e.name);
        if (textExt.indexOf(x) >= 0 || (x === "" && !e.isExe)) editFile(e.path);
        else openExternal(e.path);
    }
    function runShell(cmd) {
        const c = current;
        let s = cmd.replace(/%f/g, c ? quote(c.name) : "");
        s = s.replace(/%s/g, targets().map(p => quote(Files.basename(p))).join(" "));
        Ui.close();
        Quickshell.execDetached({
            command: Config.terminal.concat(["sh", "-c", s + '; printf "\\n[press Enter to return]"; read _']),
            workingDirectory: cwd
        });
    }
    function shellHere() {
        Ui.close();
        Quickshell.execDetached({ command: Config.terminal.concat(["sh", "-c", "exec ${SHELL:-sh}"]), workingDirectory: cwd });
    }

    // ------------------------------------------------------------------ movement
    function move(d) {
        if (view.length === 0) return;
        cur = Math.max(0, Math.min(view.length - 1, cur + d));
    }

    // ------------------------------------------------------------------ prompts
    property string filtBefore: ""
    function startPrompt(m, label, initial) {
        mode = m; promptLabel = label;
        if (m === "filter") filtBefore = filt;
        inp.text = initial || "";
        inp.cursorPosition = inp.text.length;
    }
    function endPrompt() { mode = ""; inp.text = ""; }
    function submit() {
        const m = mode, text = inp.text;
        if (m === "filter") { endPrompt(); return; }
        endPrompt();
        if (text === "") return;
        if (m === "rename") {
            const c = current;
            if (!c || text === c.name) return;
            if (text.indexOf("/") >= 0) { say("name cannot contain /", "red"); return; }
            enqueue('if [ -e "$2" ] || [ -L "$2" ]; then echo "$(basename -- "$2") already exists"; exit 1; fi; mv -- "$1" "$2"',
                    [c.path, Files.join(cwd, text)], "renamed to " + text, text);
        } else if (m === "new") {
            enqueue('cd "$1" || exit 1; if [ -e "$2" ]; then echo "$2 already exists"; exit 1; fi; mkdir -p -- "$(dirname -- "$2")" && : > "$2"',
                    [cwd, text], "created " + text, text.split("/")[0]);
        } else if (m === "newdir") {
            enqueue('cd "$1" || exit 1; if [ -e "$2" ]; then echo "$2 already exists"; exit 1; fi; mkdir -p -- "$2"',
                    [cwd, text], "created " + text, text.split("/")[0]);
        } else if (m === "shell") {
            runShell(text);
        }
    }

    // ------------------------------------------------------------------ keys
    function handleKey(event) {
        const k = event.key, t = event.text;
        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
        event.accepted = true;

        if (mode !== "") {                                    // typing in the prompt: let the TextInput edit
            if (k === Qt.Key_Escape) {
                if (mode === "filter") filt = "";
                endPrompt();
            } else if (k === Qt.Key_Return || k === Qt.Key_Enter) submit();
            else event.accepted = false;
            return;
        }
        if (help) { help = false; return; }
        if (confirmJob) {
            const job = confirmJob;
            confirmJob = null; say("");
            if (t === "y" || t === "Y") job.run();
            return;
        }
        if (pendingG) {
            pendingG = false; say("");
            if (t === "g") cur = 0;
            else if (t !== "" && Config.filesBookmarks[t] !== undefined) chdir(Files.expand(Config.filesBookmarks[t]), "");
            else say("no bookmark for that key", "red");
            return;
        }
        say("");

        if (k === Qt.Key_Escape) {
            if (filt !== "") filt = "";
            else if (selCount > 0) setSel({});
            else Ui.close();
        }
        else if (ctrl && k === Qt.Key_D) move(Math.floor(rowsShown / 2));
        else if (ctrl && k === Qt.Key_U) move(-Math.floor(rowsShown / 2));
        else if (ctrl) { /* other ctrl combos: ignore */ }
        else if (k === Qt.Key_Down) move(1);
        else if (k === Qt.Key_Up) move(-1);
        else if (k === Qt.Key_Left || k === Qt.Key_Backspace) { if (cwd !== "/") chdir(Files.dirname(cwd), Files.basename(cwd)); }
        else if (k === Qt.Key_Right || k === Qt.Key_Return || k === Qt.Key_Enter) openEntry(current);
        else if (k === Qt.Key_PageDown) move(rowsShown);
        else if (k === Qt.Key_PageUp) move(-rowsShown);
        else if (k === Qt.Key_Home) cur = 0;
        else if (k === Qt.Key_End) cur = Math.max(0, view.length - 1);
        else if (t === "j") move(1);
        else if (t === "k") move(-1);
        else if (t === "h") { if (cwd !== "/") chdir(Files.dirname(cwd), Files.basename(cwd)); }
        else if (t === "l") openEntry(current);
        else if (t === "g") { pendingG = true; say("g-", "yellow"); }
        else if (t === "G") cur = Math.max(0, view.length - 1);
        else if (t === "q") Ui.close();
        else if (t === "-") { if (prevDir !== "") chdir(prevDir, ""); }
        else if (t === " ") { if (current) { toggleSel(current); move(1); } }
        else if (t === "v") { const o = {}; for (const e of view) o[e.path] = true; setSel(o); }
        else if (t === "u") setSel({});
        else if (t === "y" || t === "x") {
            clipMode = t === "y" ? "copy" : "cut";
            clipPaths = targets();
            say((t === "y" ? "yanked " : "cut ") + clipPaths.length + " item(s)", "yellow");
            setSel({});
        }
        else if (t === "p") doPaste();
        else if (t === "d") askDelete(false);
        else if (t === "D") askDelete(true);
        else if (t === "r") { if (current) startPrompt("rename", "rename", current.name); }
        else if (t === "a") startPrompt("new", "new file", "");
        else if (t === "A") startPrompt("newdir", "new directory", "");
        else if (t === "e") { if (current && !current.isDir) editFile(current.path); }
        else if (t === "O") { if (current) openExternal(current.path); }
        else if (t === "Y") { if (current) { Clip.copy(current.path); say("copied path: " + current.path, "green"); } }
        else if (t === "!") startPrompt("shell", "$", "");
        else if (t === "S") shellHere();
        else if (t === ".") { restoreAfter(() => { hidden = !hidden; }); say("hidden files: " + (hidden ? "shown" : "hidden")); }
        else if (t === "s") { restoreAfter(() => { const o = ["name", "size", "mtime", "ext"]; sortKey = o[(o.indexOf(sortKey) + 1) % o.length]; }); }
        else if (t === "R") restoreAfter(() => { reverse = !reverse; });
        else if (t === "/") startPrompt("filter", "filter", filt);
        else if (t === "?") help = true;
    }

    MouseArea { anchors.fill: parent }   // swallow clicks inside the card

    // ------------------------------------------------------------------ UI
    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 6

        // header: path, filter, selection
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Text {
                text: Theme.glyph(0xf024b) + "  " + Files.tilde(card.cwd)
                color: Theme.yellow
                elide: Text.ElideLeft
                Layout.fillWidth: true
                font.family: Theme.font; font.pixelSize: Theme.fontSize; font.bold: true
            }
            Text {
                visible: card.filt !== ""
                text: "/" + card.filt
                color: Theme.accentLight
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
            }
            Text {
                visible: card.selCount > 0
                text: "[" + card.selCount + " selected]"
                color: Theme.yellow
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
            }
            Text {
                text: "? help"
                color: Theme.border
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
            }
        }

        // three columns
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            ListView {
                id: listPar
                Layout.preferredWidth: (card.width - 24) * 0.2
                Layout.fillHeight: true
                clip: true
                model: card.parentView
                boundsBehavior: Flickable.StopAtBounds
                delegate: MouseArea {
                    required property var modelData
                    width: ListView.view.width
                    height: 26
                    onClicked: if (modelData.isDir) card.chdir(modelData.path, "")
                    FileRow {
                        anchors.fill: parent
                        entry: parent.modelData
                        atCursor: parent.modelData.path === card.cwd
                    }
                }
            }
            Rectangle { Layout.fillHeight: true; Layout.preferredWidth: 1; color: Theme.border }

            ListView {
                id: listCur
                Layout.preferredWidth: (card.width - 24) * 0.4
                Layout.fillHeight: true
                clip: true
                model: card.view
                boundsBehavior: Flickable.StopAtBounds
                delegate: MouseArea {
                    id: crow
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    height: 26
                    onClicked: card.cur = index
                    onDoubleClicked: { card.cur = index; card.openEntry(modelData); }
                    FileRow {
                        anchors.fill: parent
                        entry: crow.modelData
                        current: true
                        atCursor: crow.index === card.cur
                        picked: card.sel[crow.modelData.path] === true
                        clipMode: card.clipPaths.indexOf(crow.modelData.path) >= 0 ? card.clipMode : ""
                    }
                }
                Text {
                    visible: card.view.length === 0
                    x: 12; y: 6
                    width: parent.width - 24
                    wrapMode: Text.Wrap
                    text: card.filt !== "" ? "no match" : (lMain.error !== "" ? lMain.error : "(empty)")
                    color: Theme.dim
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                }
            }
            Rectangle { Layout.fillHeight: true; Layout.preferredWidth: 1; color: Theme.border }

            // preview
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                ListView {
                    anchors.fill: parent
                    visible: card.previewKind === "dir"
                    clip: true
                    interactive: false
                    model: card.previewView
                    delegate: FileRow {
                        required property var modelData
                        width: ListView.view.width
                        entry: modelData
                    }
                    Text {
                        visible: card.previewView.length === 0
                        x: 12; y: 6
                        width: parent.width - 24
                        wrapMode: Text.Wrap
                        text: lPre.error !== "" ? lPre.error : "(empty)"
                        color: Theme.dim
                        font.family: Theme.font; font.pixelSize: Theme.fontSize - 1
                    }
                }
                Image {
                    anchors.fill: parent
                    anchors.margins: 8
                    visible: card.previewKind === "image"
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    cache: false                 // previews are one-off: do not keep them in the image cache
                    sourceSize.width: 700
                    source: card.previewKind === "image" && card.previewPath !== ""
                            ? "file://" + encodeURI(card.previewPath).replace(/#/g, "%23").replace(/\?/g, "%3F") : ""
                }
                Image {
                    anchors.fill: parent
                    anchors.margins: 8
                    visible: card.previewKind === "pdf" && card.pdfImage !== ""
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    cache: false
                    sourceSize.width: 900
                    source: card.previewKind === "pdf" && card.pdfImage !== "" ? "file://" + encodeURI(card.pdfImage) : ""
                }
                Text {
                    anchors.fill: parent
                    anchors.margins: 8
                    visible: card.previewKind === "text" || (card.previewKind === "pdf" && card.pdfImage === "")
                    text: card.previewText
                    textFormat: Text.PlainText
                    wrapMode: Text.NoWrap
                    color: Theme.fg
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                }
            }
        }

        // status line
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 24
            radius: 4
            color: Theme.alt
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8; anchors.rightMargin: 8
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: card.current ? card.current.perm + "   " + card.current.owner + "   " + Files.human(card.current.size)
                                         + "   " + Files.date(card.current.mtime) : ""
                    color: Theme.dim
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                }
                Text {
                    text: (card.view.length > 0 ? card.cur + 1 : 0) + "/" + card.view.length + "   " + card.sortKey
                          + (card.reverse ? "↓" : "↑") + (card.hidden ? "   hidden" : "")
                    color: Theme.accentLight
                    font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
                }
            }
        }

        // message / prompt line
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 24
            spacing: 8
            Rectangle {
                visible: card.mode !== ""
                radius: 4; color: Theme.yellow
                implicitWidth: pl.implicitWidth + 12; implicitHeight: pl.implicitHeight + 4
                Text { id: pl; anchors.centerIn: parent; text: card.promptLabel; color: "#101010"
                       font.family: Theme.font; font.pixelSize: Theme.fontSize - 2; font.bold: true }
            }
            TextInput {
                id: inp
                Layout.fillWidth: card.mode !== ""
                Layout.preferredWidth: card.mode !== "" ? -1 : 0
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.white
                selectionColor: Theme.accent
                font.family: Theme.font; font.pixelSize: Theme.fontSize
                clip: true
                cursorVisible: card.mode !== ""
                onTextChanged: if (card.mode === "filter") card.filt = text
                Keys.onPressed: event => card.handleKey(event)
            }
            Text {
                visible: card.mode === ""
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: card.msg !== "" ? card.msg : "j/k move · h/l back/open · Space select · y x p copy/cut/paste · d trash · r rename · / filter · ? help"
                color: card.msg !== "" ? card.msgColor() : Theme.border
                font.family: Theme.font; font.pixelSize: Theme.fontSize - 3
            }
        }
    }

    // help overlay
    Rectangle {
        visible: card.help
        anchors.fill: parent
        radius: card.radius
        color: Theme.bg
        MouseArea { anchors.fill: parent; onClicked: card.help = false }
        Column {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 2
            Text { text: "File manager keys"; color: Theme.accent
                   font.family: Theme.font; font.pixelSize: Theme.fontSize + 2; font.bold: true }
            Item { width: 1; height: 6 }
            Repeater {
                model: [
                    ["j k  ↓ ↑", "move"], ["h  ←  Backspace", "parent folder"], ["l  →  Enter", "open file / enter folder"],
                    ["gg  G", "top / bottom"], ["Ctrl-d  Ctrl-u", "half page down / up"],
                    ["g + key", "bookmark (gh home, gd Downloads, gc ~/.config, gr /, ...)"], ["-", "previous folder"],
                    ["Space", "select + move down        v select all        u clear"], ["y  x  p", "copy / cut / paste"],
                    ["d  D", "trash / delete permanently (asks y/N)"], ["r", "rename        a new file        A new folder"],
                    ["e  O", "edit in terminal / open with xdg-open"], ["Y", "copy path to the clipboard"],
                    ["!", "run a shell command in a terminal (%f = file, %s = selection)"], ["S", "open a terminal here"],
                    [".", "hidden files"], ["s  R", "cycle sort (name, size, mtime, ext) / reverse"],
                    ["/", "filter (Enter keeps, Esc clears)"], ["Esc", "clear filter / selection, then close"], ["q", "close"]
                ]
                delegate: Row {
                    required property var modelData
                    spacing: 14
                    Text { width: 170; text: parent.modelData[0]; color: Theme.yellow
                           font.family: Theme.font; font.pixelSize: Theme.fontSize - 2; font.bold: true }
                    Text { text: parent.modelData[1]; color: Theme.fg
                           font.family: Theme.font; font.pixelSize: Theme.fontSize - 2 }
                }
            }
        }
    }
}
