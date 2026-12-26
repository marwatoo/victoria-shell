pragma Singleton
import QtQuick
import Quickshell

// Helpers for the file manager (FilesCard.qml): sorting, icons, sizes, paths.
Singleton {
    readonly property string home: Quickshell.env("HOME")

    readonly property var imageExt: ["png", "jpg", "jpeg", "gif", "webp", "bmp", "svg", "ico", "avif"]
    readonly property var iconByExt: ({
        "png": "image", "jpg": "image", "jpeg": "image", "gif": "image", "webp": "image", "svg": "image", "bmp": "image",
        "ico": "image", "avif": "image", "mp4": "video", "mkv": "video", "webm": "video", "avi": "video", "mov": "video",
        "mp3": "audio", "flac": "audio", "ogg": "audio", "wav": "audio", "m4a": "audio", "opus": "audio",
        "zip": "archive", "tar": "archive", "gz": "archive", "xz": "archive", "bz2": "archive", "7z": "archive",
        "rar": "archive", "zst": "archive", "pdf": "pdf", "py": "python", "md": "markdown", "json": "json",
        "c": "code", "h": "code", "cpp": "code", "rs": "code", "go": "code", "js": "code", "ts": "code", "lua": "code",
        "qml": "code", "html": "code", "css": "code", "java": "code", "rb": "code", "sh": "exe", "bash": "exe",
        "txt": "text", "log": "text", "conf": "config", "toml": "config", "ini": "config", "yaml": "config", "yml": "config"
    })
    readonly property var glyphs: ({
        "dir": glyph(0xf024b), "file": glyph(0xf0214), "text": glyph(0xf0219), "link": glyph(0xf0339),
        "exe": glyph(0xf018d), "image": glyph(0xf02e9), "video": glyph(0xf0567), "audio": glyph(0xf075a),
        "archive": glyph(0xf05c4), "pdf": glyph(0xf0226), "code": glyph(0xf0174), "python": glyph(0xf0320),
        "markdown": glyph(0xf0354), "json": glyph(0xf0626), "git": glyph(0xf02a2), "config": glyph(0xf0493),
        "broken": glyph(0xf0159)
    })
    function glyph(cp) { return String.fromCodePoint(cp); }

    function ext(name) {
        const i = name.lastIndexOf(".");
        return i > 0 ? name.slice(i + 1).toLowerCase() : "";
    }
    function isImage(name) { return imageExt.indexOf(ext(name)) >= 0; }
    function isPdf(name) { return ext(name) === "pdf"; }

    function iconOf(e) {
        if (e.broken) return glyphs.broken;
        if (e.isDir) return glyphs.dir;
        if (e.isLink) return glyphs.link;
        const n = e.name.toLowerCase();
        if (n === ".gitignore" || n === ".gitconfig" || n === ".gitmodules") return glyphs.git;
        const k = iconByExt[ext(n)];
        if (k) return glyphs[k];
        return e.isExe ? glyphs.exe : glyphs.file;
    }

    function human(n) {
        n = Number(n);
        const units = ["B", "K", "M", "G", "T"];
        let i = 0;
        while (n >= 1024 && i < units.length - 1) { n /= 1024; i++; }
        return i === 0 ? n.toFixed(0) + "B" : n.toFixed(1) + units[i];
    }
    function date(t) { return Qt.formatDateTime(new Date(t * 1000), "yyyy-MM-dd HH:mm"); }

    function dirname(p) {
        if (p === "/" || p === "") return "/";
        const i = p.lastIndexOf("/");
        return i <= 0 ? "/" : p.slice(0, i);
    }
    function basename(p) { return p === "/" ? "/" : p.slice(p.lastIndexOf("/") + 1); }
    function join(d, n) { return d === "/" ? "/" + n : d + "/" + n; }
    function expand(p) { return p.indexOf("~") === 0 ? home + p.slice(1) : p; }
    function tilde(p) { return p === home ? "~" : (p.indexOf(home + "/") === 0 ? "~" + p.slice(home.length) : p); }

    // raw entries -> shown entries: hidden filter, text filter, sort (directories first)
    function view(entries, hidden, sort, reverse, filt) {
        const q = filt.toLowerCase();
        const out = entries.filter(e => (hidden || e.name.charAt(0) !== ".") && (q === "" || e.name.toLowerCase().indexOf(q) >= 0));
        const byName = (a, b) => { const x = a.name.toLowerCase(), y = b.name.toLowerCase(); return x < y ? -1 : (x > y ? 1 : 0); };
        let cmp;
        if (sort === "size") cmp = (a, b) => (a.size - b.size) || byName(a, b);
        else if (sort === "mtime") cmp = (a, b) => (b.mtime - a.mtime) || byName(a, b);
        else if (sort === "ext") cmp = (a, b) => { const x = ext(a.name), y = ext(b.name); return x < y ? -1 : (x > y ? 1 : byName(a, b)); };
        else cmp = byName;
        out.sort(cmp);
        if (reverse) out.reverse();
        const dirs = out.filter(e => e.isDir), files = out.filter(e => !e.isDir);
        return dirs.concat(files);
    }
}
