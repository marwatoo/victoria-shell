#!/bin/sh
# Called by MicroTheme.qml.  $1 = colorscheme file path, $2 = its new content, $3 = micro's settings.json path, $4 = the live-reload plugin (marwatu-micro.lua),
# $5 = "on" (default) or "off" (following switched off: settings.json gets your previous colorscheme back)
f="$1"; body="$2"; settings="$3"; plugin="$4"; mode="${5:-on}"
name=$(basename "$f" .micro)
d=$(dirname "$f"); mkdir -p "$d" "$(dirname "$settings")"

if [ "$mode" = off ]; then
    command -v python3 >/dev/null 2>&1 || exit 0
    python3 - "$settings" "$name" <<'PY'
import json, os, sys
path, name = sys.argv[1], sys.argv[2]
try:
    with open(path) as fh:
        data = json.loads(fh.read() or "{}")
except Exception:
    sys.exit(0)
if data.get("colorscheme") != name:
    sys.exit(0)                       # you already chose something else: leave it
prev = None
try:
    with open(path + ".marwatu-bak") as fh:
        prev = json.loads(fh.read() or "{}").get("colorscheme")
except Exception:
    pass
if prev and prev != name:
    data["colorscheme"] = prev
else:
    data.pop("colorscheme", None)     # micro falls back to its default scheme
with open(path + ".tmp", "w") as fh:
    json.dump(data, fh, indent=4)
    fh.write("\n")
os.replace(path + ".tmp", path)
PY
    exit 0
fi

# only touch the file (and so wake the live-reload plugins) when the colours really changed
printf '%s\n' "$body" > "$f.tmp"
if cmp -s "$f.tmp" "$f" 2>/dev/null; then rm -f "$f.tmp"; else mv "$f.tmp" "$f"; fi

# make micro use the scheme: set "colorscheme" in settings.json (done once; a backup settings.json.marwatu-bak is kept).
# Only that one key is touched; if the file is not plain JSON (hand-edited with comments) it is left alone and you are told.
# live reload for micro windows that are already open: a tiny plugin that watches the scheme file
if [ -n "$plugin" ] && [ -f "$plugin" ]; then
    pd="$(dirname "$settings")/plug/mangolive"
    cmp -s "$plugin" "$pd/mangolive.lua" 2>/dev/null || { mkdir -p "$pd" && cp "$plugin" "$pd/mangolive.lua"; }
fi

command -v python3 >/dev/null 2>&1 || { notify-send -a victoria-shell "micro theme" "python3 not found: add \"colorscheme\": \"$name\" to $settings yourself." 2>/dev/null; exit 0; }
python3 - "$settings" "$name" <<'PY'
import json, os, shutil, subprocess, sys
path, name = sys.argv[1], sys.argv[2]
data = {}
if os.path.exists(path):
    try:
        with open(path) as fh:
            txt = fh.read()
        data = json.loads(txt) if txt.strip() else {}
    except Exception:
        subprocess.run(["notify-send", "-a", "victoria-shell", "micro theme",
                        "%s is not valid JSON: set \"colorscheme\": \"%s\" there yourself." % (path, name)])
        sys.exit(0)
if data.get("colorscheme") == name:
    sys.exit(0)
if os.path.exists(path) and not os.path.exists(path + ".marwatu-bak"):
    shutil.copy(path, path + ".marwatu-bak")
data["colorscheme"] = name
with open(path + ".tmp", "w") as fh:
    json.dump(data, fh, indent=4)
    fh.write("\n")
os.replace(path + ".tmp", path)
PY
exit 0
