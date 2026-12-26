pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// YouTube downloader + converter (port of yt.py, GTK): yt-dlp downloads into a temp folder, ffmpeg converts
// into the chosen folder / format, nothing is ever overwritten. UI: YtDlCard.qml (SUPER+ALT+v ...).
// The job lives in this singleton, so closing the panel does not stop it: it carries on and sends a notification.
//   qs ipc call ytdl toggle            open / close the panel
//   qs ipc call ytdl get <url>         open the panel with that link filled in
//   qs ipc call ytdl start <url>       download + convert at once with the current settings
Singleton {
    id: root

    // ---------------------------------------------------------------- formats (same as yt.py)
    readonly property var h264: ["-c:v", "libx264", "-preset", "ultrafast", "-crf", "23", "-c:a", "copy"]
    readonly property var formats: [
        { label: "MP4 (H.264, audio copy)", ext: "mp4",  args: h264 },
        { label: "MKV (H.264, audio copy)", ext: "mkv",  args: h264 },
        { label: "MOV (H.264, audio copy)", ext: "mov",  args: h264 },
        { label: "WebM (VP9 + Opus)",       ext: "webm", args: ["-c:v", "libvpx-vp9", "-crf", "32", "-b:v", "0",
                                                                  "-deadline", "realtime", "-cpu-used", "8", "-c:a", "libopus"] }
    ]

    // ---------------------------------------------------------------- settings the card edits (kept while the bar runs)
    property string url: ""
    property int fmtIndex: 0
    property string folder: Config.ytdlFolder
    property string name: ""

    // ---------------------------------------------------------------- job state
    property bool busy: false
    property bool cancelled: false
    property real dlFrac: 0
    property real cvFrac: 0
    property string dlStatus: "Waiting"
    property string cvStatus: "Waiting"
    property string lastOutput: ""            // the finished file ("" = none yet)
    property string message: ""               // last result / error, shown in the card
    property bool messageIsError: false

    // job parameters (frozen at start)
    property string jTmp: ""
    property string jSrc: ""
    property string jOut: ""
    property real jDuration: 0
    property string jFolder: ""
    property string jName: ""
    property var jFmt: formats[0]
    property string dlError: ""

    readonly property string linkRe: "^https?://(?:(?:www|m|music)\\.)?(?:youtube\\.com/|youtu\\.be/)"
    function looksLikeLink(t) { return new RegExp(linkRe).test(t.trim()); }

    function expand(p) {
        p = p.trim();
        if (p === "~") return Quickshell.env("HOME");
        if (p.indexOf("~/") === 0) return Quickshell.env("HOME") + p.slice(1);
        return p;
    }
    function notify(icon, title, body) {
        Quickshell.execDetached(["notify-send", "-a", "YouTube Download", "-i", icon, title, body]);
    }

    // ---------------------------------------------------------------- control
    // folder / name / format come from the card or the saved settings
    function start(link) {
        if (busy) return false;
        const u = (link !== undefined ? link : url).trim();
        if (u === "") { say("Paste a YouTube link first", true); return false; }
        if (!/^https?:\/\//.test(u)) { say("That does not look like a link", true); return false; }
        url = u;
        jFolder = expand(folder) || Quickshell.env("HOME");
        jName = name.trim().replace(/[\\/:*?"<>|]/g, "_");
        jFmt = formats[Math.max(0, Math.min(formats.length - 1, fmtIndex))];
        cancelled = false;
        busy = true;
        lastOutput = "";
        message = "";
        dlFrac = 0; cvFrac = 0;
        dlStatus = "Starting…"; cvStatus = "Waiting";
        dlError = "";
        mk.running = true;
        return true;
    }

    function cancel() {
        if (!busy) return;
        cancelled = true;                             // each step looks at this when it ends
        if (dl.running) dl.running = false;           // SIGTERM
        else if (ff.running) ff.running = false;
        else if (pre.running) pre.running = false;
    }

    function say(t, isError) { message = t; messageIsError = !!isError; }

    function finish(text, ok) {
        busy = false;
        say(text, !ok);
        if (ok) {
            notify("emblem-ok-symbolic", "Download finished", text);
        } else if (cancelled) {
            dlStatus = dlFrac >= 1 ? "Download complete" : "Cancelled";
            cvStatus = "Cancelled";
        } else {
            notify("dialog-error-symbolic", "YouTube download failed", text);
            if (dlFrac >= 1) cvStatus = text; else dlStatus = text;
        }
        if (jTmp !== "") {
            Quickshell.execDetached(["rm", "-rf", "--", jTmp]);
            jTmp = "";
        }
    }

    // show the finished file in the file manager (D-Bus), else just open its folder
    function reveal() {
        if (lastOutput === "") return;
        Quickshell.execDetached(["sh", "-c",
            'dbus-send --session --print-reply --dest=org.freedesktop.FileManager1 /org/freedesktop/FileManager1 ' +
            'org.freedesktop.FileManager1.ShowItems array:string:"file://$1" string:"" >/dev/null 2>&1 || xdg-open "$(dirname "$1")"',
            "sh", lastOutput]);
    }

    // ---------------------------------------------------------------- 1. temp folder
    Process {
        id: mk
        command: ["mktemp", "-d", "/tmp/ytdl_XXXXXX"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.jTmp = text.trim();
                if (root.jTmp === "") { root.finish("Could not create a temporary folder", false); return; }
                if (root.cancelled) { root.finish("Cancelled", false); return; }
                root.startDownload();
            }
        }
    }

    // ---------------------------------------------------------------- 2. yt-dlp
    function startDownload() {
        dlStatus = "Downloading…";
        dl.command = ["sh", "-c", 'exec "$@" 2>&1', "sh",
            "yt-dlp", "-S", "res,ext:mp4:m4a", "--recode", "mp4",
            "--no-playlist", "--newline", "--no-colors",
            "--progress-template", "download:PROG %(progress._percent_str)s",
            "-o", jTmp + "/%(title).150s.%(ext)s", "--", url];
        dl.running = true;
    }

    Process {
        id: dl
        stdout: SplitParser {
            onRead: line => {
                const m = line.match(/PROG\s+([\d.]+)%/);
                if (m) {
                    root.dlFrac = Math.min(1, parseFloat(m[1]) / 100);
                    root.dlStatus = "Downloading…";
                } else if (line.indexOf("[Merger]") >= 0) root.dlStatus = "Merging video + audio…";
                else if (line.indexOf("[VideoConvertor]") >= 0) root.dlStatus = "Recoding to mp4 (yt-dlp)…";
                else if (line.indexOf("ERROR") === 0) root.dlError = line;
            }
        }
        onExited: (code, status) => {
            if (root.cancelled) { root.finish("Cancelled", false); return; }
            if (code === 127) { root.finish("yt-dlp not found. Is it installed?", false); return; }
            if (code !== 0) { root.finish(root.dlError || "yt-dlp failed (video unavailable?)", false); return; }
            root.dlFrac = 1;
            root.dlStatus = "Download complete";
            root.prepare();
        }
    }

    // ---------------------------------------------------------------- 3. pick the file, a free output name, the duration
    // prints: source path, output path, duration (seconds, may be empty)
    function prepare() {
        pre.command = ["sh", "-c", [
            'tmp=$1; folder=$2; name=$3; ext=$4',
            'src=$(ls -S "$tmp"/*.mp4 2>/dev/null | head -1)',
            '[ -n "$src" ] || src=$(ls -S "$tmp"/* 2>/dev/null | grep -v -E "\\.(part|ytdl|temp)$" | head -1)',
            '[ -n "$src" ] || exit 3',
            'mkdir -p -- "$folder" || exit 4',
            'if [ -z "$name" ]; then b=$(basename -- "$src"); name=${b%.*}; fi',
            'out="$folder/$name.$ext"; n=1',
            'while [ -e "$out" ]; do out="$folder/$name ($n).$ext"; n=$((n+1)); done',
            'echo "$src"; echo "$out"',
            'ffprobe -v error -show_entries format=duration -of default=nw=1:nk=1 "$src" 2>/dev/null | head -1'
        ].join("\n"), "sh", jTmp, jFolder, jName, jFmt.ext];
        pre.running = true;
    }

    Process {
        id: pre
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.split("\n");
                root.jSrc = l[0] || "";
                root.jOut = l[1] || "";
                root.jDuration = parseFloat(l[2]) || 0;
            }
        }
        onExited: (code, status) => {
            if (root.cancelled) { root.finish("Cancelled", false); return; }
            if (code === 3) { root.finish("No file was downloaded", false); return; }
            if (code === 4) { root.finish("Cannot create the folder " + root.jFolder, false); return; }
            if (code !== 0 || root.jSrc === "" || root.jOut === "") { root.finish("Could not prepare the conversion", false); return; }
            root.convert();
        }
    }

    // ---------------------------------------------------------------- 4. ffmpeg
    function convert() {
        cvStatus = "Converting…";
        ff.command = ["sh", "-c", 'exec "$@"', "sh", "ffmpeg", "-y", "-i", jSrc].concat(jFmt.args, ["-progress", "pipe:1", "-nostats", jOut]);
        ff.running = true;
    }

    Process {
        id: ff
        stdout: SplitParser {
            onRead: line => {
                if (root.jDuration > 0 && (line.indexOf("out_time_us=") === 0 || line.indexOf("out_time_ms=") === 0)) {
                    const us = parseInt(line.split("=")[1]);          // both fields are microseconds
                    if (!isNaN(us)) root.cvFrac = Math.max(0, Math.min(1, us / 1000000 / root.jDuration));
                }
            }
        }
        onExited: (code, status) => {
            if (root.cancelled) {
                Quickshell.execDetached(["rm", "-f", "--", root.jOut]);
                root.finish("Cancelled", false);
                return;
            }
            if (code === 127) { root.finish("ffmpeg not found. Is it installed?", false); return; }
            if (code !== 0) {
                Quickshell.execDetached(["rm", "-f", "--", root.jOut]);
                root.finish("ffmpeg conversion failed (check that the full ffmpeg with every codec is installed; Fedora ships ffmpeg-free, use RPM Fusion: sudo dnf swap ffmpeg-free ffmpeg --allowerasing)", false);
                return;
            }
            root.cvFrac = 1;
            root.cvStatus = "Conversion complete";
            root.lastOutput = root.jOut;
            root.finish("Saved: " + root.jOut.split("/").pop(), true);
        }
    }
}
