// Reads the parts of a dwm config.h that the settings window shows: keys[], buttons[], rules[], layouts[], scratchpads[],
// the command arrays (termcmd ...) and the plain numbers (borderpx, gappx ...). It is a small C reader, not a compiler:
// it understands the usual suckless layout, including TAGKEYS(...) lines, and ignores what it does not know.
// Plain JavaScript on purpose, so it can be tested outside Quickshell (`node dwmparse.test.js`).

function stripComments(src) {
    let out = "";
    let i = 0;
    const n = src.length;
    while (i < n) {
        const c = src[i];
        if (c === '"' || c === "'") {
            let j = i + 1;
            while (j < n && src[j] !== c) { if (src[j] === "\\") j++; j++; }
            out += src.slice(i, j + 1);
            i = j + 1;
        } else if (c === "/" && src[i + 1] === "/") {
            while (i < n && src[i] !== "\n") i++;
        } else if (c === "/" && src[i + 1] === "*") {
            const j = src.indexOf("*/", i + 2);
            i = j < 0 ? n : j + 2;
            out += " ";
        } else {
            out += c;
            i++;
        }
    }
    return out;
}

// the index of the bracket that closes the one at s[i]  ( { ( [ )
function matchClose(s, i) {
    const open = s[i];
    const close = open === "{" ? "}" : open === "(" ? ")" : "]";
    let depth = 0;
    for (let j = i; j < s.length; j++) {
        const c = s[j];
        if (c === '"' || c === "'") {
            j++;
            while (j < s.length && s[j] !== c) { if (s[j] === "\\") j++; j++; }
        } else if (c === open) depth++;
        else if (c === close) { depth--; if (depth === 0) return j; }
    }
    return -1;
}

// split at the commas that are not inside brackets or strings
function splitTop(s) {
    const out = [];
    let depth = 0, cur = "";
    for (let i = 0; i < s.length; i++) {
        const c = s[i];
        if (c === '"' || c === "'") {
            let j = i + 1;
            while (j < s.length && s[j] !== c) { if (s[j] === "\\") j++; j++; }
            cur += s.slice(i, j + 1);
            i = j;
        } else if (c === "{" || c === "(" || c === "[") { depth++; cur += c; }
        else if (c === "}" || c === ")" || c === "]") { depth--; cur += c; }
        else if (c === "," && depth === 0) { out.push(cur.trim()); cur = ""; }
        else cur += c;
    }
    if (cur.trim() !== "") out.push(cur.trim());
    return out;
}

// the top-level { ... } entries of an array body
function entriesOf(body) {
    const out = [];
    let i = 0;
    while (i < body.length) {
        const c = body[i];
        if (c === "{") {
            const j = matchClose(body, i);
            if (j < 0) break;
            out.push(body.slice(i + 1, j));
            i = j + 1;
        } else if (/[A-Za-z_]/.test(c)) {       // a macro call such as TAGKEYS(XK_1, 0)
            const m = /^([A-Za-z_]\w*)\s*\(/.exec(body.slice(i));
            if (m) {
                const open = i + m[0].length - 1;
                const j = matchClose(body, open);
                if (j < 0) break;
                out.push({ macro: m[1], args: splitTop(body.slice(open + 1, j)) });
                i = j + 1;
            } else i++;
        } else i++;
    }
    return out;
}

function unquote(s) {
    const m = /^"((?:[^"\\]|\\.)*)"$/.exec(s.trim());
    return m ? m[1].replace(/\\(.)/g, (x, ch) => ch === "n" ? "\n" : ch === "t" ? "\t" : ch) : null;
}

// "static const Key keys[] = {" -> the text between the braces
function arrayBody(src, typeName, varName) {
    const re = new RegExp("\\b" + typeName + "\\s+" + varName + "\\s*\\[\\s*\\]\\s*=\\s*\\{");
    const m = re.exec(src);
    if (!m) return null;
    const open = m.index + m[0].length - 1;
    const close = matchClose(src, open);
    return close < 0 ? null : src.slice(open + 1, close);
}

const MOD_NAMES = { MODKEY: null, Mod4Mask: "Super", Mod1Mask: "Alt", ControlMask: "Ctrl", ShiftMask: "Shift", LockMask: "Caps", Mod2Mask: "NumLock", Mod3Mask: "Mod3", Mod5Mask: "AltGr" };
const MOD_ORDER = ["Super", "Ctrl", "Alt", "AltGr", "Shift", "Caps", "NumLock", "Mod3"];

function parseMods(expr, modkey) {
    const set = {};
    for (const t of expr.split("|")) {
        const w = t.trim();
        if (w === "0" || w === "") continue;
        let name = w === "MODKEY" ? (MOD_NAMES[modkey] || "Super") : MOD_NAMES[w];
        if (name) set[name] = true;
    }
    return MOD_ORDER.filter(m => set[m]);
}

function parseKeysym(k) {
    k = k.trim();
    if (/^XF86XK_/.test(k)) return "XF86" + k.slice(7);
    if (/^XK_/.test(k)) return k.slice(3);
    return k;
}

function parse(raw) {
    const src = stripComments(raw);
    const res = { vars: {}, strs: {}, nums: {}, keys: [], buttons: [], rules: [], layouts: [], scratchpads: [], tags: [], autostart: [] };

    const mk = /#\s*define\s+MODKEY\s+(\w+)/.exec(src);
    const modkey = mk ? mk[1] : "Mod4Mask";

    // static const char *name[] = { "a", "b", NULL };      (also  *const  and extra tabs)
    const arrRe = /\bchar\s*\*\s*(?:const\s*)?(\w+)\s*\[\s*\]\s*=\s*\{/g;
    let m;
    while ((m = arrRe.exec(src)) !== null) {
        const open = m.index + m[0].length - 1;
        const close = matchClose(src, open);
        if (close < 0) continue;
        res.vars[m[1]] = splitTop(src.slice(open + 1, close));
        arrRe.lastIndex = close;
    }
    // static const char name[] = "text";
    const strRe = /\bchar\s+(\w+)\s*\[\s*\d*\s*\]\s*=\s*("(?:[^"\\]|\\.)*")\s*;/g;
    while ((m = strRe.exec(src)) !== null) res.strs[m[1]] = unquote(m[2]);
    // static const int name = 4;
    const numRe = /\bstatic\s+(?:const\s+)?(?:unsigned\s+)?(?:int|float|double)\s+(\w+)\s*=\s*(-?\d+(?:\.\d+)?)\s*;/g;
    while ((m = numRe.exec(src)) !== null) res.nums[m[1]] = parseFloat(m[2]);

    res.tags = (res.vars.tags || []).map(unquote).filter(t => t !== null);
    res.autostart = (res.vars.autostart || []).map(unquote).filter(t => t !== null);

    // ---- layouts
    const lbody = arrayBody(src, "Layout", "layouts");
    if (lbody) for (const e of entriesOf(lbody)) {
        if (typeof e !== "string") continue;
        const p = splitTop(e);
        const sym = unquote(p[0] || "");
        if (sym === null) continue;
        res.layouts.push({ symbol: sym, fn: (p[1] || "NULL").trim() });
    }

    // ---- scratchpads
    const sbody = arrayBody(src, "Scratchpad", "scratchpads");
    if (sbody) for (const e of entriesOf(sbody)) {
        if (typeof e !== "string") continue;
        const p = splitTop(e);
        const nameRef = (p[0] || "").trim(), cmdRef = (p[1] || "").trim();
        const name = unquote(nameRef) !== null ? unquote(nameRef) : (res.strs[nameRef] || nameRef);
        const cmdItems = res.vars[cmdRef] || [];
        res.scratchpads.push({ name: name, nameVar: nameRef, cmdVar: cmdRef, cmd: cmdText(cmdItems, res) });
    }

    // ---- keys
    const kbody = arrayBody(src, "Key", "keys");
    if (kbody) {
        const tagDef = /#\s*define\s+TAGKEYS\s*\(/.test(src);
        for (const e of entriesOf(kbody)) {
            if (typeof e !== "string") {
                if (e.macro === "TAGKEYS" && e.args.length >= 2 && tagDef) {
                    const key = parseKeysym(e.args[0]), tagN = e.args[1].trim();
                    const base = [
                        ["MODKEY", "view"], ["MODKEY|ControlMask", "toggleview"],
                        ["MODKEY|ShiftMask", "tag"], ["MODKEY|ControlMask|ShiftMask", "toggletag"]
                    ];
                    for (const b of base)
                        res.keys.push(makeKey(parseMods(b[0], modkey), key, b[1], "{.ui = 1 << " + tagN + "}", res));
                }
                continue;
            }
            const p = splitTop(e);
            if (p.length < 3) continue;
            res.keys.push(makeKey(parseMods(p[0], modkey), parseKeysym(p[1]), p[2].trim(), p.slice(3).join(",").trim(), res));
        }
    }

    // ---- mouse buttons
    const bbody = arrayBody(src, "Button", "buttons");
    if (bbody) for (const e of entriesOf(bbody)) {
        if (typeof e !== "string") continue;
        const p = splitTop(e);
        if (p.length < 4) continue;
        res.buttons.push({
            click: p[0].trim(), mods: parseMods(p[1], modkey), button: p[2].trim(),
            func: p[3].trim(), arg: p.slice(4).join(",").trim()
        });
    }

    // ---- window rules:  { class, instance, title, tags, isfloating, monitor }
    const rbody = arrayBody(src, "Rule", "rules");
    if (rbody) for (const e of entriesOf(rbody)) {
        if (typeof e !== "string") continue;
        const p = splitTop(e);
        if (p.length < 5) continue;
        const str = s => { const u = unquote(s); return u === null ? "" : u; };
        const mask = tagMask(p[3]);
        res.rules.push({
            cls: str(p[0]), instance: str(p[1]), title: str(p[2]),
            mask: mask, tag: mask > 0 ? Math.round(Math.log2(mask & -mask)) : -1,
            floating: p[4].trim() !== "0", monitor: parseInt(p[5] || "-1")
        });
    }
    return res;
}

// "1 << 3"  ->  8      "0"  ->  0      "~0"  ->  all
function tagMask(s) {
    s = s.trim();
    let m = /^(\d+)\s*<<\s*(\d+)$/.exec(s);
    if (m) return Math.pow(2, parseInt(m[2])) * parseInt(m[1]);
    m = /^\d+$/.exec(s);
    if (m) return parseInt(s);
    return 0;
}

// the words of a command array as one string: "st -t scratch -g 120x34 -e /home/me/hotkeys.py"
function cmdText(items, res) {
    const out = [];
    for (const it of items) {
        const u = unquote(it);
        if (u !== null) out.push(u);
        else if (it.trim() === "NULL") continue;
        else if (res && res.strs[it.trim()] !== undefined) out.push(res.strs[it.trim()]);
    }
    return out.join(" ");
}

// the command behind an argument:  {.v = termcmd}  /  {.v = scratchpad2cmd}  /  SHCMD("...")  /  {.v = (const char*[]){ "a", NULL }}
function argCommand(arg, res) {
    let a = arg.trim();
    let m = /^SHCMD\s*\(([\s\S]*)\)$/.exec(a);
    if (m) { const u = unquote(m[1]); return { text: u !== null ? u : m[1].trim(), shell: true, ref: "" }; }
    m = /\.v\s*=\s*&?\s*(\w+)\s*\}?$/.exec(a);
    if (m && res.vars[m[1]]) return { text: cmdText(res.vars[m[1]], res), shell: false, ref: m[1] };
    m = /\{\s*"/.exec(a);
    if (m) {
        const strs = [];
        const re = /"((?:[^"\\]|\\.)*)"/g;
        let x;
        while ((x = re.exec(a)) !== null) strs.push(x[1]);
        return { text: strs.join(" "), shell: false, ref: "" };
    }
    return { text: "", shell: false, ref: m ? m[1] : "" };
}

function makeKey(mods, key, func, arg, res) {
    const e = { mods: mods, key: key, func: func, arg: arg, cmd: "", cmdShell: false, ref: "" };
    if (func === "spawn" || func === "togglescratch") {
        const c = argCommand(arg, res);
        e.cmd = c.text; e.cmdShell = c.shell; e.ref = c.ref;
    }
    return e;
}

if (typeof module !== "undefined") module.exports = { parse, stripComments, splitTop, entriesOf, tagMask, argCommand, cmdText, unquote };
