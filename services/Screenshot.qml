pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../wm"

// Screenshots with grim (+ wl-copy for the clipboard, notify-send for the result).
//   full   = one monitor (the bar's), or every monitor together when `output` is ""
//   region = drag a rectangle (RegionPicker.qml)
// Files go to  $XDG_PICTURES_DIR/Screenshots  (default ~/Pictures/Screenshots).
Singleton {
    id: root

    property int delay: 0              // seconds before the shot (after the region is picked)
    property bool saveFile: true
    property bool toClipboard: true
    property bool annotate: false      // open swappy on the picture before it is saved / copied
    readonly property bool busy: proc.running || picking
    readonly property bool recording: recProc.running

    // region selection is drawn by the shell itself (slurp crashed when the shell or mango started it here)
    property bool picking: false
    property var pickDone: null
    function pick(done) { pickDone = done; picking = true; }
    function endPick(geo) {
        const done = pickDone;
        pickDone = null;
        Qt.callLater(() => { root.picking = false; if (done && geo !== "") done(geo); });
    }
    function dropPick() { pickDone = null; picking = false; }
    Variants {
        model: root.picking ? Quickshell.screens : []
        RegionPicker {
            onPicked: geo => root.endPick(geo)
            onCancelled: root.endPick("")
        }
    }

    function full(output)  { run("full", output || ""); }
    function region()      { run("region", ""); }

    // dwm (X11): grim / slurp need Wayland, so flameshot (the one your dwm config already binds) takes the shot.
    //   region = flameshot gui,  full = every screen into ~/Pictures/Screenshots (and the clipboard)
    function runX11(mode) {
        Ui.close();
        const cmd = mode === "region" ? "sleep 0.35; exec flameshot gui"
                  : 'sleep 0.35; d="${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"; mkdir -p "$d"; exec flameshot full -c -p "$d"';
        Quickshell.execDetached(["sh", "-c", 'command -v flameshot >/dev/null || { notify-send -a screenshot -u critical "Screenshot failed" "flameshot is not installed"; exit 1; }; ' + cmd]);
    }

    function run(mode, output) {
        if (Wm.isDwm) { runX11(mode); return; }
        if (proc.running || picking) return;
        if (!saveFile && !toClipboard) toClipboard = true;      // a shot has to go somewhere
        Ui.close();                                              // the overlay must not end up in the picture
        if (mode === "region") pick(geo => capture(mode, output, geo));
        else capture(mode, output, "");
    }
    function capture(mode, output, geo) {
        proc.command = ["sh", "-c", script, "sh", mode, output,
                        String(delay), saveFile ? "1" : "0", toClipboard ? "1" : "0", annotate ? "1" : "0", geo];
        proc.running = true;
    }

    readonly property string script: [
        "exec </dev/null",                                       // nothing here reads from stdin
        "mode=$1; out=$2; delay=$3; save=$4; clip=$5; ann=$6",
        "fail() { notify-send -a screenshot -u critical 'Screenshot failed' \"$1\"; exit 1; }",
        "for t in grim wl-copy notify-send; do command -v $t >/dev/null 2>&1 || fail \"$t is not installed\"; done",
        "sleep 0.35",                                            // let the panel disappear
        "geo=$7",
        "[ \"$delay\" -gt 0 ] && sleep \"$delay\"",
        "dir=\"${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots\"",
        "tmp=$(mktemp --suffix=.png) || fail 'cannot create a temp file'",
        "if [ -n \"$geo\" ]; then grim -g \"$geo\" \"$tmp\"",
        "elif [ -n \"$out\" ]; then grim -o \"$out\" \"$tmp\"",
        "else grim \"$tmp\"; fi || { rm -f \"$tmp\"; fail 'grim could not capture the screen'; }",
        "[ \"$ann\" = 1 ] && command -v swappy >/dev/null 2>&1 && swappy -f \"$tmp\" -o \"$tmp\"",
        "[ \"$clip\" = 1 ] && wl-copy --type image/png < \"$tmp\"",
        "msg='Copied to the clipboard'",
        "if [ \"$save\" = 1 ]; then",
        "  mkdir -p \"$dir\" || fail \"cannot create $dir\"",
        "  f=\"$dir/$(date +%Y-%m-%d_%H-%M-%S).png\"",
        "  mv \"$tmp\" \"$f\" && msg=\"$f\"",
        "  [ \"$clip\" = 1 ] && msg=\"$msg (and copied)\"",
        "else rm -f \"$tmp\"; fi",
        // buttons on the notification (needs libnotify >= 0.7.10 for -A; older versions just show the message)
        "if [ \"$save\" = 1 ] && notify-send --help 2>&1 | grep -q -- '--action'; then",
        "  ( act=$(notify-send -a screenshot -i \"$f\" -A open=Open -A folder=Folder -A delete=Delete -t 8000 'Screenshot' \"$msg\")",
        "    case \"$act\" in",
        "      open) xdg-open \"$f\" ;;",
        "      folder) xdg-open \"$dir\" ;;",
        "      delete) rm -f \"$f\" ;;",
        "    esac ) >/dev/null 2>&1 </dev/null &",
        "else notify-send -a screenshot -i camera-photo 'Screenshot' \"$msg\"; fi"
    ].join("\n")

    // a capture that hangs (e.g. a selector that never gets input) can be cancelled from the bar
    function cancel() {
        dropPick();
        proc.running = false;
    }
    Timer {                                  // safety net: never stay "busy" forever (an annotation may take a while)
        interval: root.annotate ? 900000 : 120000
        running: proc.running
        onTriggered: root.cancel()
    }

    Process { id: proc }

    // ---- screen recording: pick a region, record, call record() again to stop.
    // mango (Wayland): wf-recorder.   dwm (X11): slop picks the region, ffmpeg (x11grab) records it.
    // Files go to $XDG_VIDEOS_DIR/Recordings (default ~/Videos/Recordings).
    function record() {
        if (recProc.running) { stopRecording(); return; }
        if (picking || proc.running || slopProc.running) return;
        Ui.close();
        if (Wm.isDwm) { slopProc.running = true; return; }
        pick(geo => {
            recProc.command = ["sh", "-c", recScript, "sh", geo];
            recProc.running = true;
        });
    }
    function stopRecording() {
        // both let the recorder finish the file. ffmpeg is signalled through its own shell, never with pkill:
        // the downloader (YtDl.qml) runs ffmpeg too
        if (Wm.isDwm) recProc.signal(15);
        else Quickshell.execDetached(["pkill", "-INT", "-x", "wf-recorder"]);
        stopGuard.restart();
    }
    Timer { id: stopGuard; interval: 5000; onTriggered: recProc.running = false }

    readonly property string recScript: [
        "exec </dev/null",
        "fail() { notify-send -a screenrecord -u critical 'Recording failed' \"$1\"; exit 1; }",
        "for t in wf-recorder notify-send; do command -v $t >/dev/null 2>&1 || fail \"$t is not installed\"; done",
        "sleep 0.35",
        "geo=$1",
        "dir=\"${XDG_VIDEOS_DIR:-$HOME/Videos}/Recordings\"",
        "mkdir -p \"$dir\" || fail \"cannot create $dir\"",
        "f=\"$dir/$(date +%Y-%m-%d_%H-%M-%S).mp4\"",
        "notify-send -a screenrecord 'Recording started' 'Click the red icon in the bar to stop'",
        "wf-recorder -g \"$geo\" -f \"$f\" >/dev/null 2>&1",
        "[ -s \"$f\" ] && notify-send -a screenrecord -i video-x-generic 'Recording saved' \"$f\"",
        "exit 0"
    ].join("\n")
    Process { id: recProc; onExited: stopGuard.stop() }

    // ---- X11 (dwm). slop prints "x y w h" in screen pixels; Esc or right click cancels (no output).
    Process {
        id: slopProc
        command: ["sh", "-c", [
            "fail() { notify-send -a screenrecord -u critical 'Recording failed' \"$1\"; exit 1; }",
            "for t in slop ffmpeg notify-send; do command -v $t >/dev/null 2>&1 || fail \"$t is not installed\"; done",
            "sleep 0.35",                                        // let the panel disappear
            "exec slop -f '%x %y %w %h'"
        ].join("\n")]
        stdout: StdioCollector {
            onStreamFinished: {
                const g = text.trim().split(" ");
                if (g.length !== 4) return;
                recProc.command = ["sh", "-c", root.recScriptX11, "sh"].concat(g);
                recProc.running = true;
            }
        }
    }

    readonly property string recScriptX11: [
        "exec </dev/null",
        "fail() { notify-send -a screenrecord -u critical 'Recording failed' \"$1\"; exit 1; }",
        "x=$1; y=$2; w=$(($3 / 2 * 2)); h=$(($4 / 2 * 2))",      // libx264 + yuv420p need even sizes
        "[ \"$w\" -ge 2 ] && [ \"$h\" -ge 2 ] || fail 'the selected region is too small'",
        "dir=\"${XDG_VIDEOS_DIR:-$HOME/Videos}/Recordings\"",
        "mkdir -p \"$dir\" || fail \"cannot create $dir\"",
        "f=\"$dir/$(date +%Y-%m-%d_%H-%M-%S).mp4\"",
        "pid=",
        "trap '[ -n \"$pid\" ] && kill -TERM $pid 2>/dev/null' INT TERM",
        "ffmpeg -nostdin -loglevel error -f x11grab -framerate 30 -video_size \"${w}x${h}\" -i \"${DISPLAY}+${x},${y}\" \\",
        "  -c:v libx264 -preset veryfast -crf 23 -pix_fmt yuv420p \"$f\" >/dev/null 2>&1 &",
        "pid=$!",
        "notify-send -a screenrecord 'Recording started' 'Click the red icon in the bar to stop'",
        "while kill -0 $pid 2>/dev/null; do wait $pid; done",
        "[ -s \"$f\" ] || fail 'ffmpeg wrote no video (it needs x11grab and libx264)'",
        "notify-send -a screenrecord -i video-x-generic 'Recording saved' \"$f\""
    ].join("\n")
}
