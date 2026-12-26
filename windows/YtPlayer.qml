import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtMultimedia
import Quickshell
import Quickshell.Io
import "../core"
import "../services"

// built-in player: yt-dlp gives the stream URLs (video, then audio)
ColumnLayout {
    id: p
    property string status: ""
    property bool split: false
    property bool muted: false
    property string page: ""           // the video's YouTube address
    property bool fallback: false      // second try: the plain progressive stream
    property int resume: 0             // where the failed stream had got to (ms)
    property double lastSync: 0
    property bool waiting: false       // loaded paused, not started yet
    property bool gotFrame: false
    property bool fromCache: false     // playing addresses remembered from before
    property bool live: false          // Live TV: a direct stream, nothing to seek
    property int tries: 0
    property bool loop: false
    property real rate: 1
    property real chase: 1
    property bool shown: true          // fullscreen: controls fade out
    property var pending: []
    property var channel: ({})
    function loadStream(c) { const url = c.url; channel = c; stop(); live = true; tries = 0; page = url; resume = 0; rate = 1; begin([url]); }
    function vid() { const m = page.match(/(?:youtu\.be\/|[?&]v=|\/(?:shorts|live|embed)\/)([\w-]{11})/); return m ? m[1] : ""; }
    function save() { if (!live && !waiting && v.duration > 0 && v.position > 10000) YtSubs.savePos(vid(), v.position, v.duration); }
    function seek(ms) {
        if (live || waiting) return;
        const t = Math.max(0, Math.min(v.duration, ms));
        if (!split) { v.position = t; return; }
        // two streams: hold both until both have data at the new place
        if (!settle.running) settle.play = v.playbackState === MediaPlayer.PlayingState;
        v.pause(); a.pause();
        a.position = t; v.position = t;
        settle.ticks = 0; settle.restart();
    }
    Timer {
        id: settle
        property bool play: false
        property int ticks: 0
        interval: 200; repeat: true
        onTriggered: {
            const ready = m => m === MediaPlayer.BufferedMedia || m === MediaPlayer.LoadedMedia;
            if (++ticks < 3 || (ticks < 30 && !(ready(v.mediaStatus) && ready(a.mediaStatus)))) return;
            stop(); p.lastSync = Date.now();
            if (play) { v.play(); a.play(); }
        }
    }
    function volume(x) { muted = false; Settings.set("ytVolume", Math.round(Math.max(0, Math.min(1, x)) * 100)); }
    function external(cmd) { save(); if (!waiting && v.playbackState === MediaPlayer.PlayingState) toggle(); Quickshell.execDetached(cmd); }
    function poke() { shown = true; hide.restart(); }
    // keys shared by the YouTube and Live TV windows
    function key(k) {
        if (k === Qt.Key_Space) toggle();
        else if (k === Qt.Key_Left) seek(v.position - 10000);
        else if (k === Qt.Key_Right) seek(v.position + 10000);
        else if (k === Qt.Key_Up) volume(YtSubs.volume + 0.05);
        else if (k === Qt.Key_Down) volume(YtSubs.volume - 0.05);
        else if (k === Qt.Key_M) muted = !muted;
        else if (k === Qt.Key_F) YtSubs.full = !YtSubs.full;
        else return false;
        poke(); return true;
    }
    Timer { id: hide; interval: 3000; onTriggered: p.shown = false }
    Timer { interval: 5000; repeat: true; running: v.playbackState === MediaPlayer.PlayingState; onTriggered: p.save() }
    // YouTube refuses (403) an address before its "available_at" time
    Timer { id: hold; onTriggered: p.begin(p.pending) }
    Component.onDestruction: save()
    // start sound and picture together, once the first picture is there
    function tryStart() {
        if (!waiting || !gotFrame) return;
        if (split && a.mediaStatus !== MediaPlayer.LoadedMedia && a.mediaStatus !== MediaPlayer.BufferedMedia) return;
        start();
    }
    function start() {
        waiting = false; status = "";
        if (resume > 0) { v.position = resume; if (split) a.position = resume; resume = 0; }
        lastSync = Date.now();
        v.play(); if (split) a.play();
    }
    Connections { target: out.videoSink; function onVideoFrameChanged() { if (p.waiting) { p.gotFrame = true; p.tryStart(); } } }
    Timer { id: giveUp; interval: 8000; onTriggered: if (p.waiting) p.start() }   // no picture (audio only, ...): play anyway
    function clock(ms) {
        const s = Math.floor(ms / 1000), h = Math.floor(s / 3600), two = n => String(n).padStart(2, "0");
        return (h ? h + ":" : "") + two(Math.floor(s / 60) % 60) + ":" + two(s % 60);
    }
    function load(url) { save(); stop(); page = url; live = false; fallback = false; resume = YtSubs.posOf(vid()); fetch(); }
    function fetch() {
        stop(); status = fallback ? "Trying another stream…" : "Finding the stream…";
        fromCache = false;
        yt.running = false;
        const h = Settings.ytQuality;
        const key = h + " " + page;
        const hit = fallback ? null : YtSubs.urlCache[key];
        if (hit && hit.until > Date.now()) { fromCache = true; begin(hit.urls); return; }
        yt.key = fallback ? "" : key;
        const js = Quickshell.env("HOME") + "/.deno/bin/deno";
        yt.command = ["yt-dlp", "--no-playlist", "--no-warnings", "--js-runtimes", "deno:" + js,
            // one HLS stream with sound if there is one (no second player to keep in step), else video + audio
            "-f", fallback ? "18/b[protocol=https]/b"
                : `b[protocol^=m3u8][height<=${h}][vcodec^=avc1]/bv*[height<=${h}][vcodec^=avc1]+ba/bv*[height<=${h}]+ba/b`,
            "--print", "%(requested_formats.:.available_at)j %(available_at|0)s", "--print", "urls", "--", page];
        Qt.callLater(() => yt.running = true);
    }
    function stop() { save(); settle.stop(); hold.stop(); yt.running = false; waiting = false; giveUp.stop(); v.stop(); a.stop(); v.source = ""; a.source = ""; }
    function toggle() {
        if (waiting) { start(); return; }
        if (settle.running) { settle.play = !settle.play; return; }
        const play = v.playbackState !== MediaPlayer.PlayingState;
        play ? v.play() : v.pause();
        if (split) play ? a.play() : a.pause();
    }
    // a stream the server refuses (403) or cuts off: fetch once more, then report
    function failed(msg) {
        if (v.source.toString() === "") return;
        if (live) {
            if (tries++ < 2) Qt.callLater(() => begin([page]));
            else status = "This channel did not play. Try the mpv button.";
            return;
        }
        if (fromCache) {    // a remembered address went stale: ask yt-dlp again
            delete YtSubs.urlCache[Settings.ytQuality + " " + page];
            fromCache = false;
            if (!waiting) resume = v.position;
            Qt.callLater(fetch);
            return;
        }
        if (fallback) { status = msg; return; }
        fallback = true; resume = v.position;
        Qt.callLater(fetch);
    }
    function begin(u) {
        split = u.length > 1;
        gotFrame = false; waiting = true; status = "Buffering…";
        v.source = u[0]; v.pause();
        if (split) { a.source = u[1]; a.pause(); }
        giveUp.restart();
    }
    // YouTube's addresses expire: keep them for an hour at most, less if they say so
    function remember(key, urls) {
        const m = urls[0].match(/[\/?&]expire[=\/](\d+)/);
        const until = Math.min(Date.now() + 3600000, m ? (+m[1] - 600) * 1000 : Infinity);
        YtSubs.urlCache[key] = { urls: urls, until: until };
    }
    function nextQuality() {
        const list = [480, 720, 1080];
        const at = waiting ? resume : v.position;
        Settings.set("ytQuality", list[(list.indexOf(Settings.ytQuality) + 1) % list.length]);
        if (page === "") return;
        fallback = false; resume = at; fetch();
    }
    Process {
        id: yt
        property string key: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const u = text.trim().split("\n");
                if (u.length < 2) return;
                let ready = 0;
                ready = Math.max(0, ...(u[0].match(/\d+/g) || []).map(Number));
                u.shift();
                if (yt.key !== "") p.remember(yt.key, u);
                const wait = Math.min(ready - Date.now() / 1000 + 1, 30);
                if (wait > 0) { p.pending = u; p.status = "Waiting for YouTube…"; hold.interval = wait * 1000; hold.restart(); }
                else p.begin(u);
            }
        }
        onExited: code => { if (code > 0) p.status = "yt-dlp could not read this video"; }
    }
    MediaPlayer { id: v; loops: p.loop && !p.live ? MediaPlayer.Infinite : 1; playbackRate: p.rate * p.chase; videoOutput: out; audioOutput: AudioOutput { muted: p.split || p.muted; volume: YtSubs.volume }
        onErrorOccurred: (e, m) => p.failed(m) }
    MediaPlayer { id: a; loops: p.loop && !p.live ? MediaPlayer.Infinite : 1; playbackRate: p.rate; audioOutput: AudioOutput { muted: p.muted; volume: YtSubs.volume }
        onErrorOccurred: (e, m) => p.failed(m)
        onMediaStatusChanged: p.tryStart() }
    Timer {   // keep the picture on the sound
        interval: 500; repeat: true; running: p.split && v.playbackState === MediaPlayer.PlayingState
        onRunningChanged: p.chase = 1
        onTriggered: {
            const d = a.position - v.position       // > 0: picture is late
            const ready = m => m === MediaPlayer.BufferedMedia;
            // small gaps: run the (silent) picture a little faster or slower
            p.chase = Math.abs(d) < 60 ? 1 : 1 + Math.max(-0.1, Math.min(0.1, d / 2000));
            // big gaps: seek, but not again for 8 s (every seek is a new request)
            if (Math.abs(d) > 1000 && ready(v.mediaStatus) && ready(a.mediaStatus) && Date.now() - p.lastSync > 8000) {
                p.seek(a.position);
            }
        }
    }
    VideoOutput {
        id: out
        Layout.fillWidth: true; Layout.fillHeight: true
        HoverHandler { onPointChanged: p.poke(); cursorShape: YtSubs.full && !p.shown ? Qt.BlankCursor : Qt.ArrowCursor }
        TapHandler { onTapped: p.toggle(); onDoubleTapped: YtSubs.full = !YtSubs.full }
        Text { anchors.centerIn: parent; text: p.status === "Buffering…" && v.bufferProgress > 0 ? "Buffering… " + Math.round(v.bufferProgress * 100) + "%"
            : p.status !== "" ? p.status : v.mediaStatus === MediaPlayer.StalledMedia ? "Buffering…" : ""; color: "white"; font.family: Theme.font }
    }
    RowLayout {
        spacing: 8
        visible: !YtSubs.full || p.shown || v.playbackState !== MediaPlayer.PlayingState
        YtButton { code: v.playbackState === MediaPlayer.PlayingState ? 0xf03e4 : 0xf040a; onClicked: p.toggle() }
        YtBar { visible: !p.live; Layout.fillWidth: true; value: v.duration > 0 ? v.position / v.duration : 0; onMoved: x => p.seek(x * v.duration) }
        Text { visible: !p.live; text: p.clock(v.position) + "/" + p.clock(v.duration); color: Theme.fg; font.family: Theme.font }
        Text { visible: p.live; Layout.fillWidth: true; text: "● LIVE"; color: Theme.red; font.family: Theme.font; font.bold: true }
        YtButton { code: p.muted || YtSubs.volume === 0 ? 0xf075f : 0xf057e; onClicked: p.muted = !p.muted }
        YtBar { Layout.preferredWidth: 80; value: YtSubs.volume; onMoved: x => p.volume(x) }
        YtButton { visible: !p.live; code: 0xf0450; onClicked: p.seek(0) }                    // start over
        YtButton { visible: !p.live; code: p.loop ? 0xf0458 : 0xf0456; onClicked: p.loop = !p.loop }
        YtButton { visible: !p.live; label: p.rate + "×"; onClicked: p.rate = [1, 1.25, 1.5, 2, 0.75][([1, 1.25, 1.5, 2, 0.75].indexOf(p.rate) + 1) % 5] }
        YtButton { visible: !p.live; label: Settings.ytQuality + "p"; onClicked: p.nextQuality() }
        YtButton {
            label: "External"; visible: YtSubs.players.length > 0
            onClicked: players.popup()
            Menu {
                id: players
                Repeater {
                    model: YtSubs.players
                    MenuItem {
                        required property var modelData
                        text: modelData.name
                        onTriggered: p.external(YtSubs.externalCmd(modelData, p.page, p.live
                            ? { title: p.channel.name, ua: p.channel.ua, ref: p.channel.ref }
                            : { start: Math.floor(v.position / 1000) }))
                    }
                }
            }
        }
        YtButton { code: YtSubs.full ? 0xf0294 : 0xf0293; onClicked: YtSubs.full = !YtSubs.full }
    }
}
