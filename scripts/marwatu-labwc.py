#!/usr/bin/env python3
"""Read and edit ~/.config/labwc for the settings window. Comments in rc.xml are kept.
Every command prints the whole state as JSON; changes are followed by `labwc --reconfigure`."""
import json, os, re, shutil, subprocess, sys
from xml.dom import minidom

DIR = os.environ.get("LABWC_CONFIG_DIR") or os.path.join(
    os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "labwc")
RC, ENV, THEME = (os.path.join(DIR, n) for n in ("rc.xml", "environment", "themerc-override"))
BEGIN, END = "# >>> victoria-shell theme", "# <<< victoria-shell theme"

PATHS = {"gap": "core/gap", "decoration": "core/decoration",
         "followMouse": "focus/followMouse", "raiseOnFocus": "focus/raiseOnFocus",
         "placement": "placement/policy", "themeName": "theme/name",
         "cornerRadius": "theme/cornerRadius", "fontName": "theme/font@name",
         "fontSize": "theme/font@size", "repeatRate": "keyboard/repeatRate",
         "repeatDelay": "keyboard/repeatDelay", "numlock": "keyboard/numlock"}
for k in ("naturalScroll", "tap", "pointerSpeed", "leftHanded", "disableWhileTyping"):
    PATHS[k] = "libinput/device/" + k


def read(path):
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except FileNotFoundError:
        return ""


def write(path, text):
    os.makedirs(DIR, exist_ok=True)
    real = os.path.realpath(path)          # keep symlinked dotfiles
    if os.path.exists(real):
        shutil.copy2(real, real + ".bak")
    with open(real + ".tmp", "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(real + ".tmp", real)


def load():
    text = read(RC).strip() or '<?xml version="1.0"?>\n<labwc_config>\n</labwc_config>'
    return minidom.parseString(text.encode())


def kids(node, tag):
    return [c for c in node.childNodes if c.nodeType == c.ELEMENT_NODE and c.tagName == tag]


def depth(node):
    d = 0
    while node.parentNode and node.parentNode.nodeType == node.ELEMENT_NODE:
        node, d = node.parentNode, d + 1
    return d


def add(doc, parent, tag, attrs=None):
    el = doc.createElement(tag)
    for k, v in (attrs or {}).items():
        el.setAttribute(k, v)
    pad = "\n" + "  " * (depth(parent) + 1)
    last = parent.lastChild
    if last and last.nodeType == last.TEXT_NODE and not last.data.strip():
        parent.removeChild(last)
    parent.appendChild(doc.createTextNode(pad))
    parent.appendChild(el)
    parent.appendChild(doc.createTextNode("\n" + "  " * depth(parent)))
    return el


def drop(node):
    p, prev = node.parentNode, node.previousSibling
    if prev and prev.nodeType == prev.TEXT_NODE and not prev.data.strip():
        p.removeChild(prev)
    p.removeChild(node)


def find(doc, path, create=False):
    node = doc.documentElement
    for tag in path.split("/"):
        found = kids(node, tag)
        if tag == "font":
            found = [f for f in found if not f.getAttribute("place")]
        if tag == "device":
            found = [f for f in found if f.getAttribute("category") in ("", "default")]
        if found:
            node = found[0]
        elif create:
            attrs = {"category": "default"} if tag == "device" else None
            node = add(doc, node, tag, attrs)
            if tag in ("keyboard", "mouse"):
                add(doc, node, "default")      # or labwc drops its built-in bindings
        else:
            return None
    return node


def text_of(el):
    return "".join(c.data for c in el.childNodes if c.nodeType == c.TEXT_NODE).strip()


def set_text(doc, el, value):
    while el.firstChild:
        el.removeChild(el.firstChild)
    el.appendChild(doc.createTextNode(value))


def get_value(doc, path):
    path, _, attr = path.partition("@")
    el = find(doc, path)
    if el is None:
        return ""
    return el.getAttribute(attr) if attr else text_of(el)


def set_value(doc, path, value):
    path, _, attr = path.partition("@")
    el = find(doc, path, True)
    if attr:
        el.setAttribute(attr, value)
    else:
        set_text(doc, el, value)


def keybinds(doc):
    kb = find(doc, "keyboard")
    return kids(kb, "keybind") if kb else []


def rules(doc):
    wr = find(doc, "windowRules")
    return kids(wr, "windowRule") if wr else []


def action_info(el):
    acts = kids(el, "action")
    if not acts:
        return "", ""
    a = acts[0]
    for k in ("command", "to", "menu", "direction"):
        v = a.getAttribute(k) or "".join(text_of(c) for c in kids(a, k))
        if v:
            return a.getAttribute("name"), v
    return a.getAttribute("name"), ""


def env_get():
    out = {}
    for line in read(ENV).splitlines():
        m = re.match(r"\s*([A-Za-z_]\w*)=(.*)", line)
        if m:
            out[m.group(1)] = m.group(2).strip()
    return out


def env_set(key, value):
    lines = [l for l in read(ENV).splitlines() if not re.match(r"\s*%s=" % re.escape(key), l)]
    if value:
        lines.append("%s=%s" % (key, value.replace("\n", " ")))
    write(ENV, "\n".join(lines) + "\n")


STARTER = """<?xml version="1.0"?>
<labwc_config>
  <keyboard>
    <default />
  </keyboard>
  <mouse>
    <default />
  </mouse>
</labwc_config>
"""


# the files the editor pages write: accepted root elements, and the text shown when there is none yet
ROOTS = {"rc.xml": ("labwc_config", "openbox_config"), "menu.xml": ("openbox_menu",)}
STARTERS = {"rc.xml": STARTER, "menu.xml": """<?xml version="1.0" encoding="UTF-8"?>
<openbox_menu>
  <menu id="root-menu">
    <item label="Terminal">
      <action name="Execute" command="foot" />
    </item>
    <item label="Reconfigure">
      <action name="Reconfigure" />
    </item>
    <item label="Exit">
      <action name="Exit" />
    </item>
  </menu>
  <menu id="client-menu">
    <item label="Minimize">
      <action name="Iconify" />
    </item>
    <item label="Maximize">
      <action name="ToggleMaximize" />
    </item>
    <item label="Fullscreen">
      <action name="ToggleFullscreen" />
    </item>
    <item label="Decorations">
      <action name="ToggleDecorations" />
    </item>
    <item label="Always on top">
      <action name="ToggleAlwaysOnTop" />
    </item>
    <menu id="workspaces" label="Workspace">
      <item label="Move left">
        <action name="SendToDesktop" to="left" />
      </item>
      <item label="Move right">
        <action name="SendToDesktop" to="right" />
      </item>
    </menu>
    <item label="Close">
      <action name="Close" />
    </item>
  </menu>
</openbox_menu>
"""}


def check(name, text):
    """Why labwc could not use this file, or "" if it is fine."""
    try:
        root = minidom.parseString(text.encode()).documentElement.tagName
    except Exception as e:
        return str(e)
    return "" if root in ROOTS[name] else "the root element must be <%s>" % ROOTS[name][0]


def backup(name):
    return os.path.realpath(os.path.join(DIR, name)) + ".bak"


# ---- the friendly Menu page ------------------------------------------------
def load_menu():
    """menu.xml, with labwc's two standard menus filled in when the file does not define them."""
    doc = minidom.parseString((read(os.path.join(DIR, "menu.xml")).strip()
                               or STARTERS["menu.xml"]).encode())
    have = {m.getAttribute("id") for m in kids(doc.documentElement, "menu")}
    for m in kids(minidom.parseString(STARTERS["menu.xml"].encode()).documentElement, "menu"):
        if m.getAttribute("id") not in have:
            doc.documentElement.appendChild(doc.importNode(m, True))
    return doc


def definitions(doc):
    """{id: element} of every menu that has its own contents, nested ones included."""
    return {m.getAttribute("id"): m for m in doc.getElementsByTagName("menu")
            if kids(m, "item") or kids(m, "menu") or kids(m, "separator") or m.getAttribute("label")}


def entries(menu):
    return [c for c in menu.childNodes
            if c.nodeType == c.ELEMENT_NODE and c.tagName in ("item", "menu", "separator")]


def menu_state():
    try:
        defs = definitions(load_menu())
    except Exception:
        return []
    names = {"root-menu": "Desktop right-click menu", "client-menu": "Window menu"}
    out = []
    for mid, menu in defs.items():
        rows = []
        for e in entries(menu):
            row = {"type": e.tagName, "label": e.getAttribute("label"), "action": "", "arg": "",
                   "id": "", "custom": False}
            if e.tagName == "item":
                row["action"], row["arg"] = action_info(e)
                row["custom"] = len(kids(e, "action")) > 1
            elif e.tagName == "menu":
                row["id"] = e.getAttribute("id")
                if not row["label"] and row["id"] in defs:
                    row["label"] = defs[row["id"]].getAttribute("label")
            rows.append(row)
        out.append({"id": mid, "name": names.get(mid) or menu.getAttribute("label") or mid,
                    "items": rows})
    out.sort(key=lambda m: (m["id"] != "root-menu", m["id"] != "client-menu"))
    return out


def set_action(doc, el, action, arg):
    for old in kids(el, "action"):
        drop(old)
    act = add(doc, el, "action", {"name": action})
    if arg:
        attr = {"Execute": "command", "GoToDesktop": "to", "SendToDesktop": "to",
                "ShowMenu": "menu"}.get(action, "direction")
        act.setAttribute(attr, arg)


def menu_edit(cmd, a):
    doc = load_menu()
    menu = definitions(doc)[a[0]]
    rows = entries(menu)
    if cmd == "menu-remove":
        drop(rows[int(a[1])])
    elif cmd == "menu-move":
        i = int(a[1])
        j = i + int(a[2])
        if 0 <= j < len(rows):
            first, second = rows[min(i, j)], rows[max(i, j)]
            mark = doc.createTextNode("")          # swap, keeping the indentation
            menu.replaceChild(mark, first)
            menu.replaceChild(first, second)
            menu.replaceChild(second, mark)
    else:                              # menu-save  menu-id  index(-1 = new)  {type,label,action,arg}
        i, new = int(a[1]), json.loads(a[2])
        if i >= 0:
            el = rows[i]
            if new["label"] and el.getAttribute("label") != new["label"]:
                el.setAttribute("label", new["label"])
            if el.tagName == "item" and len(kids(el, "action")) <= 1 \
                    and action_info(el) != (new["action"], new["arg"]):
                set_action(doc, el, new["action"], new["arg"])
        elif new["type"] == "separator":
            add(doc, menu, "separator")
        elif new["type"] == "menu":
            used = {m.getAttribute("id") for m in doc.getElementsByTagName("menu")}
            n = 1
            while "menu-%d" % n in used:
                n += 1
            add(doc, menu, "menu", {"id": "menu-%d" % n, "label": new["label"]})
        else:
            set_action(doc, add(doc, menu, "item", {"label": new["label"]}),
                       new["action"], new["arg"])
    write(os.path.join(DIR, "menu.xml"), doc.toxml() + "\n")


# ---- clicks on the desktop --------------------------------------------------
def root_context(doc, create=False):
    mouse = find(doc, "mouse", create)
    if mouse is None:
        return None
    for c in kids(mouse, "context"):
        if c.getAttribute("name") == "Root":
            return c
    return add(doc, mouse, "context", {"name": "Root"}) if create else None


def clicks(doc):
    ctx = root_context(doc)
    out = {}
    for b in (kids(ctx, "mousebind") if ctx else []):
        if b.getAttribute("action") == "Press":
            name, arg = action_info(b)
            out[b.getAttribute("button")] = {"action": name, "arg": arg}
    return out


def click_set(doc, button, action, arg):     # action "" = back to labwc's default
    ctx = root_context(doc, bool(action))
    if ctx is None:
        return
    for b in kids(ctx, "mousebind"):
        if b.getAttribute("button") == button and b.getAttribute("action") == "Press":
            drop(b)
    if action:
        set_action(doc, add(doc, ctx, "mousebind", {"button": button, "action": "Press"}), action, arg)


def state():
    doc, error = None, ""
    try:
        doc = load()
    except Exception as e:
        error = "rc.xml: %s" % e
    out = {"dir": DIR, "error": error, "values": {}, "env": env_get(), "binds": [], "rules": [],
           "workspaces": [], "menus": menu_state(), "clicks": {},
           "files": {n: read(os.path.join(DIR, n)) or STARTERS[n] for n in ROOTS},
           "backups": {n: os.path.exists(backup(n)) for n in ROOTS}, "saveError": {}}
    if doc is None:
        return out
    out["values"] = {k: get_value(doc, p) for k, p in PATHS.items()}
    out["clicks"] = clicks(doc)
    for b in keybinds(doc):
        name, arg = action_info(b)
        out["binds"].append({"key": b.getAttribute("key"), "action": name, "arg": arg})
    for r in rules(doc):
        match = {k: v for k, v in r.attributes.items() if k in ("identifier", "title")}
        props = ["%s=%s" % (k, v) for k, v in r.attributes.items() if k not in match]
        name, arg = action_info(r)
        if name:
            props.append((name + " " + arg).strip())
        first = [(k, v) for k, v in r.attributes.items() if k not in match]
        prop, value = first[0] if first else (name, arg)
        by, pattern = next(iter(match.items()), ("identifier", ""))
        out["rules"].append({"by": by, "pattern": pattern, "prop": prop, "value": value,
                             "match": ", ".join("%s: %s" % i for i in match.items()),
                             "props": ", ".join(props)})
    d = find(doc, "desktops")
    if d is not None:
        nm = find(doc, "desktops/names")
        names = [text_of(n) for n in kids(nm, "name")] if nm else []
        num = int(d.getAttribute("number") or 0)
        names += [str(i + 1) for i in range(len(names), num)]
        out["workspaces"] = names
    return out


def set_workspaces(doc, names):
    d = find(doc, "desktops", True)
    d.setAttribute("number", str(len(names)))
    for old in kids(d, "names"):
        drop(old)
    nm = add(doc, d, "names")
    for n in names:
        set_text(doc, add(doc, nm, "name"), n)


def bind_add(doc, key, action, arg):
    kb = find(doc, "keyboard", True)
    for old in keybinds(doc):
        if old.getAttribute("key").lower() == key.lower():
            drop(old)
    act = add(doc, add(doc, kb, "keybind", {"key": key}), "action", {"name": action})
    if arg:
        attr = {"Execute": "command", "GoToDesktop": "to", "SendToDesktop": "to",
                "ShowMenu": "menu"}.get(action, "direction")
        act.setAttribute(attr, arg)


def shell_binds(shell):
    q = "qs -c %s ipc call " % shell
    rows = [("W-q", "launcher toggle"), ("W-Escape", "power toggle"),
            ("W-n", "panel toggle notifs"), ("W-period", "panel toggle emoji"),
            ("W-b", "panel toggle browsers"), ("W-e", "panel toggle files"),
            ("W-C-v", "panel toggle yt"), ("W-A-v", "panel toggle ytdl"),
            ("W-F1", "panel toggle hotkeys"), ("W-w", "panel toggle wallpaper"),
            ("W-comma", "panel toggle settings"), ("Print", "screenshot region"),
            ("XF86_AudioRaiseVolume", "audio up"), ("XF86_AudioLowerVolume", "audio down"),
            ("XF86_AudioMute", "audio mute"), ("XF86_AudioMicMute", "audio micmute"),
            ("XF86_MonBrightnessUp", "brightness up"),
            ("XF86_MonBrightnessDown", "brightness down"),
            ("A-Tab", "switcher next"), ("A-S-Tab", "switcher prev"),
            ("A-grave", "switcher nextwindow"), ("A-S-grave", "switcher prevwindow")]
    return [(k, "Execute", q + c) for k, c in rows]


def reconfigure():
    if os.environ.get("LABWC_PID"):
        subprocess.run(["labwc", "--reconfigure"], check=False,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def main(argv):
    cmd, a = (argv[0] if argv else "get"), argv[1:]
    if cmd in ("file-save", "file-restore"):     # a whole file, from an editor page
        name = a[0]
        if name not in ROOTS:
            sys.exit("unknown file " + name)
        text = a[1] if cmd == "file-save" else read(backup(name))
        error = check(name, text)
        if not error:
            write(os.path.join(DIR, name), text.rstrip("\n") + "\n")
            reconfigure()
        print(json.dumps(dict(state(), saveError={name: error})))
        return
    if cmd == "env":
        env_set(a[0], a[1])
    elif cmd == "theme":             # theme key=value ...   (none = remove the block)
        old = re.sub(r"\n?%s.*?%s\n?" % (re.escape(BEGIN), re.escape(END)), "\n",
                     read(THEME), flags=re.S).strip()
        block = "\n".join([BEGIN] + [s.replace("=", ": ", 1) for s in a] + [END]) if a else ""
        new = "\n".join(x for x in (old, block) if x) + "\n"
        if new == read(THEME):
            a = None
        else:
            write(THEME, new)
    elif cmd.startswith("menu-"):
        menu_edit(cmd, a)
    elif cmd != "get":
        doc = load()
        if cmd == "set":
            set_value(doc, PATHS[a[0]], a[1])
        elif cmd == "workspaces":
            set_workspaces(doc, json.loads(a[0]))
        elif cmd == "bind-add":
            bind_add(doc, a[0], a[1], a[2])
        elif cmd == "bind-remove":
            b = keybinds(doc)[int(a[0])]
            drop(b)
        elif cmd == "bind-shell":      # only keys that are still free
            used = {b.getAttribute("key").lower() for b in keybinds(doc)}
            rows = shell_binds(a[0])
            n = len(state()["workspaces"]) or 1
            for i in range(1, min(n, 9) + 1):
                rows += [("W-%d" % i, "GoToDesktop", str(i)), ("W-S-%d" % i, "SendToDesktop", str(i))]
            for row in rows:
                if row[0].lower() not in used:
                    bind_add(doc, *row)
        elif cmd == "rule-add":        # identifier|title  pattern  property  value
            wr = find(doc, "windowRules", True)
            r = add(doc, wr, "windowRule", {a[0]: a[1]})
            if a[2] == "SendToDesktop":
                add(doc, r, "action", {"name": a[2], "to": a[3]})
            else:
                r.setAttribute(a[2], a[3])
        elif cmd == "bind-update":     # index  key  action  argument
            el = keybinds(doc)[int(a[0])]
            for other in keybinds(doc):
                if other is not el and other.getAttribute("key").lower() == a[1].lower():
                    drop(other)
            same = action_info(el) == (a[2], a[3])
            el.setAttribute("key", a[1])
            if not same:
                set_action(doc, el, a[2], a[3])
        elif cmd == "click":
            click_set(doc, a[0], a[1], a[2])
        elif cmd == "rule-update":     # index  identifier|title  pattern  property  value
            r = rules(doc)[int(a[0])]
            for k in ("identifier", "title"):
                if k != a[1] and r.hasAttribute(k):
                    r.removeAttribute(k)
            r.setAttribute(a[1], a[2])
            # the form edits one property (the first): replace it, keep any others
            shown = [k for k in r.attributes.keys() if k not in ("identifier", "title")]
            if shown and shown[0] != a[3]:
                r.removeAttribute(shown[0])
            elif not shown and a[3] != "SendToDesktop":
                for act in kids(r, "action"):
                    drop(act)
            if a[3] == "SendToDesktop":
                set_action(doc, r, a[3], a[4])
            else:
                r.setAttribute(a[3], a[4])
        elif cmd == "rule-remove":
            drop(rules(doc)[int(a[0])])
        else:
            sys.exit("unknown command " + cmd)
        write(RC, doc.toxml() + "\n")
    if cmd != "get" and a is not None:
        reconfigure()
    print(json.dumps(state()))


main(sys.argv[1:])
