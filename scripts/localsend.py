#!/usr/bin/env python3
"""localsend.py - LocalSend (protocol v2.1) backend for victoria-shell. Python 3 standard library only.

    python3 localsend.py --daemon [--state-dir DIR] [--no-discovery]

Talks to the LocalSend apps (Android, iOS, Windows, macOS, Linux) on the same network:
  * discovery   UDP multicast 224.0.0.167 + a HTTP sweep of the local /24 (for networks that block multicast)
  * receiving   HTTP(S) server on the LocalSend port, with an optional PIN (the "password" of the LocalSend app)
  * sending     files, folders and text to a device found on the network (or added by IP address)

Like kdc.py it is driven by the bar over stdio:
  stdout  one JSON state object per line
  stdin   one JSON command per line. The FIRST line must be {"cmd":"config", ...}: nothing listens before it
          arrives, so the PIN is never passed on a command line (where `ps` would show it).

Commands:
  config      {alias, port, https, dir, pin, accept}   alias/port/https are read once (the bar restarts the daemon
                                                       when they change); dir/pin/accept apply at once
  refresh     announce again + look for devices
  add_peer    {host, port}                             add a device by IP address
  send        {id, paths: [...], text: ""}             id = the device's fingerprint
  retry       {tid, pin}                               send again after the device asked for its PIN
  accept / reject / cancel / dismiss   {tid}      dismiss = remove one finished transfer from the list
  clear                                                forget finished transfers
  quit

A device is a peer = {id, alias, deviceModel, deviceType, ip, port, protocol}.
A transfer = {id, dir: "send" | "recv", peer, state, name, files, done, total, text, error, ...}
  state: pending (recv: waiting for you) | waiting (send: waiting for the other device) | pin | active | done
         | rejected | cancelled | failed
"""
import argparse
import hashlib
import hmac
import http.client
import http.server
import json
import mimetypes
import os
import re
import secrets
import select
import shutil
import socket
import ssl
import struct
import subprocess
import sys
import threading
import time
import uuid
from concurrent.futures import ThreadPoolExecutor
from urllib.parse import parse_qs, quote, urlparse

VERSION = "2.1"
API = "/api/localsend/v2"
MCAST = "224.0.0.167"
DEVICE_TYPES = ("mobile", "desktop", "web", "headless", "server")
ASK_TIMEOUT = 120          # seconds a sender may wait for you to accept
IDLE_TIMEOUT = 45          # an accepted transfer with no data for this long is dropped (frees the one receive slot)
MAX_BODY = 8 << 20         # biggest JSON body we read (a prepare-upload with many files)
MAX_FILES = 10000
PIN_TRIES = 3              # wrong PINs from one address before it is blocked for PIN_BLOCK seconds
PIN_BLOCK = 300
KEEP = 30                  # finished transfers kept in the list

CTRL = re.compile(r"[\x00-\x1f\x7f]")


def clean(s, n=64):
    """A string that came from the network: no control characters, bounded."""
    return CTRL.sub("", str(s))[:n].strip() if isinstance(s, (str, int, float)) else ""


def safe_rel(name):
    """A file name from the network -> a relative path that cannot leave the download folder."""
    parts = []
    for p in str(name).replace("\\", "/").split("/"):
        p = CTRL.sub("", p).strip()[:200]
        if p in ("", ".", ".."):
            continue
        parts.append(p)
    return "/".join(parts[-8:]) or "file"


def unique_path(path):
    """path, or 'name (1).ext' ... when it is taken."""
    if not os.path.lexists(path):
        return path
    base, ext = os.path.splitext(path)
    for i in range(1, 10000):
        cand = "%s (%d)%s" % (base, i, ext)
        if not os.path.lexists(cand):
            return cand
    return "%s (%s)%s" % (base, uuid.uuid4().hex[:6], ext)


def local_ipv4():
    """[(ip, prefix, ifname)] of the non-loopback IPv4 addresses."""
    out = []
    try:
        txt = subprocess.run(["ip", "-4", "-o", "addr", "show"], capture_output=True, text=True, timeout=3).stdout
        for line in txt.splitlines():
            m = re.search(r"^\d+:\s+(\S+)\s+inet\s+(\d+\.\d+\.\d+\.\d+)/(\d+)", line)
            if m and not m.group(2).startswith("127."):
                out.append((m.group(2), int(m.group(3)), m.group(1)))
    except Exception:
        pass
    if not out:
        try:
            s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            s.connect(("10.255.255.255", 1))
            out.append((s.getsockname()[0], 24, ""))
            s.close()
        except Exception:
            pass
    return out


class ChunkedReader:
    """read(n) over an HTTP body sent with Transfer-Encoding: chunked (some LocalSend apps stream a file without a length)."""

    def __init__(self, rfile):
        self.rfile = rfile
        self.left = 0
        self.eof = False

    def read(self, n):
        if self.eof:
            return b""
        if self.left == 0:
            line = self.rfile.readline(1024).split(b";")[0].strip()
            if not line:
                line = self.rfile.readline(1024).split(b";")[0].strip()   # the CRLF that ends the previous chunk
            try:
                self.left = int(line, 16)
            except ValueError:
                raise ConnectionError("bad chunked body")
            if self.left == 0:
                while self.rfile.readline(1024).strip():                   # trailers
                    pass
                self.eof = True
                return b""
        data = self.rfile.read(min(n, self.left))
        if not data:
            raise ConnectionError("connection closed")
        self.left -= len(data)
        return data


class Transfer:
    """One send or receive. The fields in view() go to the bar; the rest stays here."""

    def __init__(self, direction, peer_id, peer_name):
        self.id = uuid.uuid4().hex[:12]
        self.dir = direction
        self.peer = peer_id
        self.peer_name = peer_name
        self.peer_info = {}
        self.state = "pending" if direction == "recv" else "waiting"
        self.files = {}              # fileId -> {id, name, size, type, ...}
        self.text = ""               # a text message (not a file)
        self.name = ""
        self.done = 0
        self.total = 0
        self.error = ""
        self.pin_wrong = False
        self.session = ""            # LocalSend sessionId
        self.cancel = False
        self.decision = None         # recv: "accept" | "reject"
        self.event = threading.Event()
        self.t0 = time.time()
        self.last = time.time()
        self.saved = []              # recv: paths of the files written
        self.conn = None             # send: the connection to close on cancel
        self.params = None           # send: what to send again after a PIN

    def view(self):
        names = [f["name"] for f in self.files.values()]
        return {
            "id": self.id, "dir": self.dir, "peer": self.peer, "peerName": self.peer_name,
            "state": self.state, "name": self.name, "count": len(self.files), "names": names[:4],
            "done": self.done, "total": self.total, "text": self.text if len(self.text) < 4000 else self.text[:4000],
            "error": self.error, "pinWrong": self.pin_wrong, "saved": self.saved[:20], "t": int(self.t0),
        }


class Daemon:
    def __init__(self, args):
        self.args = args
        self.lock = threading.RLock()
        self.out_lock = threading.Lock()
        self.dirty = threading.Event()
        self.running = True
        self.alias = ""
        self.port = 53317
        self.https = True
        self.dir = os.path.expanduser("~/Downloads")
        self.pin = ""
        self.accept = "ask"
        self.fp = ""
        self.sctx = None
        self.cctx = ssl.create_default_context()
        self.cctx.check_hostname = False
        self.cctx.verify_mode = ssl.CERT_NONE        # LocalSend devices use self-signed certificates
        # OpenSSL's security level still rejects weak self-signed certificates (small RSA keys, SHA-1) even with
        # verification off, and that is what the LocalSend apps present: accept them (this is a LAN transfer tool)
        try:
            self.cctx.set_ciphers("DEFAULT:@SECLEVEL=0")
        except ssl.SSLError:
            pass
        try:
            self.cctx.options |= getattr(ssl, "OP_LEGACY_SERVER_CONNECT", 0)
        except Exception:
            pass
        self.peers = {}
        self.transfers = {}          # id -> Transfer (both directions)
        self.sessions = {}           # LocalSend sessionId -> Transfer (receiving)
        self.active = None           # the one receiving transfer allowed at a time
        self.pin_fail = {}           # ip -> [count, first time]
        self.log_msg = None
        self.ips = []
        self.pool = ThreadPoolExecutor(max_workers=48)
        self.scan_pool = ThreadPoolExecutor(max_workers=64)   # separate: scan/prune tasks wait on it from inside self.pool
        self.joined = set()
        self.usock = None
        self.server = None
        self.model = "Linux"

    # ------------------------------------------------------------------ output
    def emit(self, obj):
        line = json.dumps(obj, ensure_ascii=False)
        with self.out_lock:
            try:
                sys.stdout.write(line + "\n")
                sys.stdout.flush()
            except (BrokenPipeError, ValueError):
                os._exit(0)           # the bar is gone

    def touch(self):
        self.dirty.set()

    def log(self, msg, kind="blue"):
        self.log_msg = {"ts": time.time(), "msg": msg, "kind": kind}
        self.touch()

    def snapshot(self):
        with self.lock:
            peers = sorted(self.peers.values(), key=lambda p: (p["alias"].lower(), p["id"]))
            trs = sorted(self.transfers.values(), key=lambda t: -t.t0)
            return {
                "name": self.alias, "port": self.port, "https": self.https, "fingerprint": self.fp,
                "ips": [i[0] for i in self.ips], "dir": self.dir, "pinSet": self.pin != "", "accept": self.accept,
                "peers": [{k: v for k, v in p.items() if k not in ("seen", "fails")} for p in peers],
                "transfers": [t.view() for t in trs], "log": self.log_msg,
            }

    def emitter(self):
        while self.running:
            self.dirty.wait()
            time.sleep(0.12)           # coalesce bursts (upload progress)
            self.dirty.clear()
            self.emit(self.snapshot())

    # ------------------------------------------------------------------ identity
    def setup_identity(self, state_dir):
        os.makedirs(state_dir, mode=0o700, exist_ok=True)
        cert, key = os.path.join(state_dir, "cert.pem"), os.path.join(state_dir, "key.pem")
        idf = os.path.join(state_dir, "identity.json")
        if self.https:
            if not (os.path.exists(cert) and os.path.exists(key)):
                try:
                    subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", key, "-out", cert,
                                    "-days", "3650", "-subj", "/CN=LocalSend User/O=LocalSend"],
                                   check=True, capture_output=True, timeout=60)
                    os.chmod(key, 0o600)
                except Exception as e:
                    self.https = False
                    self.log("HTTPS needs openssl (%s): using plain HTTP" % (e.__class__.__name__), "amber")
            if self.https:
                try:
                    with open(cert) as f:
                        der = ssl.PEM_cert_to_DER_cert(f.read())
                    self.fp = hashlib.sha256(der).hexdigest()
                    self.sctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
                    self.sctx.load_cert_chain(cert, key)
                    # newer LocalSend apps ask the sender for a client certificate (mutual TLS: "certificate required"):
                    # present the same certificate whose fingerprint we announce
                    self.cctx.load_cert_chain(cert, key)
                except Exception as e:
                    self.https = False
                    self.fp = ""
                    self.log("certificate problem (%s): using plain HTTP" % e, "amber")
        if not self.https:
            try:
                self.fp = json.load(open(idf)).get("fingerprint", "")
            except Exception:
                self.fp = ""
            if not re.fullmatch(r"[0-9a-f]{32}", self.fp or ""):
                self.fp = secrets.token_hex(16)
                with open(idf, "w") as f:
                    json.dump({"fingerprint": self.fp}, f)
                os.chmod(idf, 0o600)

    def info(self, full=True):
        d = {"alias": self.alias, "version": VERSION, "deviceModel": self.model, "deviceType": "desktop",
             "fingerprint": self.fp, "download": False}
        if full:
            d["port"] = self.port
            d["protocol"] = "https" if self.https else "http"
        return d

    # ------------------------------------------------------------------ peers
    def add_peer(self, ip, d, port=None, proto=None):
        if not isinstance(d, dict):
            return None
        fp = clean(d.get("fingerprint"), 128)
        if not fp or fp == self.fp:
            return None
        try:
            prt = int(d.get("port") or port or self.port)
        except (TypeError, ValueError):
            return None
        if not 1 <= prt <= 65535:
            return None
        protocol = d.get("protocol") or proto or "https"
        if protocol not in ("http", "https"):
            return None
        dtype = d.get("deviceType")
        peer = {"id": fp, "alias": clean(d.get("alias")) or ip, "deviceModel": clean(d.get("deviceModel")),
                "deviceType": dtype if dtype in DEVICE_TYPES else "desktop", "ip": ip, "port": prt, "protocol": protocol,
                "version": clean(d.get("version"), 12), "seen": time.time(), "fails": 0}
        with self.lock:
            old = self.peers.get(fp)
            self.peers[fp] = peer
            if not old or {k: v for k, v in old.items() if k not in ("seen", "fails")} != \
                          {k: v for k, v in peer.items() if k not in ("seen", "fails")}:
                self.touch()
        return peer

    def connect(self, ip, port, proto, timeout):
        if proto == "https":
            return http.client.HTTPSConnection(ip, port, timeout=timeout, context=self.cctx)
        return http.client.HTTPConnection(ip, port, timeout=timeout)

    @staticmethod
    def describe(e):
        if isinstance(e, ssl.SSLError):
            return "TLS error: %s" % (getattr(e, "reason", None) or e)
        return str(e) or e.__class__.__name__

    def open_conn(self, peer, timeout):
        """A connected connection to the device. If the handshake fails (the device may have switched between HTTPS and
        plain HTTP, or hiccuped) it tries again and then the other protocol, and remembers what worked."""
        first = peer["protocol"]
        order = [first, first, "http" if first == "https" else "https"]
        last = None
        for i, proto in enumerate(order):
            if i:
                time.sleep(0.25)
            c = self.connect(peer["ip"], peer["port"], proto, min(timeout, 10))
            try:
                c.connect()
                c.sock.settimeout(timeout)
                if proto != first:
                    peer["protocol"] = proto
                    with self.lock:
                        cur = self.peers.get(peer["id"])
                        if cur:
                            cur["protocol"] = proto
                            self.touch()
                return c
            except (ssl.SSLError, OSError) as e:
                last = e
                try:
                    c.close()
                except Exception:
                    pass
        raise ConnectionError("cannot connect to %s (%s)" % (peer["alias"], self.describe(last)))

    def probe(self, ip, port, timeout=0.6):
        """GET /info on https, then http. -> (info dict, protocol) or None"""
        try:                                   # nothing listening: skip the two slow protocol attempts
            socket.create_connection((ip, port), timeout=max(0.5, min(timeout, 2.5))).close()
        except OSError:
            return None
        for proto in ("https", "http"):
            c = None
            try:
                c = self.connect(ip, port, proto, timeout)
                c.request("GET", "%s/info?fingerprint=%s" % (API, self.fp))
                r = c.getresponse()
                body = r.read(65536)
                if r.status == 200:
                    d = json.loads(body)
                    if isinstance(d, dict) and d.get("fingerprint"):
                        return d, proto
            except Exception:
                pass
            finally:
                if c:
                    try:
                        c.close()
                    except Exception:
                        pass
        return None

    def probe_add(self, ip, port):
        r = self.probe(ip, port)
        if r and r[0].get("fingerprint") != self.fp:
            return self.add_peer(ip, r[0], port, r[1])
        return None

    def scan(self):
        """HTTP sweep of the local subnets: finds devices when multicast does not get through."""
        self.ips = local_ipv4()
        seen = set()
        jobs = []
        own = {i[0] for i in self.ips}
        for ip, prefix, _ in self.ips:
            a = struct.unpack("!I", socket.inet_aton(ip))[0]
            plen = max(prefix, 24)                     # never sweep more than a /24
            mask = (0xFFFFFFFF << (32 - plen)) & 0xFFFFFFFF
            net = a & mask
            for h in range(1, (1 << (32 - plen)) - 1):
                cand = socket.inet_ntoa(struct.pack("!I", net + h))
                if cand not in own and cand not in seen:
                    seen.add(cand)
                    jobs.append(cand)
        found = list(self.scan_pool.map(lambda h: self.probe_add(h, self.port), jobs))
        return len([f for f in found if f])

    def add_by_address(self, host, port):
        try:
            ip = socket.gethostbyname(str(host).strip())
        except Exception:
            self.log("cannot resolve %s" % clean(host), "red")
            return
        try:
            port = int(port or self.port)
        except (TypeError, ValueError):
            port = self.port
        p = self.probe_add(ip, port) if 1 <= port <= 65535 else None
        if p:
            self.log("added %s" % p["alias"], "green")
        else:
            self.log("no LocalSend device at %s:%s" % (ip, port), "red")

    def prune(self):
        """Forget devices that stopped answering (checked twice, so one lost packet does not remove one)."""
        with self.lock:
            peers = list(self.peers.values())
            busy = {t.peer for t in self.transfers.values() if t.state in ("waiting", "active", "pin")}
        def check(p):
            # a device that spoke to us a moment ago, or that we are talking to, is not checked (a phone that is
            # busy with a transfer or in Wi-Fi power save answers slowly and used to vanish from the list)
            if p["id"] in busy or time.time() - p.get("seen", 0) < 40:
                return
            if self.probe(p["ip"], p["port"], 3):
                p["fails"] = 0
                p["seen"] = time.time()
            else:
                p["fails"] = p.get("fails", 0) + 1
        list(self.scan_pool.map(check, peers))
        with self.lock:
            for fp, p in list(self.peers.items()):
                if p.get("fails", 0) >= 3 and fp not in busy:
                    del self.peers[fp]
                    self.touch()

    # --------------------------------------------------------------- multicast
    def announce(self, announce=True):
        if not self.usock:
            return
        d = self.info(True)
        d["announce"] = announce
        data = json.dumps(d).encode()
        for ip, _, _ in self.ips or [("0.0.0.0", 24, "")]:
            try:
                self.usock.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_IF, socket.inet_aton(ip))
                self.usock.sendto(data, (MCAST, self.port))
            except OSError:
                pass

    def open_multicast(self):
        try:
            s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM, socket.IPPROTO_UDP)
            s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            if hasattr(socket, "SO_REUSEPORT"):
                try:
                    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEPORT, 1)
                except OSError:
                    pass
            s.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_TTL, 1)
            s.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_LOOP, 1)
            s.bind(("", self.port))
            self.usock = s
            if not self.join_groups():
                self.usock = None
                raise OSError("no interface could join the multicast group")
            threading.Thread(target=self.mcast_loop, daemon=True).start()
        except Exception as e:
            self.usock = None
            self.log("multicast discovery is off (%s): devices are found by scanning" % e, "amber")

    def join_groups(self):
        """Join the multicast group on every interface not joined yet (new Wi-Fi address, VPN, ...)."""
        n = 0
        if not self.usock:
            return 0
        for ip, _, _ in self.ips or [("0.0.0.0", 24, "")]:
            if ip in self.joined:
                continue
            try:
                self.usock.setsockopt(socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP, socket.inet_aton(MCAST) + socket.inet_aton(ip))
                self.joined.add(ip)
                n += 1
            except OSError:
                pass
        return n + len(self.joined & {i[0] for i in self.ips})

    def mcast_loop(self):
        while self.running:
            try:
                data, addr = self.usock.recvfrom(65535)
            except OSError:
                if not self.running:
                    return
                time.sleep(0.5)
                continue
            try:
                d = json.loads(data)
            except Exception:
                continue
            if not isinstance(d, dict) or d.get("fingerprint") == self.fp:
                continue
            peer = self.add_peer(addr[0], d)
            if peer and d.get("announce"):
                self.pool.submit(self.reply_announce, peer)

    def reply_announce(self, peer):
        """Tell the device that announced itself that we are here: HTTP register, UDP if that fails."""
        c = None
        try:
            c = self.open_conn(peer, 4)
            body = json.dumps(dict(self.info(True), announce=False)).encode()
            c.request("POST", API + "/register", body, {"Content-Type": "application/json", "Content-Length": str(len(body))})
            c.getresponse().read(65536)
            return
        except Exception:
            pass
        finally:
            if c:
                try:
                    c.close()
                except Exception:
                    pass
        try:
            d = self.info(True)
            d["announce"] = False
            self.usock.sendto(json.dumps(d).encode(), (peer["ip"], self.port))
        except Exception:
            pass

    def refresh(self):
        self.ips = local_ipv4()
        self.announce(True)
        def work():
            n = self.scan()
            self.prune()
            self.log("%d device%s found" % (len(self.peers), "" if len(self.peers) == 1 else "s"), "blue")
        self.pool.submit(work)

    # ------------------------------------------------------------- receiving
    def release(self, t):
        with self.lock:
            if self.active == t.id:
                self.active = None
            self.touch()

    def trim(self):
        with self.lock:
            done = [t for t in self.transfers.values() if t.state not in ("pending", "waiting", "pin", "active")]
            done.sort(key=lambda t: t.t0)
            for t in done[:max(0, len(done) - KEEP)]:
                del self.transfers[t.id]
                self.sessions.pop(t.session, None)

    def pin_blocked(self, ip):
        with self.lock:
            e = self.pin_fail.get(ip)
            if e and time.time() - e[1] > PIN_BLOCK:
                del self.pin_fail[ip]
                return False
            return bool(e and e[0] >= PIN_TRIES)

    def pin_failed(self, ip):
        with self.lock:
            e = self.pin_fail.setdefault(ip, [0, time.time()])
            e[0] += 1

    def prepare_upload(self, ip, pin, body, gone=None):
        """-> (status, json object or None). Blocks until you accept, reject or the sender gives up."""
        if self.pin:
            if self.pin_blocked(ip):
                return 429, {"message": "Too many attempts"}
            if not pin or not hmac.compare_digest(pin.encode(), self.pin.encode()):
                if pin:
                    self.pin_failed(ip)
                return 401, {"message": "Invalid PIN" if pin else "PIN required"}
            with self.lock:
                self.pin_fail.pop(ip, None)
        if not isinstance(body, dict) or not isinstance(body.get("info"), dict) or not isinstance(body.get("files"), dict):
            return 400, {"message": "Request body malformed"}
        files = body["files"]
        if not files or len(files) > MAX_FILES:
            return 400, {"message": "No files"}
        info = body["info"]
        fp = clean(info.get("fingerprint"), 128)
        if fp and fp == self.fp:
            return 412, {"message": "Self-discovered"}

        t = Transfer("recv", fp, clean(info.get("alias")) or ip)
        t.peer_info = {"ip": ip, "deviceModel": clean(info.get("deviceModel"))}
        total = 0
        for fid, f in files.items():
            if not isinstance(f, dict):
                return 400, {"message": "Request body malformed"}
            try:
                size = int(f.get("size") or 0)
            except (TypeError, ValueError):
                return 400, {"message": "Request body malformed"}
            if size < 0:
                return 400, {"message": "Request body malformed"}
            fid = clean(fid, 100)
            if not fid:
                return 400, {"message": "Request body malformed"}
            sha = f.get("sha256")
            t.files[fid] = {"id": fid, "name": safe_rel(f.get("fileName")), "size": size, "type": clean(f.get("fileType"), 100),
                            "sha": sha.lower() if isinstance(sha, str) and re.fullmatch(r"[0-9a-fA-F]{64}", sha) else "",
                            "token": secrets.token_urlsafe(24), "state": "new"}
            total += size
        preview = None
        if len(files) == 1:
            f0 = next(iter(files.values()))
            if isinstance(f0.get("preview"), str) and str(f0.get("fileType", "")).startswith("text/"):
                preview = f0["preview"]
        if preview is not None:
            t.text = CTRL.sub(lambda m: "\n" if m.group() in "\n\r\t" else "", preview)[:65536]
            t.name = "Message"
        else:
            t.name = next(iter(t.files.values()))["name"] if len(t.files) == 1 else "%d files" % len(t.files)
            t.total = total
            try:
                os.makedirs(self.dir, exist_ok=True)
                if total > shutil.disk_usage(self.dir).free:
                    return 507, {"message": "Not enough space"}
            except OSError as e:
                return 500, {"message": "Cannot write to the download folder: %s" % e.strerror}

        with self.lock:
            if self.active:
                return 409, {"message": "Blocked by another session"}
            self.active = t.id
            self.transfers[t.id] = t
            auto = self.accept == "auto"
            if auto:
                t.decision = "accept"
            t.session = secrets.token_urlsafe(16)
            self.sessions[t.session] = t
            self.touch()

        if not auto:
            deadline = time.time() + ASK_TIMEOUT
            while not t.event.wait(1.0):
                if time.time() > deadline:
                    break
                if gone and gone():             # the sender gave up (closed its app, lost Wi-Fi): do not keep asking
                    t.cancel = True
                    t.error = "the sender cancelled"
                    break
        if t.decision != "accept" or t.cancel:
            with self.lock:
                if t.state == "pending":
                    t.state = "rejected" if t.decision == "reject" else "cancelled" if t.cancel else "rejected"
                    if t.decision is None and not t.cancel:
                        t.error = "not answered in time"
            self.release(t)
            self.trim()
            return 403, {"message": "File request declined"}

        if preview is not None:
            t.state = "done"
            self.release(t)
            self.trim()
            return 204, None
        t.state = "active"
        t.last = time.time()
        self.touch()
        return 200, {"sessionId": t.session, "files": {fid: f["token"] for fid, f in t.files.items()}}

    def receive_file(self, h, q):
        """POST /upload: the body is the file."""
        t = self.sessions.get(q.get("sessionId", ""))
        f = t.files.get(q.get("fileId", "")) if t else None
        if not t or not f:
            return 404, {"message": "Unknown session or file"}
        if not hmac.compare_digest(f["token"].encode(), q.get("token", "").encode()):
            return 403, {"message": "Invalid token"}
        if t.state != "active" or f["state"] != "new":
            return 409, {"message": "Not accepted or already received"}
        chunked = "chunked" in (h.headers.get("Transfer-Encoding") or "").lower()
        try:
            length = int(h.headers.get("Content-Length") or -1)
        except ValueError:
            length = -1
        if not chunked and length != f["size"]:
            t.state, t.error = "failed", "the sender announced %d bytes but sent a body of %d" % (f["size"], length)
            self.release(t)
            self.touch()
            return 400, {"message": "Wrong size"}
        f["state"] = "receiving"
        t.name = f["name"]
        target = os.path.join(self.dir, f["name"])
        tmp = None
        try:
            os.makedirs(os.path.dirname(target), exist_ok=True)
            real = os.path.realpath(os.path.dirname(target))
            if os.path.commonpath([real, os.path.realpath(self.dir)]) != os.path.realpath(self.dir):
                raise OSError("path outside the download folder")
            tmp = os.path.join(real, ".%s.part" % uuid.uuid4().hex[:10])
            sha = hashlib.sha256() if f["sha"] else None
            src = ChunkedReader(h.rfile) if chunked else h.rfile
            left = f["size"] if not chunked else None          # chunked: read until the last chunk, then compare the size
            got = 0
            with open(tmp, "wb") as out:
                while chunked or left > 0:
                    if t.cancel:
                        raise InterruptedError("cancelled")
                    chunk = src.read(65536 if chunked else min(65536, left))
                    if not chunk:
                        if chunked:
                            break
                        raise ConnectionError("connection closed")
                    out.write(chunk)
                    if sha:
                        sha.update(chunk)
                    got += len(chunk)
                    if not chunked:
                        left -= len(chunk)
                    t.done += len(chunk)
                    t.last = time.time()
                    self.touch()
            if chunked and got != f["size"]:
                raise ValueError("received %d bytes, announced %d" % (got, f["size"]))
            if sha and sha.hexdigest() != f["sha"]:
                raise ValueError("checksum does not match")
            final = os.path.join(real, os.path.basename(target))
            while True:
                final = unique_path(final)
                try:
                    os.link(tmp, final)
                    os.unlink(tmp)
                    break
                except FileExistsError:
                    continue
                except OSError:
                    os.rename(tmp, final)
                    break
            tmp = None
            f["state"] = "done"
            t.saved.append(final)
            with self.lock:
                if all(x["state"] == "done" for x in t.files.values()):
                    t.state = "done"
                    t.name = t.name if len(t.files) == 1 else "%d files" % len(t.files)
                    self.release(t)
                    self.trim()
            self.touch()
            return 200, None
        except Exception as e:
            f["state"] = "failed"
            if t.state == "active":
                t.state = "cancelled" if t.cancel else "failed"
                t.error = "" if t.cancel else str(e)
            self.release(t)
            h.close_connection = True
            return 500, {"message": str(e)}
        finally:
            if tmp:
                try:
                    os.unlink(tmp)
                except OSError:
                    pass

    def cancel_session(self, sid):
        t = self.sessions.get(sid)
        if t and t.state in ("pending", "active"):
            t.cancel = True
            if t.state == "active":
                t.state = "cancelled"
            t.event.set()
            self.release(t)

    # --------------------------------------------------------------- sending
    def collect(self, paths):
        """[(path, relative name)] for files and, recursively, folders."""
        out = []
        for p in paths:
            p = os.path.expanduser(str(p))
            if os.path.isdir(p):
                root = os.path.dirname(os.path.abspath(p))
                for dp, dn, fn in os.walk(p):
                    dn[:] = sorted(d for d in dn if not os.path.islink(os.path.join(dp, d)))
                    for n in sorted(fn):
                        fp = os.path.join(dp, n)
                        if os.path.isfile(fp) and not os.path.islink(fp):
                            out.append((fp, os.path.relpath(fp, root)))
                        if len(out) >= MAX_FILES:
                            return out
            elif os.path.isfile(p):
                out.append((p, os.path.basename(p)))
        return out

    def start_send(self, peer_id, paths, text):
        with self.lock:
            peer = self.peers.get(peer_id)
        if not peer:
            self.log("that device is gone, refresh the list", "red")
            return
        t = Transfer("send", peer["id"], peer["alias"])
        files, sources = {}, {}
        text = text if isinstance(text, str) else ""
        if text:
            raw = text.encode("utf-8")
            fid = uuid.uuid4().hex
            files[fid] = {"id": fid, "fileName": fid + ".txt", "size": len(raw), "fileType": "text/plain", "preview": text}
            sources[fid] = raw
            t.text = text
            t.name = "Message"
        else:
            found = self.collect(paths if isinstance(paths, list) else [])
            if not found:
                self.log("nothing to send", "amber")
                return
            for path, rel in found:
                fid = uuid.uuid4().hex
                try:
                    size = os.path.getsize(path)
                except OSError:
                    continue
                files[fid] = {"id": fid, "fileName": rel.replace(os.sep, "/"), "size": size,
                              "fileType": mimetypes.guess_type(path)[0] or "application/octet-stream"}
                sources[fid] = path
            if not files:
                self.log("nothing to send", "amber")
                return
            t.name = next(iter(files.values()))["fileName"] if len(files) == 1 else "%d files" % len(files)
            t.total = sum(f["size"] for f in files.values())
        t.files = {k: {"id": k, "name": v["fileName"], "size": v["size"]} for k, v in files.items()}
        t.params = {"files": files, "sources": sources}
        with self.lock:
            self.transfers[t.id] = t
            self.touch()
        self.pool.submit(self.run_send, t, "")

    def retry(self, tid, pin):
        t = self.transfers.get(tid)
        if t and t.dir == "send" and t.state == "pin" and t.params:
            t.state = "waiting"
            t.error = ""
            self.touch()
            self.pool.submit(self.run_send, t, str(pin or ""))

    def run_send(self, t, pin):
        with self.lock:
            peer = self.peers.get(t.peer)
        if not peer:
            t.state, t.error = "failed", "device not found"
            self.touch()
            return
        files, sources = t.params["files"], t.params["sources"]
        t.done = 0
        t.cancel = False
        sid = ""
        try:
            body = json.dumps({"info": self.info(True), "files": files}).encode()
            url = API + "/prepare-upload" + ("?pin=" + quote(pin, safe="") if pin else "")
            t0 = time.time()
            for attempt in (0, 1):
                c = None
                try:
                    c = self.open_conn(peer, ASK_TIMEOUT + 15)
                    t.conn = c
                    c.request("POST", url, body, {"Content-Type": "application/json", "Content-Length": str(len(body))})
                    r = c.getresponse()
                    raw = r.read(MAX_BODY)
                    break
                except (ssl.SSLError, ConnectionError, http.client.HTTPException) as e:
                    # failed at once (not while the other user was deciding): the device may have changed protocol or
                    # port, ask it again who it is and try one more time
                    if attempt or t.cancel or time.time() - t0 > 8:
                        raise
                    found = self.probe(peer["ip"], peer["port"], 3)
                    if not found:
                        raise
                    peer = self.add_peer(peer["ip"], found[0], peer["port"], found[1]) or peer
                finally:
                    if c:
                        try:
                            c.close()
                        except Exception:
                            pass
            t.conn = None
            if t.cancel:
                raise InterruptedError("cancelled")
            if r.status == 401:
                t.state = "pin"
                t.pin_wrong = bool(pin)
                t.error = "wrong PIN" if pin else ""
                self.touch()
                return
            if r.status == 204:
                t.state = "done"
                t.done = t.total
                self.touch()
                self.log("sent to %s" % t.peer_name, "green")
                return
            if r.status != 200:
                msg = {403: "declined by %s" % t.peer_name, 409: "%s is busy with another transfer" % t.peer_name,
                       429: "too many attempts, try again later", 507: "not enough space on %s" % t.peer_name}.get(r.status, "error %d" % r.status)
                t.state = "rejected" if r.status == 403 else "failed"
                t.error = msg
                self.touch()
                return
            resp = json.loads(raw)
            sid = str(resp.get("sessionId", ""))
            tokens = resp.get("files") or {}
            t.state = "active"
            self.touch()
            for fid, f in files.items():
                tok = tokens.get(fid)
                if not tok:
                    continue                   # the other device skipped this file
                t.name = f["fileName"]
                self.upload_one(t, peer, sid, fid, tok, f, sources[fid])
            t.state = "done"
            t.name = next(iter(files.values()))["fileName"] if len(files) == 1 else "%d files" % len(files)
            self.touch()
            self.log("sent %s to %s" % (t.name, t.peer_name), "green")
        except InterruptedError:
            t.state = "cancelled"
            t.error = ""
            self.touch()
            if sid:
                self.post_cancel(peer, sid)
        except Exception as e:
            if t.cancel:
                t.state, t.error = "cancelled", ""
            else:
                t.state, t.error = "failed", self.describe(e)
            self.touch()
            if sid:
                self.post_cancel(peer, sid)
        finally:
            t.conn = None
            self.trim()

    def upload_one(self, t, peer, sid, fid, tok, f, src):
        c = self.open_conn(peer, 60)
        t.conn = c
        try:
            c.putrequest("POST", "%s/upload?sessionId=%s&fileId=%s&token=%s" % (API, quote(sid, safe=""), quote(fid, safe=""), quote(tok, safe="")))
            c.putheader("Content-Type", f["fileType"])
            c.putheader("Content-Length", str(f["size"]))
            c.endheaders()
            if isinstance(src, bytes):
                c.send(src)
                t.done += len(src)
            else:
                with open(src, "rb") as fh:
                    while True:
                        if t.cancel:
                            raise InterruptedError("cancelled")
                        chunk = fh.read(65536)
                        if not chunk:
                            break
                        c.send(chunk)
                        t.done += len(chunk)
                        t.last = time.time()
                        self.touch()
            r = c.getresponse()
            r.read(65536)
            if r.status != 200:
                raise IOError("%s refused %s (%d)" % (t.peer_name, f["fileName"], r.status))
        finally:
            try:
                c.close()
            except Exception:
                pass
            t.conn = None

    def post_cancel(self, peer, sid):
        try:
            c = self.open_conn(peer, 3)
            c.request("POST", "%s/cancel?sessionId=%s" % (API, quote(sid, safe="")), b"", {"Content-Length": "0"})
            c.getresponse().read(1024)
            c.close()
        except Exception:
            pass

    # --------------------------------------------------------------- commands
    def decide(self, tid, what):
        t = self.transfers.get(tid)
        if t and t.dir == "recv" and t.state == "pending":
            t.decision = what
            t.event.set()

    def cancel(self, tid):
        t = self.transfers.get(tid)
        if not t:
            return
        if t.dir == "recv":
            if t.state == "pending":
                t.decision = "reject"
                t.event.set()
            elif t.state == "active":
                t.cancel = True
                t.state = "cancelled"
                self.release(t)
        else:
            if t.state in ("waiting", "active"):
                t.cancel = True
                c = t.conn
                if c:
                    try:
                        c.close()
                    except Exception:
                        pass
            elif t.state == "pin":
                t.state = "cancelled"
        self.touch()

    def dismiss(self, tid):
        """Remove one finished transfer from the list (a running one is cancelled first)."""
        t = self.transfers.get(tid)
        if not t:
            return
        if t.state in ("pending", "waiting", "pin", "active"):
            self.cancel(tid)
            if t.state in ("pending", "waiting", "active"):
                return              # it settles by itself; dismiss again once it is finished
        with self.lock:
            self.transfers.pop(tid, None)
            self.sessions.pop(t.session, None)
            self.touch()

    def clear(self):
        with self.lock:
            for tid, t in list(self.transfers.items()):
                if t.state not in ("pending", "waiting", "pin", "active"):
                    del self.transfers[tid]
                    self.sessions.pop(t.session, None)
            self.touch()

    def apply_config(self, c):
        if isinstance(c.get("dir"), str) and c["dir"].strip():
            self.dir = os.path.expanduser(c["dir"].strip())
        if "pin" in c:
            self.pin = str(c["pin"] or "")[:32]
        if c.get("accept") in ("ask", "auto"):
            self.accept = c["accept"]
        self.touch()

    def handle(self, cmd):
        name = cmd.get("cmd")
        if name == "refresh":
            self.refresh()
        elif name == "config":
            self.apply_config(cmd)
        elif name == "add_peer":
            self.pool.submit(self.add_by_address, cmd.get("host", ""), cmd.get("port"))
        elif name == "send":
            self.pool.submit(self.start_send, cmd.get("id"), cmd.get("paths"), cmd.get("text"))
        elif name == "retry":
            self.retry(cmd.get("tid"), cmd.get("pin"))
        elif name == "accept":
            self.decide(cmd.get("tid"), "accept")
        elif name == "reject":
            self.decide(cmd.get("tid"), "reject")
        elif name == "cancel":
            self.cancel(cmd.get("tid"))
        elif name == "dismiss":
            self.dismiss(cmd.get("tid"))
        elif name == "clear":
            self.clear()
        elif name == "quit":
            self.shutdown()

    # --------------------------------------------------------------- housekeeping
    def housekeeping(self):
        n = 0
        while self.running:
            time.sleep(5)
            n += 1
            now = time.time()
            with self.lock:
                trs = list(self.transfers.values())
            for t in trs:
                if t.dir == "recv" and t.state == "active" and now - t.last > IDLE_TIMEOUT:
                    t.state, t.error, t.cancel = "failed", "timed out", True
                    self.release(t)
                if t.dir == "recv" and t.state == "pending" and now - t.t0 > ASK_TIMEOUT + 10:
                    t.event.set()
            if n % 3 == 0:                  # a device that switched off disappears after ~30 s (two missed checks)
                self.pool.submit(self.prune)
            if n % 6 == 0:
                self.announce(True)         # keep the other devices (and their lists) aware of us
            if n % 6 == 3:
                ips = local_ipv4()
                if {i[0] for i in ips} != {i[0] for i in self.ips}:       # the network changed (Wi-Fi reconnect, VPN)
                    self.ips = ips
                    self.joined &= {i[0] for i in ips}
                    self.join_groups()
                    self.announce(True)
                    self.pool.submit(self.refresh)

    def shutdown(self):
        self.running = False
        for t in list(self.transfers.values()):
            t.cancel = True
            t.event.set()
        try:
            if self.server:
                threading.Thread(target=self.server.shutdown, daemon=True).start()
        except Exception:
            pass
        os._exit(0)


# ------------------------------------------------------------------ HTTP server
def make_handler(D):
    class Handler(http.server.BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"
        server_version = "LocalSend"
        timeout = 60

        def setup(self):
            if D.sctx:
                self.request.settimeout(15)
                self.request = D.sctx.wrap_socket(self.request, server_side=True)
            super().setup()

        def log_message(self, *a):
            pass

        def reply(self, code, obj=None):
            data = b"" if obj is None else json.dumps(obj).encode()
            self.send_response(code)
            if code != 204:
                if data:
                    self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(data)))
            if self.close_connection:
                self.send_header("Connection", "close")
            self.end_headers()
            if data and code != 204:
                self.wfile.write(data)

        def peer_gone(self):
            """True once the other side has closed the connection (we are only waiting for the user, it sends nothing)."""
            sock = self.request
            try:
                if not select.select([sock], [], [], 0)[0]:
                    return False
                old = sock.gettimeout()
                sock.settimeout(0)
                try:
                    return sock.recv(1) == b""
                finally:
                    sock.settimeout(old)
            except (ssl.SSLWantReadError, ssl.SSLWantWriteError, BlockingIOError):
                return False
            except (OSError, ValueError):
                return True

        def body_json(self):
            try:
                n = int(self.headers.get("Content-Length") or 0)
            except ValueError:
                n = -1
            if n < 0 or n > MAX_BODY:
                return None
            try:
                return json.loads(self.rfile.read(n) or b"null")
            except Exception:
                return None

        def route(self, method):
            u = urlparse(self.path)
            q = {k: v[0] for k, v in parse_qs(u.query).items()}
            ip = self.client_address[0]
            if os.environ.get("LOCALSEND_DEBUG"):          # run the daemon by hand with LOCALSEND_DEBUG=1 to see what a sender does
                hd = {k: v for k, v in self.headers.items() if k.lower() in ("content-length", "transfer-encoding", "content-type", "expect", "connection")}
                sys.stderr.write("[localsend] %s %s %s %s\n" % (ip, method, self.path.split("token=")[0], hd))
                sys.stderr.flush()
            p = u.path.rstrip("/")
            for v in ("/api/localsend/v2", "/api/localsend/v1"):
                if p.startswith(v):
                    p = p[len(v):]
                    break
            else:
                return self.reply(404, {"message": "Not found"})
            try:
                if method == "GET" and p == "/info":
                    if q.get("fingerprint") and q["fingerprint"] == D.fp:
                        return self.reply(412, {"message": "Self-discovered"})
                    return self.reply(200, D.info(False))
                if method == "POST" and p == "/register":
                    d = self.body_json()
                    if d is None:
                        return self.reply(400, {"message": "Request body malformed"})
                    D.add_peer(ip, d)
                    return self.reply(200, D.info(True))
                if method == "POST" and p == "/prepare-upload":
                    d = self.body_json()
                    if d is None:
                        return self.reply(400, {"message": "Request body malformed"})
                    code, obj = D.prepare_upload(ip, q.get("pin", ""), d, self.peer_gone)
                    return self.reply(code, obj)
                if method == "POST" and p == "/upload":
                    code, obj = D.receive_file(self, q)
                    if code >= 400 and code != 500:
                        self.close_connection = True       # the body was not read: do not reuse the connection
                    return self.reply(code, obj)
                if method == "POST" and p == "/cancel":
                    D.cancel_session(q.get("sessionId", ""))
                    return self.reply(200, None)
                return self.reply(404, {"message": "Not found"})
            except (BrokenPipeError, ConnectionError, ssl.SSLError, socket.timeout):
                self.close_connection = True
            except Exception as e:
                self.close_connection = True
                try:
                    self.reply(500, {"message": e.__class__.__name__})
                except Exception:
                    pass

        def do_GET(self):  self.route("GET")
        def do_POST(self): self.route("POST")

    return Handler


class Server(http.server.ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True
    request_queue_size = 32

    def handle_error(self, request, client_address):
        pass            # a failed TLS handshake or a dropped connection is not an error worth a traceback


# ------------------------------------------------------------------ main
def main():
    ap = argparse.ArgumentParser(description="LocalSend backend for victoria-shell")
    ap.add_argument("--daemon", action="store_true")
    ap.add_argument("--state-dir", default=os.path.expanduser("~/.local/state/victoria-shell/localsend"))
    ap.add_argument("--no-discovery", action="store_true", help="no multicast and no scan (tests)")
    args = ap.parse_args()
    if not args.daemon:
        ap.print_help()
        return 2

    D = Daemon(args)
    # the first line is the configuration
    first = sys.stdin.readline()
    if not first:
        return 0
    try:
        cfg = json.loads(first)
        assert cfg.get("cmd") == "config"
    except Exception:
        print("first line on stdin must be a config command", file=sys.stderr)
        return 2
    D.apply_config(cfg)
    try:
        D.port = int(cfg.get("port") or 53317)
    except (TypeError, ValueError):
        D.port = 53317
    D.https = bool(cfg.get("https", True))
    try:
        D.alias = clean(cfg.get("alias"), 40) or socket.gethostname()[:40]
        with open("/sys/devices/virtual/dmi/id/product_name") as f:
            D.model = clean(f.read(), 40) or "Linux"
    except Exception:
        D.model = "Linux"
    D.setup_identity(args.state_dir)
    D.ips = local_ipv4()

    try:
        os.makedirs(D.dir, exist_ok=True)
        D.server = Server(("0.0.0.0", D.port), make_handler(D))
    except OSError as e:
        D.emit({"fatal": "cannot listen on port %d: %s%s" % (D.port, e.strerror or e,
                " (is the LocalSend app running on this computer? change the port in Settings)" if e.errno == 98 else "")})
        return 1
    threading.Thread(target=D.server.serve_forever, daemon=True).start()
    threading.Thread(target=D.emitter, daemon=True).start()
    threading.Thread(target=D.housekeeping, daemon=True).start()
    if not args.no_discovery:
        D.open_multicast()
        for delay in (0.1, 0.6, 2.0):
            threading.Timer(delay, D.announce, (True,)).start()
        threading.Timer(1.5, D.refresh).start()
    D.touch()

    for line in sys.stdin:
        try:
            cmd = json.loads(line)
            if isinstance(cmd, dict):
                D.handle(cmd)
        except Exception as e:
            D.log("bad command: %s" % e.__class__.__name__, "red")
    D.shutdown()      # stdin closed: the bar is gone
    return 0


if __name__ == "__main__":
    sys.exit(main())
