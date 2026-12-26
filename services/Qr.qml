pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../lib/qrcode.js" as Enc
import "../core"
import "../wm"

// QR generator backend (the popup is QrCard.qml, the drawing QrView.qml, the encoder qrcode.js: plain JavaScript, no program needed).
//   qs ipc call qr toggle | text <string> | wifi | clipboard      (panel name: qr)
// Wi-Fi: the saved networks and their passwords come from NetworkManager (nmcli). A password is never put on a command line
// and never written anywhere but a private temporary file while it is being copied.
// Clipboard: xclip on dwm (X11), wl-clipboard on Wayland (the same split as Clip.qml).
Singleton {
    id: root

    readonly property bool x11: Wm.isDwm

    // ---------------------------------------------------------------- encoder
    function encode(text, ecl) { return Enc.encode(text, ecl, true); }
    function runs(result) { return Enc.runs(result); }
    function wifi(ssid, password, type, hidden) { return Enc.wifiPayload(ssid, password, type, hidden); }
    readonly property int maxBytes: Enc.MAX_BYTES

    // ---------------------------------------------------------------- what to show when the popup opens
    property string lastMode: "text"          // the tab used last time: text | wifi
    property string presetMode: ""            // set by the IPC calls below; the card takes it and clears it
    property string presetText: ""
    property string presetNet: ""             // connection name or uuid; empty = the network in use
    property int presetSeq: 0                 // changes at every call, so a card that is already open notices

    function show() { if (Ui.panel !== "qr") Ui.toggleNamed("qr"); }
    function openText(t)      { presetMode = "text"; presetText = t; presetSeq++; show(); }
    function openClipboard()  { presetMode = "clipboard"; presetSeq++; show(); }
    function openWifi(net)    { presetMode = "wifi"; presetNet = net || ""; presetSeq++; show(); }

    // ---------------------------------------------------------------- saved Wi-Fi networks
    property var saved: []                    // [{ name, uuid, active }] newest first = the one in use, then by name
    function refreshSaved() { if (!listProc.running) listProc.running = true; }

    Process {
        id: listProc
        command: ["nmcli", "-t", "-f", "NAME,UUID,TYPE,ACTIVE", "connection", "show"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                for (const line of text.split("\n")) {
                    if (line === "") continue;
                    const f = Net.splitT(line);
                    if (f.length >= 4 && f[2] === "802-11-wireless") out.push({ name: f[0], uuid: f[1], active: f[3] === "yes" });
                }
                out.sort((a, b) => (b.active - a.active) || a.name.localeCompare(b.name));
                root.saved = out;
            }
        }
    }

    // details of one saved network: { uuid, ssid, hidden, type, pass, note }
    //   type: WPA | SAE | WEP | nopass | eap (cannot be shared)
    signal loaded(var info)
    function loadNetwork(uuid) {
        loadProc.uuid = uuid;
        // two calls: if the second one fails (no security section) the first one still gives the name
        loadProc.command = ["sh", "-c", [
            'nmcli -g 802-11-wireless.ssid,802-11-wireless.hidden connection show uuid "$1" 2>/dev/null | sed "s/^/A:/"',
            'nmcli -s -g 802-11-wireless-security.key-mgmt,802-11-wireless-security.psk,802-11-wireless-security.wep-key0 connection show uuid "$1" 2>/dev/null | sed "s/^/B:/"'
        ].join("\n"), "sh", uuid];
        loadProc.running = true;
    }
    Process {
        id: loadProc
        property string uuid: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const a = [], b = [];
                for (const line of text.split("\n")) {
                    if (line.startsWith("A:")) a.push(line.slice(2));
                    else if (line.startsWith("B:")) b.push(line.slice(2));
                }
                const km = (b[0] || "").trim();
                const psk = b[1] || "";
                const wep = b[2] || "";
                let type = "nopass", note = "";
                if (km === "wpa-psk") type = "WPA";
                else if (km === "sae") type = "SAE";
                else if (km === "wpa-eap" || km === "wpa-eap-suite-b-192") { type = "eap"; note = "Enterprise (802.1X) networks cannot be shared with a QR code."; }
                else if (km === "none" && wep !== "") type = "WEP";
                const pass = type === "WEP" ? wep : psk;
                if ((type === "WPA" || type === "SAE" || type === "WEP") && pass === "")
                    note = "NetworkManager did not hand over the password (it may be kept in a keyring). Type it in.";
                root.loaded({ uuid: loadProc.uuid, ssid: a[0] || "", hidden: (a[1] || "") === "yes", type: type, pass: pass, note: note });
            }
        }
    }

    // ---------------------------------------------------------------- clipboard
    readonly property string runtime: Quickshell.env("XDG_RUNTIME_DIR") || Store.dir      // a private folder, in memory

    // copy text without it ever being on a command line (a Wi-Fi payload holds the password)
    function copyText(text, sensitive) {
        if (sensitive) Clip.skipFor(4000);                  // keep it out of the clipboard history
        textTmp.setText(text);
    }
    // xclip reads everything before it goes to the background, so the file can be removed at once
    readonly property string needXclip: 'command -v xclip >/dev/null 2>&1 || { rm -f "$1"; notify-send -a victoria-shell "QR code" "Copying needs xclip (' + Deps.installHint("xclip") + ')"; exit 1; }; '
    FileView {
        id: textTmp
        path: root.runtime + "/victoria-shell-qr.txt"
        atomicWrites: true
        printErrors: false
        onSaved: textCopy.running = true
    }
    Process {
        id: textCopy
        command: root.x11
            ? ["sh", "-c", root.needXclip + 'xclip -selection clipboard -i < "$1" >/dev/null 2>&1; rm -f "$1"', "sh", textTmp.path]
            : ["sh", "-c", 'wl-copy --type text/plain < "$1"; rm -f "$1"', "sh", textTmp.path]
    }

    // copy a picture file (a code saved by QrView.save) to the clipboard, then delete it
    readonly property string imageTmp: runtime + "/victoria-shell-qr.png"
    function copyImageFile(sensitive) {
        if (sensitive) Clip.skipFor(4000);
        imageCopy.running = true;
    }
    Process {
        id: imageCopy
        command: root.x11
            ? ["sh", "-c", root.needXclip + 'xclip -selection clipboard -t image/png -i < "$1" >/dev/null 2>&1; rm -f "$1"', "sh", root.imageTmp]
            : ["sh", "-c", 'wl-copy --type image/png < "$1"; rm -f "$1"', "sh", root.imageTmp]
    }

    // ---------------------------------------------------------------- the text on the clipboard (qs ipc call qr clipboard)
    signal clipboardText(string text)
    function readClipboard() { if (!pasteProc.running) pasteProc.running = true; }
    Process {
        id: pasteProc
        command: root.x11
            ? ["sh", "-c", 'xclip -selection clipboard -o -t UTF8_STRING 2>/dev/null || xclip -selection clipboard -o -t STRING 2>/dev/null']
            : ["wl-paste", "--no-newline", "--type", "text"]
        stdout: StdioCollector { onStreamFinished: root.clipboardText(text) }
    }
}
