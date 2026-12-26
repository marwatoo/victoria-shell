pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

// Emoji data + ranked search + recents for EmojiCard.qml (same logic as emoji_tui.py).
// The list comes from emoji.json (made by gen_emoji.py from the python `emoji` package).
Singleton {
    id: root

    property var groups: []              // group titles
    property var all: []                 // every emoji allowed by Config (skin tones / sequences)
    property var recent: []              // characters, newest first
    property bool ready: false
    property string error: ""

    // ------------------------------------------------------------------ data
    // emoji.json is 650 KB and becomes several MB of JS objects, so it is only read while the picker is
    // open (acquire / release from EmojiCard) and dropped again 30 s after it closes.
    property int users: 0
    property bool keep: false            // the data is loaded / kept (from the first open until 30 s after the last close)
    function acquire() { users++; keep = true; freeTimer.stop(); }
    function release() { users = Math.max(0, users - 1); if (users === 0) freeTimer.restart(); }
    Timer {
        id: freeTimer
        interval: 30000
        onTriggered: { root.keep = false; root.all = []; root.groups = []; root.ready = false; gc(); }
    }

    FileView {
        id: data
        path: root.keep ? Quickshell.shellPath("data/emoji.json") : ""
        printErrors: false
        onLoaded: {
            try {
                const d = JSON.parse(text());
                root.groups = d.groups;
                root.all = d.emojis.filter(e => (Config.emojiTones || !e.t) && (!Config.emojiSimple || !e.z));
                root.ready = true;
                root.error = "";
            } catch (e) { root.error = "emoji.json is not valid: " + e; }
        }
        onLoadFailed: root.error = "emoji.json not found - run: python3 scripts/gen_emoji.py"
    }

    // --------------------------------------------------------------- recents
    StateFile {
        id: recentFile
        name: "emoji-recent.json"
        onLoaded: {
            try {
                const saved = JSON.parse(text()).filter(c => typeof c === "string");
                const have = {};
                for (const c of root.recent) have[c] = true;
                root.recent = root.recent.concat(saved.filter(c => !have[c])).slice(0, Config.emojiMaxRecent);
            } catch (e) { }
        }
    }
    function remember(chars) {
        const out = [];
        for (const c of chars.concat(recent)) if (out.indexOf(c) < 0) out.push(c);
        recent = out.slice(0, Config.emojiMaxRecent);
        recentFile.save(recent);
    }

    // ---------------------------------------------------------------- search
    function fold(s) {
        s = s.toLowerCase();
        try { s = s.normalize("NFKD").replace(/[̀-ͯ]/g, ""); } catch (e) { }
        return s;
    }
    function words(s) { return s.match(/[a-z0-9_&]+/g) || []; }

    // whole name 100 > word prefix 70 (first word) / 50 (any word) > substring 20. Every word must match.
    function search(query) {
        const toks = words(fold(query));
        if (toks.length === 0) return all;
        const scored = [];
        for (let pos = 0; pos < all.length; pos++) {
            const e = all[pos];
            let total = 0;
            for (const t of toks) {
                let best = 0;
                for (const full of e.s) {
                    let s = 0;
                    if (full === t) s = 100;
                    else {
                        const w = words(full);
                        if (w.length > 0 && w[0].startsWith(t)) s = 70;
                        else if (w.some(x => x.startsWith(t))) s = 50;
                        else if (full.indexOf(t) >= 0) s = 20;
                    }
                    if (s > best) best = s;
                }
                if (best === 0) { total = 0; break; }
                total += best;
            }
            if (total > 0) scored.push({ score: total, len: e.n.length, pos: pos, e: e });
        }
        scored.sort((a, b) => (b.score - a.score) || (a.len - b.len) || (a.pos - b.pos));
        return scored.map(r => r.e);
    }

    // sections shown when the search box is empty: RECENT + one per group
    function sections() {
        const out = [];
        const byChar = {};
        for (const e of all) byChar[e.c] = e;
        const rec = recent.map(c => byChar[c]).filter(e => e !== undefined);
        if (rec.length > 0) out.push({ title: "RECENT", items: rec, kind: "recent" });
        for (let g = 0; g < groups.length; g++) {
            const items = all.filter(e => e.g === g);
            if (items.length > 0) out.push({ title: groups[g], items: items, kind: "group" });
        }
        return out;
    }

    function codepoints(ch) {
        const out = [];
        for (const c of ch) { const cp = c.codePointAt(0); if (cp !== 0xFE0F) out.push("U+" + cp.toString(16).toUpperCase().padStart(4, "0")); }
        return out.join(" ");
    }

    // copy (wl-copy keeps serving the selection by itself)
    function copy(text) { Clip.copy(text); }
}
