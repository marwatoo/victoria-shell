#!/usr/bin/env python3
"""Victoria Shell web remote: open http://<this computer>:8765 in any browser and use it as a remote control.

Started by the shell (services/Remote.qml) while Settings > Remote control is on; it can also be run by hand:  python3 remote.py --port 8765

What it does
  * serves web/index.html and a WebSocket (/ws) to the browser over plain HTTP, or HTTPS with --https (self-signed certificate, made on first start with
    the openssl command and kept in <state dir>/tls); an old http:// link on the same port is redirected to https:// then. Standard library only, apart from the openssl program
  * login with the PIN shown in Settings > Remote control; the browser then keeps a cookie
  * touchpad / keyboard events go straight to the same input injector KDE Connect uses (kdc.Injector:
    wlrctl / wtype / ydotool / xdotool), so the shell sees an ordinary mouse and keyboard
  * the Settings tab: web/settings.json (made by gen_remote_settings.py) lists every setting of the settings window. A browser may only change
    what that file lists, and only to a value it allows (type, range, choices); the shell checks again
  * everything else (media, volume, brightness, windows, apps, power) is a JSON command handed to the
    shell over stdout; the shell answers with its state over stdin, which is pushed to every browser

Shell <-> server protocol (one JSON object per line)
  shell -> server   {"t":"state","k":"audio","v":{...}}   a piece of state (pushed to browsers only when it changed)
                    {"t":"toast","msg":"..."}              a message for the browsers
                    {"t":"newpin"} | {"t":"signout"}       from Settings > Remote control
  server -> shell   {"c":"volume","v":0.5}                 a command from a browser (see ALLOWED)
                    {"c":"setting","k":"s.theme","v":"nord","t":"choice"}   a changed setting, already checked against web/settings.json
                    {"c":"action","id":"a.reloadShell"}    a button of the settings pages (only ids that web/settings.json lists)
                    {"c":"_info", ...}                     address, PIN, number of browsers, input helper status
"""
import argparse, base64, hashlib, hmac, http.server, json, os, re, secrets, socket, socketserver
import queue, ssl, struct, subprocess, sys, threading, time, urllib.parse
from http.cookies import SimpleCookie
from pathlib import Path

HERE = Path(__file__).resolve().parent
WEB = HERE.parent / "web"
STATE_DIR = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local" / "state") / "victoria-shell" / "remote"
WS_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
COOKIE = "vs_remote"
MAX_FRAME = 1 << 20
IMG_EXT = {".png", ".jpg", ".jpeg", ".webp", ".svg", ".gif", ".xpm", ".bmp"}
MIME = {".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".webp": "image/webp", ".svg": "image/svg+xml",
        ".gif": "image/gif", ".bmp": "image/bmp"}

# commands a browser may hand to the shell (the shell checks the arguments again)
ALLOWED = {"volume", "volstep", "mute", "micmute", "media", "brightness", "launch", "window", "toggle", "power", "launcher", "refresh", "settingsopen"}
SCHEMA_FILE = WEB / "settings.json"
LISTOPS = {"aps": {"connect", "disconnect", "forget"}, "bt": {"connect", "disconnect", "pair", "forget"}}      # Wi-Fi networks, Bluetooth devices

KEYS = {"backspace": 1, "tab": 2, "enter": 12, "left": 4, "up": 5, "right": 6, "down": 7, "pgup": 8, "pgdn": 9,
        "home": 10, "end": 11, "delete": 13, "esc": 14}
KEYS.update({"f%d" % i: 20 + i for i in range(1, 13)})
MODS = ("ctrl", "alt", "shift", "super")
CTRL = re.compile(r"[\x00-\x1f\x7f-\x9f]")

TLS_DIR = STATE_DIR / "tls"                # both follow --state-dir (see main())
TLS = False                             # set in main(): is this server speaking HTTPS?

out_lock = threading.Lock()


def to_shell(obj):
    """One line to the shell (stdout). Quiet when nobody reads."""
    try:
        with out_lock:
            sys.stdout.write(json.dumps(obj, separators=(",", ":")) + "\n")
            sys.stdout.flush()
    except (OSError, ValueError):
        os._exit(0)


def num(v, lim=3000.0):
    try:
        return max(-lim, min(lim, float(v)))
    except (TypeError, ValueError):
        return 0.0


# ----------------------------------------------------------------------------- settings
_schema = {"m": None, "doc": None, "raw": b"{}"}


def schema():
    """web/settings.json, read again when it changes -> {"keys": {...}, "actions": {...}, ...}"""
    try:
        st = SCHEMA_FILE.stat()
        if _schema["m"] != st.st_mtime_ns:
            raw = SCHEMA_FILE.read_bytes()
            doc = json.loads(raw)
            _schema.update(m=st.st_mtime_ns, doc=doc, raw=raw)
    except (OSError, ValueError) as e:
        if _schema["doc"] is None:
            print("settings.json: %s" % e, file=sys.stderr)
            _schema["doc"] = {"keys": {}, "actions": {}, "pages": []}
    return _schema["doc"]


def check_setting(m):
    """A change a browser asked for -> the message for the shell, or None when it is not allowed (unknown key, wrong type, out of range ...)."""
    keys = schema().get("keys", {})
    k, v = m.get("k"), m.get("v")
    spec = keys.get(k) if isinstance(k, str) else None
    if not spec:
        return None
    t = spec.get("t")
    if t == "switch":
        if not isinstance(v, bool):
            return None
    elif t == "num":
        if isinstance(v, bool) or not isinstance(v, (int, float)) or v != v or abs(v) > 1e9:
            return None
        lo, hi = spec.get("min"), spec.get("max")
        if lo is not None and v < lo - 1e-9 or hi is not None and v > hi + 1e-9:
            return None
        if spec.get("int"):
            v = int(round(v))
        mul = spec.get("mul")
        if mul:
            v = int(round(v * mul))
    elif t in ("seg", "choice"):
        if isinstance(v, bool):
            return None
        if "opts" in spec:
            if not any(type(v) is type(o) and v == o for o in spec["opts"]):
                return None
        elif isinstance(v, str):
            if len(v) > 300 or CTRL.search(v):
                return None
        elif not isinstance(v, (int, float)):
            return None
    elif t == "text":
        if not isinstance(v, str) or len(v) > spec.get("maxlen", 300) or CTRL.search(v):
            return None
        v = v.strip()
        if v and spec.get("re") and not re.fullmatch(spec["re"], v):
            return None
    elif t == "color":
        if not isinstance(v, str) or not (re.fullmatch(r"#[0-9a-fA-F]{6}", v) or (v == "" and spec.get("empty"))):
            return None
    else:
        return None
    out = {"c": "setting", "k": k, "v": v, "t": t}
    if "def" in spec:
        out["def"] = spec["def"]
    return out


# ----------------------------------------------------------------------------- PIN and logins
class Auth:
    """PIN (kept in <state dir>/remote.json) and the cookies of browsers that have entered it.
    Only the SHA-256 of a cookie is stored. Wrong PINs are rate limited per address and globally."""

    def __init__(self):
        self.lock = threading.Lock()
        self.file = STATE_DIR / "remote.json"
        self.pin, self.tokens = "", {}
        self.fails = {}                     # ip -> [timestamps]
        self.all_fails = []
        try:
            d = json.loads(self.file.read_text())
            self.pin = str(d.get("pin", ""))
            self.tokens = {k: v for k, v in d.get("tokens", {}).items() if isinstance(k, str)}
        except Exception:
            pass
        if not re.fullmatch(r"\d{6}", self.pin):
            self.new_pin(save=False)
            self.save()

    def save(self):
        try:
            STATE_DIR.mkdir(parents=True, exist_ok=True)
            tmp = self.file.with_suffix(".tmp")
            fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
            with os.fdopen(fd, "w") as f:
                json.dump({"pin": self.pin, "tokens": self.tokens}, f)
            os.replace(tmp, self.file)
        except OSError as e:
            print("cannot save %s: %s" % (self.file, e), file=sys.stderr)

    def new_pin(self, save=True):
        with self.lock:
            self.pin = "%06d" % secrets.randbelow(1000000)
        if save:
            self.save()

    def sign_out_all(self):
        with self.lock:
            self.tokens = {}
        self.save()

    @staticmethod
    def _h(token):
        return hashlib.sha256(token.encode()).hexdigest()

    def valid(self, token):
        return bool(token) and self._h(token) in self.tokens

    def forget(self, token):
        with self.lock:
            self.tokens.pop(self._h(token), None)
        self.save()

    def login(self, ip, pin):
        """-> (token | None, message)"""
        now = time.time()
        with self.lock:
            f = [t for t in self.fails.get(ip, []) if now - t < 300]
            self.fails[ip] = f
            self.all_fails = [t for t in self.all_fails if now - t < 600]
            if len(f) >= 5 or len(self.all_fails) >= 20:
                return None, "too many wrong PINs, wait a few minutes"
            if hmac.compare_digest(str(pin).strip().encode(), self.pin.encode()):
                token = secrets.token_urlsafe(24)
                self.tokens[self._h(token)] = int(now)
                if len(self.tokens) > 50:                       # keep the 50 newest
                    for k in sorted(self.tokens, key=self.tokens.get)[:-50]:
                        del self.tokens[k]
                self.fails.pop(ip, None)
                ok = token
            else:
                f.append(now)
                self.all_fails.append(now)
                ok = None
        if ok:
            self.save()
            return ok, ""
        return None, "wrong PIN"


# ----------------------------------------------------------------------------- browsers
class Client:
    """One connected browser. Frames are queued and written by a thread of their own: a phone that went to sleep (its TCP buffer fills up and a
    write would block) can no longer hold up the other browsers or the shell. A browser that falls too far behind, or does not answer, is dropped;
    the page reconnects by itself."""
    QUEUE = 400                         # frames; state updates are small, a browser that is this far behind is gone
    PING_EVERY = 20                     # seconds between pings from this side (the page pings too); a dead path shows up as a write error / no pong
    DEAD_AFTER = 55                     # seconds without anything from the browser (its page pings every 15 s) and the connection is dropped

    def __init__(self, wfile, ip, sock=None):
        self.wfile, self.ip, self.sock, self.dead = wfile, ip, sock, False
        self.q = queue.Queue(self.QUEUE)
        self.last_rx = time.time()
        threading.Thread(target=self._writer, daemon=True).start()

    @staticmethod
    def frame(op, payload=b""):
        n = len(payload)
        head = bytes([0x80 | op]) + (bytes([n]) if n < 126 else b"\x7e" + struct.pack(">H", n) if n < 65536
                                     else b"\x7f" + struct.pack(">Q", n))
        return head + payload

    def send_frame(self, op, payload=b""):
        if self.dead:
            return
        try:
            self.q.put_nowait(self.frame(op, payload))
        except queue.Full:
            self.kill()                 # far behind: drop it (the page reconnects and gets the whole state again)

    def send(self, obj):
        self.send_frame(1, json.dumps(obj, separators=(",", ":")).encode())

    def kill(self):
        self.dead = True
        try:
            self.q.put_nowait(None)
        except queue.Full:
            pass
        try:
            if self.sock:
                self.sock.shutdown(socket.SHUT_RDWR)        # wakes the thread that is reading from it
        except OSError:
            pass

    def _writer(self):
        while True:
            try:
                data = self.q.get(timeout=self.PING_EVERY)
            except queue.Empty:
                if self.dead:
                    return
                if time.time() - self.last_rx > self.DEAD_AFTER:
                    self.kill()
                    return
                data = self.frame(9)                        # ping: keeps NAT / Wi-Fi power saving awake and finds half-open connections
            if data is None or self.dead:
                return
            if time.time() - self.last_rx > self.DEAD_AFTER:        # busy line but nothing comes back: the browser is gone
                self.kill()
                return
            try:
                self.wfile.write(data)
                self.wfile.flush()
            except (OSError, ValueError):
                self.kill()
                return


class Hub:
    """The state the shell sent, the browsers, and the input injector."""

    def __init__(self, inj):
        self.inj = inj
        self.lock = threading.Lock()
        self.clients = set()
        self.state = {}                 # key -> JSON text, what a new browser gets first
        self.allowed_files = set()      # image files the shell mentioned (icons, wallpapers): the only files /f serves
        self.port, self.urls = 0, []
        self.fp = ""                    # SHA-256 fingerprint of the certificate (shown in Settings to check the browser warning)
        self.locked = True              # the screen is locked (from the shell's "ui" state); touchpad and keyboard events are still passed on

    # -- browsers
    def add(self, c):
        with self.lock:
            self.clients.add(c)
            snap = list(self.state.items())
        c.send({"t": "hello", "host": socket.gethostname(), "input": self.input_info()})
        for k, v in snap:
            c.send_frame(1, ('{"t":"state","k":%s,"v":%s}' % (json.dumps(k), v)).encode())
        self.info()

    def remove(self, c):
        with self.lock:
            self.clients.discard(c)
        self.info()

    def broadcast(self, obj=None, raw=None):
        data = raw if raw is not None else json.dumps(obj, separators=(",", ":")).encode()
        with self.lock:
            cs = list(self.clients)
        for c in cs:
            c.send_frame(1, data)

    def drop_all(self):
        with self.lock:
            cs = list(self.clients)
        for c in cs:
            c.send_frame(8, struct.pack(">H", 1008))
            threading.Timer(1.0, c.kill).start()            # after the close frame had a chance to leave

    def input_info(self):
        i = self.inj
        if not i:
            return {"ok": False, "hint": "input helper unavailable (kdc.py could not be loaded)"}
        return {"ok": bool(i.ok), "mouse": i.mouse, "keys": i.keys, "hint": i.hint or i.problem or ""}

    def info(self, pin=None):
        to_shell({"c": "_info", "port": self.port, "urls": self.urls, "pin": auth.pin, "clients": len(self.clients),
                  "input": self.input_info(), "tls": TLS, "fp": self.fp})

    # -- from the shell
    def on_shell(self, m):
        t = m.get("t")
        if t == "state" and isinstance(m.get("k"), str):
            js = json.dumps(m.get("v"), separators=(",", ":"))
            if m["k"] == "ui" and isinstance(m.get("v"), dict):
                self.locked = m["v"].get("locked") is not False
            with self.lock:
                if self.state.get(m["k"]) == js:
                    return
                self.state[m["k"]] = js
                self._collect_files(m.get("v"))
            self.broadcast(raw=('{"t":"state","k":%s,"v":%s}' % (json.dumps(m["k"]), js)).encode())
        elif t == "toast":
            self.broadcast({"t": "toast", "msg": str(m.get("msg", ""))[:300]})
        elif t == "newpin":
            auth.new_pin()
            auth.sign_out_all()
            self.drop_all()
            self.info()
        elif t == "signout":
            auth.sign_out_all()
            self.drop_all()
            self.info()

    def _collect_files(self, v, depth=0):
        if depth > 6:
            return
        if isinstance(v, dict):
            for k, x in v.items():
                if k in ("icon", "img") and isinstance(x, str) and x.startswith("/"):
                    if len(self.allowed_files) < 20000:
                        self.allowed_files.add(x)
                else:
                    self._collect_files(x, depth + 1)
        elif isinstance(v, list):
            for x in v:
                self._collect_files(x, depth + 1)

    # -- from a browser
    def on_client(self, c, m):
        t = m.get("t")
        inj = self.inj
        if t == "ping":
            c.send({"t": "pong"})
        elif t == "c":
            cmd = m.get("c")
            if cmd == "setting":
                msg = check_setting(m)
                if msg:
                    to_shell(msg)
            elif cmd == "action":
                aid = m.get("id")
                if isinstance(aid, str) and aid in schema().get("actions", {}):
                    to_shell({"c": "action", "id": aid})
            elif cmd == "listop":
                lst, op, ident, pw = m.get("list"), m.get("op"), m.get("id"), m.get("pw", "")
                if (LISTOPS.get(lst) and op in LISTOPS[lst] and isinstance(ident, str) and 0 < len(ident) <= 120 and not CTRL.search(ident)
                        and isinstance(pw, str) and len(pw) <= 200 and not CTRL.search(pw)):
                    to_shell({"c": "listop", "list": lst, "op": op, "id": ident, "pw": pw})
            elif cmd in ALLOWED:
                msg = {k: v for k, v in m.items() if k not in ("t", "c")}
                msg["c"] = cmd
                to_shell(msg)
        elif not inj:                   # the touchpad and the keyboard also work while the screen is locked (to type the password)
            return
        elif t == "mv":
            inj.push(("move", num(m.get("dx")), num(m.get("dy"))))
        elif t == "sc":
            inj.push(("scroll", num(m.get("dx")), num(m.get("dy"))))
        elif t == "ck":
            b, n = m.get("b"), m.get("n", 1)
            if b in (1, 2, 3) and n in (1, 2):
                inj.push(("click", b, n))
        elif t in ("dn", "up") and m.get("b") in (1, 2, 3):
            inj.push(("down" if t == "dn" else "up", m["b"]))
        elif t == "tx" and isinstance(m.get("s"), str):
            s = CTRL.sub("", m["s"])[:512]
            mods = [x for x in (m.get("m") or []) if x in MODS] if isinstance(m.get("m"), list) else []
            if s:
                inj.push(("type", s, mods))
        elif t == "sk" and m.get("k") in KEYS:
            mods = [x for x in (m.get("m") or []) if x in MODS] if isinstance(m.get("m"), list) else []
            inj.push(("special", KEYS[m["k"]], mods))


auth = None                             # Auth(), made in main() once --state-dir is known
hub = None
page_cache = {}                         # index.html, re-read only when it changes
file_cache = {}                         # /f files: path -> (etag, bytes)


def keepalive(sock):
    """TCP keepalive + no Nagle delay on a connection: a phone that left the Wi-Fi is noticed after ~30 s instead of never."""
    try:
        sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_KEEPALIVE, 1)
        for name, val in (("TCP_KEEPIDLE", 15), ("TCP_KEEPINTVL", 5), ("TCP_KEEPCNT", 3)):
            if hasattr(socket, name):
                sock.setsockopt(socket.IPPROTO_TCP, getattr(socket, name), val)
    except OSError:
        pass


# ----------------------------------------------------------------------------- HTTP
class Handler(http.server.BaseHTTPRequestHandler):
    server_version = "victoria-remote"
    sys_version = ""
    timeout = 75                        # idle seconds for plain HTTP; the WebSocket is watched by Client (pings, DEAD_AFTER)
    protocol_version = "HTTP/1.1"       # keep-alive: the page and its dozens of icons share a few connections (every reply has a Content-Length)

    def log_message(self, *a):
        pass

    # -- helpers
    def ip(self):
        return self.client_address[0]

    def token(self):
        try:
            c = SimpleCookie(self.headers.get("Cookie", ""))
            return c[COOKIE].value if COOKIE in c else ""
        except Exception:
            return ""

    def authed(self):
        return auth.valid(self.token())

    def reply(self, code, body=b"", ctype="text/plain; charset=utf-8", extra=()):
        if isinstance(body, str):
            body = body.encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        for k, v in extra:
            self.send_header(k, v)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def same_origin(self):
        o = self.headers.get("Origin")
        if not o:
            return True
        return urllib.parse.urlparse(o).netloc == self.headers.get("Host", "")

    # -- routes
    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        u = urllib.parse.urlparse(self.path)
        if u.path in ("/", "/index.html"):
            try:
                st = (WEB / "index.html").stat()
                if page_cache.get("m") != st.st_mtime_ns:
                    page_cache.update(m=st.st_mtime_ns, body=(WEB / "index.html").read_bytes())
                body = page_cache["body"]
            except OSError:
                return self.reply(500, "web/index.html is missing")
            return self.reply(200, body, "text/html; charset=utf-8",
                              [("Content-Security-Policy", "default-src 'self' 'unsafe-inline'; img-src 'self' data:; connect-src *; frame-ancestors 'none'")])
        if u.path == "/ws":
            return self.websocket()
        if u.path == "/f":
            if not self.authed():
                return self.reply(401, "login first")
            p = urllib.parse.parse_qs(u.query).get("p", [""])[0]
            ext = os.path.splitext(p)[1].lower()
            if p not in hub.allowed_files or ext not in IMG_EXT:
                return self.reply(404, "not found")
            try:
                st = os.stat(p)
                etag = '"%x-%x"' % (st.st_mtime_ns, st.st_size)
                hdr = [("Cache-Control", "private, max-age=86400"), ("ETag", etag)]
                if self.headers.get("If-None-Match") == etag:
                    return self.reply(304, b"", MIME.get(ext, "application/octet-stream"), hdr)
                ent = file_cache.get(p)
                if not ent or ent[0] != etag:
                    with open(p, "rb") as f:
                        ent = (etag, f.read(20 << 20))
                    if len(ent[1]) < (192 << 10):           # small icons stay in memory; big pictures and wallpapers do not
                        if len(file_cache) > 400:
                            file_cache.clear()
                        file_cache[p] = ent
            except OSError:
                return self.reply(404, "not found")
            return self.reply(200, ent[1], MIME.get(ext, "application/octet-stream"), hdr)
        if u.path == "/settings.json":
            if not self.authed():
                return self.reply(401, "login first")
            schema()
            return self.reply(200, _schema["raw"], "application/json")
        if u.path == "/api/me":
            return self.reply(200, json.dumps({"auth": self.authed()}), "application/json")
        self.reply(404, "not found")

    def do_POST(self):
        u = urllib.parse.urlparse(self.path)
        if not self.same_origin():
            return self.reply(403, "cross-site request")
        try:
            n = int(self.headers.get("Content-Length", "0"))
            if n > 4096:
                self.close_connection = True
            body = json.loads(self.rfile.read(min(n, 4096)) or b"{}")
        except Exception:
            return self.reply(400, "bad request")
        if u.path == "/login":
            token, msg = auth.login(self.ip(), body.get("pin", ""))
            if not token:
                return self.reply(403 if msg == "wrong PIN" else 429, json.dumps({"ok": False, "error": msg}), "application/json")
            ck = "%s=%s; Path=/; HttpOnly; SameSite=Strict; Max-Age=%d%s" % (COOKIE, token, 180 * 86400, "; Secure" if TLS else "")
            return self.reply(200, json.dumps({"ok": True}), "application/json", [("Set-Cookie", ck)])
        if u.path == "/logout":
            if self.token():
                auth.forget(self.token())
            return self.reply(200, json.dumps({"ok": True}), "application/json",
                              [("Set-Cookie", "%s=; Path=/; HttpOnly; Max-Age=0%s" % (COOKIE, "; Secure" if TLS else ""))])
        self.reply(404, "not found")

    # -- WebSocket (RFC 6455: text frames, ping / pong, close)
    def websocket(self):
        h = self.headers
        key = h.get("Sec-WebSocket-Key")
        if "websocket" not in h.get("Upgrade", "").lower() or not key:
            return self.reply(400, "websocket expected")
        if not self.same_origin():
            return self.reply(403, "cross-site request")
        if not self.authed():
            return self.reply(401, "login first")
        acc = base64.b64encode(hashlib.sha1((key + WS_GUID).encode()).digest()).decode()
        self.wfile.write(("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                          "Sec-WebSocket-Accept: %s\r\n\r\n" % acc).encode())
        self.wfile.flush()
        self.close_connection = True
        keepalive(self.connection)
        c = Client(self.wfile, self.ip(), self.connection)
        hub.add(c)
        try:
            self.ws_loop(c)
        except (OSError, EOFError, ValueError, socket.timeout):
            pass
        finally:
            c.kill()
            hub.remove(c)

    def ws_loop(self, c):
        rf, buf, bop = self.rfile, b"", 0
        while not c.dead:
            head = rf.read(2)
            if len(head) < 2:
                return
            c.last_rx = time.time()
            fin, op, ln = head[0] & 0x80, head[0] & 0x0F, head[1] & 0x7F
            if not head[1] & 0x80:
                return                                  # a browser always masks
            if ln == 126:
                ln = struct.unpack(">H", rf.read(2))[0]
            elif ln == 127:
                ln = struct.unpack(">Q", rf.read(8))[0]
            if ln > MAX_FRAME:
                return
            mask = rf.read(4)
            data = rf.read(ln)
            if len(mask) < 4 or len(data) < ln:
                return
            c.last_rx = time.time()
            if ln:
                data = bytes(a ^ b for a, b in zip(data, (mask * (ln // 4 + 1))[:ln]))
            if op == 8:
                c.send_frame(8, data[:2])
                return
            if op == 9:
                c.send_frame(10, data)
                continue
            if op == 10:
                continue
            if op in (1, 2):
                buf, bop = data, op
            elif op == 0:
                buf += data
                if len(buf) > MAX_FRAME:
                    return
            if not fin:
                continue
            if bop == 1:
                try:
                    m = json.loads(buf.decode("utf-8"))
                except ValueError:
                    continue
                if isinstance(m, dict):
                    hub.on_client(c, m)
            buf = b""


class Server(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    allow_reuse_address = True
    request_queue_size = 32
    ctx = None                          # ssl.SSLContext when serving HTTPS

    def server_bind(self):
        """HTTPServer.server_bind() asks DNS for the name of this computer (socket.getfqdn): seconds of nothing at boot, before the network is up."""
        socketserver.TCPServer.server_bind(self)
        self.server_name, self.server_port = "victoria", self.server_address[1]

    def finish_request(self, request, client_address):
        """Runs in the thread of the connection, so a slow or broken TLS handshake never blocks the other browsers."""
        if self.ctx is None:
            return super().finish_request(request, client_address)
        try:
            request.settimeout(10)
            if not self._is_tls(request):
                return self._redirect(request)
            conn = self.ctx.wrap_socket(request, server_side=True)
        except (ssl.SSLError, OSError, ValueError):
            return                      # port scan, wrong protocol, a browser that refused the certificate ...
        try:
            conn.settimeout(None)
            super().finish_request(conn, client_address)
        finally:
            try:
                conn.close()
            except OSError:
                pass

    @staticmethod
    def _is_tls(sock):
        return sock.recv(1, socket.MSG_PEEK) == b"\x16"          # a TLS handshake starts with byte 0x16

    @staticmethod
    def _redirect(sock):
        """Someone typed http:// on the HTTPS port: send them to https:// instead of a failed connection."""
        try:
            head = sock.recv(2048, socket.MSG_PEEK).decode("latin-1")
            host = re.search(r"(?im)^host:\s*([A-Za-z0-9.\-:\[\]]{1,255})\s*$", head)
            path = head.split(" ", 2)[1] if head.count(" ") >= 2 else "/"
            if not host or not re.fullmatch(r"/[\x21-\x7e]{0,2000}", path):
                path = "/"
            if host:
                sock.sendall(("HTTP/1.1 301 Moved Permanently\r\nLocation: https://%s%s\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                              % (host.group(1), path)).encode())
            else:
                sock.sendall(b"HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
        except OSError:
            pass


# ----------------------------------------------------------------------------- HTTPS certificate
def local_ips():
    ips = []
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("192.0.2.1", 9))
        ips.append(s.getsockname()[0])
        s.close()
    except OSError:
        pass
    try:
        for ip in socket.gethostbyname_ex(socket.gethostname())[2]:
            if ip not in ips and not ip.startswith("127."):
                ips.append(ip)
    except OSError:
        pass
    return ips


def local_urls(port):
    scheme = "https" if TLS else "http"
    return ["%s://%s:%d" % (scheme, ip, port) for ip in local_ips()] or ["%s://%s:%d" % (scheme, socket.gethostname(), port)]


def cert_names():
    """What the certificate has to be valid for: every name and address the browser may use."""
    host = socket.gethostname()
    short = host.split(".")[0]
    names = {"localhost", host, short, short + ".local"}
    ips = {"127.0.0.1", "::1"} | set(local_ips())
    return sorted(names), sorted(ips)


def ensure_cert():
    """-> (cert path, key path, sha256 fingerprint). A self-signed certificate (ECDSA P-256, valid 10 years) is made once and
    kept; it is made again only when it is missing, about to expire, or this computer got an address it does not cover."""
    names, ips = cert_names()
    want = ["DNS:" + n for n in names] + ["IP:" + i for i in ips]
    cert, key, san = TLS_DIR / "cert.pem", TLS_DIR / "key.pem", TLS_DIR / "san.txt"
    ok = False
    try:
        have = set(san.read_text().split())
        ok = cert.is_file() and key.is_file() and set(want) <= have
        if ok:
            ok = subprocess.run(["openssl", "x509", "-checkend", str(30 * 86400), "-noout", "-in", str(cert)],
                                capture_output=True, timeout=20).returncode == 0
    except (OSError, subprocess.SubprocessError):
        ok = False
    if not ok:
        TLS_DIR.mkdir(parents=True, exist_ok=True)
        os.chmod(TLS_DIR, 0o700)
        tmp_c, tmp_k = TLS_DIR / "cert.tmp", TLS_DIR / "key.tmp"
        cmd = ["openssl", "req", "-x509", "-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:prime256v1", "-nodes",
               "-keyout", str(tmp_k), "-out", str(tmp_c), "-days", "3650", "-subj", "/CN=victoria-shell",
               "-addext", "subjectAltName=" + ",".join(want),
               "-addext", "basicConstraints=critical,CA:FALSE", "-addext", "keyUsage=critical,digitalSignature",
               "-addext", "extendedKeyUsage=serverAuth"]
        try:
            r = subprocess.run(cmd, capture_output=True, timeout=60)
        except FileNotFoundError:
            raise RuntimeError("HTTPS needs the openssl program (sudo apt install openssl)")
        except subprocess.SubprocessError as e:
            raise RuntimeError("openssl failed: %s" % e)
        if r.returncode != 0:
            raise RuntimeError("openssl could not make a certificate: %s" % r.stderr.decode(errors="replace").strip()[-200:])
        os.chmod(tmp_k, 0o600)
        os.replace(tmp_k, key)
        os.replace(tmp_c, cert)
        san.write_text("\n".join(want))
    try:
        der = ssl.PEM_cert_to_DER_cert(cert.read_text())
    except (OSError, ValueError) as e:
        raise RuntimeError("cannot read %s: %s" % (cert, e))
    h = hashlib.sha256(der).hexdigest().upper()
    return str(cert), str(key), ":".join(h[i:i + 2] for i in range(0, len(h), 2))


def stdin_loop():
    for line in sys.stdin:
        try:
            m = json.loads(line)
            if isinstance(m, dict):
                hub.on_shell(m)
        except Exception as e:
            print("bad line from the shell: %s" % e, file=sys.stderr)
    os._exit(0)                          # the shell is gone


def main():
    global hub, TLS
    ap = argparse.ArgumentParser(description="Victoria Shell web remote")
    ap.add_argument("--port", type=int, default=8765)
    ap.add_argument("--host", default="0.0.0.0", help="address to listen on (127.0.0.1 = this computer only)")
    ap.add_argument("--https", action="store_true", help="HTTPS with a self-signed certificate (needs openssl; default is plain HTTP)")
    ap.add_argument("--http", action="store_true", help=argparse.SUPPRESS)      # old flag, plain HTTP is the default now
    ap.add_argument("--no-input", action="store_true", help="do not load the input injector (testing)")
    ap.add_argument("--invert-scroll", action="store_true")
    ap.add_argument("--state-dir", default="", help="where the PIN, the logged-in browsers and the certificate are kept")
    args = ap.parse_args()

    global auth, STATE_DIR, TLS_DIR
    if args.state_dir:
        STATE_DIR = Path(args.state_dir)
        TLS_DIR = STATE_DIR / "tls"
    auth = Auth()                           # after the state dir is known

    hub = Hub(None)
    if not args.no_input:
        # Injector() probes wlrctl / wtype / ydotool with subprocesses (a few seconds in the worst case): the server must not wait for that,
        # or the remote is unreachable for the first seconds after the shell starts.
        def load_injector():
            try:
                sys.path.insert(0, str(HERE))
                import kdc                # the same injector the phone uses (importing it starts nothing)
                inj = kdc.Injector(invert=args.invert_scroll)
                inj.on_error = lambda msg: hub.broadcast({"t": "toast", "msg": msg})
                hub.inj = inj
            except Exception as e:
                print("input injector not loaded: %s" % e, file=sys.stderr)
            hub.broadcast({"t": "hello", "host": socket.gethostname(), "input": hub.input_info()})
            hub.info()
        threading.Thread(target=load_injector, daemon=True).start()
    ctx = None
    if args.https and not args.http:
        try:
            cert, key, hub.fp = ensure_cert()
            ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
            ctx.minimum_version = ssl.TLSVersion.TLSv1_2
            # the WebSocket is read and written by different threads: no tickets / renegotiation = no handshake traffic in the middle of it
            ctx.options |= ssl.OP_NO_TICKET | getattr(ssl, "OP_NO_RENEGOTIATION", 0)
            ctx.load_cert_chain(cert, key)
            TLS = True
        except (RuntimeError, ssl.SSLError, OSError) as e:
            to_shell({"c": "_fatal", "msg": "HTTPS: %s" % e})
            print("HTTPS: %s" % e, file=sys.stderr)
            sys.exit(3)
    srv = None
    for attempt in range(12):           # the port may still be held for a moment by the copy of this server of a shell that was just restarted
        try:
            srv = Server((args.host, args.port), Handler)
            break
        except OSError as e:
            err = e
            time.sleep(0.5)
    if srv is None:
        to_shell({"c": "_fatal", "msg": "port %d: %s" % (args.port, err.strerror or err)})
        print("cannot listen on port %d: %s" % (args.port, err), file=sys.stderr)
        sys.exit(2)
    srv.ctx = ctx
    hub.port, hub.urls = args.port, ["%s://%s:%d" % ("https" if TLS else "http", socket.gethostname(), args.port)]
    threading.Thread(target=stdin_loop, daemon=True).start()
    hub.info()

    def refresh_addresses():
        """The address shown in Settings is looked up in the background (the lookup can wait for DNS) and again every 20 s: this computer may get
        its address from DHCP after the shell started, or move to another network."""
        while True:
            try:
                urls = local_urls(args.port)
                if urls != hub.urls:
                    hub.urls = urls
                    hub.info()
            except Exception:
                pass
            time.sleep(20)
    threading.Thread(target=refresh_addresses, daemon=True).start()
    threading.Thread(target=lambda: [time.sleep(30) or hub.info() for _ in iter(int, 1)], daemon=True).start()
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
