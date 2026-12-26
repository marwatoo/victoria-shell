"""IPTV: M3U parsing, stream checks, export."""
import hashlib
import re
import urllib.parse
import urllib.request

from .config import UA

ATTR_RE = re.compile(r'([\w-]+)="([^"]*)"')
FIELDS = (("tvg-id", "tvg"), ("tvg-logo", "logo"), ("group-title", "group"),
          ("http-referrer", "ref"), ("http-user-agent", "ua"))


def parse_m3u(text):
    out, cur = [], {}
    for line in map(str.strip, text.lstrip("\ufeff").splitlines()):
        if line.startswith("#EXTINF"):
            attrs = dict(ATTR_RE.findall(line))
            cur = {key: attrs.get(attr, "") for attr, key in FIELDS}
            cur["name"] = ATTR_RE.sub("", line).partition(",")[2].strip()
        elif line.startswith("#EXTVLCOPT:"):
            key, _, value = line[11:].partition("=")
            if key in ("http-referrer", "http-user-agent"):
                cur["ref" if key == "http-referrer" else "ua"] = value
        elif line and not line.startswith("#"):
            if "://" in line:
                out.append({**cur, "url": line, "name": cur.get("name") or line,
                            "id": "iptv:" + hashlib.sha1(line.encode()).hexdigest()[:16]})
            cur = {}
    return out


def channel_groups(channel):
    """group-title may list several groups: "News;Sports"."""
    return [g.strip() for g in channel.get("group", "").split(";") if g.strip()] or ["Other"]


def initials(name):
    """Stand-in for a missing logo: "BBC One (720p)" -> "BO"."""
    words = re.findall(r"\w+", re.sub(r"\([^)]*\)|\[[^\]]*\]", " ", name))
    return "".join(w[0] for w in words[:2]).upper() or "TV"


def export_m3u(channels):
    lines = ["#EXTM3U"]
    for c in channels:
        attrs = "".join(f' {attr}="{c[key]}"' for attr, key in FIELDS if c.get(key))
        lines.append(f"#EXTINF:-1{attrs},{c['name']}")
        for key, opt in (("ref", "http-referrer"), ("ua", "http-user-agent")):
            if c.get(key):
                lines.append(f"#EXTVLCOPT:{opt}={c[key]}")
        lines.append(c["url"])
    return "\n".join(lines) + "\n"


def _fetch(url, channel):
    headers = {"User-Agent": channel.get("ua") or UA}
    if channel.get("ref"):
        headers["Referer"] = channel["ref"]
    with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=8) as r:
        return r.geturl(), r.read(65536)


def check_stream(channel):
    """True = answers with media, False = broken, None = can't be tested (rtmp etc.)."""
    url = channel["url"]
    if not url.lower().startswith(("http://", "https://")):
        return None
    try:
        for _level in range(3):       # master playlist -> variant -> segments
            url, data = _fetch(url, channel)
            if not data.lstrip(b"\xef\xbb\xbf \r\n").startswith(b"#EXTM3U"):
                return bool(data) and not data.lstrip().startswith(b"<")
            entries = [l.strip() for l in data.decode("utf-8", "replace").splitlines()
                       if l.strip() and not l.startswith("#")]
            if not entries:
                return False
            if b"#EXT-X-STREAM-INF" not in data:
                return True
            url = urllib.parse.urljoin(url, entries[0])
        return True
    except Exception:
        return False
