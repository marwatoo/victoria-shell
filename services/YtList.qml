pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Data for the YouTube picker (YtCard.qml, SUPER+CTRL+v): YouTube links from the clipboard history and from
// the history of every browser, with their titles and thumbnails. Playing is Yt.qml (Celluloid).
//   groups  = [{ name, kind: "clip" | "browser", items: [{ id, url, ts, src, title }] }]  - Clipboard first, then browsers (newest first)
//   meta    = { videoId: { title, author } }   from YouTube's oEmbed (cached by yt-meta.sh)
//   thumbs  = { videoId: true }                thumbnail downloaded -> thumbPath(id)
// Browser history comes from yt-list.sh (needs sqlite3), thumbnails / titles from yt-meta.sh (needs curl).
Singleton {
    id: root

    property bool loading: false
    property bool active: false                    // the picker is open (set by YtCard): only then are thumbnails / titles fetched
    property var histRows: []                      // [{ src, ts, url, id, title }] from the browsers
    property var meta: ({})
    property var thumbs: ({})
    property var requested: ({})                   // ids already handed to yt-meta.sh in this round

    readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/victoria-shell/yt"

    // every YouTube link in a text (same kinds of link as Yt.qml)
    readonly property var linkRe: /https?:\/\/(?:(?:www|m|music)\.)?youtube\.com\/(?:watch\?[^\s"'<>]*|shorts\/[^\s"'<>]*)|https?:\/\/youtu\.be\/[^\s"'<>]*/g

    readonly property var groups: build(Clip.items, histRows, Config.ytPerSource)

    // ------------------------------------------------------------------ helpers
    function videoId(url) {
        let m = url.match(/[?&]v=([A-Za-z0-9_-]{11})(?:[&#]|$)/);
        if (m) return m[1];
        m = url.match(/youtu\.be\/([A-Za-z0-9_-]{11})(?:[?&#\/]|$)/);
        if (m) return m[1];
        m = url.match(/youtube\.com\/shorts\/([A-Za-z0-9_-]{11})(?:[?&#\/]|$)/);
        return m ? m[1] : "";
    }

    // "(3) Some title - YouTube" -> "Some title"; the bare "YouTube" / an address means "no title"
    function cleanTitle(t) {
        t = t.replace(/^\(\d+\)\s*/, "").replace(/\s+-\s+YouTube$/, "").trim();
        if (t === "YouTube" || /^https?:\/\//.test(t)) return "";
        return t;
    }

    function thumbPath(id) { return cacheDir + "/" + id + ".jpg"; }
    function thumbUrl(id)  { return thumbs[id] ? "file://" + encodeURI(thumbPath(id)) : ""; }

    function titleOf(it) {
        const m = meta[it.id];
        if (m && m.title !== "") return m.title;
        if (it.title !== "") return it.title;
        return "youtube.com/watch?v=" + it.id;
    }
    function channelOf(it) {
        const m = meta[it.id];
        return m ? m.author : "";
    }

    function ago(ts) {
        const s = Math.floor(Date.now() / 1000) - ts;
        if (s < 60) return "just now";
        if (s < 3600) return Math.floor(s / 60) + " min ago";
        if (s < 86400) return Math.floor(s / 3600) + " h ago";
        if (s < 86400 * 14) return Math.floor(s / 86400) + " d ago";
        return Qt.formatDate(new Date(ts * 1000), "d MMM yyyy");
    }

    // ------------------------------------------------------------------ building the lists
    function parseRows(text) {
        const out = [];
        for (const line of text.split("\n")) {
            if (line === "") continue;
            const f = line.split("\t");
            if (f.length < 3) continue;
            const ts = parseInt(f[1]);
            const id = videoId(f[2]);
            if (id === "" || !(ts > 0)) continue;
            out.push({ src: f[0], ts: ts, url: f[2], id: id, title: cleanTitle(f.slice(3).join(" ")) });
        }
        return out;
    }

    function build(clipItems, rows, per) {
        const out = [];

        // clipboard history: every link in it, newest first
        const hidden = u => Settings.ytHideShorts && u.indexOf("/shorts/") >= 0;
        const clip = [];
        const seenClip = {};
        for (const c of clipItems) {
            const found = c.text.match(linkRe);
            if (!found) continue;
            for (const raw of found) {
                const url = raw.replace(/[).,;!?]+$/, "");
                const id = videoId(url);
                if (id === "" || seenClip[id] || hidden(url)) continue;
                seenClip[id] = true;
                clip.push({ id: id, url: url, ts: Math.floor(c.ts / 1000), src: "Clipboard", title: "" });
            }
        }
        out.push({ name: "Clipboard", kind: "clip", items: clip.slice(0, per) });

        // browsers: one list each, the same video seen twice (&t=42s ...) once
        const by = {};
        for (const r of rows) {
            if (hidden(r.url)) continue;
            if (!by[r.src]) by[r.src] = [];
            by[r.src].push(r);
        }
        const browsers = [];
        for (const name in by) {
            const list = by[name].sort((a, b) => b.ts - a.ts);
            const seen = {};
            const items = [];
            for (const r of list) {
                if (seen[r.id]) continue;
                seen[r.id] = true;
                items.push(r);
            }
            browsers.push({ name: name, kind: "browser", items: items.slice(0, per) });
        }
        browsers.sort((a, b) => b.items[0].ts - a.items[0].ts);
        return out.concat(browsers);
    }

    // ------------------------------------------------------------------ loading
    // called every time the picker opens: read the histories again, fetch what is missing
    function refresh() {
        requested = ({});
        if (!histProc.running) { loading = true; histProc.running = true; }
        metaTimer.restart();
    }

    function startMeta() {
        if (!active || metaProc.running) return;       // onExited looks again
        const ids = [];
        for (const g of groups) {
            for (const it of g.items) {
                if (requested[it.id] || (thumbs[it.id] && meta[it.id]) || ids.indexOf(it.id) >= 0) continue;
                ids.push(it.id);
            }
        }
        if (ids.length === 0) return;
        for (const id of ids) requested[id] = true;
        metaProc.command = ["bash", Quickshell.shellPath("scripts/yt-meta.sh"), cacheDir].concat(ids);
        metaProc.running = true;
    }

    function gotMeta(line) {
        const f = line.split("\t");
        const id = f[0];
        if (!id) return;
        if (f[1] === "1" && !thumbs[id]) {
            const t = Object.assign({}, thumbs);
            t[id] = true;
            thumbs = t;
        }
        if (f.length > 2 && f[2] !== "") {
            try {
                const j = JSON.parse(f.slice(2).join("\t"));
                const m = Object.assign({}, meta);
                m[id] = { title: j.title || "", author: j.author_name || "" };
                meta = m;
            } catch (e) { }
        }
    }

    // new items appear while the picker is open (a copy, a finished history read): look for their thumbnails
    onGroupsChanged: if (active) metaTimer.restart()
    Timer { id: metaTimer; interval: 150; onTriggered: root.startMeta() }

    Process {
        id: histProc
        command: ["bash", Quickshell.shellPath("scripts/yt-list.sh"), String(Config.ytPerSource * 3)]
        stdout: StdioCollector {
            onStreamFinished: {
                root.histRows = root.parseRows(text);
                root.loading = false;
            }
        }
        onExited: root.loading = false
    }

    Process {
        id: metaProc
        stdout: SplitParser { onRead: line => root.gotMeta(line) }
        onExited: metaTimer.restart()
    }
}
