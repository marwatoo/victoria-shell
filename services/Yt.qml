pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../wm"
import "../core"

// "Play the last YouTube video" (port of yt.sh):  qs ipc call yt play     (bind it to SUPER+CTRL+v)
//   1. a YouTube link in the clipboard wins,
//   2. else the newest YouTube video in any browser's history (yt-history.sh, needs sqlite3),
//   3. played in Celluloid (native or Flatpak) with the same mpv options as before.
// qs ipc call yt open <url>   plays a given link. Messages go through notify-send like the other modules.
Singleton {
    id: root

    property bool busy: false

    // same pattern as the script
    readonly property var linkRe: /https?:\/\/(?:(?:www|m|music)\.)?youtube\.com\/(?:watch\?[^\s"'<>]*|shorts\/[^\s"'<>]*)|https?:\/\/youtu\.be\/[^\s"'<>]*/

    readonly property string flatpakId: "io.github.celluloid_player.Celluloid"
    readonly property var playerArgs: [
        // hardware decoding (VA-API / NVDEC), also for the codecs mpv would otherwise leave to the CPU
        "--mpv-hwdec=auto-safe",
        "--mpv-hwdec-codecs=all",
        "--mpv-vd-lavc-dr=yes",                      // decode straight into GPU buffers (less copying)
        "--mpv-vd-lavc-threads=0",                   // software fallback: use every core
        "--mpv-video-sync=display-resample",         // lock to the monitor refresh: no judder
        "--mpv-framedrop=vo",
        // prefer H.264 up to 1080p (every GPU decodes it), 60 fps allowed
        "--mpv-ytdl-format=bv*[height<=1080][vcodec^=avc1]+ba/bv*[height<=1080]+ba/b",
        // network buffer
        "--mpv-cache=yes",
        "--mpv-cache-secs=120",
        "--mpv-demuxer-max-bytes=400MiB",
        "--mpv-demuxer-max-back-bytes=100MiB",
        "--mpv-demuxer-readahead-secs=90"
    ]

    function notify(icon, title, body) {
        Quickshell.execDetached(["notify-send", "-a", "YouTube Player", "-i", icon, title, body.replace(/&/g, "&amp;")]);
    }

    function play() {
        if (busy) return;
        busy = true;
        check.player = ""; notify("system-search-symbolic", "YouTube Player", "Searching for last YouTube link...");
        clip.running = true;
    }
    // title is optional (the picker passes the video title for the notification)
    function open(url, title, player) {
        check.player = player || "";
        if (busy) return;
        const m = String(url).match(linkRe);
        if (!m) { notify("dialog-error-symbolic", "YouTube Player", "Not a YouTube link: " + url); return; }
        busy = true;
        launch(m[0], title);
    }

    function launch(url, title) {

        notify("media-playback-start-symbolic", "YouTube Player", title ? title : url);
        check.url = url;
        const want = check.player || Settings.ytPlayer;
        const p = YtSubs.players.find(x => x.id === want);
        if (p) {
            let args = [];
            if (p.id.startsWith("celluloid")) args = playerArgs;
            else if (p.id.startsWith("mpv")) args = playerArgs.map(a => a.replace("--mpv-", "--"));
            Quickshell.execDetached(p.cmd.concat(args, [url]));
            busy = false;
            return;
        }
        check.running = true;
    }
    function fail(msg) {
        notify("dialog-error-symbolic", "YouTube Player", msg);
        busy = false;
    }

    // 1: clipboard
    Process {
        id: clip
        command: Wm.isDwm ? ["xclip", "-selection", "clipboard", "-o"] : ["wl-paste", "--no-newline"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = text.match(root.linkRe);
                if (m) {
                    root.notify("media-playback-start-symbolic", "YouTube Player", "Found link in clipboard:\n" + m[0]);
                    root.launch(m[0]);
                } else history.running = true;
            }
        }
    }

    // 2: browser history
    Process {
        id: history
        command: ["bash", Quickshell.shellPath("scripts/yt-history.sh")]
        stdout: StdioCollector {
            onStreamFinished: {
                const url = text.trim();
                if (url === "") { root.fail("No YouTube link or video found."); return; }
                root.notify("media-playback-start-symbolic", "YouTube Player", "Playing last watched video:\n" + url);
                root.launch(url);
            }
        }
    }

    // 3: which Celluloid is there?
    Process {
        id: check
        property string url: ""
        property string player: ""
        command: ["sh", "-c", "if command -v celluloid >/dev/null 2>&1; then echo native; " +
                  "elif command -v flatpak >/dev/null 2>&1 && flatpak info " + root.flatpakId + " >/dev/null 2>&1; then echo flatpak; fi"]
        stdout: StdioCollector {
            onStreamFinished: {
                const kind = text.trim();
                if (kind === "native") Quickshell.execDetached(["celluloid"].concat(root.playerArgs, [check.url]));
                else if (kind === "flatpak") Quickshell.execDetached(["flatpak", "run", root.flatpakId].concat(root.playerArgs, [check.url]));
                else { root.fail("Celluloid is not installed.\nRun: " + (Deps.installHint("celluloid") || "install celluloid")); return; }
                root.busy = false;
            }
        }
    }
}
