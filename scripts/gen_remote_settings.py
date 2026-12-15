#!/usr/bin/env python3
"""Builds web/settings.json: every setting of the settings window (settings/pages/*.qml) described for the web remote.

    python3 scripts/gen_remote_settings.py            write web/settings.json
    python3 scripts/gen_remote_settings.py --report   also list what was left out and why

Run it again after a settings page changed. The browser draws its Settings tab from the file; remote.py checks every change a
browser sends against it (key, type, range, allowed choices) and hands the rest to remote/RemoteBridge.qml. A setting that is not
in the file cannot be changed from a browser.

Most rows are read straight from the pages (a switch, a slider, a choice ... and the Settings / mango / picom option behind it).
The few rows whose value does not live in a plain option (brightness, volume, night light, Wi-Fi, time zone ...) are listed in FIX and
EXTRA below and implemented in remote/RemoteBridge.qml under the same key.

Keys (the prefix names the place the value lives in):
    s.NAME         Settings.NAME  (core/Settings.qml);  s.NAME.3 = element 3 of a list setting (tag icons / names)
    m.NAME         MangoConf option NAME (m.@root ... = the theme colour options, whose name depends on the mango version)
    p.NAME         top-level picom option;    pg.GROUP.NAME  an option inside a picom group (blur { ... })
    x.NAME         handled by name in RemoteBridge.qml (x.bri, x.vol, x.nlMode, x.tz, x.mod.clock ...)
    a.NAME         an action (a button)
"""
import json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import qmlparse as Q

ROOT = os.path.dirname(HERE)
PAGES = os.path.join(ROOT, "settings", "pages")
OUT = os.path.join(ROOT, "web", "settings.json")

# page id, file, title, sidebar group, window manager ("" = both)
PAGE_LIST = [
    ("appearance", "MwPageAppearance", "Appearance", "Shell", ""),
    ("bar", "MwPageBar", "Top bar", "Shell", ""),
    ("dock", "MwPageDock", "Dock", "Shell", ""),
    ("switcher", "MwPageSwitcher", "Alt+Tab", "Shell", "mango"),
    ("notifications", "MwPageNotifications", "Notifications", "Shell", ""),
    ("network", "MwPageNetwork", "Network", "Connectivity", ""),
    ("bluetooth", "MwPageBluetooth", "Bluetooth", "Connectivity", ""),
    ("kdeconnect", "MwPageKdeConnect", "KDE Connect", "Connectivity", ""),
    ("localsend", "MwPageLocalSend", "LocalSend", "Connectivity", ""),
    ("display", "MwPageDisplay", "Display & Night light", "Devices", ""),
    ("sound", "MwPageSound", "Sound", "Devices", ""),
    ("input", "MwPageInput", "Keyboard & Mouse", "Devices", "mango"),
    ("power", "MwPagePower", "Power & Battery", "Devices", ""),
    ("datetime", "MwPageDateTime", "Date & Time", "System", ""),
    ("privacy", "MwPagePrivacy", "Privacy & Clipboard", "System", ""),
    ("clean", "MwPageClean", "Clean", "System", ""),
    ("apps", "MwPageApps", "Applications", "System", ""),
    ("windows", "MwPageWindows", "Windows", "MangoWC", "mango"),
    ("animations", "MwPageAnimations", "Animations", "MangoWC", "mango"),
    ("layouts", "MwPageLayouts", "Layouts", "MangoWC", "mango"),
    ("dwmlayouts", "MwPageDwmLayouts", "Layouts", "dwm", "dwm"),
    ("picom", "MwPagePicom", "Compositor", "picom", "dwm"),
    ("picomanim", "MwPagePicomAnimations", "Animations", "picom", "dwm"),
    ("system", "MwPageSystem", "System", "About", ""),
]
# Not here on purpose: Remote control itself (a browser must not switch off its own connection), About (information only), and the pages
# that are lists to edit rather than settings: Shortcuts, Window rules, Startup programs, picom window rules, dwm tags.

ROWS = {"MwSwitchRow": "switch", "MwSegRow": "seg", "MwChoiceRow": "choice", "MwSpinRow": "num", "MwSliderRow": "num",
        "MwEntryRow": "text", "MwColorRow": "color",
        "MwMSwitch": "switch", "MwMSeg": "seg", "MwMSpin": "num", "MwMSlider": "num", "MwMEntry": "text", "MwMColor": "color"}
MANGO = {"MwMSwitch", "MwMSeg", "MwMSpin", "MwMSlider", "MwMEntry", "MwMColor"}

# the plain conditions of "visible:" that depend on a service: the bridge pushes these as x.NAME
SIMPLE = {
    "Brightness.available": "x.briAvail", "page.locMode": "x.nlLoc", "page.hasBat": "x.hasBat", "TimeCtl.ntpKnown": "x.ntpKnown",
    "Net.radio": "x.wifi", "page.powered": "x.bt", "!!page.adapter": "x.btAdapter", "Picom.running": "x.picomRunning",
    "Dock.hasApplet(\"clock\")": "x.applet.clock", "!TimeCtl.ntp": "!x.ntp", "page.shownStyle !== \"none\"": ["x.animStyle", "!=", "none"],
    "Remote.up": None,
}

report = []


def note(fn, node, msg):
    report.append("%s:%d  %s  %s" % (fn, node.line if node else 0, node.type if node else "", msg))


def s(node, name, default=""):
    v = Q.lit(node.props.get(name))
    return v if isinstance(v, str) else default


def num_of(node, name, default=None):
    v = Q.lit(node.props.get(name))
    return v if isinstance(v, (int, float)) and not isinstance(v, bool) else default


def unwrap(p):
    p = p.strip()
    while p.startswith("(") and p.endswith(")") and p.count("(") == p.count(")"):
        inner = p[1:-1]
        depth = 0
        ok = True
        for ch in inner:
            depth += (ch == "(") - (ch == ")")
            if depth < 0:
                ok = False
                break
        if not ok:
            break
        p = inner.strip()
    return p


# ----------------------------------------------------------------------------- "visible:" -> a condition the page can evaluate
def cond(raw):
    """-> (wm | None, [conditions], ok).  A condition is "key" | "!key" | [key, op, value]; all of them have to hold."""
    if raw is None:
        return None, [], True
    wm, out, ok = None, [], True
    for part in [unwrap(p) for p in raw.split("&&")]:
        if part in ("Session.isMango", "Session.wayland", "Wm.isMango"):
            wm = "mango"
        elif part in ("Session.isDwm", "Session.x11", "Wm.isDwm"):
            wm = "dwm"
        elif part == "true":
            pass
        elif part in SIMPLE and SIMPLE[part] is not None:
            out.append(SIMPLE[part])
        elif re.fullmatch(r"!?Settings\.\w+", part):
            out.append(("!" if part[0] == "!" else "") + "s." + part.split(".")[-1])
        elif re.fullmatch(r"Settings\.\w+\s*(===|!==)\s*\"[^\"]*\"", part):
            m = re.fullmatch(r"Settings\.(\w+)\s*(===|!==)\s*\"([^\"]*)\"", part)
            out.append(["s." + m.group(1), "=" if m.group(2) == "===" else "!=", m.group(3)])
        elif re.fullmatch(r"Settings\.\w+\s*(===|!==|>=|<=|>|<)\s*-?\d+", part):
            m = re.fullmatch(r"Settings\.(\w+)\s*(===|!==|>=|<=|>|<)\s*(-?\d+)", part)
            out.append(["s." + m.group(1), {"===": "=", "!==": "!="}.get(m.group(2), m.group(2)), int(m.group(3))])
        elif re.fullmatch(r"!?MangoConf\.bool\(\"[\w-]+\",\s*(true|false)\)", part):
            m = re.fullmatch(r"(!?)MangoConf\.bool\(\"([\w-]+)\",\s*(true|false)\)", part)
            out.append([m.group(1) + "m." + m.group(2), "def", m.group(3) == "true"])
        elif re.fullmatch(r"!?Picom\.get\(\"[\w-]+\",\s*(true|false)\)", part):
            m = re.fullmatch(r"(!?)Picom\.get\(\"([\w-]+)\",\s*(true|false)\)", part)
            out.append([m.group(1) + "p." + m.group(2), "def", m.group(3) == "true"])
        elif re.fullmatch(r"Picom\.getIn\(\"(\w+)\",\s*\"([\w-]+)\",\s*\"([^\"]*)\"\)\s*!==\s*\"([^\"]*)\"", part):
            m = re.fullmatch(r"Picom\.getIn\(\"(\w+)\",\s*\"([\w-]+)\",\s*\"([^\"]*)\"\)\s*!==\s*\"([^\"]*)\"", part)
            out.append(["pg.%s.%s" % (m.group(1), m.group(2)), "!=", m.group(4), m.group(3)])
        else:
            ok = False
    return wm, out, ok


# ----------------------------------------------------------------------------- what a control reads and writes
def binding(node):
    """-> (key, transform) ; key None = not a plain option"""
    if node.type in MANGO:
        k = s(node, "key")
        return ("m." + k if k else None), None
    handler = ""
    for h in ("onToggled", "onPicked", "onMoved", "onAccepted"):
        if h in node.props:
            handler = node.props[h]
    m = re.search(r'Settings\.set\("(\w+)",\s*([^)]*)\)', handler)
    if m and handler.count("Settings.set(") == 1:
        arg = m.group(2).strip()
        return "s." + m.group(1), None if arg in ("v", "v.trim()") else arg
    h2 = handler.strip().rstrip(";")
    m = re.search(r'Picom\.set\("([\w-]+)",\s*(.*)\)$', h2)
    if m:
        return "p." + m.group(1), (None if m.group(2) == "v" else m.group(2))
    m = re.search(r'Picom\.setIn\("(\w+)",\s*"([\w-]+)",\s*(.*)\)$', h2)
    if m:
        return "pg.%s.%s" % (m.group(1), m.group(2)), (None if m.group(3) == "v" else m.group(3))
    return None, None


def picom_def(node):
    for p in ("checked", "value", "current"):
        m = re.search(r'Picom\.get(?:In)?\("[\w-]+"(?:,\s*"[\w-]+")?,\s*([^()]+)\)', node.props.get(p, ""))
        if m:
            return Q.lit(m.group(1))
    return None


TIME_RE = r"^([01]?\d|2[0-3]):[0-5]\d$"


# ----------------------------------------------------------------------------- the rows that need a hand: (page file, title) -> fields
# optsFrom: the list of choices is live (pushed by the bridge as state "sopts"): themes sinks sources zones dwmLayouts profiles
FIX = {
    ("MwPageAppearance", "Daytime theme"): {"key": "s.themeDay", "optsFrom": "themes"},
    ("MwPageAppearance", "Night theme"): {"key": "s.themeNight", "optsFrom": "themes"},
    ("MwPageAppearance", "Transition"): {"key": "s.wallpaperTransition", "opts": [{"v": t, "l": t.capitalize()} for t in
                                         ["fade", "simple", "wipe", "grow", "center", "outer", "any", "random", "none"]]},
    ("MwPageBar", "Show the bar"): {"key": "x.barVisible"},
    ("MwPageNotifications", "Do not disturb"): {"key": "x.dnd"},
    ("MwPageNetwork", "Wi-Fi"): {"key": "x.wifi"},
    ("MwPageBluetooth", "Bluetooth"): {"key": "x.bt", "if": ["x.btAdapter"]},
    ("MwPageBluetooth", "Visible to other devices"): {"key": "x.btVisible", "if": ["x.bt", "x.btCanVis"]},
    ("MwPageLocalSend", "Port"): {"type": "num", "min": 1024, "max": 65535, "step": 1, "int": True},
    ("MwPageDisplay", "Screen brightness"): {"key": "x.bri", "if": ["x.briAvail"]},
    ("MwPageDisplay", "Fade to the new brightness"): {"if": ["x.briAvail"]},
    ("MwPageDisplay", "Step per key press"): {"if": ["x.briAvail"]},
    ("MwPageDisplay", "Mode"): {"key": "x.nlMode", "opts": [{"v": "auto", "l": "Automatic"}, {"v": "on", "l": "Always on"}, {"v": "off", "l": "Off"}]},
    ("MwPageDisplay", "Night colour temperature"): {"key": "x.nlTemp"},
    ("MwPageDisplay", "Follow sunrise and sunset"): {"key": "x.nlLoc"},
    ("MwPageDisplay", "Latitude"): {"if": ["x.nlLoc"], "re": r"^-?\d{1,2}(\.\d+)?$"},
    ("MwPageDisplay", "Longitude"): {"if": ["x.nlLoc"], "re": r"^-?\d{1,3}(\.\d+)?$"},
    ("MwPageDisplay", "Night starts at"): {"if": ["!x.nlLoc"], "re": TIME_RE},
    ("MwPageDisplay", "Night ends at"): {"if": ["!x.nlLoc"], "re": TIME_RE},
    ("MwPageDisplay", "Fade time"): {"mul": 60},
    ("MwPageSound", "Volume"): {"key": "x.vol"},
    ("MwPageSound", "Mute"): {"key": "x.muted"},
    ("MwPageSound", "Output device"): {"key": "x.sink", "optsFrom": "sinks"},
    ("MwPageSound", "Microphone volume"): {"key": "x.mic"},
    ("MwPageSound", "Mute the microphone"): {"key": "x.micMuted"},
    ("MwPageSound", "Input device"): {"key": "x.source", "optsFrom": "sources"},
    ("MwPageInput", "Switch layout with"): {"key": "x.xkbSwitch", "opts": [
        {"v": "", "l": "None"}, {"v": "grp:caps_toggle", "l": "Caps Lock"}, {"v": "grp:alt_shift_toggle", "l": "Alt + Shift"},
        {"v": "grp:ctrl_shift_toggle", "l": "Ctrl + Shift"}, {"v": "grp:win_space_toggle", "l": "Super + Space"}, {"v": "grp:alt_space_toggle", "l": "Alt + Space"}]},
    ("MwPagePower", "Profile now"): {"key": "x.profile", "optsFrom": "profiles"},
    ("MwPagePower", "Keep the screen awake"): {"key": "x.caffeine"},
    ("MwPagePower", "Quiet from"): {"re": TIME_RE},
    ("MwPageNotifications", "Quiet from"): {"re": TIME_RE},
    ("MwPageNotifications", "Quiet until"): {"re": TIME_RE},
    ("MwPageDateTime", "Set the time automatically"): {"key": "x.ntp", "if": ["x.ntpKnown"]},
    ("MwPageDateTime", "Change the time zone"): {"key": "x.tz", "type": "choice", "optsFrom": "zones"},
    ("MwPageDateTime", "Set the time by hand"): {"key": "x.time", "if": ["!x.ntp"], "re": r"^\d{4}-\d{2}-\d{2}( \d{2}:\d{2}(:\d{2})?)?$", "submit": True,
                                                  "ph": "2026-11-22 18:30:00"},
    ("MwPageDateTime", "Date format"): {"key": "s.dateFormat", "opts": [{"v": f, "l": f, "fmt": f} for f in
                                        ["ddd d MMM", "ddd dd/MM", "d MMMM", "dd/MM/yyyy", "yyyy-MM-dd", "MMM d"]]},
    ("MwPagePrivacy", "Record the clipboard"): {"key": "x.clipRec"},
    ("MwPagePrivacy", "Show the privacy indicator"): {"key": "x.mod.privacy"},
    ("MwPageDock", "Clock style"): {"if": ["x.applet.clock"]},
    ("MwPagePicom", "Focused window"): {"key": "x.dimActive", "def": 1},
    ("MwPagePicom", "Other windows"): {"key": "x.dimInactive", "def": 1},
    ("MwPagePicomAnimations", "Style"): {"key": "x.animStyle"},
    ("MwPagePicomAnimations", "Duration"): {"key": "x.animSecs", "if": [["x.animStyle", "!=", "none"]]},
    ("MwPagePicomAnimations", "Slide when changing tag"): {"key": "x.animGeo", "if": [["x.animStyle", "!=", "none"]]},
}
# fields that must be added to every item of a page even though the page left them out (the "(trim)" entries etc. need nothing)
NUM_SCALE = {"Math.round(v)": {"int": True}}
LOCK_COLORS = {"Tint / background colour", "Clock colour", "Text colour"}      # colour or empty = the theme's own

# ----------------------------------------------------------------------------- buttons -> actions
# onClicked text -> (action id, label when the button has only an icon, danger)
ACTIONS = [
    (r"Quickshell\.reload\(false\)", "reloadShell", "Reload", False),
    (r"Quickshell\.reload\(true\)", "restartShell", "Full restart", False),
    (r"Wallpaper\.random\(\)", "wallpaperRandom", "Random picture", False),
    (r"Notifs\.clear\(\)", "notifsClear", "Clear", True),
    (r"Clip\.clear\(\)", "clipClear", "Clear", True),
    (r"Screenshot\.region\(\)", "shotRegion", "Region", False),
    (r"Screenshot\.full\(\"\"\)", "shotScreen", "Screen", False),
    (r"Ui\.lock\(\)", "lockNow", "Lock", False),
    (r"Kdc\.restart\(\)", "kdcRestart", "Restart", False),
    (r"LocalSend\.refresh\(\)", "lsScan", "Scan", False),
    (r"LocalSend\.restart\(true\)", "lsRestart", "Restart", False),
    (r"Net\.rescan\(\)", "netScan", "Scan", False),
    (r"Updates\.check\(\)", "updatesCheck", "Check", False),
    (r"MangoConf\.reload\(\)", "mangoReload", "Reload mango", False),
    (r"Picom\.start\(\)", "picomStart", "Start", False),
    (r"Picom\.reloadPicom\(\)", "picomReload", "Reload", False),
    (r"Picom\.restart\(\)", "picomRestart", "Restart", False),
    (r"Picom\.stop\(\)", "picomStop", "Stop", True),
    (r"Dwm\.cycleLayout\(-1\)", "dwmPrev", "Previous", False),
    (r"Dwm\.cycleLayout\(1\)", "dwmNext", "Next", False),
    (r"Dwm\.setMfact\(-0\.05\)", "dwmMfactDown", "−", False),
    (r"Dwm\.setMfact\(0\.05\)", "dwmMfactUp", "+", False),
    (r"Dwm\.incNmaster\(-1\)", "dwmNmasterDown", "−", False),
    (r"Dwm\.incNmaster\(1\)", "dwmNmasterUp", "+", False),
    (r"Dwm\.zoom\(\)", "dwmZoom", "Promote to master", False),
    (r"Dwm\.toggleFloating\(\)", "dwmFloat", "Float / tile it", False),
]
BTN_IF = {"!Picom.running": "!x.picomRunning", "Picom.running": "x.picomRunning"}


def action_for(click):
    c = " ".join(click.split())
    for pat, aid, label, danger in ACTIONS:
        if re.fullmatch(pat, c):
            return aid, label, danger
    return None


# ----------------------------------------------------------------------------- items
def item(fn, node):
    typ = ROWS[node.type]
    title = s(node, "title")
    key, tf = binding(node)
    it = {"type": typ, "title": title, "sub": s(node, "subtitle")}
    fix = FIX.get((fn, title), {})
    if "key" in fix:
        key = fix["key"]
    if key is None:
        note(fn, node, "left out, no option behind it: " + title)
        return None
    it["key"] = key
    if tf:
        if tf in NUM_SCALE:
            it.update(NUM_SCALE[tf])
        else:
            m = re.fullmatch(r"v \* (\d+)", tf)
            if m:
                it["mul"] = int(m.group(1))
            elif node.type != "MwEntryRow" and "type" not in fix:
                note(fn, node, "writes a changed value (%s): %s" % (tf, title))
    if typ in ("seg", "choice"):
        opts = Q.lit(node.props.get("options"))
        if isinstance(opts, list):
            it["opts"] = [{"v": o["v"], "l": o.get("label", str(o["v"]))} for o in opts]
    if typ == "num":
        it.update({"min": num_of(node, "from", 0), "max": num_of(node, "to", 100), "step": num_of(node, "step", 1)})
        if "decimals" in node.props:
            it["dec"] = int(num_of(node, "decimals", 0))
        if node.props.get("unit"):
            it["unit"] = s(node, "unit")
        if node.type in ("MwSliderRow", "MwMSlider"):
            it["slider"] = True
    if typ == "text":
        if node.props.get("placeholder"):
            it["ph"] = s(node, "placeholder")
        if node.props.get("password"):
            it["password"] = True
    if node.type in MANGO and "def" in node.props:
        d = Q.lit(node.props["def"])
        if d is not None:
            it["def"] = d
    if key.startswith(("p.", "pg.")):
        pd = picom_def(node)
        if pd is not None:
            it["def"] = pd
    if node.type == "MwMSeg" and node.props.get("numeric") == "true":
        it["numeric"] = True
    if typ == "color" and title in LOCK_COLORS:
        it["empty"] = True
    wm, c, ok = cond(node.props.get("visible"))
    if node.props.get("visible") and not ok and "if" not in fix:
        note(fn, node, "condition dropped (always shown): %s  [%s]" % (node.props["visible"][:70], title))
    if wm:
        it["wm"] = wm
    if c:
        it["if"] = c
    for k, v in fix.items():
        if k == "if":
            it["if"] = v
        elif k != "key":
            it[k] = v
    if typ in ("seg", "choice") and "opts" not in it and "optsFrom" not in it:
        note(fn, node, "left out, choices are computed: " + title)
        return None
    if "optsFrom" in it:
        it.pop("opts", None)
    return it


def walk_page(fn, root):
    groups = []

    def do_group(g):
        wm, c, ok = cond(g.props.get("visible"))
        if g.props.get("visible") and not ok:
            note(fn, g, "group condition dropped (always shown): " + g.props["visible"][:70])
        grp = {"title": s(g, "title"), "desc": s(g, "description"), "items": []}
        if wm:
            grp["wm"] = wm
        if c:
            grp["if"] = c
        collect(g, grp)
        if grp["items"]:
            groups.append(grp)

    def collect(node, grp):
        for ch in node.children:
            if ch.type in ROWS:
                it = item(fn, ch)
                if it:
                    grp["items"].append(it)
            elif ch.type in ("MwBlock", "Item", "Column", "ColumnLayout"):
                collect(ch, grp)
            elif ch.type == "Repeater":
                note(fn, ch, "repeater, see EXTRA: " + ch.props.get("model", "")[:60].replace("\n", " "))
            elif ch.type == "MwRow":
                btns = []
                for b in ch.children:
                    if b.type != "MwButton":
                        continue
                    a = action_for(b.props.get("onClicked", ""))
                    if not a:
                        note(fn, b, "button left out: [%s] %s -> %s" % (s(ch, "title"), s(b, "text"), " ".join(b.props.get("onClicked", "").split())[:80]))
                        continue
                    aid, label, danger = a
                    btn = {"id": "a." + aid, "l": s(b, "text") or label}
                    if danger or s(b, "kind") == "destructive":
                        btn["danger"] = True
                    vis = b.props.get("visible", "").strip()
                    if vis in BTN_IF:
                        btn["if"] = [BTN_IF[vis]]
                    btns.append(btn)
                if btns:
                    wm, c, ok = cond(ch.props.get("visible"))
                    row = {"type": "actions", "title": s(ch, "title") or ("picom" if any(b["id"].startswith("a.picom") for b in btns) else ""),
                           "sub": s(ch, "subtitle"), "btns": btns}
                    if ch.props.get("visible") and not ok:
                        note(fn, ch, "button row condition dropped: " + ch.props["visible"][:60])
                    if wm:
                        row["wm"] = wm
                    if c:
                        row["if"] = c
                    # a row of mango-only / dwm-only buttons
                    for b in btns:
                        if b["id"] in ("a.mangoReload",):
                            row["wm"] = "mango"
                        if b["id"].startswith(("a.dwm", "a.picom")):
                            row["wm"] = "dwm"
                    grp["items"].append(row)

    for ch in root.children:
        if ch.type == "MwGroup":
            do_group(ch)
    return groups


# ----------------------------------------------------------------------------- what the pages build with a Repeater, or have no row for
def sw(title, key, sub="", **kw):
    d = {"type": "switch", "title": title, "sub": sub, "key": key}
    d.update(kw)
    return d


def extra(pages):
    P = {p["id"]: p for p in pages}

    def grp(pid, title, items, desc="", before=None, **kw):
        g = {"title": title, "desc": desc, "items": items}
        g.update(kw)
        lst = P[pid]["groups"]
        i = next((k for k, x in enumerate(lst) if x["title"] == before), len(lst)) if before else len(lst)
        lst.insert(i, g)

    def add_to(pid, gtitle, items, at=None):
        g = next(x for x in P[pid]["groups"] if x["title"] == gtitle)
        g["items"][len(g["items"]) if at is None else at:len(g["items"]) if at is None else at] = items

    # --- Appearance: the theme cards
    grp("appearance", "Theme", [{"type": "choice", "title": "Theme", "sub": "Applied at once to the bar, the popups, the lock screen and the settings window",
                                 "key": "s.theme", "optsFrom": "themes"}], before="Light and dark by the sun")
    # --- Appearance: mango colours (their option names depend on the mango version: the bridge looks them up)
    colors = [("Background (root)", "@root", "#282a36"), ("Window border", "@border", "#44475a"), ("Focused border", "@focus", "#8a63d2"),
              ("Scratchpad border", "@scratchpad", "#bd93f9"), ("Urgent border", "@urgent", "#c73b4b")]
    for g in P["appearance"]["groups"]:
        if g["title"] == "MangoWC colours":
            for t, k, d in colors:
                g["items"].append({"type": "color", "title": t, "key": "m." + k, "def": d, "if": ["!s.mangoFollowTheme"]})
    # --- Top bar: workspaces (names and icons of the tags) and the modules
    page = Q.parse(open(os.path.join(PAGES, "MwPageBar.qml"), encoding="utf-8").read())
    labels = Q.lit(page.props.get("property labels"), {}) or {}
    mods = ["privacy", "updates", "media", "extras", "caffeine", "shot", "clip", "notifs", "nightlight", "kdc", "localsend", "sysmon", "netspeed", "vpn",
            "brightness", "volume", "bluetooth", "keyboard", "weather", "clock", "battery", "network", "tray", "quick", "qr", "lock", "power"]
    mod_items = []
    for m in mods:
        t, sub = (labels.get(m) or [m, ""])[:2] if isinstance(labels.get(m), list) else (m, "")
        mod_items.append(sw(t, "x.mod." + m, sub, **{"if": [["x.avail", "has", m]]}))
    tag_items = []
    for i in range(12):
        tag_items.append({"type": "text", "title": "Tag %d icon" % (i + 1), "sub": "A glyph, or its code point (f0f94, U+F0F94)" if i == 0 else "", "key": "s.tagIcons.%d" % i,
                          "ph": "default", "if": [["x.tagCount", ">", i]], "maxlen": 12})
        tag_items.append({"type": "text", "title": "Tag %d name" % (i + 1), "sub": "", "key": "s.tagNames.%d" % i, "ph": "default",
                          "if": [["x.tagCount", ">", i]], "maxlen": 16})
    for g in P["bar"]["groups"]:
        if g["title"] == "Workspaces":
            g["items"].extend(tag_items)
    grp("bar", "Modules", mod_items, "Choose what appears in the bar. A few only show up when they have something to say (privacy, updates, VPN, recording).", before="Weather")
    # --- Dock: the applets (order and separators stay in the settings window)
    for g in P["dock"]["groups"]:
        if g["items"] and any(i.get("key") == "s.dockClockStyle" for i in g["items"]):
            g["items"][0:0] = [sw("Trash applet", "x.applet.trash", "Click opens the trash, right click empties it"),
                               sw("Clock applet", "x.applet.clock", "Analogue or digital: see the style below")]
    # --- Mango layout of this tag, mango animation presets
    grp("layouts", "This tag", [{"type": "actions", "title": "Change the layout to", "sub": "Every tag keeps its own layout",
                                 "btns": [{"id": "a.layout." + n, "l": n.capitalize()} for n in ["dwindle", "tile", "scroller", "monocle", "grid"]]}], before="Tags")
    pres = Q.lit(Q.parse(open(os.path.join(PAGES, "MwPageAnimations.qml"), encoding="utf-8").read()).props.get("property presets"), {}) or {}
    if pres:
        grp("animations", "Presets", [{"type": "preset", "title": "Preset", "sub": "Sets the durations and the curves below in one go",
                                       "presets": [{"l": {"marwatu": "MARWATU", "snappy": "Snappy", "relaxed": "Relaxed"}.get(k, k), "set": {"m." + a: b for a, b in v.items()}}
                                                   for k, v in pres.items()]}], before=None)
        # the presets go first on that page
        pg = P["animations"]["groups"]
        pg.insert(0, pg.pop())
    # --- dwm layouts
    grp("dwmlayouts", "This tag", [{"type": "choice", "title": "Layout", "sub": "Every tag keeps its own layout", "key": "x.dwmLayout", "optsFrom": "dwmLayouts"}], before="Cycle" if False else None)
    pg = P["dwmlayouts"]["groups"]
    pg.insert(0, pg.pop())
    # --- the lists the pages fill from the services: Wi-Fi networks and Bluetooth devices (state "lists", see RemoteBridge.qml)
    for g in P["network"]["groups"]:
        if g["title"] == "Wi-Fi":
            g["items"].append({"type": "list", "list": "aps", "title": "", "empty": "No networks found yet. Tap Scan.", "if": ["x.wifi"], "head": "Networks",
                               "sub": "Tap a network to connect. A saved network connects without asking again."})
    for g in P["bluetooth"]["groups"]:
        if g["title"] == "Adapter":
            g["items"].append({"type": "list", "list": "bt", "title": "", "empty": "No paired devices. Start a scan to find some.", "if": ["x.bt"], "head": "Devices",
                               "sub": "Connected devices first. Paired devices connect with one tap; new ones show up while a scan is running."})
    # --- Bluetooth scan, picom animation apply
    for g in P["bluetooth"]["groups"]:
        if g["title"] == "Adapter":
            g["items"].append({"type": "actions", "title": "Look for new devices", "sub": "", "if": ["x.bt"], "btns": [{"id": "a.btScan", "l": "Scan / Stop"}]})
    for g in P["picomanim"]["groups"]:
        if g["title"] == "Open and close":
            g["items"].append({"type": "actions", "title": "Apply", "sub": "Replaces the animations list of the picom file", "btns": [{"id": "a.animApply", "l": "Apply"}]})
    # --- Clean
    clean = [("tmp", "Temporary files", "Your files in /tmp and /var/tmp that nothing has touched for 10 minutes"),
             ("core", "Core dumps", "core.NNNN style files in your home folder"),
             ("cache", "Cache", "Everything in ~/.cache except the bar's own icon cache"),
             ("trash", "Trash", "Empties the trash can for good"),
             ("all", "Clean everything above", "Temporary files, core dumps, cache and trash in one go")]
    grp("clean", "Clean now", [{"type": "actions", "title": t, "sub": sub, "btns": [{"id": "a.clean." + w, "l": "Clean", "danger": True}]} for w, t, sub in clean],
        "Only your own files are touched. Deleted files do not go to the trash.")
    P["clean"]["groups"].insert(0, P["clean"]["groups"].pop())


def index_keys(pages):
    """the flat table remote.py checks a change against: key -> spec"""
    keys, acts, presets = {}, {}, []
    for p in pages:
        for g in p["groups"]:
            for it in g["items"]:
                t = it["type"]
                if t == "actions":
                    for b in it["btns"]:
                        acts[b["id"]] = {"danger": bool(b.get("danger"))}
                    continue
                if t == "list":
                    continue
                if t == "preset":
                    presets.extend(it["presets"])
                    continue
                spec = {"t": t}
                for f in ("min", "max", "int", "mul", "re", "empty", "maxlen", "def"):
                    if f in it:
                        spec[f] = it[f]
                if t == "num" and "dec" not in it and not it.get("int") and float(it.get("step", 1)) == int(it.get("step", 1)):
                    spec["int"] = True
                if t in ("seg", "choice"):
                    if "opts" in it:
                        spec["opts"] = [o["v"] for o in it["opts"]]
                    else:
                        spec["live"] = it["optsFrom"]
                    if it.get("numeric"):
                        spec["numeric"] = True
                if t == "text":
                    spec["maxlen"] = it.get("maxlen", 300)
                keys.setdefault(it["key"], spec)
                if keys[it["key"]] != spec and t != "num":
                    pass
    for pr in presets:                          # a preset sets options that have a row of their own; a key without one is dropped from it
        for k in [k for k in pr["set"] if k not in keys]:
            report.append("preset key %s has no row: dropped from the preset" % k)
        pr["set"] = {k: v for k, v in pr["set"].items() if k in keys}
    return keys, acts


def main():
    pages = []
    for pid, fn, title, group, wm in PAGE_LIST:
        root = Q.parse(open(os.path.join(PAGES, fn + ".qml"), encoding="utf-8").read())
        pages.append({"id": pid, "title": title, "group": group, "wm": wm, "groups": walk_page(fn, root)})
    extra(pages)
    pages = [p for p in pages if p["groups"]]
    keys, acts = index_keys(pages)
    # tag icons / names: the list index is part of the key
    doc = {"version": 1, "pages": pages, "keys": keys, "actions": acts}
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(doc, f, ensure_ascii=False, indent=1)
        f.write("\n")
    n = sum(len(g["items"]) for p in pages for g in p["groups"])
    print("%d pages, %d controls, %d keys, %d actions -> %s" % (len(pages), n, len(keys), len(acts), os.path.relpath(OUT, ROOT)))
    if "--report" in sys.argv:
        print("\n".join(report))


if __name__ == "__main__":
    main()
