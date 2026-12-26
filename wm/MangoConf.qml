pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../core"
import "../themes"

// Reads and changes mango's options from the settings window WITHOUT rewriting your config.conf.
//
//  * Reading: config.conf is flattened (`source=` files are followed) and the last value of every key wins.
//  * Writing: changed options go to  ~/.config/mango/marwatu.conf  (generated, like theme.conf).
//    config.conf has to load it LAST:   source=/home/<you>/.config/mango/marwatu.conf
//    (System page > "Link to config.conf" appends that line for you.)
//  * After a change mango gets `reload_config`. Options mango only reads at start (touchpad, mouse, keyboard)
//    need a new login.
//  * Extra lines (windowrule=..., bind=...) added in the settings window are kept in the same file.
//
// mango >= 0.18 (0.18.x and 0.19.x) renamed its options to snake_case and dropped the old names. The pages of this
// shell use the 0.14-style names as logical keys; `modernNames` translates them when `mango -v` reports 0.18 or newer
// (MangoTheme.style). Rule keywords (window_rule, tag_rule ...) are translated by ruleKey().
// A key that is not listed is the same in every version.
Singleton {
    id: root

    readonly property string overridePath: Quickshell.env("HOME") + "/.config/mango/marwatu.conf"
    readonly property string confPath: Config.mangoConfig

    property bool loaded: false          // config.conf read
    property bool ovLoaded: false        // marwatu.conf read
    property bool missing: false         // config.conf not found
    property bool linked: false          // config.conf (or a file it sources) loads marwatu.conf
    property var base: ({})              // key -> value as in config.conf (without marwatu.conf)
    property var multis: []              // [{key, value, src}] for windowrule / bind / exec ... lines of config.conf
    property var disabled: []            // [{key, value, src}] bind lines the Shortcuts page switched off ("# [MARWATU disabled] bind=...")
    property var sources: []             // every file the flattening visited
    property var overrides: ({})         // key -> value, from marwatu.conf
    property var extras: []              // raw lines of marwatu.conf that are not plain options

    readonly property var effective: Object.assign({}, base, overrides)
    readonly property bool modern: MangoTheme.style === "modern"
    // logical (0.14) name -> name read by mango >= 0.18. Taken from mango's own assets/config.conf of the 0.18 / 0.19 line.
    readonly property var modernNames: ({
        borderpx: "border_px",
        gappih: "gap_inner_horizontal", gappiv: "gap_inner_vertical",
        gappoh: "gap_outer_horizontal", gappov: "gap_outer_vertical",
        overviewgappi: "overview_gap_inner", overviewgappo: "overview_gap_outer",
        smartgaps: "smart_gaps", sloppyfocus: "sloppy_focus", warpcursor: "warp_cursor", numlockon: "numlock_on",
        default_mfact: "default_master_factor", default_nmaster: "default_master_count",
        idleinhibit_ignore_visible: "idle_inhibit_ignore_visible",
        fadein_begin_opacity: "fade_in_begin_opacity", fadeout_begin_opacity: "fade_out_begin_opacity",
        animation_curve_opafadein: "animation_curve_opacity_fade_in", animation_curve_opafadeout: "animation_curve_opacity_fade_out",
        shadowscolor: "shadows_color", dropcolor: "drop_color", splitcolor: "split_color", globalcolor: "global_color",
        overlaycolor: "overlay_color", maximizescreencolor: "maximized_screen_color",
        disable_while_typing: "trackpad_disable_while_typing", left_handed: "trackpad_left_handed",
        middle_button_emulation: "trackpad_middle_button_emulation"
    })
    // rule / startup keywords: 0.14 spelling -> 0.18+ spelling
    readonly property var modernRules: ({
        windowrule: "window_rule", tagrule: "tag_rule", layerrule: "layer_rule", monitorrule: "monitor_rule", "exec-once": "exec_once"
    })
    // options INSIDE a window_rule line: 0.14 spelling -> 0.18+ spelling (mango 0.19 rejects "appid", "isfloating" ...)
    readonly property var modernRuleOpts: ({
        appid: "app_id", isfloating: "is_floating", isnamedscratchpad: "is_named_scratchpad"
    })
    // both spellings are accepted when reading, so a config.conf that is only half migrated still shows up
    readonly property var multiRe: /^(windowrule|window_rule|tagrule|tag_rule|layerrule|layer_rule|monitorrule|monitor_rule|exec|exec-once|exec_once|env|bind\w*|mousebind\w*|axisbind\w*|gesturebind\w*|key_mode\w*)$/

    function kn(key) { return (modern && modernNames[key]) ? modernNames[key] : key; }
    // spelling of a rule keyword for the running mango ("windowrule" -> "window_rule" on 0.18+)
    function ruleKey(key) { return (modern && modernRules[key]) ? modernRules[key] : key; }
    // spelling of a window-rule option for the running mango ("appid" -> "app_id" on 0.18+)
    function ruleOpt(name) { return (modern && modernRuleOpts[name]) ? modernRuleOpts[name] : name; }
    // rewrite a whole window_rule line for the running mango (keyword and option names); other lines are returned as they are
    function fixRule(line) {
        const kvp = split(line);
        if (!kvp || !isRule(kvp.key, "windowrule")) return line;
        const parts = kvp.value.split(",").map(p => {
            const i = p.indexOf(":");
            return i > 0 ? ruleOpt(p.slice(0, i).trim()) + p.slice(i) : p;
        });
        return ruleKey("windowrule") + "=" + parts.join(",");
    }
    // rules saved earlier in the old spelling are rewritten once the running version is known
    readonly property bool rulesNeedFix: modern && ovLoaded && extras.some(l => fixRule(l) !== l)
    onRulesNeedFixChanged: if (rulesNeedFix) { extras = extras.map(fixRule); schedule(); }
    // is `key` (either spelling) the rule keyword `logical`?
    function isRule(key, logical) { return key === logical || key === modernRules[logical]; }

    // ------------------------------------------------------------------ reading
    function get(key, def)  { const v = effective[kn(key)]; return v === undefined ? (def === undefined ? "" : String(def)) : v; }
    function num(key, def)  { const v = parseFloat(get(key, def)); return isFinite(v) ? v : def; }
    function bool(key, def) { const v = get(key, def ? "1" : "0"); return v === "1" || v === "true"; }
    function has(key)       { return effective[kn(key)] !== undefined; }
    function isSet(key)     { return overrides[kn(key)] !== undefined; }

    // colours are written as 0xRRGGBBAA
    function colorHex(key, def) {
        const m = /^0x([0-9a-fA-F]{6})([0-9a-fA-F]{2})?$/.exec(get(key, def || ""));
        return m ? "#" + m[1].toLowerCase() : "#000000";
    }
    function colorAlpha(key, def) {
        const m = /^0x([0-9a-fA-F]{6})([0-9a-fA-F]{2})?$/.exec(get(key, def || ""));
        return (m && m[2]) ? m[2].toLowerCase() : "ff";
    }
    function setColor(key, hex, def) {
        const h = String(hex).replace("#", "").toLowerCase();
        if (!/^[0-9a-f]{6}$/.test(h)) return;
        set(key, "0x" + h + colorAlpha(key, def));
    }

    function split(line) {
        const i = line.indexOf("=");
        return i < 0 ? null : { key: line.slice(0, i).trim(), value: line.slice(i + 1).trim() };
    }

    // ------------------------------------------------------------------ writing
    function set(key, value) {
        const o = Object.assign({}, overrides);
        o[kn(key)] = String(value);
        overrides = o;
        schedule();
    }
    function setMany(map) {
        const o = Object.assign({}, overrides);
        for (const k in map) o[kn(k)] = String(map[k]);
        overrides = o;
        schedule();
    }
    function setBool(key, b) { set(key, b ? "1" : "0"); }
    function unset(key) {
        const o = Object.assign({}, overrides);
        delete o[kn(key)];
        overrides = o;
        schedule();
    }
    function addExtra(line) {
        if (extras.indexOf(line) >= 0) return;
        extras = extras.concat([line]);
        schedule();
    }
    function removeExtra(line) {
        extras = extras.filter(l => l !== line);
        schedule();
    }
    function replaceExtra(oldLine, newLine) {
        extras = extras.map(l => l === oldLine ? newLine : l);
        schedule();
    }
    function resetAll() {
        overrides = ({});
        extras = [];
        schedule();
    }

    property bool pending: false
    function schedule() { pending = true; writeTimer.restart(); }
    Timer { id: writeTimer; interval: 600; onTriggered: root.flush() }

    function render() {
        let out = "# Generated by MARWATU (MangoConf.qml). Edit it from the settings window.\n"
                + "# config.conf must load this file LAST, so these values win:  source=" + overridePath + "\n";
        for (const k of Object.keys(overrides).sort()) out += k + "=" + overrides[k] + "\n";
        for (const l of extras) out += l + "\n";
        return out;
    }
    function flush() {
        if (!ovLoaded) { writeTimer.restart(); return; }
        pending = false;
        ovFile.setText(render());
    }

    // ------------------------------------------------------------------ linking
    function link() {
        Quickshell.execDetached(["sh", "-c",
            'touch "$2"; grep -qsF "marwatu.conf" "$1" || printf "\\n# MARWATU settings (generated, loaded last)\\nsource=%s\\n" "$2" >> "$1"; sleep 0.3; mmsg dispatch reload_config 2>/dev/null || mmsg -d reload_config',
            "sh", confPath, overridePath]);
        relink.restart();
    }
    Timer { id: relink; interval: 900; onTriggered: root.refresh() }

    function reload() { Mango.dispatch("reload_config"); }

    // ------------------------------------------------------------------ parsing
    function parseFlat(text) {
        const kv = {}, multi = [], srcs = [], stack = [], dis = [];
        let isMissing = false;
        for (const raw of text.split("\n")) {
            if (raw.startsWith("#@BEGIN ")) { const p = raw.slice(8); stack.push(p); srcs.push(p); continue; }
            if (raw.startsWith("#@END "))   { stack.pop(); continue; }
            if (raw.startsWith("#@MISSING ")) {
                if (stack.length === 0) isMissing = true;
                else srcs.push(raw.slice(10));          // a sourced file that does not exist yet still counts as linked
                continue;
            }
            const cur = stack.length ? stack[stack.length - 1] : "";
            if (cur === overridePath) continue;                    // read separately (overrides)
            const line = raw.trim();
            const dm = /^#\s*\[MARWATU disabled\]\s*(\w+)\s*=\s*(.*)$/.exec(line);
            if (dm) { dis.push({ key: dm[1], value: dm[2].trim(), src: cur }); continue; }
            if (line === "" || line[0] === "#") continue;
            const kvp = split(line);
            if (!kvp || kvp.key === "source") continue;
            if (multiRe.test(kvp.key)) multi.push({ key: kvp.key, value: kvp.value, src: cur });
            else kv[kvp.key] = kvp.value;
        }
        base = kv;
        multis = multi;
        disabled = dis;
        sources = srcs;
        missing = isMissing;
        linked = srcs.indexOf(overridePath) >= 0;
        loaded = true;
    }

    function parseOverrides(text) {
        const o = {}, ex = [];
        for (const raw of text.split("\n")) {
            const line = raw.trim();
            if (line === "" || line[0] === "#") continue;
            const kvp = split(line);
            if (!kvp) continue;
            if (multiRe.test(kvp.key)) ex.push(line);
            else o[kvp.key] = kvp.value;
        }
        overrides = o;
        extras = ex;
        ovLoaded = true;
    }

    function refresh() { if (Session.isMango && !reader.running) reader.running = true; }

    Process {
        id: reader
        command: ["bash", Quickshell.shellPath("scripts/marwatu-flatten.sh"), root.confPath]
        stdout: StdioCollector { onStreamFinished: root.parseFlat(text) }
    }

    FileView {
        id: ovFile
        path: root.overridePath
        printErrors: false
        atomicWrites: true
        onLoaded: root.parseOverrides(text())
        onLoadFailed: { root.overrides = ({}); root.extras = []; root.ovLoaded = true; }
        onSaved: root.reload()
    }

    Component.onCompleted: refresh()
}
