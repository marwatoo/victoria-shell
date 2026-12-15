#!/usr/bin/env python3
"""
kdc.py - a pretty KDE Connect client for the terminal.

A curses TUI that speaks the KDE Connect protocol (v7/v8), so the stock KDE Connect
Android app pairs with it. No kdeconnect packages, no GTK, no daemon: standard
library only (curses), Python 3.8+, plus the `openssl` CLI for the one-time certificate.

Features
    * pairing, ping, find my phone, notifications mirror, battery
    * send / receive files, send text, receive text / links
    * AUTO CLIPBOARD SYNC  - copy on the desktop and it lands on the phone, and the other
      way round (toggle with C)
    * REMOTE INPUT         - use the phone as touchpad + keyboard: mouse move, clicks, drag,
      scroll, typed text, special keys and shortcuts (toggle with i)
    * GSCONNECT COMPATIBLE - shares GSConnect's certificate / device id and its pairing store,
      so a phone paired in GNOME (GSConnect) is already paired here, and the other way round
    * a layout modelled on the KDE Connect GUI: device sidebar, device page with action
      tiles, plugin switches, notifications. Mouse clicks work too.

Usage
    kdc.py [--demo] [--list] [--no-icons] [--no-mouse] [--invert-scroll]
           [--name NAME] [--download-dir DIR]
           [--gsconnect | --standalone] [--force]
           [--daemon [--no-popups]]

    --daemon       headless, for status bars: JSON state lines on stdout, JSON commands on stdin
                   (this is how victoria-shell embeds kdc; see Kdc.qml)

    --gsconnect    share identity and pairings with GSConnect (default when ~/.config/gsconnect exists)
    --standalone   ignore GSConnect and use kdc's own identity in ~/.config/kdc
    --force        start even if GSConnect appears to be running in this session

    GSConnect and kdc share ONE identity, so run only one of them at a time
    (GNOME session -> GSConnect, dwm session -> kdc).

Keys
    j k / arrows    move                Enter   pair / accept the request / ping
    y  n            accept / reject a pair request          x   unpair
    p               ping                f   find my phone (again to stop)
    s               send files (opens a file browser)       t   send text
    c               send the clipboard now
    C               toggle automatic clipboard sync
    i               toggle remote input (phone mouse / keyboard)
    Tab             focus notifications, d dismiss, D dismiss all
    a               add a phone by IP   r   refresh        l   log     q   quit

Remote input needs a helper:  xdotool (X11),  wlrctl + wtype (wlroots Wayland, e.g. river, sway: no root,
no daemon)  or  ydotool (any Wayland; needs ydotoold + /dev/uinput).   Check with:  kdc.py --diagnose
Clipboard needs xclip / xsel / wl-clipboard.  Popups use notify-send or gdbus.
Firewall: allow 1714-1764 tcp+udp from your LAN.

As a dwm scratchpad:
    static const char *scratchpad7cmd[] = { "st", "-t", scratchpad7name,
        "-c", scratchpad7name, "-g", "110x32",
        "-e", "python3", "/home/YOU/.config/dwm/kdc.py", NULL };
"""
import argparse, ast, base64, collections, curses, glob, hashlib, json, locale, os, random, re, shutil
import socket, ssl, subprocess, sys, threading, time, unicodedata, urllib.parse, uuid
from pathlib import Path

PROTO = 8
CFG = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "kdc"
DEV_FILE = CFG / "devices.json"
SET_FILE = CFG / "settings.json"
GSC_DIR = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "gsconnect"
GSC_CACHE = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "gsconnect"
CERT_FILE, KEY_FILE = CFG / "cert.pem", CFG / "key.pem"     # switched to GSConnect's files in GSConnect mode
DEVNULL = subprocess.DEVNULL
ID_RE = re.compile(r"[A-Za-z0-9_]{32,38}")
CTRL_RE = re.compile(r"[\x00-\x1f\x7f-\x9f]")

IN_CAPS = ["kdeconnect.ping", "kdeconnect.battery", "kdeconnect.notification",
           "kdeconnect.share.request", "kdeconnect.clipboard", "kdeconnect.clipboard.connect",
           "kdeconnect.telephony", "kdeconnect.mousepad.request"]
OUT_CAPS = ["kdeconnect.ping", "kdeconnect.battery.request", "kdeconnect.notification.request",
            "kdeconnect.share.request", "kdeconnect.clipboard", "kdeconnect.clipboard.connect",
            "kdeconnect.findmyphone.request", "kdeconnect.mousepad.keyboardstate",
            "kdeconnect.mousepad.echo"]

MAX_CLIP = 1_000_000


# ----------------------------------------------------------------------------- helpers
def pkt(type_, body=None, **top):
    d = {"id": int(time.time() * 1000), "type": type_, "body": body or {}}
    d.update(top)
    return json.dumps(d, separators=(",", ":")).encode() + b"\n"


def clean(s):
    return CTRL_RE.sub(" ", str(s))


def safe_name(n):
    n = os.path.basename(str(n).replace("\\", "/")).strip().lstrip(".")
    return CTRL_RE.sub("_", n) or "file"


def unique(p: Path):
    if not p.exists():
        return p
    i = 1
    while True:
        q = p.with_name(f"{p.stem} ({i}){p.suffix}")
        if not q.exists():
            return q
        i += 1


def norm_path(p):
    """Accepts what a terminal gives for a dropped / pasted file: quotes, file:// URIs, '\\ ' escapes."""
    p = str(p).strip()
    if len(p) > 1 and p[0] == p[-1] and p[0] in "'\"":
        p = p[1:-1]
    elif p.startswith("file://"):
        p = urllib.parse.unquote(p[7:])
    else:
        p = re.sub(r"\\(.)", r"\1", p)
    return p


def human(n):
    for unit in ("B", "KB", "MB", "GB"):
        if n < 1024 or unit == "GB":
            return ("%d %s" % (n, unit)) if unit == "B" else ("%.1f %s" % (n, unit))
        n /= 1024.0


def ago(ts):
    s = int(max(0, time.time() - ts))
    if s < 5:
        return "just now"
    if s < 60:
        return "%ds ago" % s
    if s < 3600:
        return "%dm ago" % (s // 60)
    return "%dh ago" % (s // 3600)


def spki(der):
    pem = ssl.DER_cert_to_PEM_cert(der).encode()
    out = subprocess.run(["openssl", "x509", "-pubkey", "-noout"], input=pem,
                         capture_output=True, check=True).stdout.decode()
    return base64.b64decode("".join(l for l in out.splitlines() if "-----" not in l))


def broadcast_addrs():
    addrs = {"255.255.255.255"}
    try:
        out = subprocess.run(["ip", "-4", "-o", "addr", "show"], capture_output=True, timeout=3).stdout.decode()
        addrs |= set(re.findall(r"\bbrd (\d+\.\d+\.\d+\.\d+)", out))
    except Exception:
        pass
    return addrs


def clip_get():
    """Current clipboard text, '' when empty / not text, None when no clipboard tool exists."""
    try:
        if os.environ.get("WAYLAND_DISPLAY") and shutil.which("wl-paste"):
            cmd = ["wl-paste", "-n"]
        elif shutil.which("xclip"):
            cmd = ["xclip", "-selection", "clipboard", "-o"]
        elif shutil.which("xsel"):
            cmd = ["xsel", "-bo"]
        else:
            return None
        r = subprocess.run(cmd, capture_output=True, timeout=3)
        return r.stdout.decode(errors="replace") if r.returncode == 0 else ""
    except Exception:
        return None


def clip_set(text):
    try:
        if os.environ.get("WAYLAND_DISPLAY") and shutil.which("wl-copy"):
            cmd = ["wl-copy"]
        elif shutil.which("xclip"):
            cmd = ["xclip", "-selection", "clipboard"]
        elif shutil.which("xsel"):
            cmd = ["xsel", "-bi"]
        else:
            return False
        subprocess.run(cmd, input=text.encode(), stdout=DEVNULL, stderr=DEVNULL, timeout=3)
        return True
    except Exception:
        return False


def _gq(s):  # GVariant string quoting for gdbus / gsettings
    return "'" + s.replace("\\", "\\\\").replace("'", "\\'").replace("\n", " ") + "'"


POPUPS = True      # --no-popups turns the desktop notifications off (the bar shows them instead)


def desktop_notify(title, body):
    if not POPUPS:
        return
    title, body = clean(title)[:100], clean(body)[:300]

    def run():
        try:
            if shutil.which("notify-send"):
                subprocess.run(["notify-send", "-a", "kdc", "-i", "phone", "--", title, body],
                               stdout=DEVNULL, stderr=DEVNULL, timeout=5)
            elif shutil.which("gdbus"):
                subprocess.run(["gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications",
                                "--object-path", "/org/freedesktop/Notifications",
                                "--method", "org.freedesktop.Notifications.Notify",
                                "kdc", "0", "phone", _gq(title), _gq(body), "[]", "{}", "5000"],
                               stdout=DEVNULL, stderr=DEVNULL, timeout=5)
        except Exception:
            pass
    threading.Thread(target=run, daemon=True).start()


# ----------------------------------------------------------------------------- identity / GSConnect
def _clean_name(n):
    return re.sub(r'["\',;:.!?()\[\]<>]', "", n)[:32] or "desktop"


def cert_cn(path):
    out = subprocess.run(["openssl", "x509", "-in", str(path), "-noout", "-subject",
                          "-nameopt", "RFC2253"], capture_output=True, check=True).stdout.decode()
    m = re.search(r"CN=([^,\n]+)", out)
    return m.group(1).strip() if m else ""


def gsc_running():
    try:
        out = subprocess.run(["gdbus", "call", "--session", "--dest", "org.freedesktop.DBus",
                              "--object-path", "/org/freedesktop/DBus",
                              "--method", "org.freedesktop.DBus.NameHasOwner",
                              "org.gnome.Shell.Extensions.GSConnect"],
                             capture_output=True, timeout=3).stdout.decode()
        return "true" in out
    except Exception:
        return False


class GscStore:
    """GSConnect's pairing data: ~/.config/gsconnect/<id>/certificate.pem + GSettings."""
    MAIN = "org.gnome.Shell.Extensions.GSConnect"
    DEV = "org.gnome.Shell.Extensions.GSConnect.Device"
    ENV = dict(os.environ, GSETTINGS_BACKEND="dconf")      # never fall back to the throw-away memory backend

    def __init__(self):
        ext = "gnome-shell/extensions/gsconnect@andyholmes.github.io/schemas"
        self.dirs = [None] + [d for d in (str(Path.home() / ".local/share" / ext), "/usr/share/" + ext)
                              if os.path.isdir(d)]

    def gs(self, op, schema, path, key, value=None):
        """gsettings get/set. Returns stdout ('' for a successful set) or None on failure."""
        spec = schema + (":" + path if path else "")
        for i, d in enumerate(self.dirs):
            cmd = ["gsettings"] + (["--schemadir", d] if d else []) + [op, spec, key] + \
                  ([value] if value is not None else [])
            try:
                r = subprocess.run(cmd, capture_output=True, timeout=5, env=self.ENV)
            except Exception:
                return None
            if r.returncode == 0:
                if i:
                    self.dirs.insert(0, self.dirs.pop(i))   # remember the schema dir that works
                return r.stdout.decode().strip()
        return None

    @staticmethod
    def _dpath(did):
        return "/org/gnome/shell/extensions/gsconnect/device/%s/" % did

    @staticmethod
    def _parse(out):
        try:
            return ast.literal_eval(re.sub(r"^@\w+\s+", "", out))
        except Exception:
            return None

    def own_name(self):
        v = self._parse(self.gs("get", self.MAIN, None, "name") or "")
        if isinstance(v, str) and v.strip():
            return v
        try:
            v = json.loads((GSC_DIR / "config.json").read_text()).get("name")
            return v if isinstance(v, str) and v.strip() else None
        except Exception:
            return None

    def known_ids(self):
        ids = set()
        v = self._parse(self.gs("get", self.MAIN, None, "devices") or "")
        if isinstance(v, list):
            ids |= {x for x in v if isinstance(x, str)}
        for base in (GSC_DIR, GSC_CACHE):
            try:
                ids |= {p.name for p in base.iterdir() if p.is_dir()}
            except OSError:
                pass
        return sorted(i for i in ids if ID_RE.fullmatch(i))

    def paired_cert(self, did):
        """DER certificate if GSConnect has this device paired, else None.
        Newer GSConnect keeps the device certificate in GSettings ('certificate-pem'),
        older ones in ~/.config/gsconnect/<id>/certificate.pem."""
        p = self.gs("get", self.DEV, self._dpath(did), "paired")
        if p is not None and p != "true":
            return None
        pem = None
        for f in (GSC_DIR / did / "certificate.pem", GSC_CACHE / did / "certificate.pem"):
            try:
                pem = f.read_text()
                break
            except OSError:
                continue
        if not pem:
            v = self._parse(self.gs("get", self.DEV, self._dpath(did), "certificate-pem") or "")
            if isinstance(v, str) and "BEGIN CERTIFICATE" in v:
                pem = v
        if not pem:
            return None
        try:
            return ssl.PEM_cert_to_DER_cert(pem)
        except Exception:
            return None

    def info(self, did, key):
        v = self._parse(self.gs("get", self.DEV, self._dpath(did), key) or "")
        return v if isinstance(v, str) and v else None

    def mark(self, did, name, dtype, der):
        """Record pair (der given) / unpair (der None). Returns False if the GSettings write failed."""
        d = GSC_DIR / did
        path = self._dpath(did)
        if der:
            pem = ssl.DER_cert_to_PEM_cert(der)
            if self.gs("get", self.DEV, path, "certificate-pem") is not None:
                self.gs("set", self.DEV, path, "certificate-pem", _gq(pem))
            else:
                d.mkdir(parents=True, exist_ok=True)
                (d / "certificate.pem").write_text(pem)
            ok = self.gs("set", self.DEV, path, "paired", "true") is not None
            self.gs("set", self.DEV, path, "name", _gq(name))
            self.gs("set", self.DEV, path, "type", _gq(dtype))
            ids = self._parse(self.gs("get", self.MAIN, None, "devices") or "")
            if isinstance(ids, list) and did not in ids:
                self.gs("set", self.MAIN, None, "devices", repr(ids + [did]))
            return ok
        try:
            (d / "certificate.pem").unlink()
        except OSError:
            pass
        return self.gs("set", self.DEV, path, "paired", "false") is not None


def load_identity(name_override=None, gsc=None):
    global CERT_FILE, KEY_FILE
    if gsc:
        GSC_DIR.mkdir(parents=True, exist_ok=True)
        CERT_FILE, KEY_FILE = GSC_DIR / "certificate.pem", GSC_DIR / "private.pem"
        if not (CERT_FILE.exists() and KEY_FILE.exists()):     # GSConnect never ran: make a compatible cert
            subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-sha256", "-nodes",
                            "-keyout", str(KEY_FILE), "-out", str(CERT_FILE), "-days", "3650",
                            "-subj", f"/O=andyholmes.github.io/OU=GSConnect/CN={uuid.uuid4().hex}"],
                           check=True, capture_output=True)
            os.chmod(KEY_FILE, 0o600)
        did = cert_cn(CERT_FILE)
        if not ID_RE.fullmatch(did):
            raise SystemExit(f"unexpected device id in {CERT_FILE}: {did!r}")
        return {"deviceId": did,
                "deviceName": _clean_name(name_override or gsc.own_name() or socket.gethostname())}
    CFG.mkdir(parents=True, exist_ok=True)
    os.chmod(CFG, 0o700)
    f = CFG / "identity.json"
    ident = json.loads(f.read_text()) if f.exists() else {}
    ident.setdefault("deviceId", uuid.uuid4().hex)
    ident.setdefault("deviceName", socket.gethostname())
    if name_override:
        ident["deviceName"] = name_override
    ident["deviceName"] = _clean_name(ident["deviceName"])
    f.write_text(json.dumps(ident))
    if not CERT_FILE.exists() or not KEY_FILE.exists():
        subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-sha256", "-nodes",
                        "-keyout", str(KEY_FILE), "-out", str(CERT_FILE), "-days", "3650",
                        "-subj", f"/O=KDE/OU=Kde connect/CN={ident['deviceId']}"],
                       check=True, capture_output=True)
        os.chmod(KEY_FILE, 0o600)
    return ident


def load_settings():
    try:
        d = json.loads(SET_FILE.read_text())
        return d if isinstance(d, dict) else {}
    except Exception:
        return {}


# ----------------------------------------------------------------------------- input injection
class Injector:
    """Turns phone touchpad / keyboard packets into real input events.

    X11 -> xdotool.  Wayland -> ydotool (ydotoold must be running).
    Events go through a small queue; consecutive mouse moves / scrolls are merged so a fast
    finger never builds up lag."""

    SCROLL_STEP = 1.0   # phone scroll units per wheel notch; raise it for slower scrolling

    SPECIAL_X = {1: "BackSpace", 2: "Tab", 3: "Linefeed", 4: "Left", 5: "Up", 6: "Right", 7: "Down",
                 8: "Prior", 9: "Next", 10: "Home", 11: "End", 12: "Return", 13: "Delete",
                 14: "Escape", 15: "Sys_Req", 16: "Scroll_Lock"}
    SPECIAL_X.update({21 + i: "F%d" % (i + 1) for i in range(12)})
    SPECIAL_Y = {1: 14, 2: 15, 3: 28, 4: 105, 5: 103, 6: 106, 7: 108, 8: 104, 9: 109, 10: 102,
                 11: 107, 12: 28, 13: 111, 14: 1, 15: 99, 16: 70}
    SPECIAL_Y.update({21 + i: (59 + i if i < 10 else 87 + i - 10) for i in range(12)})
    MOD_Y = {"ctrl": 29, "shift": 42, "alt": 56, "super": 125}
    CHAR_Y = {c: base + i for row, base in (("qwertyuiop", 16), ("asdfghjkl", 30),
                                            ("zxcvbnm", 44), ("1234567890", 2))
              for i, c in enumerate(row)}
    CHAR_Y[" "] = 57
    BTN_Y = {1: 0, 2: 2, 3: 1}      # ydotool: left=0, middle=2, right=1 (added to 0x40 / 0x80 / 0xC0)

    PUNCT_KS = {" ": "space", ".": "period", ",": "comma", "-": "minus", "=": "equal", "/": "slash",
                "\\": "backslash", ";": "semicolon", "'": "apostrophe", "`": "grave", "[": "bracketleft",
                "]": "bracketright", "\t": "Tab", "\n": "Return"}

    def __init__(self, invert=False, start=True):
        self.invert = invert
        self.mouse = self.keys = None      # backend names: "xdotool" | "ydotool" | "wlrctl" | "wtype"
        self.backend, self.problem = None, ""
        self.on_error, self._err_ts, self._probe_ts = None, 0, 0
        self.q, self.cv, self.res = collections.deque(), threading.Condition(), {}
        if start:
            self.detect()
            threading.Thread(target=self._loop, daemon=True).start()

    # -- which tools can really inject input here? (installed is not enough: ydotool needs its
    #    daemon and /dev/uinput, wlrctl / wtype need the compositor to offer the virtual-input protocols)
    @staticmethod
    def _ydotool_socket():
        run = os.environ.get("XDG_RUNTIME_DIR") or "/run/user/%d" % os.getuid()
        for c in (os.environ.get("YDOTOOL_SOCKET"), run + "/.ydotool_socket", "/tmp/.ydotool_socket",
                  "/run/ydotoold/socket", "/run/ydotool.sock"):
            if c and os.path.exists(c):
                return c
        return None

    def _try(self, *argv):
        """(ok, stderr) of a short probe command."""
        try:
            r = subprocess.run([str(a) for a in argv], stdout=DEVNULL, stderr=subprocess.PIPE,
                               timeout=3, env=self._env())
            return r.returncode == 0, r.stderr.decode("utf-8", "replace").strip()
        except Exception as e:
            return False, str(e)

    def _env(self):
        env = dict(os.environ)
        sock = self._ydotool_socket()
        if sock:
            env["YDOTOOL_SOCKET"] = sock
        return env

    def detect(self):
        self._probe_ts = time.time()
        wl = bool(os.environ.get("WAYLAND_DISPLAY"))
        why, mouse, keys = [], None, None
        yk = wk = False                    # which keyboard helpers really work
        if wl:
            if shutil.which("ydotool"):
                if not self._ydotool_socket():
                    why.append("ydotool is installed but ydotoold is not running "
                               "(systemctl --user enable --now ydotool)")
                else:
                    ok, err = self._try("ydotool", "mousemove", "-x", 0, "-y", 0)
                    if ok:
                        mouse, yk = "ydotool", True
                    else:
                        why.append("ydotool cannot reach ydotoold / write /dev/uinput" + (": " + err[:80] if err else ""))
            if shutil.which("wlrctl"):
                ok, err = self._try("wlrctl", "pointer", "move", 0, 0)
                if ok and not mouse:
                    mouse = "wlrctl"
                elif not ok:
                    why.append("wlrctl: " + (err[:80] or "compositor refused virtual pointer"))
            if shutil.which("wtype"):
                ok, err = self._try("wtype", "-M", "shift", "-m", "shift")
                if ok:
                    wk = True               # layout independent, handles any unicode text
                else:
                    why.append("wtype: " + (err[:80] or "compositor refused virtual keyboard"))
            # ydotool types by key code and does not need the compositor's virtual-keyboard
            # protocol, so it is the safer default; KDC_KEYS / --keys forces one
            want = os.environ.get("KDC_KEYS", "")
            keys = want if (want == "ydotool" and yk) or (want == "wtype" and wk) else \
                   ("ydotool" if yk else "wtype" if wk else None)
            if want and keys != want:
                why.append("--keys %s requested but it does not work here" % want)
            if not (mouse or keys):
                if not why:
                    why.append("install wlrctl + wtype (no root needed) or ydotool")
        elif os.environ.get("DISPLAY") and shutil.which("xdotool"):
            mouse = keys = "xdotool"
        elif not os.environ.get("DISPLAY"):
            why.append("no WAYLAND_DISPLAY / DISPLAY in the environment of kdc.py")
        else:
            why.append("install xdotool")
        self.mouse, self.keys, self.problem = mouse, keys, "; ".join(why)
        self.wtype_ok = wk
        self.backend = " + ".join(dict.fromkeys(b for b in (mouse, keys) if b)) or None
        return self.ok

    @property
    def ok(self):
        return bool(self.backend)

    @property
    def hint(self):
        """One line for the UI: what is missing, or what a limited setup cannot do."""
        if not self.backend:
            return self.problem or "no input helper found"
        if self.mouse is None:
            return "mouse unavailable (%s)" % (self.problem or "no pointer helper")
        if self.mouse == "wlrctl":
            return "wlrctl: no click-and-drag (install ydotool for that)"
        return ""

    def _fail(self, what, err):
        now = time.time()
        if self.on_error and now - self._err_ts > 20:
            self._err_ts = now
            self.on_error("remote input: %s failed%s" % (what, (" - " + err[:100]) if err else ""))
        if now - self._probe_ts > 5:          # maybe ydotoold was started / stopped meanwhile
            self.detect()

    def push(self, ev):
        with self.cv:
            if self.q and ev[0] in ("move", "scroll") and self.q[-1][0] == ev[0]:
                last = self.q[-1]
                self.q[-1] = (ev[0], last[1] + ev[1], last[2] + ev[2])
            else:
                self.q.append(ev)
            self.cv.notify()

    def _loop(self):
        while True:
            with self.cv:
                while not self.q:
                    self.cv.wait()
                ev = self.q.popleft()
            try:
                self._do(ev)
            except Exception:
                pass

    def _run(self, *argv):
        r = subprocess.run([str(a) for a in argv], stdout=DEVNULL, stderr=subprocess.PIPE,
                           timeout=3, env=self._env())
        if r.returncode:
            self._fail(str(argv[0]), r.stderr.decode("utf-8", "replace").strip())

    def _take(self, key, value, unit=1.0):
        """Whole steps out of an accumulated fractional value; the remainder is kept."""
        v = self.res.get(key, 0.0) + value / unit
        n = int(v)
        self.res[key] = v - n
        return n

    def _do(self, ev):
        kind = ev[0]
        if kind in ("move", "scroll", "click", "down", "up"):
            self._do_mouse(ev)
        else:
            self._do_keys(ev)

    def _do_mouse(self, ev):
        kind, m = ev[0], self.mouse
        if not m:
            return
        x, w = m == "xdotool", m == "wlrctl"
        if kind == "move":
            dx, dy = self._take("mx", ev[1]), self._take("my", ev[2])
            if dx or dy:
                if x:
                    self._run("xdotool", "mousemove_relative", "--", dx, dy)
                elif w:
                    self._run("wlrctl", "pointer", "move", dx, dy)
                else:
                    self._run("ydotool", "mousemove", "-x", dx, "-y", dy)
        elif kind == "scroll":
            sx, sy = self._take("sx", ev[1], self.SCROLL_STEP), self._take("sy", ev[2], self.SCROLL_STEP)
            if self.invert:
                sx, sy = -sx, -sy
            if sy:
                if x:
                    self._run("xdotool", "click", "--repeat", abs(sy), "--delay", 4, 4 if sy > 0 else 5)
                elif w:
                    self._run("wlrctl", "pointer", "scroll", -sy * 15, 0)   # wlrctl: positive = down
                else:
                    self._run("ydotool", "mousemove", "--wheel", "-x", 0, "-y", sy)
            if sx:
                if x:
                    self._run("xdotool", "click", "--repeat", abs(sx), "--delay", 4, 7 if sx > 0 else 6)
                elif w:
                    self._run("wlrctl", "pointer", "scroll", 0, sx * 15)
                else:
                    self._run("ydotool", "mousemove", "--wheel", "-x", sx, "-y", 0)
        elif kind == "click":
            btn, count = ev[1], ev[2]
            if x:
                self._run("xdotool", "click", "--repeat", count, "--delay", 40, btn)
            elif w:
                for _ in range(count):
                    self._run("wlrctl", "pointer", "click", {1: "left", 2: "middle", 3: "right"}[btn])
            else:
                for _ in range(count):
                    self._run("ydotool", "click", hex(0xC0 + self.BTN_Y[btn]))
        elif kind in ("down", "up"):
            btn = ev[1]
            if x:
                self._run("xdotool", "mousedown" if kind == "down" else "mouseup", btn)
            elif not w:                    # wlrctl cannot hold a button
                self._run("ydotool", "click", hex((0x40 if kind == "down" else 0x80) + self.BTN_Y[btn]))

    def _do_keys(self, ev):
        kind, k = ev[0], self.keys
        if not k:
            return
        if kind == "type":
            text, mods = ev[1], ev[2]
            ks = self.PUNCT_KS.get(text) or (text if text.isascii() and text.isalnum() else None)
            if k == "wtype":
                m = [a for md in mods for a in ("-M", md)]
                if mods and len(text) == 1 and ks:
                    self._run("wtype", *m, "-k", ks, *[a for md in reversed(mods) for a in ("-m", md)])
                else:
                    self._run("wtype", "--", text)
            elif k == "xdotool":
                if mods and len(text) == 1:
                    self._run("xdotool", "key", "--clearmodifiers", "+".join(mods + ["space" if text == " " else text]))
                else:
                    self._run("xdotool", "type", "--clearmodifiers", "--delay", 1, "--", text)
            elif mods and len(text) == 1 and text.lower() in self.CHAR_Y:
                self._ykeys(self.CHAR_Y[text.lower()], mods)
            elif not text.isascii() and self.wtype_ok:      # ydotool cannot type accents / emoji
                self._run("wtype", "--", text)
            else:
                self._run("ydotool", "type", "--", text)
        elif kind == "special":
            code, mods = ev[1], ev[2]
            sym = self.SPECIAL_X.get(code)
            if k in ("xdotool", "wtype") and sym:
                if k == "xdotool":
                    self._run("xdotool", "key", "--clearmodifiers", "+".join(mods + [sym]))
                else:
                    self._run("wtype", *[a for md in mods for a in ("-M", md)], "-k", sym,
                              *[a for md in reversed(mods) for a in ("-m", md)])
            elif k == "ydotool" and code in self.SPECIAL_Y:
                self._ykeys(self.SPECIAL_Y[code], mods)

    def _ykeys(self, code, mods):
        ms = [self.MOD_Y[m] for m in mods if m in self.MOD_Y]
        seq = ["%d:1" % m for m in ms] + ["%d:1" % code, "%d:0" % code] + ["%d:0" % m for m in reversed(ms)]
        self._run("ydotool", "key", *seq)


# ----------------------------------------------------------------------------- model
class Link:
    def __init__(self, sock):
        self.sock, self.wl, self.buf = sock, threading.Lock(), b""

    def send(self, data):
        with self.wl:
            self.sock.sendall(data)

    def read(self):
        while b"\n" not in self.buf:
            chunk = self.sock.recv(65536)
            if not chunk or len(self.buf) > 8_000_000:
                return None
            self.buf += chunk
        line, self.buf = self.buf.split(b"\n", 1)
        return line

    def close(self):
        try:
            self.sock.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass
        try:
            self.sock.close()
        except OSError:
            pass


class Device:
    def __init__(self, did, name="?", dtype="phone"):
        self.id, self.name, self.type = did, name, dtype
        self.paired, self.cert, self.peer_cert = False, None, None
        self.link, self.ip, self.proto = None, None, 7
        self.battery = None            # (percent, charging)
        self.notifs = {}               # id -> dict
        self.pair_state, self.pair_ts = None, 0   # None | "in" | "out"
        self.transfer = None           # (name, done, total)
        self.warned, self.warned_input = False, False
        self.last_seen, self.last_poke = time.time(), 0


class App:
    # defaults, so DemoApp (which skips __init__) has them too
    clip_sync, remote_on = True, True
    last_clip, clip_ts = None, 0
    last_clip_event = None             # ("sent"|"received", time, chars, device name)
    last_input = None                  # (time, "mouse"|"click"|"scroll"|"keyboard", device name)
    inject = None
    gsc = None                         # GscStore when sharing GSConnect's identity / pairings

    def __init__(self, ident, dl_dir, invert_scroll=False, gsc=None):
        self.gsc = gsc
        self.id, self.name, self.dl_dir = ident["deviceId"], ident["deviceName"], Path(dl_dir)
        self.devices = {}
        self.lock = threading.RLock()
        self.logs = collections.deque(maxlen=300)
        self.dirty, self.stop = True, False
        self.toast = ("", "dim", 0)
        self.tcp_port, self.tcp, self.udp = None, None, None
        self.cert_der = ssl.PEM_cert_to_DER_cert(CERT_FILE.read_text())
        self.cctx = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
        self.cctx.check_hostname = False
        self.cctx.verify_mode = ssl.CERT_NONE
        self.cctx.minimum_version = ssl.TLSVersion.TLSv1_2
        self.cctx.load_cert_chain(CERT_FILE, KEY_FILE)
        st = load_settings()
        self.clip_sync, self.remote_on = bool(st.get("clip_sync", True)), bool(st.get("remote_input", True))
        self.inject = Injector(invert_scroll)
        self.inject.on_error = lambda m: self.log(m, "amber")
        self.load_devices()

    # -- bookkeeping
    def log(self, msg, kind="dim"):
        msg = clean(msg)
        self.logs.append((time.time(), msg, kind))
        self.toast = (msg, kind, time.time())
        self.dirty = True

    def snapshot(self):
        with self.lock:
            return list(self.devices.values())

    def load_devices(self):
        if self.gsc:
            for did in self.gsc.known_ids():
                der = self.gsc.paired_cert(did)
                if der:
                    dev = Device(did, clean(self.gsc.info(did, "name") or "?")[:40],
                                 clean(self.gsc.info(did, "type") or "phone")[:16])
                    dev.paired, dev.cert = True, der
                    self.devices[did] = dev
            return
        try:
            data = json.loads(DEV_FILE.read_text())
        except Exception:
            data = {}
        for did, d in data.items():
            dev = Device(did, clean(d.get("name", "?")), d.get("type", "phone"))
            dev.paired, dev.cert = True, base64.b64decode(d["cert"])
            self.devices[did] = dev

    def sync_from_store(self, dev):
        """Pick up pair / unpair done in GSConnect while kdc wasn't looking."""
        der = self.gsc.paired_cert(dev.id)
        with self.lock:
            if der:
                if not dev.paired or dev.cert != der:
                    dev.paired, dev.cert, dev.pair_state = True, der, None
            elif dev.paired:
                dev.paired, dev.cert, dev.pair_state, dev.notifs = False, None, None, {}

    def save_devices(self, dev=None):
        if self.gsc:
            if dev is not None and not self.gsc.mark(dev.id, dev.name, dev.type, dev.cert if dev.paired else None):
                self.log("could not update GSConnect's settings (dconf unreachable?) - "
                         "GSConnect may not see this change", "amber")
            return
        with self.lock:
            data = {d.id: {"name": d.name, "type": d.type, "cert": base64.b64encode(d.cert).decode()}
                    for d in self.devices.values() if d.paired and d.cert}
        tmp = DEV_FILE.with_suffix(".tmp")
        tmp.write_text(json.dumps(data, indent=1))
        os.chmod(tmp, 0o600)
        tmp.replace(DEV_FILE)

    def save_settings(self):
        try:
            CFG.mkdir(parents=True, exist_ok=True)
            SET_FILE.write_text(json.dumps({"clip_sync": self.clip_sync, "remote_input": self.remote_on}))
        except OSError:
            pass

    def status_text(self):
        parts = []
        for d in self.snapshot():
            if d.link:
                b = f" {d.battery[0]}%{'+' if d.battery[1] else ''}" if d.battery else ""
                parts.append(d.name + b)
        return "connected: " + ", ".join(parts) if parts else "no device connected"

    def notify(self, title, body=""):
        desktop_notify(title, body)

    def targets(self):
        return [d for d in self.snapshot() if d.paired and d.link]

    # -- networking
    def identity(self):
        return pkt("kdeconnect.identity", {
            "deviceId": self.id, "deviceName": self.name, "deviceType": "desktop",
            "protocolVersion": PROTO, "incomingCapabilities": IN_CAPS,
            "outgoingCapabilities": OUT_CAPS, "tcpPort": self.tcp_port})

    def start(self):
        self.tcp = socket.socket()
        self.tcp.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        for port in range(1716, 1765):
            try:
                self.tcp.bind(("", port))
                self.tcp_port = port
                break
            except OSError:
                continue
        else:
            raise SystemExit("no free TCP port in 1716-1764 (is kdeconnectd or GSConnect running?)")
        self.tcp.listen(8)
        threading.Thread(target=self._accept_loop, daemon=True).start()
        try:
            self.udp = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            self.udp.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            self.udp.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
            self.udp.bind(("", 1716))
            threading.Thread(target=self._udp_loop, daemon=True).start()
        except OSError as e:
            self.udp = None
            self.log(f"UDP 1716 unavailable ({e}); discovery only via 'add by IP' from the phone", "amber")
        threading.Thread(target=self._beacon_loop, daemon=True).start()
        threading.Thread(target=self._clip_loop, daemon=True).start()
        self.log(f"listening on tcp/{self.tcp_port} as '{self.name}'"
                 + (" (GSConnect identity)" if self.gsc else ""))
        if not self.inject.ok:
            self.log("remote input disabled: " + self.inject.problem, "amber")
        else:
            self.log("remote input via " + self.inject.backend
                     + (" - " + self.inject.hint if self.inject.hint else ""), "dim")

    def _send_udp(self, data, addr):
        try:
            if self.udp:
                self.udp.sendto(data, (addr, 1716))
        except OSError:
            pass

    def broadcast(self):
        data = self.identity()
        for a in broadcast_addrs():
            self._send_udp(data, a)

    def probe(self, ip):
        self._send_udp(self.identity(), ip)
        self.log(f"sent identity to {ip}:1716 - the phone should connect back")

    def _beacon_loop(self):
        while not self.stop:
            with self.lock:
                idle = not any(d.link for d in self.devices.values())
                for did in [i for i, d in self.devices.items()
                            if not d.paired and not d.link and time.time() - d.last_seen > 180]:
                    del self.devices[did]
            if idle:
                self.broadcast()
            self.dirty = True
            time.sleep(15)

    def _udp_loop(self):
        while not self.stop:
            try:
                data, (ip, _) = self.udp.recvfrom(65535)
                msg = json.loads(data)
                if msg.get("type") != "kdeconnect.identity":
                    continue
                dev = self._upsert(msg.get("body") or {})
            except (OSError, ValueError, AttributeError):
                continue
            if dev and not dev.link and time.time() - dev.last_poke > 5:
                dev.last_poke = time.time()
                self._send_udp(self.identity(), ip)    # makes the phone connect to our TCP port
            self.dirty = True

    def _upsert(self, body, force=False):
        did = body.get("deviceId")
        if not isinstance(did, str) or not ID_RE.fullmatch(did) or did == self.id:
            return None
        with self.lock:
            dev = self.devices.get(did)
            if dev is None:
                dev = self.devices[did] = Device(did)
            dev.name = clean(body.get("deviceName") or dev.name)[:40]
            dev.type = clean(body.get("deviceType") or dev.type)[:16]
            try:
                dev.proto = int(body.get("protocolVersion", dev.proto))
            except (TypeError, ValueError):
                pass
            dev.last_seen = time.time()
        if self.gsc and (force or time.time() - getattr(dev, "_sync", 0) > 3):
            dev._sync = time.time()
            self.sync_from_store(dev)
        return dev

    def _accept_loop(self):
        while not self.stop:
            try:
                conn, addr = self.tcp.accept()
            except OSError:
                return
            threading.Thread(target=self._handle, args=(conn, addr[0]), daemon=True).start()

    def _handle(self, conn, ip):
        dev = link = None
        try:
            conn.settimeout(10)
            conn.setsockopt(socket.SOL_SOCKET, socket.SO_KEEPALIVE, 1)
            for opt, val in (("TCP_KEEPIDLE", 15), ("TCP_KEEPINTVL", 5), ("TCP_KEEPCNT", 3)):
                if hasattr(socket, opt):
                    conn.setsockopt(socket.IPPROTO_TCP, getattr(socket, opt), val)
            line = b""
            while not line.endswith(b"\n"):          # plaintext identity, byte-wise so TLS bytes stay untouched
                ch = conn.recv(1)
                if not ch or len(line) > 16384:
                    raise ConnectionError("bad identity")
                line += ch
            msg = json.loads(line)
            if msg.get("type") != "kdeconnect.identity":
                raise ConnectionError("not an identity packet")
            dev = self._upsert(msg.get("body") or {}, force=True)
            if dev is None:
                raise ConnectionError("invalid device id")
            tls = self.cctx.wrap_socket(conn)         # we accepted the TCP -> we are the TLS *client*
            der = tls.getpeercert(True)
            if dev.paired and dev.cert != der:
                self.log(f"{dev.name}: certificate differs from the paired one - refused "
                         f"(reinstalled the app? select it and press x, then pair again)", "red")
                tls.close()
                return
            tls.settimeout(None)
            link = Link(tls)
            with self.lock:
                old, dev.link, dev.peer_cert, dev.ip, dev.warned = dev.link, link, der, ip, False
            if old:
                old.close()
            link.send(self.identity())                # protocol v8: identity again, inside TLS
            self.log(f"{dev.name} connected ({ip})", "green")
            if dev.paired:
                self.on_ready(dev)
            while True:
                raw = link.read()
                if raw is None:
                    break
                if not raw.strip():
                    continue
                try:
                    p = json.loads(raw)
                    self.on_packet(dev, p)
                except ValueError:
                    continue
        except (OSError, ConnectionError, ValueError) as e:
            if dev is None or link is None:
                self.log(f"connection from {ip} failed: {e}", "red")
        finally:
            if link:
                link.close()
                with self.lock:
                    if dev.link is link:
                        dev.link, dev.pair_state, dev.battery = None, None, None
                self.log(f"{dev.name} disconnected")
            else:
                try:
                    conn.close()
                except OSError:
                    pass

    def send(self, dev, data):
        l = dev.link
        if not l:
            self.log(f"{dev.name} is offline", "amber")
            return False
        try:
            l.send(data)
            return True
        except OSError as e:
            self.log(f"send to {dev.name} failed: {e}", "red")
            l.close()
            return False

    def on_ready(self, dev):
        self.send(dev, pkt("kdeconnect.battery.request", {"request": True}))
        self.send(dev, pkt("kdeconnect.notification.request", {"request": True}))
        if self.remote_on and self.inject and self.inject.ok:
            self.send(dev, pkt("kdeconnect.mousepad.keyboardstate", {"state": True}))
        if self.clip_sync and self.clip_ts and self.last_clip:
            self.send(dev, pkt("kdeconnect.clipboard.connect",
                               {"content": self.last_clip, "timestamp": self.clip_ts}))

    # -- pairing
    def vkey(self, dev):
        ck = (dev.peer_cert, dev.pair_ts, dev.proto)
        if getattr(dev, "_vk", (None, ""))[0] == ck:
            return dev._vk[1]
        try:
            a, b = sorted([spki(self.cert_der), spki(dev.peer_cert)])
            h = hashlib.sha256(a + b)
            if dev.proto >= 8 and dev.pair_ts:
                h.update(str(dev.pair_ts).encode())
            dev._vk = (ck, h.hexdigest()[:8].upper())
            return dev._vk[1]
        except Exception:
            return "?"

    def request_pair(self, dev):
        if dev.paired or not dev.link:
            return self.log("need a connected, unpaired device", "amber")
        dev.pair_state, dev.pair_ts = "out", int(time.time())
        self.send(dev, pkt("kdeconnect.pair", {"pair": True, "timestamp": dev.pair_ts}))
        self.log(f"pair request sent to {dev.name}, key {self.vkey(dev)} - accept on the phone", "amber")

        def timeout():
            time.sleep(30)
            if dev.pair_state == "out":
                dev.pair_state = None
                self.log(f"pairing with {dev.name} timed out", "red")
        threading.Thread(target=timeout, daemon=True).start()

    def accept_pair(self, dev):
        if dev.pair_state == "in":
            self.send(dev, pkt("kdeconnect.pair", {"pair": True, "timestamp": int(time.time())}))
            self._finish_pair(dev)

    def reject_pair(self, dev):
        if dev.pair_state == "in":
            self.send(dev, pkt("kdeconnect.pair", {"pair": False}))
            dev.pair_state = None
            self.log(f"rejected pairing with {dev.name}")

    def unpair(self, dev):
        if dev.link:
            self.send(dev, pkt("kdeconnect.pair", {"pair": False}))
        dev.paired, dev.cert, dev.pair_state, dev.notifs = False, None, None, {}
        self.save_devices(dev)
        self.log(f"unpaired {dev.name}")

    def _finish_pair(self, dev):
        dev.paired, dev.cert, dev.pair_state = True, dev.peer_cert, None
        self.save_devices(dev)
        self.log(f"paired with {dev.name}", "green")
        self.on_ready(dev)

    def _pair(self, dev, b):
        if b.get("pair"):
            if dev.pair_state == "out":
                self._finish_pair(dev)
            elif dev.paired:                              # they re-pair; cert is pinned, so just accept
                self.send(dev, pkt("kdeconnect.pair", {"pair": True, "timestamp": int(time.time())}))
            else:
                dev.pair_state = "in"
                try:
                    dev.pair_ts = int(b.get("timestamp", 0))
                except (TypeError, ValueError):
                    dev.pair_ts = 0
                self.log(f"{dev.name} wants to pair - key {self.vkey(dev)} - press y / n", "amber")
                self.notify("Pair request", f"{dev.name} wants to pair (key {self.vkey(dev)}). Open kdc.")
        else:
            if dev.paired or dev.pair_state:
                self.log(f"{dev.name} unpaired / declined")
            dev.paired, dev.cert, dev.pair_state = False, None, None
            self.save_devices(dev)

    # -- packets
    def on_packet(self, dev, p):
        t, b = p.get("type", ""), p.get("body") or {}
        if not isinstance(b, dict):
            return
        if t == "kdeconnect.identity":
            self._upsert(b)
        elif t == "kdeconnect.pair":
            self._pair(dev, b)
        elif not dev.paired:
            if not dev.warned and not self.gsc:                            # tell a phone that thinks we're paired
                dev.warned = True
                self.send(dev, pkt("kdeconnect.pair", {"pair": False}))
        else:
            h = {"kdeconnect.ping": self._ping, "kdeconnect.battery": self._battery,
                 "kdeconnect.notification": self._notification, "kdeconnect.clipboard": self._clipboard,
                 "kdeconnect.clipboard.connect": self._clipboard_connect,
                 "kdeconnect.share.request": self._share, "kdeconnect.telephony": self._telephony,
                 "kdeconnect.mousepad.request": self._mousepad}.get(t)
            if h:
                h(dev, b, p)
        self.dirty = True

    def _ping(self, dev, b, p):
        msg = clean(b.get("message", "ping!"))
        self.log(f"ping from {dev.name}: {msg}")
        self.notify(dev.name, msg)

    def _battery(self, dev, b, p):
        try:
            dev.battery = (int(b.get("currentCharge", -1)), bool(b.get("isCharging")))
        except (TypeError, ValueError):
            pass

    def _notification(self, dev, b, p):
        nid = str(b.get("id", ""))
        if b.get("isCancel"):
            dev.notifs.pop(nid, None)
            return
        n = {"app": clean(b.get("appName", "")), "title": clean(b.get("title", "")),
             "text": clean(b.get("text", b.get("ticker", ""))), "clearable": bool(b.get("isClearable"))}
        new = nid not in dev.notifs
        dev.notifs[nid] = n
        if new and not b.get("silent") and (n["title"] or n["text"]):
            self.notify(f"{n['app']}: {n['title']}" if n["app"] else n["title"], n["text"])

    # -- clipboard sync
    def _apply_remote_clip(self, dev, c, ts=None):
        self.last_clip = c                      # remember it first, so the watcher never echoes it back
        self.clip_ts = int(ts) if ts else int(time.time() * 1000)
        ok = clip_set(c)
        self.last_clip_event = ("received", time.time(), len(c), dev.name)
        self.log(f"clipboard from {dev.name} ({len(c)} chars)" + ("" if ok else " - no clipboard tool found"),
                 "blue" if ok else "amber")

    def _clipboard(self, dev, b, p):
        c = b.get("content")
        if isinstance(c, str) and self.clip_sync and len(c) <= MAX_CLIP:
            self._apply_remote_clip(dev, c)

    def _clipboard_connect(self, dev, b, p):
        c, ts = b.get("content"), b.get("timestamp", 0)
        if (isinstance(c, str) and self.clip_sync and len(c) <= MAX_CLIP
                and isinstance(ts, (int, float)) and not isinstance(ts, bool)
                and ts > self.clip_ts and c != self.last_clip):
            self._apply_remote_clip(dev, c, ts)

    def _clip_loop(self):
        """Watches the local clipboard and pushes every change to the connected paired devices."""
        self.last_clip = clip_get()
        warned = False
        while not self.stop:
            time.sleep(0.8)
            if not self.clip_sync:
                continue
            c = clip_get()
            if c is None:
                if not warned:
                    warned = True
                    self.log("clipboard sync needs xclip, xsel or wl-clipboard", "amber")
                continue
            if c == self.last_clip:
                continue
            self.last_clip = c
            if not c.strip() or "\x00" in c or len(c) > MAX_CLIP:
                continue
            self.clip_ts = int(time.time() * 1000)
            sent = [d for d in self.targets() if self.send(d, pkt("kdeconnect.clipboard", {"content": c}))]
            if sent:
                names = ", ".join(d.name for d in sent)
                self.last_clip_event = ("sent", time.time(), len(c), names)
                self.log(f"clipboard sent to {names} ({len(c)} chars)", "blue")

    def set_clip_sync(self, on):
        self.clip_sync = on
        if on:
            self.last_clip = clip_get()         # enabling must not broadcast whatever is already copied
        self.save_settings()
        self.log("clipboard sync " + ("on" if on else "off"), "green" if on else "amber")

    def set_remote(self, on):
        self.remote_on = on
        self.save_settings()
        if on and not (self.inject and self.inject.ok):
            self.log("remote input is on, but unavailable: " + (self.inject.problem if self.inject else "no helper"), "amber")
        else:
            self.log("remote input " + ("on" if on else "off"), "green" if on else "amber")
        for d in self.targets():
            self.send(d, pkt("kdeconnect.mousepad.keyboardstate",
                             {"state": bool(on and self.inject and self.inject.ok)}))

    # -- remote input (phone as touchpad + keyboard)
    CLICKS = (("singleclick", 1, 1), ("doubleclick", 1, 2), ("middleclick", 2, 1), ("rightclick", 3, 1))

    def _mousepad(self, dev, b, p):
        inj = self.inject
        if not (self.remote_on and inj and inj.ok):
            if not dev.warned_input:
                dev.warned_input = True
                self.log(f"{dev.name} sent remote input, ignored ("
                         + ("switched off" if not self.remote_on else inj.problem or "no input helper") + ")", "amber")
            return
        dev.warned_input = False

        def num(k):
            try:
                return max(-3000.0, min(3000.0, float(b.get(k, 0))))
            except (TypeError, ValueError):
                return 0.0

        what = None
        mods = [m for m in ("ctrl", "alt", "shift", "super") if b.get(m)]
        sk = b.get("specialKey")
        if isinstance(sk, int) and not isinstance(sk, bool):
            inj.push(("special", sk, mods))
            what = "keyboard"
        elif isinstance(b.get("key"), str) and b["key"]:
            raw = b["key"]
            text = CTRL_RE.sub("", raw)[:64]
            if text:
                inj.push(("type", text, mods))
                what = "keyboard"
            else:                       # only control characters: some phone keyboards send delete / enter that way
                sp = {"\x08": 1, "\x7f": 13, "\t": 2, "\n": 12, "\r": 12, "\x1b": 14}.get(raw[:1])
                self.log("%s sent control key %r%s" % (dev.name, raw, "" if sp else " (ignored)"), "dim")
                if sp:
                    inj.push(("special", sp, mods))
                    what = "keyboard"
        elif b.get("scroll"):
            inj.push(("scroll", num("dx"), num("dy")))
            what = "scroll"
        elif "dx" in b or "dy" in b:
            inj.push(("move", num("dx"), num("dy")))
            what = "mouse"
        for flag, btn, count in self.CLICKS:
            if b.get(flag):
                inj.push(("click", btn, count))
                what = "click"
        if b.get("singlehold"):
            inj.push(("down", 1))
            what = "click"
        if b.get("singlerelease"):
            inj.push(("up", 1))
            what = "click"
        if what:
            self.last_input = (time.time(), what, dev.name)
            if b.get("sendAck"):
                echo = {k: v for k, v in b.items() if k != "sendAck"}
                echo["isAck"] = True
                self.send(dev, pkt("kdeconnect.mousepad.echo", echo))

    def _telephony(self, dev, b, p):
        if b.get("isCancel"):
            return
        who = clean(b.get("contactName") or b.get("phoneNumber") or "unknown")
        ev = b.get("event")
        msg = {"ringing": f"Incoming call from {who}", "missedCall": f"Missed call from {who}",
               "sms": f"SMS from {who}: {clean(b.get('messageBody', ''))}"}.get(ev)
        if msg:
            self.log(msg)
            self.notify(dev.name, msg)

    def _share(self, dev, b, p):
        if "filename" in b and isinstance(p.get("payloadTransferInfo"), dict):
            threading.Thread(target=self._recv_file, args=(dev, b, p), daemon=True).start()
        elif isinstance(b.get("text"), str):
            clip_set(b["text"])
            self.log(f"text from {dev.name} (copied): {clean(b['text'])[:200]}")
            self.notify(f"Text from {dev.name}", b["text"])
        elif isinstance(b.get("url"), str):
            self.log(f"URL from {dev.name}: {clean(b['url'])}")
            self.notify(f"Link from {dev.name}", b["url"])

    def _recv_file(self, dev, b, p):
        name = safe_name(b["filename"])
        try:
            size = int(p.get("payloadSize", -1))
            port = int(p["payloadTransferInfo"]["port"])
            self.dl_dir.mkdir(parents=True, exist_ok=True)
            dest = unique(self.dl_dir / name)
            tmp = dest.with_name(dest.name + ".part")
            tls = self.cctx.wrap_socket(socket.create_connection((dev.ip, port), timeout=15))
            if tls.getpeercert(True) != dev.cert:
                raise ssl.SSLError("payload certificate mismatch")
            tls.settimeout(30)
            done = 0
            with open(tmp, "wb") as f:
                while size < 0 or done < size:
                    chunk = tls.recv(65536 if size < 0 else min(65536, size - done))
                    if not chunk:
                        break
                    f.write(chunk)
                    done += len(chunk)
                    dev.transfer, self.dirty = (name, done, size), True
            tls.close()
            if size >= 0 and done < size:
                raise ConnectionError(f"incomplete ({done}/{size} bytes)")
            tmp.replace(dest)
            self.log(f"received {dest}", "green")
            self.notify(f"File from {dev.name}", dest.name)
        except Exception as e:
            self.log(f"receiving {name} failed: {e}", "red")
        finally:
            dev.transfer = None
            self.dirty = True

    # -- actions
    def ping(self, dev):
        if self.send(dev, pkt("kdeconnect.ping", {})):
            self.log(f"pinged {dev.name}")

    def find(self, dev):
        if self.send(dev, pkt("kdeconnect.findmyphone.request", {})):
            self.log(f"find-my-phone sent to {dev.name} (send again to stop)")

    def send_text(self, dev, text):
        if text and self.send(dev, pkt("kdeconnect.share.request", {"text": text})):
            self.log(f"text sent to {dev.name}")

    def send_clipboard(self, dev):
        c = clip_get()
        if c is None:
            return self.log("no clipboard tool (install xclip or wl-clipboard)", "amber")
        if self.send(dev, pkt("kdeconnect.clipboard", {"content": c})):
            self.last_clip_event = ("sent", time.time(), len(c), dev.name)
            self.log(f"clipboard sent to {dev.name} ({len(c)} chars)")

    def refresh(self, dev=None):
        self.broadcast()
        for d in ([dev] if dev else self.snapshot()):
            if d.link and d.paired:
                self.on_ready(d)

    def dismiss(self, dev, nid):
        dev.notifs.pop(nid, None)
        self.send(dev, pkt("kdeconnect.notification.request", {"cancel": nid}))

    def send_files(self, dev, paths):
        """Sends several files one after the other."""
        for i, p in enumerate(paths, 1):
            if len(paths) > 1:
                self.log("file %d of %d..." % (i, len(paths)))
            self.send_file(dev, p)
            if not (dev.link and dev.paired):
                break

    def send_file(self, dev, path):
        srv = None
        try:
            path = Path(os.path.expanduser(norm_path(path)))
            if not path.is_file():
                return self.log(f"not a file: {path}", "red")
            if not (dev.link and dev.paired):
                return self.log(f"{dev.name} must be connected and paired", "amber")
            size = path.stat().st_size
            srv = socket.socket()
            srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            for port in range(1739, 1765):
                try:
                    srv.bind(("", port))
                    break
                except OSError:
                    continue
            else:
                return self.log("no free payload port (1739-1764)", "red")
            srv.listen(1)
            srv.settimeout(60)
            self.send(dev, pkt("kdeconnect.share.request",
                               {"filename": path.name, "open": False, "numberOfFiles": 1,
                                "totalPayloadSize": size, "lastModified": int(path.stat().st_mtime * 1000)},
                               payloadSize=size, payloadTransferInfo={"port": port}))
            self.log(f"offering {path.name} to {dev.name}...")
            while True:
                conn, addr = srv.accept()
                if addr[0] == dev.ip:
                    break
                conn.close()
            ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)    # sender = TLS server; peer cert must be the paired one
            ctx.load_cert_chain(CERT_FILE, KEY_FILE)
            ctx.verify_mode = ssl.CERT_REQUIRED
            ctx.verify_flags &= ~ssl.VERIFY_X509_STRICT
            ctx.load_verify_locations(cadata=ssl.DER_cert_to_PEM_cert(dev.cert))
            tls = ctx.wrap_socket(conn, server_side=True)
            done = 0
            with open(path, "rb") as f:
                while True:
                    chunk = f.read(65536)
                    if not chunk:
                        break
                    tls.sendall(chunk)
                    done += len(chunk)
                    dev.transfer, self.dirty = (path.name, done, size), True
            tls.close()
            self.log(f"sent {path.name} ({size} bytes)", "green")
        except Exception as e:
            self.log(f"sending failed: {e}", "red")
        finally:
            dev.transfer, self.dirty = None, True
            if srv:
                srv.close()


# ---------------------------------------------------------------------------
#  the UI - modelled on the KDE Connect GUI: sidebar + device page
# ---------------------------------------------------------------------------

USE_ICONS = True
SPINNER = "⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏"
ICONS = {"phone": "\uf10b", "tablet": "\uf10a", "laptop": "\uf109", "desktop": "\uf108",
         "tv": "\uf26c", "bell": "\uf0f3", "kde": "\uf10b", "log": "\uf0ae",
         "ping": "\uf1eb", "find": "\uf002", "file": "\uf1d8", "text": "\uf27a",
         "clip": "\uf0ea", "pair": "\uf0c1", "ok": "\uf00c", "no": "\uf00d",
         "mouse": "\uf245", "keys": "\uf11c", "bolt": "\uf0e7", "unlink": "\uf127"}
FALLBACK = {"ping": "~", "find": "?", "file": "▤", "text": "✎", "clip": "▣", "pair": "⚭",
            "ok": "✓", "no": "✕", "mouse": "◉", "keys": "⌨", "bolt": "ϟ", "unlink": "✕"}
KIND_LABEL = {"phone": "Phone", "tablet": "Tablet", "laptop": "Laptop",
              "desktop": "Desktop", "tv": "Display"}


def ic(name):
    return ICONS[name] if USE_ICONS else FALLBACK.get(name, "•")


# name -> (fg256, bg256, bold, fg8, bg8)      palette follows Breeze Dark
STYLES = {
    "none":     (-1, -1, False, -1, -1),
    "title":    (75, -1, True, 4, -1),
    "accent":   (74, -1, True, 4, -1),
    "dim":      (244, -1, False, 7, -1),
    "faint":    (240, -1, False, 7, -1),
    "text":     (252, -1, False, 7, -1),
    "bold":     (255, -1, True, 7, -1),
    "green":    (114, -1, True, 2, -1),
    "blue":     (75, -1, True, 4, -1),
    "amber":    (221, -1, True, 3, -1),
    "red":      (203, -1, True, 1, -1),
    "pink":     (175, -1, False, 5, -1),
    "pill_on":  (16, 114, True, 0, 2),
    "pill_off": (16, 203, True, 0, 1),
    "pill_scan": (16, 221, True, 0, 3),
    "pill_busy": (16, 74, True, 0, 4),
    "pill_dim": (252, 239, True, 7, 0),
    "sect_c":   (114, -1, True, 2, -1),
    "sect_p":   (110, -1, True, 4, -1),
    "sect_n":   (221, -1, True, 3, -1),
    "rule":     (238, -1, False, 7, -1),
    "tile":     (253, 238, True, 7, 0),
    "tile_ic":  (74, 238, True, 4, 0),
    "tile_grn": (114, 238, True, 2, 0),
    "tile_red": (203, 238, True, 1, 0),
    "tile_k":   (244, 238, False, 7, 0),
    "tile_off": (240, 236, False, 7, 0),
    "foot":     (244, 236, False, 7, 0),
    "foot_k":   (74, 236, True, 4, 0),
    "prompt":   (16, 221, True, 0, 3),
}


def cwidth(ch):
    if unicodedata.combining(ch):
        return 0
    return 2 if unicodedata.east_asian_width(ch) in ("W", "F") else 1


def swidth(s):
    return sum(cwidth(c) for c in s)


def clip(s, width):
    out, w = [], 0
    for c in s:
        cw = cwidth(c)
        if w + cw > width:
            break
        out.append(c)
        w += cw
    return "".join(out)


def fit(s, width):
    if width <= 0:
        return ""
    return s if swidth(s) <= width else clip(s, width - 1) + "…"


def center(s, width):
    s = fit(s, width)
    pad = width - swidth(s)
    return " " * (pad // 2) + s + " " * (pad - pad // 2)


def complete_path(path):
    p = os.path.expanduser(path)
    m = sorted(glob.glob(glob.escape(p) + "*"))
    if not m:
        return path
    pre = os.path.commonprefix(m)
    if len(m) == 1 and os.path.isdir(m[0]):
        pre += "/"
    return pre


def kind_of(d):
    return d.type if d.type in KIND_LABEL else "phone"


KEYS = {"j": "down", curses.KEY_DOWN: "down", "k": "up", curses.KEY_UP: "up",
        curses.KEY_HOME: "first", curses.KEY_END: "last", "\t": "focus", "l": "log", "r": "refresh",
        "a": "add", "C": "sync", "i": "remote", "y": "accept", "n": "reject", "x": "unpair",
        "d": "dismiss", "D": "dismiss_all", "p": "ping", "f": "find", "c": "clip_send",
        "s": "file", "t": "text", "\n": "enter", "\r": "enter", curses.KEY_ENTER: "enter",
        "q": "quit", "Q": "quit", "\x03": "quit", "\x1b": "quit"}
NEEDS_PAIRED = {"ping", "find", "clip_send", "file", "text"}
WHEEL_UP = getattr(curses, "BUTTON4_PRESSED", 0)
WHEEL_DOWN = getattr(curses, "BUTTON5_PRESSED", 0)


class UI:
    def __init__(self, scr, app, mouse=True):
        self.scr, self.app, self.mouse = scr, app, mouse
        self.sel, self.sel_idx, self.top = None, 0, 0
        self.focus, self.nsel, self.ntop = 0, 0, 0     # focus 0 = devices, 1 = notifications
        self.show_log = False
        self.asking = ""
        self.pstate = None            # (label, text, cursor position) while a prompt is open
        self.pk = None                # file browser state while it is open
        self.last_dir = str(Path.home())
        self.styles, self.frame, self.hits = {}, 0, []
        self.init_colors()

    # ----- colours ------------------------------------------------------------
    def init_colors(self):
        curses.start_color()
        try:
            curses.use_default_colors()
        except curses.error:
            pass
        rich = curses.COLORS >= 256
        n = 1
        for name, st in STYLES.items():
            fg, bg = (st[0], st[1]) if rich else (st[3], st[4])
            for variant in ("", "+"):
                use_bg, extra = bg, 0
                if variant:
                    if rich:
                        use_bg = 238 if bg == -1 else bg
                    else:
                        extra = curses.A_REVERSE
                try:
                    curses.init_pair(n, fg, use_bg)
                except curses.error:
                    curses.init_pair(n, -1, -1)
                attr = curses.color_pair(n) | extra
                if st[2]:
                    attr |= curses.A_BOLD
                self.styles[name + variant] = attr
                n += 1

    def put(self, y, x, text, style="none", maxx=None):
        h, w = self.scr.getmaxyx()
        limit = min(maxx if maxx is not None else w, w)
        if y < 0 or y >= h or x >= limit:
            return x
        text = clip(text, limit - x)
        try:
            self.scr.addstr(y, x, text, self.styles.get(style, 0))
        except curses.error:
            pass
        return x + swidth(text)

    def row(self, y, x, segs, maxx):
        for text, style in segs:
            x = self.put(y, x, text, style, maxx=maxx)
        return x

    def hit(self, y0, y1, x0, x1, act):
        self.hits.append((y0, y1, x0, x1, act))

    # ----- model ----------------------------------------------------------------
    def groups(self):
        devs = self.app.snapshot()
        conn = sorted((d for d in devs if d.link), key=lambda d: d.name.lower())
        paired = sorted((d for d in devs if d.paired and not d.link), key=lambda d: d.name.lower())
        near = sorted((d for d in devs if not d.paired and not d.link), key=lambda d: -d.last_seen)
        return conn, paired, near

    def flat(self):
        c, p, n = self.groups()
        return c + p + n

    def current(self):
        flat = self.flat()
        if not flat:
            return None
        for i, d in enumerate(flat):
            if d.id == self.sel:
                self.sel_idx = i
                return d
        self.sel_idx = max(0, min(self.sel_idx, len(flat) - 1))
        self.sel = flat[self.sel_idx].id
        return flat[self.sel_idx]

    def move(self, delta):
        flat = self.flat()
        if not flat:
            return
        self.current()
        i = max(0, min(self.sel_idx + delta, len(flat) - 1))
        if flat[i].id != self.sel:
            self.focus, self.nsel, self.ntop = 0, 0, 0
        self.sel, self.sel_idx = flat[i].id, i

    def notif_items(self, d):
        return list(d.notifs.items())[::-1] if d else []

    @staticmethod
    def dev_status(d):
        if d.pair_state == "in":
            return "Pair request", "amber"
        if d.pair_state == "out":
            return "Pairing…", "amber"
        if d.link and d.paired:
            extra = ""
            if d.battery:
                extra = " · %d%%%s" % (d.battery[0], " ⚡" if d.battery[1] else "")
            return "Connected" + extra, "green"
        if d.link:
            return "Available · not paired", "dim"
        if d.paired:
            return "Paired · offline", "faint"
        return "Nearby", "faint"

    # ----- small widgets ----------------------------------------------------------
    @staticmethod
    def battery_bar(pct, width=5):
        filled = max(0, min(width, int(round(pct * width / 100.0))))
        style = "green" if pct > 50 else "amber" if pct > 20 else "red"
        return [("▰" * filled, style), ("▱" * (width - filled), "faint"), (" %3d%%" % pct, "text")]

    @staticmethod
    def progress_bar(done, total, width=12):
        frac = 0 if total <= 0 else max(0.0, min(1.0, done / total))
        n = int(round(frac * width))
        return [("▰" * n, "blue"), ("▱" * (width - n), "faint"),
                (" %3d%%" % int(frac * 100) if total > 0 else " %d KB" % (done // 1024), "text")]

    def section(self, y, x, w, title):
        x2 = self.put(y, x, title, "sect_p")
        self.put(y, x2 + 1, "─" * max(0, w - (x2 - x) - 1), "rule", maxx=x + w)
        return y + 1

    # ----- drawing: sidebar -------------------------------------------------------
    def build_rows(self):
        conn, paired, near = self.groups()
        rows = []
        for title, items, style in (("CONNECTED", conn, "sect_c"), ("PAIRED", paired, "sect_p"),
                                    ("NEARBY", near, "sect_n")):
            if not items:
                continue
            if rows:
                rows.append(("gap",))
            rows.append(("hdr", title, len(items), style))
            for d in items:
                rows += [("dev", d, 0), ("dev", d, 1)]
        return rows

    def draw_sidebar(self, sw, h):
        flat = self.flat()
        conn_n = sum(1 for d in flat if d.link)
        spin = SPINNER[self.frame % len(SPINNER)]
        self.put(1, 2, (ic("kde") + "  " if USE_ICONS else "") + "KDE Connect", "title", maxx=sw)
        if conn_n:
            self.put(2, 2, "● %d connected" % conn_n, "green", maxx=sw)
        else:
            self.put(2, 2, "%s searching…" % spin, "amber", maxx=sw)
        self.put(3, 1, "─" * (sw - 2), "rule")
        rows = self.build_rows()
        top, height = 4, h - 3 - 4
        cur = self.current()
        if not rows:
            self.put(top + 1, 2, "Looking for devices…", "dim", maxx=sw)
            self.put(top + 2, 2, "Open KDE Connect on", "faint", maxx=sw)
            self.put(top + 3, 2, "the phone (same Wi-Fi)", "faint", maxx=sw)
            self.put(top + 4, 2, "or press a to add it", "faint", maxx=sw)
            return
        sel_row = next((i for i, r in enumerate(rows) if r[0] == "dev" and cur and r[1].id == cur.id), 0)
        if sel_row < self.top:
            self.top = max(0, sel_row - 1)
        if sel_row + 1 >= self.top + height:
            self.top = sel_row + 2 - height
        self.top = max(0, min(self.top, max(len(rows) - height, 0)))
        for i in range(height):
            j = self.top + i
            if j >= len(rows):
                break
            r, y = rows[j], top + i
            if r[0] == "hdr":
                x = self.put(y, 2, "● " if r[3] == "sect_c" else "○ ", r[3])
                x = self.put(y, x, r[1], r[3])
                self.put(y, x + 1, "%d" % r[2], "dim")
            elif r[0] == "dev":
                d, part = r[1], r[2]
                sel = bool(cur and d.id == cur.id)
                suf = "+" if sel else ""
                if sel:
                    self.put(y, 0, " " * sw, "none+")
                bar = ("▌", "accent" + suf) if sel else (" ", "none")
                if part == 0:
                    color = "green" if d.link else "blue" if d.paired else "dim"
                    icon = ic(kind_of(d)) if USE_ICONS else "•"
                    badge = ""
                    if d.notifs:
                        badge = " %s%d" % (ic("bell") if USE_ICONS else "!", len(d.notifs))
                    nm = fit(d.name, sw - 7 - swidth(badge))
                    self.row(y, 0, [bar, (" %s  " % icon, color + suf), (nm, ("bold" if d.link else "text") + suf),
                                    (badge, "blue" + suf)], sw)
                else:
                    text, st = self.dev_status(d)
                    self.row(y, 0, [bar, ("     ", "none" + suf), (fit(text, sw - 7), st + suf)], sw)
                self.hit(y, y, 0, sw - 1, "select:" + d.id)

    # ----- drawing: device page ---------------------------------------------------
    def tiles_for(self, d):
        """-> (tiles, enabled).  tile = (icon, label, key, action, icon style)"""
        if d.pair_state == "in":
            return [("ok", "Accept", "y", "accept", "tile_grn"), ("no", "Reject", "n", "reject", "tile_red")], True
        if d.pair_state == "out":
            return [], False
        if d.link and not d.paired:
            return [("pair", "Request pairing", "Enter", "pair", "tile_ic")], True
        if d.paired:
            return [("ping", "Ping", "p", "ping", "tile_ic"), ("find", "Find phone", "f", "find", "tile_ic"),
                    ("file", "Send file", "s", "file", "tile_ic"), ("text", "Send text", "t", "text", "tile_ic"),
                    ("clip", "Clipboard", "c", "clip_send", "tile_ic")], bool(d.link)
        return [], False

    def draw_tiles(self, y, x, w, d, th):
        tiles, en = self.tiles_for(d)
        n = len(tiles)
        if not n:
            return y
        gap = 1
        tw = min(26, w) if n == 1 else min(18, (w - gap * (n - 1)) // n)
        for i, (icon, label, key, act, ist) in enumerate(tiles):
            tx = x + i * (tw + gap)
            base, ics, kst = ("tile", ist, "tile_k") if en else ("tile_off", "tile_off", "tile_off")
            if th >= 3:
                self.put(y, tx, center(ic(icon) if USE_ICONS else "", tw), ics)
                self.put(y + 1, tx, center(label, tw), base)
                self.put(y + 2, tx, center("[%s]" % key, tw), kst)
            else:
                self.put(y, tx, center("%s %s" % (ic(icon), label) if USE_ICONS else "%s [%s]" % (label, key), tw), base)
            if en:
                self.hit(y, y + th - 1, tx, tx + tw - 1, act)
        return y + th

    def clip_status(self):
        a = self.app
        if not a.clip_sync:
            return "off - the clipboard stays on this computer", "faint"
        ev = a.last_clip_event
        if ev:
            way, ts, n, name = ev
            return "%s %s · %s · %d chars" % ("↑ sent to" if way == "sent" else "↓ received from",
                                              name, ago(ts), n), "text"
        return "watching the clipboard - copy something to sync it", "dim"

    def remote_status(self):
        a = self.app
        if not (a.inject and a.inject.ok):
            return a.inject.problem or "needs wlrctl + wtype, ydotool or xdotool", "red"
        if not a.remote_on:
            return "off - input from the phone is ignored", "faint"
        if a.last_input:
            ts, what, name = a.last_input
            return "%s from %s · %s" % (what, name, ago(ts)), "text"
        return ("ready via %s - open 'Remote input' in the phone app" % a.inject.backend
                + ("  (%s)" % a.inject.hint if a.inject.hint else "")), "dim"

    def toggle(self, y, x, w, on, label, desc, key, act, status, st, two):
        sw_segs = [("──", "green"), ("●", "green")] if on else [("●", "faint"), ("──", "faint")]
        if two:
            self.row(y, x, sw_segs + [("  ", "none"), (label, "bold"), ("   " + desc, "dim")], x + w - 4)
            self.put(y + 1, x + 6, fit(status, w - 8), st)
            rows = 2
        else:
            self.row(y, x, sw_segs + [("  ", "none"), (label, "bold"), ("   " + status, st)], x + w - 4)
            rows = 1
        self.put(y, x + w - 2, key, "accent")
        self.hit(y, y + rows - 1, x, x + w - 1, act)
        return y + rows

    def draw_main(self, mx, mw, h):
        a = self.app
        d = self.current()
        last = h - 3                                   # last usable row
        if not d:
            self.put(h // 2 - 2, mx, center(ic("kde") if USE_ICONS else "KDE", mw), "faint")
            self.put(h // 2 - 1, mx, center("No device selected", mw), "dim")
            y = self.draw_plugins(h // 2 + 1, mx, mw, last, False)
            return
        kind = kind_of(d)
        # header: name + state pill
        pill, pst = {"in": (" PAIR REQUEST ", "pill_scan"), "out": (" PAIRING ", "pill_busy")}.get(
            d.pair_state, (" CONNECTED ", "pill_on") if d.link and d.paired
            else (" NOT PAIRED ", "pill_busy") if d.link
            else (" OFFLINE ", "pill_dim") if d.paired else (" NEARBY ", "pill_dim"))
        x = self.put(1, mx, (ic(kind) + "  ") if USE_ICONS else "", "accent")
        self.put(1, x, fit(d.name, mw - swidth(pill) - 6), "bold")
        self.put(1, mx + mw - swidth(pill), pill, pst)
        sub = [KIND_LABEL[kind]]
        if d.ip:
            sub.append(d.ip)
        sub.append("protocol %d" % d.proto)
        self.put(2, mx, "  ·  ".join(sub), "dim", maxx=mx + mw)
        self.put(3, mx, "─" * mw, "rule")
        # battery + unpair
        if d.battery is not None and d.link:
            segs = [("Battery  ", "dim")] + self.battery_bar(d.battery[0], 16)
            if d.battery[1]:
                segs.append(("  %s charging" % ic("bolt"), "green"))
        else:
            segs = [("Battery  ", "dim"), ("—", "faint")]
        self.row(4, mx, segs, mx + mw)
        if d.paired:
            label = "%s Unpair  x" % ic("unlink")
            self.put(4, mx + mw - swidth(label), label, "red")
            self.hit(4, 4, mx + mw - swidth(label), mx + mw - 1, "unpair")
        # status line
        if d.transfer:
            n, done, tot = d.transfer
            self.row(5, mx, [("Transfer  ", "dim"), (fit(n, 26) + "  ", "text")] + self.progress_bar(done, tot, 16), mx + mw)
        elif d.pair_state == "in":
            self.put(5, mx, "Pairing key %s - accept only if it matches the phone" % a.vkey(d), "amber", maxx=mx + mw)
        elif d.pair_state == "out":
            self.put(5, mx, "Accept on the phone · key %s" % a.vkey(d), "blue", maxx=mx + mw)
        elif d.link and not d.paired:
            self.put(5, mx, "Pair this device to unlock actions and plugins", "dim", maxx=mx + mw)
        elif not d.link:
            self.put(5, mx, "Offline - open KDE Connect on the device, same Wi-Fi", "faint", maxx=mx + mw)
        y = 7
        tall = h >= 26
        tiles, _ = self.tiles_for(d)
        if tiles:
            y = self.section(y, mx, mw, "ACTIONS")
            y = self.draw_tiles(y, mx, mw, d, 3 if tall else 1) + 1
        if d.paired:
            y = self.draw_plugins(y, mx, mw, last, tall and h >= 30)
        rest = last - y + 1
        if rest >= 3:
            if self.show_log:
                self.draw_log(mx, y, mw, rest)
            elif d.paired:
                self.draw_notifs(mx, y, mw, rest)

    def draw_plugins(self, y, x, w, last, two):
        a = self.app
        y = self.section(y, x, w, "PLUGINS")
        st, sst = self.clip_status()
        y = self.toggle(y, x, w, a.clip_sync, "Clipboard sync", "share the clipboard both ways, automatically",
                        "C", "sync", st, sst, two)
        st, sst = self.remote_status()
        y = self.toggle(y, x, w, a.remote_on, "Remote input", "use the phone as touchpad and keyboard",
                        "i", "remote", st, sst, two)
        return y + 1

    def draw_notifs(self, x0, top, inner, height):
        d = self.current()
        items = self.notif_items(d)
        x = self.put(top, x0, (ic("bell") + "  " if USE_ICONS else "") + "NOTIFICATIONS", "sect_p")
        x = self.put(top, x + 1, "%d" % len(items), "dim")
        self.put(top, x + 1, "─" * max(0, x0 + inner - x - 1), "rule", maxx=x0 + inner)
        if not items:
            return self.put(top + 1, x0 + 2, "all clear" if d.link else "device offline", "faint")
        rows = height - 1
        self.nsel = max(0, min(self.nsel, len(items) - 1))
        if self.nsel < self.ntop:
            self.ntop = self.nsel
        if self.nsel >= self.ntop + rows:
            self.ntop = self.nsel - rows + 1
        self.ntop = max(0, min(self.ntop, max(len(items) - rows, 0)))
        for i in range(rows):
            j = self.ntop + i
            if j >= len(items):
                break
            n = items[j][1]
            sel = self.focus == 1 and j == self.nsel
            suf, y = ("+" if sel else ""), top + 1 + i
            if sel:
                self.put(y, x0, " " * inner, "none+")
            segs = [("▌" if sel else " ", "accent" + suf if sel else "none"), (" ", "none" + suf)]
            if n["app"]:
                segs.append((n["app"] + "  ", "blue" + suf))
            segs.append((n["title"], "bold" + suf))
            if n["text"]:
                segs.append(("  " + n["text"], "dim" + suf))
            self.row(y, x0, segs, x0 + inner)
            self.hit(y, y, x0, x0 + inner - 1, "notif:%d" % j)

    def draw_log(self, x0, top, inner, height):
        x = self.put(top, x0, (ic("log") + "  " if USE_ICONS else "") + "LOG", "sect_p")
        self.put(top, x + 1, "─" * max(0, x0 + inner - x - 1), "rule", maxx=x0 + inner)
        for i, (ts, msg, kind) in enumerate(list(self.app.logs)[-(height - 1):]):
            self.row(top + 1 + i, x0 + 2, [(time.strftime("%H:%M:%S  ", time.localtime(ts)), "faint"),
                                           (msg, kind if kind != "dim" else "text")], x0 + inner)

    # ----- drawing: frame ------------------------------------------------------------
    def draw(self):
        a = self.app
        h, w = self.scr.getmaxyx()
        self.frame += 1
        self.hits = []
        self.scr.erase()
        if h < 16 or w < 60:
            self.put(0, 0, "terminal too small (min 60x16)")
            self.scr.refresh()
            return
        if self.pk:
            self.draw_picker(h, w)
            if self.pstate:
                self.draw_prompt(h, w)
            self.scr.refresh()
            return
        sw = 30 if w >= 100 else 26 if w >= 80 else 22
        mx = sw + 3
        mw = w - mx - 2
        spin = SPINNER[self.frame % len(SPINNER)]
        self.draw_sidebar(sw, h)
        for y in range(1, h - 2):
            self.put(y, sw + 1, "│", "rule")
        self.draw_main(mx, mw, h)

        # toast row + footer
        d = self.current()
        busy = next((x for x in self.flat() if x.transfer), None)
        text, kind, ts = a.toast
        if self.asking:
            self.put(h - 2, 2, "? " + self.asking, "amber", maxx=w - 2)
        elif d and d.pair_state == "in":
            self.put(h - 2, 2, "? %s wants to pair (key %s)  -  y accept · n reject" % (d.name, a.vkey(d)),
                     "amber", maxx=w - 2)
        elif busy:
            n, done, tot = busy.transfer
            x = self.put(h - 2, 2, "%s %s " % (spin, fit(n, 28)), "blue")
            self.row(h - 2, x, self.progress_bar(done, tot), w - 2)
        elif text and time.time() - ts < 12:
            self.put(h - 2, 2, text, kind, maxx=w - 2)
        try:
            self.scr.addstr(h - 1, 0, " " * (w - 1), self.styles["foot"])
        except curses.error:
            pass
        x = 1
        for key, label in self.footer_items(d):
            if x + len(key) + len(label) + 4 > w - 1:
                break
            x = self.put(h - 1, x, " %s " % key, "foot_k")
            x = self.put(h - 1, x, label + " ", "foot")
        if self.pstate:
            self.draw_prompt(h, w)
        self.scr.refresh()

    # ----- file browser -----------------------------------------------------------
    def pk_refresh(self, want=None):
        pk = self.pk
        rows = []
        try:
            ents = list(os.scandir(pk["dir"]))
        except OSError as e:
            ents = []
            self.app.log("cannot read %s: %s" % (pk["dir"], e.strerror or e), "red")
        f = pk["flt"].lower()
        for e in ents:
            if not pk["hidden"] and e.name.startswith("."):
                continue
            if f and f not in e.name.lower():
                continue
            try:
                isd = e.is_dir()
            except OSError:
                isd = False
            size = 0
            if not isd:
                try:
                    size = e.stat().st_size
                except OSError:
                    pass
            rows.append((e.name, isd, size))
        rows.sort(key=lambda r: (not r[1], r[0].lower()))
        if pk["dir"].parent != pk["dir"] and not f:
            rows.insert(0, ("..", True, 0))
        pk["rows"] = rows
        idx = next((i for i, r in enumerate(rows) if want and r[0] == want), None)
        if idx is not None:
            pk["sel"] = idx
        pk["sel"] = max(0, min(pk["sel"], len(rows) - 1))

    def pk_cd(self, path, want=None):
        pk = self.pk
        pk["dir"], pk["flt"], pk["typing"], pk["sel"], pk["top"] = path, "", False, 0, 0
        self.pk_refresh(want)
        return False

    def pk_activate(self):
        pk = self.pk
        if not pk["rows"]:
            return False
        name, isd, _ = pk["rows"][pk["sel"]]
        if name == "..":
            return self.pk_cd(pk["dir"].parent, pk["dir"].name)
        if isd:
            return self.pk_cd(pk["dir"] / name)
        return list(pk["marked"]) or [str(pk["dir"] / name)]

    def pk_key(self, k):
        """Handles one key in the file browser. -> False to go on, a list of paths to finish ([] = cancel)."""
        pk = self.pk
        n = len(pk["rows"])
        page = max(1, self.scr.getmaxyx()[0] - 8)
        if k == curses.KEY_MOUSE:
            act = self.on_mouse()
            if act == "up":
                k = curses.KEY_UP
            elif act == "down":
                k = curses.KEY_DOWN
            elif act and act.startswith("pk:"):
                i = int(act[3:])
                if i == pk["sel"]:
                    return self.pk_activate()
                pk["sel"] = i
                return False
            else:
                return False
        moves = {curses.KEY_DOWN: 1, curses.KEY_UP: -1, curses.KEY_NPAGE: page, curses.KEY_PPAGE: -page,
                 curses.KEY_HOME: -10 ** 9, curses.KEY_END: 10 ** 9}
        if k in moves:
            pk["sel"] = max(0, min(pk["sel"] + moves[k], n - 1))
            return False
        if pk["typing"]:
            if k in ("\n", "\r") or k == curses.KEY_ENTER:
                pk["typing"] = False
            elif k in ("\x1b", "\x03"):
                pk["typing"], pk["flt"] = False, ""
            elif k in ("\x7f", "\b") or k == curses.KEY_BACKSPACE:
                pk["flt"] = pk["flt"][:-1]
            elif isinstance(k, str) and k.isprintable():
                pk["flt"] += k
            else:
                return False
            pk["sel"] = 0
            self.pk_refresh()
            return False
        if k in ("\x1b", "q", "Q", "\x03"):
            if pk["flt"]:
                pk["flt"] = ""
                self.pk_refresh()
                return False
            return []
        if k in ("\n", "\r", "l", curses.KEY_RIGHT) or k == curses.KEY_ENTER:
            return self.pk_activate()
        if k in ("h", "\x7f", "\b", curses.KEY_LEFT, curses.KEY_BACKSPACE):
            if pk["flt"]:
                pk["flt"] = ""
                self.pk_refresh()
            elif pk["dir"].parent != pk["dir"]:
                self.pk_cd(pk["dir"].parent, pk["dir"].name)
            return False
        if k == "j":
            pk["sel"] = min(pk["sel"] + 1, n - 1)
        elif k == "k":
            pk["sel"] = max(pk["sel"] - 1, 0)
        elif k == " " and n:
            name, isd, _ = pk["rows"][pk["sel"]]
            if not isd:
                full = str(pk["dir"] / name)
                if full in pk["marked"]:
                    del pk["marked"][full]
                else:
                    pk["marked"][full] = None
                pk["sel"] = min(pk["sel"] + 1, n - 1)
        elif k == "a":
            files = [str(pk["dir"] / r[0]) for r in pk["rows"] if not r[1]]
            if files and all(f in pk["marked"] for f in files):
                for f in files:
                    del pk["marked"][f]
            else:
                pk["marked"].update({f: None for f in files})
        elif k == "/":
            pk["typing"] = True
        elif k == ".":
            pk["hidden"] = not pk["hidden"]
            self.pk_refresh()
        elif k == "~":
            self.pk_cd(Path.home())
        elif k == "g":
            p = self.prompt("Go to", str(pk["dir"]) + "/", path=True)
            if p and p.strip():
                target = Path(os.path.expanduser(norm_path(p)))
                if target.is_dir():
                    self.pk_cd(target.resolve())
                elif target.is_file():
                    return [str(target)]
                else:
                    self.app.log("not found: %s" % target, "red")
        return False

    def pick_files(self, title, start):
        start = Path(start)
        self.pk = {"title": title, "dir": start if start.is_dir() else Path.home(), "rows": [], "sel": 0,
                   "top": 0, "hidden": False, "flt": "", "typing": False, "marked": {}}
        self.pk_refresh()
        try:
            while True:
                self.draw()
                k = self.getkey(wait=False)
                if k is None or k == curses.KEY_RESIZE:
                    continue
                r = self.pk_key(k)
                if r is not False:
                    self.last_dir = str(self.pk["dir"])
                    return [p for p in r if os.path.isfile(p)]
        finally:
            self.pk = None

    def draw_picker(self, h, w):
        pk = self.pk
        self.put(1, 2, (ic("file") + "  " if USE_ICONS else "") + pk["title"], "title", maxx=w - 2)
        path = str(pk["dir"])
        if swidth(path) > w - 6:
            tail, tw = [], 0
            for c in reversed(path):
                if tw + cwidth(c) > w - 8:
                    break
                tail.append(c)
                tw += cwidth(c)
            path = "…" + "".join(reversed(tail))
        self.put(2, 2, path, "accent", maxx=w - 2)
        self.put(3, 1, "─" * (w - 2), "rule")
        rows, height = pk["rows"], h - 7
        if pk["sel"] < pk["top"]:
            pk["top"] = pk["sel"]
        if pk["sel"] >= pk["top"] + height:
            pk["top"] = pk["sel"] - height + 1
        pk["top"] = max(0, min(pk["top"], max(len(rows) - height, 0)))
        if not rows:
            self.put(4, 2, "(nothing matches)" if pk["flt"] else "(empty)", "faint")
        for i in range(height):
            j = pk["top"] + i
            if j >= len(rows):
                break
            name, isd, size = rows[j]
            y, sel = 4 + i, j == pk["sel"]
            suf = "+" if sel else ""
            marked = str(pk["dir"] / name) in pk["marked"]
            if sel:
                self.put(y, 0, " " * (w - 1), "none+")
            box = "   " if isd else ("[✓]" if marked else "[ ]")
            style = "green" if marked else "blue" if isd else "text"
            label = clean(name) + ("/" if isd and name != ".." else "")
            right = "" if isd else human(size)
            self.row(y, 0, [("▌" if sel else " ", "accent" + suf if sel else "none"), (" ", "none" + suf),
                            (box + " ", ("green" if marked else "faint") + suf),
                            (fit(label, w - 12 - len(right)), style + suf)], w - 1)
            self.put(y, w - 2 - len(right), right, "dim" + suf)
            self.hit(y, y, 0, w - 1, "pk:%d" % j)
        self.put(h - 3, 1, "─" * (w - 2), "rule")
        if pk["typing"] or pk["flt"]:
            self.put(h - 2, 2, "filter: %s%s" % (pk["flt"], "▏" if pk["typing"] else ""), "amber", maxx=w - 2)
        elif pk["marked"]:
            self.put(h - 2, 2, "%d file%s marked  -  Enter sends them" % (
                len(pk["marked"]), "" if len(pk["marked"]) == 1 else "s"), "green", maxx=w - 2)
        else:
            self.put(h - 2, 2, "Enter on a file sends it  ·  Space marks several" +
                     ("  ·  hidden files shown" if pk["hidden"] else ""), "dim", maxx=w - 2)
        try:
            self.scr.addstr(h - 1, 0, " " * (w - 1), self.styles["foot"])
        except curses.error:
            pass
        items = ([("Enter", "done"), ("Esc", "clear")] if pk["typing"] else
                 [("↑↓", "move"), ("Enter", "open/send"), ("←", "up"), ("Space", "mark"), ("a", "all"),
                  ("/", "filter"), (".", "hidden"), ("g", "path"), ("~", "home"), ("Esc", "cancel")])
        x = 1
        for key, label in items:
            if x + swidth(key) + swidth(label) + 4 > w - 1:
                break
            x = self.put(h - 1, x, " %s " % key, "foot_k")
            x = self.put(h - 1, x, label + " ", "foot")

    def draw_prompt(self, h, w):
        label, text, pos = self.pstate
        try:
            self.scr.addstr(h - 1, 0, " " * (w - 1), 0)
        except curses.error:
            pass
        x = self.put(h - 1, 0, " %s " % label[:w // 2], "prompt")
        shown_from = max(0, swidth(text[:pos]) - (w - x - 3))
        self.put(h - 1, x + 1, clip(text[shown_from:], w - x - 2), "none")
        try:
            self.scr.move(h - 1, min(x + 1 + swidth(text[:pos]) - shown_from, w - 1))
        except curses.error:
            pass

    def footer_items(self, d):
        items = []
        if d:
            if d.pair_state == "in":
                items += [("y", "accept"), ("n", "reject")]
            elif not d.paired and d.link:
                items.append(("Enter", "pair"))
            elif d.paired and d.link:
                items += [("p", "ping"), ("f", "find"), ("s", "file"), ("t", "text"), ("c", "clip")]
            if d.notifs:
                items.append(("Tab", "notifs"))
                if self.focus == 1:
                    items.append(("d", "dismiss"))
        items += [("C", "clip sync"), ("i", "input"), ("r", "refresh"), ("a", "add IP"), ("l", "log"), ("q", "quit")]
        return items

    # ----- input --------------------------------------------------------------------
    def getkey(self, wait=True):
        while True:
            try:
                return self.scr.get_wch()
            except KeyboardInterrupt:
                return "\x03"
            except curses.error:
                if not wait:
                    return None
                self.draw()

    def confirm(self, question):
        self.asking = question + " [y/N]"
        self.draw()
        k = self.getkey()
        self.asking = ""
        return k in ("y", "Y")

    def prompt(self, label, initial="", path=False):
        buf, pos = list(initial), len(initial)
        try:
            curses.curs_set(1)
        except curses.error:
            pass
        try:
            while True:
                text = "".join(buf)
                self.pstate = (label, text, pos)
                k = self.getkey()
                if k in ("\n", "\r") or k == curses.KEY_ENTER:
                    return text
                if k in ("\x1b", "\x03"):
                    return None
                if k in ("\x7f", "\b") or k == curses.KEY_BACKSPACE:
                    if pos:
                        del buf[pos - 1]
                        pos -= 1
                elif k == curses.KEY_LEFT:
                    pos = max(0, pos - 1)
                elif k == curses.KEY_RIGHT:
                    pos = min(len(buf), pos + 1)
                elif k in ("\x01", curses.KEY_HOME):
                    pos = 0
                elif k in ("\x05", curses.KEY_END):
                    pos = len(buf)
                elif k == "\x15":
                    buf, pos = [], 0
                elif k == "\t" and path:
                    buf = list(complete_path(text))
                    pos = len(buf)
                elif isinstance(k, str) and k.isprintable():
                    buf.insert(pos, k)
                    pos += 1
        finally:
            self.pstate = None
            try:
                curses.curs_set(0)
            except curses.error:
                pass

    def perform(self, act):
        """Runs one action (from a key or a mouse click). Returns True to quit."""
        a = self.app
        d = self.current()
        items = self.notif_items(d)
        bg = lambda fn, *args: threading.Thread(target=fn, args=args, daemon=True).start()
        if act == "quit":
            return True
        if act in ("down", "up"):
            step = 1 if act == "down" else -1
            if self.focus == 1:
                self.nsel = max(0, min(self.nsel + step, len(items) - 1))
            else:
                self.move(step)
        elif act == "first":
            self.move(-999)
        elif act == "last":
            self.move(999)
        elif act == "focus":
            self.focus = 1 if (self.focus == 0 and items) else 0
        elif act == "log":
            self.show_log = not self.show_log
        elif act == "refresh":
            a.log("refreshing…")
            bg(a.refresh, d)
        elif act == "add":
            ip = self.prompt("Phone IP")
            if ip and ip.strip():
                bg(a.probe, ip.strip())
        elif act == "sync":
            a.set_clip_sync(not a.clip_sync)
        elif act == "remote":
            a.set_remote(not a.remote_on)
        elif act.startswith("select:"):
            self.sel, self.focus, self.nsel, self.ntop = act[7:], 0, 0, 0
        elif d is None:
            pass
        elif act.startswith("notif:"):
            self.focus, self.nsel = 1, int(act[6:])
        elif act == "enter":
            if d.pair_state == "in":
                a.accept_pair(d)
            elif not d.paired and d.link:
                a.request_pair(d)
            elif d.paired and d.link:
                a.ping(d)
            else:
                a.log("%s is offline" % d.name, "amber")
        elif act == "pair":
            a.request_pair(d)
        elif act == "accept":
            a.accept_pair(d)
        elif act == "reject":
            a.reject_pair(d)
        elif act == "unpair":
            if d.paired and self.confirm("Unpair %s?" % d.name):
                a.unpair(d)
        elif act == "dismiss":
            if d.paired and items:
                a.dismiss(d, items[min(self.nsel, len(items) - 1)][0])
        elif act == "dismiss_all":
            if d.paired:
                for nid, n in list(d.notifs.items()):
                    if n["clearable"]:
                        a.dismiss(d, nid)
        elif act in NEEDS_PAIRED:
            if not d.paired:
                a.log("pair %s first (Enter)" % d.name, "amber")
            elif act == "ping":
                a.ping(d)
            elif act == "find":
                a.find(d)
            elif act == "clip_send":
                bg(a.send_clipboard, d)
            elif act == "file":
                chosen = self.pick_files("Send files to %s" % d.name, self.last_dir)
                if chosen:
                    bg(a.send_files, d, chosen)
            elif act == "text":
                t = self.prompt("Text to send")
                if t:
                    a.send_text(d, t)
        return False

    def on_mouse(self):
        try:
            _, mx, my, _, bs = curses.getmouse()
        except curses.error:
            return None
        if WHEEL_UP and bs & WHEEL_UP:
            return "up"
        if WHEEL_DOWN and bs & WHEEL_DOWN:
            return "down"
        if bs & (curses.BUTTON1_PRESSED | curses.BUTTON1_CLICKED):
            for y0, y1, x0, x1, act in reversed(self.hits):
                if y0 <= my <= y1 and x0 <= mx <= x1:
                    return act
        return None

    def run(self):
        try:
            curses.curs_set(0)
        except curses.error:
            pass
        self.scr.keypad(True)
        self.scr.timeout(120)
        if self.mouse:
            try:
                curses.mouseinterval(0)
                curses.mousemask(curses.BUTTON1_PRESSED | curses.BUTTON1_CLICKED | WHEEL_UP | WHEEL_DOWN)
            except curses.error:
                pass
        while not self.app.stop:
            self.draw()
            k = self.getkey(wait=False)
            if k is None or k == curses.KEY_RESIZE:
                continue
            act = self.on_mouse() if k == curses.KEY_MOUSE else KEYS.get(k)
            if act and self.perform(act):
                return


# ---------------------------------------------------------------------------
#  demo mode: fake phones, no network
# ---------------------------------------------------------------------------

class DemoApp(App):
    def __init__(self):
        self.id, self.name, self.dl_dir = "d" * 32, "demo-desktop", Path("/tmp")
        self.devices, self.lock = {}, threading.RLock()
        self.logs = collections.deque(maxlen=300)
        self.dirty, self.stop, self.toast = True, False, ("", "dim", 0)
        self.tcp_port, self.tcp, self.udp, self.cert_der = 1716, None, None, b""
        self.inject = Injector(start=False)
        self.inject.backend = self.inject.mouse = self.inject.keys = "xdotool"
        self.last_clip_event = ("sent", time.time() - 12, 48, "Pixel 7")
        self.last_input = (time.time() - 4, "mouse", "Pixel 7")

        def add(i, name, dtype, paired=False, online=False, battery=None, notifs=(), pair_state=None):
            d = Device(i * 32, name, dtype)
            d.paired, d.cert, d.peer_cert, d.proto = paired, b"x" if paired else None, b"x", 8
            d.link = object() if online else None
            d.ip = "192.168.1.%d" % random.randint(20, 90) if online else None
            d.battery, d.pair_state, d.pair_ts = battery, pair_state, 1
            for k, (app, title, text) in enumerate(notifs):
                d.notifs["n%d" % k] = {"app": app, "title": title, "text": text, "clearable": True}
            self.devices[d.id] = d
        add("a", "Pixel 7", "phone", True, True, (82, True), [
            ("Signal", "Amina", "are we still on for tonight?"),
            ("Gmail", "Your order has shipped", "Arriving Thursday between 10 and 2"),
            ("Calendar", "Standup in 10 minutes", "Meet link attached"),
            ("Telegram", "Dev chat", "someone pushed to main again")])
        add("b", "Galaxy Tab S9", "tablet", True, False)
        add("c", "Fairphone 5", "phone", False, True, (47, False), pair_state="in")
        add("d", "Old Moto G", "phone", False, False)

    def start(self):
        self.log("demo mode - nothing leaves this machine", "amber")

    def save_devices(self, dev=None):
        pass

    def save_settings(self):
        pass

    def send(self, dev, data):
        return True

    def notify(self, title, body=""):
        pass

    def vkey(self, dev):
        return "A52D1437"

    def request_pair(self, dev):
        if dev.paired or not dev.link:
            return self.log("need a connected, unpaired device", "amber")
        dev.pair_state = "out"
        self.log("pair request sent to %s - accept on the phone" % dev.name, "amber")

        def later():
            time.sleep(2.5)
            self._finish_pair(dev)
        threading.Thread(target=later, daemon=True).start()

    def send_file(self, dev, path):
        name, size = os.path.basename(path.rstrip("/")) or "file", 6_000_000
        for i in range(1, 31):
            dev.transfer = (name, size * i // 30, size)
            time.sleep(0.08)
        dev.transfer = None
        self.log("sent %s (demo)" % name, "green")


# ---------------------------------------------------------------------------
#  headless mode - the front-end for status bars (used by victoria-shell / Quickshell)
# ---------------------------------------------------------------------------

class Daemon:
    """Runs App without curses.

    stdout : one JSON object per line - the full state, re-sent whenever something changed
             (or {"fatal": "..."} right before exiting when it cannot start)
    stdin  : one JSON command per line, {"cmd": "ping", "id": "<device id>", ...}
             stdin closing (the bar quit / crashed) shuts the daemon down.
    """

    def __init__(self, app):
        self.app, self.out_lock = app, threading.Lock()

    # -- output
    def emit(self, obj):
        try:
            with self.out_lock:
                sys.stdout.write(json.dumps(obj, separators=(",", ":")) + "\n")
                sys.stdout.flush()
            return True
        except (OSError, ValueError):
            self.app.stop = True       # the reader is gone
            return False

    def state(self):
        a = self.app
        devs = []
        for d in sorted(a.snapshot(), key=lambda d: (not d.link, not d.paired, d.name.lower())):
            notifs = [{"id": k, "app": n["app"], "title": n["title"], "text": n["text"],
                       "clearable": n["clearable"]} for k, n in list(d.notifs.items())[-40:]]
            tr = d.transfer
            devs.append({
                "id": d.id, "name": d.name, "type": d.type, "paired": bool(d.paired),
                "online": bool(d.link), "battery": d.battery[0] if d.battery else -1,
                "charging": bool(d.battery and d.battery[1]), "pair": d.pair_state or "",
                "key": a.vkey(d) if d.pair_state and d.peer_cert else "",
                "notifs": notifs,
                "transfer": {"name": tr[0], "done": tr[1], "total": tr[2]} if tr else None})
        lg = a.logs[-1] if a.logs else None
        ce, li = a.last_clip_event, a.last_input
        return {"name": a.name, "devices": devs, "clipSync": bool(a.clip_sync),
                "remoteOn": bool(a.remote_on), "remoteOk": bool(a.inject and a.inject.ok),
                "remoteHint": (a.inject.hint or a.inject.problem) if a.inject else "",
                "gsconnect": bool(a.gsc),
                "log": {"ts": lg[0], "msg": lg[1], "kind": lg[2]} if lg else None,
                "clipEvent": list(ce) if ce else None, "lastInput": list(li) if li else None}

    # -- input
    def stdin_loop(self):
        for line in sys.stdin:
            try:
                c = json.loads(line)
                if isinstance(c, dict):
                    self.handle(c)
            except Exception as e:      # a bad command must never kill the daemon
                self.app.log("bad command: %s" % e, "red")
        self.app.stop = True

    def handle(self, c):
        a, cmd = self.app, c.get("cmd")
        on = bool(c.get("on"))
        if cmd == "clip_sync":
            return a.set_clip_sync(on)
        if cmd == "remote":
            return a.set_remote(on)
        if cmd == "probe" and isinstance(c.get("ip"), str):
            return a.probe(c["ip"][:64])
        if cmd == "quit":
            a.stop = True
            return
        dev = a.devices.get(c.get("id")) if isinstance(c.get("id"), str) else None
        if cmd == "refresh":
            return a.refresh(dev)
        if cmd == "send_clip" and dev is None:                   # no id = every connected phone
            return [a.send_clipboard(d) for d in a.targets()]
        if dev is None:
            return a.log("unknown device", "amber")
        if cmd == "ping":
            a.ping(dev)
        elif cmd == "find":
            a.find(dev)
        elif cmd == "pair":
            a.request_pair(dev)
        elif cmd == "accept":
            a.accept_pair(dev)
        elif cmd == "reject":
            a.reject_pair(dev)
        elif cmd == "unpair":
            a.unpair(dev)
        elif cmd == "send_clip":
            a.send_clipboard(dev)
        elif cmd == "send_text" and isinstance(c.get("text"), str):
            a.send_text(dev, c["text"][:100000])
        elif cmd == "send_files" and isinstance(c.get("paths"), list):
            paths = [p for p in c["paths"] if isinstance(p, str)][:200]
            threading.Thread(target=a.send_files, args=(dev, paths), daemon=True).start()
        elif cmd == "dismiss" and isinstance(c.get("nid"), str):
            a.dismiss(dev, c["nid"])
        elif cmd == "dismiss_all":
            for nid in [k for k, n in list(dev.notifs.items()) if n.get("clearable")]:
                a.dismiss(dev, nid)
        a.dirty = True

    # -- main loop
    def run(self):
        a = self.app
        threading.Thread(target=self.stdin_loop, daemon=True).start()
        last, last_t = None, 0.0
        while not a.stop:
            if a.dirty or time.time() - last_t > 5:
                a.dirty = False                 # cleared first: a change during the snapshot re-arms it
                try:
                    s = self.state()
                except RuntimeError:            # a dict changed size under us - try again next tick
                    a.dirty = True
                    time.sleep(0.05)
                    continue
                js = json.dumps(s, sort_keys=True)
                last_t = time.time()
                if js != last:
                    last = js
                    if not self.emit(s):
                        break
            time.sleep(0.15)


def run_daemon(args, use_gsc):
    global POPUPS
    POPUPS = not args.no_popups
    d = None
    try:
        if args.demo:
            app = DemoApp()
        else:
            store = GscStore() if use_gsc else None
            if store and gsc_running() and not args.force:
                raise SystemExit("GSConnect is running in this session and shares kdc's identity - "
                                 "stop it, or start kdc with --standalone")
            ident = load_identity(args.name, store)
            dl = args.download_dir or os.environ.get("XDG_DOWNLOAD_DIR") or str(Path.home() / "Downloads")
            app = App(ident, dl, args.invert_scroll, store)
        d = Daemon(app)
        app.start()
    except (SystemExit, Exception) as e:
        msg = e.code if isinstance(e, SystemExit) else "%s: %s" % (type(e).__name__, e)
        print(json.dumps({"fatal": str(msg) if msg else "kdc could not start"}), flush=True)
        sys.exit(2)
    try:
        d.run()
    except KeyboardInterrupt:
        pass
    finally:
        app.stop = True


def diagnose():
    inj = Injector(start=False)
    print("session: WAYLAND_DISPLAY=%r DISPLAY=%r XDG_RUNTIME_DIR=%r" % tuple(
        os.environ.get(k) for k in ("WAYLAND_DISPLAY", "DISPLAY", "XDG_RUNTIME_DIR")))
    for t in ("wlrctl", "wtype", "ydotool", "ydotoold", "xdotool"):
        print("  %-9s %s" % (t, shutil.which(t) or "not installed"))
    print("  ydotool socket:", inj._ydotool_socket() or "none (ydotoold not running)")
    u = "/dev/uinput"
    print("  /dev/uinput:", ("writable" if os.access(u, os.W_OK) else "exists, NOT writable by you (add a udev rule / input group)")
          if os.path.exists(u) else "missing (sudo modprobe uinput)")
    inj.detect()
    print("result: mouse via %s, keyboard via %s" % (inj.mouse or "NOTHING", inj.keys or "NOTHING"))
    if inj.problem:
        print("problems:", inj.problem)
    if inj.hint and inj.ok:
        print("note:", inj.hint)
    if inj.mouse:
        print("moving the pointer 40px right and back ...")
        inj._do(("move", 40.0, 0.0)); time.sleep(0.2); inj._do(("move", -40.0, 0.0))
    if inj.keys:
        print("keyboard test in 4 s: click into a text field now (typing via %s) ..." % inj.keys)
        time.sleep(4)
        inj._do(("type", "kdc-test ", [])); inj._do(("special", 1, []))
        print("   if 'kdc-test' appeared (minus the last space), keys work.  Try the other helper with --keys wtype / --keys ydotool")
    return 0 if inj.ok else 1


def main():
    global USE_ICONS
    ap = argparse.ArgumentParser(description="pretty KDE Connect client (TUI)")
    ap.add_argument("--daemon", action="store_true",
                    help="headless: JSON state on stdout, JSON commands on stdin (for status bars)")
    ap.add_argument("--no-popups", action="store_true",
                    help="no desktop notifications (the bar shows them instead)")
    ap.add_argument("--demo", action="store_true", help="fake phones, to preview the interface")
    ap.add_argument("--list", action="store_true", help="print paired devices and exit")
    ap.add_argument("--no-icons", action="store_true", help="no Nerd Font icons")
    ap.add_argument("--no-mouse", action="store_true", help="do not capture mouse clicks in the terminal")
    ap.add_argument("--invert-scroll", action="store_true", help="flip the phone's scroll direction")
    ap.add_argument("--name", help="device name shown on the phone (default: hostname)")
    ap.add_argument("--download-dir", help="where received files go (default: ~/Downloads)")
    ap.add_argument("--gsconnect", action="store_true", help="share identity and pairings with GSConnect")
    ap.add_argument("--standalone", action="store_true", help="ignore GSConnect, use kdc's own identity")
    ap.add_argument("--force", action="store_true", help="start even if GSConnect appears to be running")
    ap.add_argument("--keys", choices=("ydotool", "wtype"),
                    help="force the keyboard helper (default: ydotool if it works, else wtype)")
    ap.add_argument("--diagnose", action="store_true", help="test remote input (mouse / keyboard from the phone) and exit")
    args = ap.parse_args()
    if args.keys:
        os.environ["KDC_KEYS"] = args.keys
    if args.diagnose:
        sys.exit(diagnose())
    if args.no_icons:
        USE_ICONS = False
    use_gsc = args.gsconnect or (not args.standalone and GSC_DIR.exists())
    if args.list:
        if use_gsc:
            store = GscStore()
            for did in store.known_ids():
                if store.paired_cert(did):
                    print("paired  %s  %s" % (did, store.info(did, "name") or "?"))
            return
        try:
            for did, d in json.loads(DEV_FILE.read_text()).items():
                print("paired  %s  %s" % (did, d.get("name", "?")))
        except (OSError, ValueError):
            pass
        return
    if args.daemon:
        return run_daemon(args, use_gsc)
    if not (sys.stdin.isatty() and sys.stdout.isatty()):
        sys.exit("kdc needs to run in a terminal")
    locale.setlocale(locale.LC_ALL, "")
    os.environ.setdefault("ESCDELAY", "25")
    if args.demo:
        app = DemoApp()
    else:
        store = GscStore() if use_gsc else None
        if store and gsc_running() and not args.force:
            sys.exit("GSConnect is running in this session and shares this identity - stop it "
                     "(or use --force / --standalone)")
        ident = load_identity(args.name, store)
        dl = args.download_dir or os.environ.get("XDG_DOWNLOAD_DIR") or str(Path.home() / "Downloads")
        app = App(ident, dl, args.invert_scroll, store)
    app.start()
    try:
        curses.wrapper(lambda scr: UI(scr, app, mouse=not args.no_mouse).run())
    except KeyboardInterrupt:
        pass
    finally:
        app.stop = True


if __name__ == "__main__":
    main()
