#!/usr/bin/env python3
"""iptv.py list | import <file|url> | check | prune | remove <id> | clear | export <file>"""
import json, os, sys, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from tube.iptv import UA, parse_m3u, check_stream, export_m3u
F = Path.home() / ".local/state/victoria-shell/iptv.json"
cmd, arg = (sys.argv[1:] + ["list"])[0], (sys.argv[2:] + [""])[0]
try: ch = json.loads(F.read_text())
except FileNotFoundError: ch = []
msg = ""
try:
    if cmd == "import":
        if arg.startswith(("http://", "https://")):
            data = urllib.request.urlopen(urllib.request.Request(arg, headers={"User-Agent": UA}), timeout=30).read()
        else:
            data = Path(arg.removeprefix("file://")).expanduser().read_bytes()
        have = {c["url"] for c in ch}
        new = list({c["url"]: c for c in parse_m3u(data.decode("utf-8", "replace")) if c["url"] not in have}.values())
        ch += new; msg = f"Added {len(new)} channels"
    elif cmd == "check":
        with ThreadPoolExecutor(24) as pool:
            for c, ok in zip(ch, pool.map(check_stream, ch)): c["ok"] = ok
        msg = f"{sum(c['ok'] is False for c in ch)} broken"
    elif cmd == "prune": ch = [c for c in ch if c.get("ok") is not False]
    elif cmd == "remove": ch = [c for c in ch if c["id"] != arg]
    elif cmd == "clear": ch = []
    elif cmd == "export":
        Path(arg).expanduser().write_text(export_m3u(ch)); msg = "Exported to " + arg
    if cmd not in ("list", "export"):
        F.parent.mkdir(parents=True, exist_ok=True)
        tmp = F.with_suffix(".tmp"); tmp.write_text(json.dumps(ch)); os.replace(tmp, F)
except Exception as e: msg = f"Error: {e}"
print(json.dumps({"channels": ch, "msg": msg}))
