#!/usr/bin/env python3
"""Edit ONE bind line of a mango config file for the MARWATU settings window (Shortcuts page).

usage:  marwatu-editbind.py replace|disable|enable  FILE  KEY  VALUE  [NEWVALUE]

  replace   `KEY=VALUE`  ->  `KEY=NEWVALUE`
  disable   `KEY=VALUE`  ->  `# [MARWATU disabled] KEY=VALUE`          (kept in the file, mango ignores it)
  enable    `# [MARWATU disabled] KEY=VALUE`  ->  `KEY=VALUE`

Only the first matching line is touched, everything else in the file stays byte for byte the same.
A copy of the original file is saved once as FILE.marwatu-bak. Symlinked configs are edited through the link.
Exit code 0 = done, 2 = the line was not found, 3 = could not read / write.  A short message goes to stdout.
"""
import os
import re
import shutil
import sys
import tempfile

TAG = "# [MARWATU disabled] "
LINE_RE = re.compile(r"^(\s*)([A-Za-z_][A-Za-z_0-9\-]*)\s*=\s*(.*?)\s*$")
OFF_RE = re.compile(r"^(\s*)#\s*\[MARWATU disabled\]\s*([A-Za-z_][A-Za-z_0-9\-]*)\s*=\s*(.*?)\s*$")


def main(argv):
    if len(argv) < 5 or argv[1] not in ("replace", "disable", "enable"):
        print("usage: marwatu-editbind.py replace|disable|enable FILE KEY VALUE [NEWVALUE]")
        return 3
    mode, path, key, value = argv[1], argv[2], argv[3], argv[4]
    new_value = argv[5] if len(argv) > 5 else ""
    real = os.path.realpath(os.path.expanduser(path))

    try:
        with open(real, "r", encoding="utf-8", newline="") as fh:
            text = fh.read()
    except OSError as e:
        print("Cannot read %s: %s" % (path, e.strerror or e))
        return 3

    lines = text.split("\n")
    pattern = OFF_RE if mode == "enable" else LINE_RE
    hit = -1
    for i, raw in enumerate(lines):
        line = raw.rstrip("\r")
        m = pattern.match(line)
        if not m:
            continue
        if mode != "enable" and line.lstrip().startswith("#"):
            continue
        if m.group(2) == key and m.group(3) == value:
            hit = i
            break
    if hit < 0:
        print("The line  %s=%s  is no longer in %s. Read the config again." % (key, value, os.path.basename(real)))
        return 2

    cr = "\r" if lines[hit].endswith("\r") else ""
    indent = pattern.match(lines[hit].rstrip("\r")).group(1)
    if mode == "replace":
        lines[hit] = "%s%s=%s%s" % (indent, key, new_value, cr)
    elif mode == "disable":
        lines[hit] = "%s%s%s=%s%s" % (indent, TAG, key, value, cr)
    else:
        lines[hit] = "%s%s=%s%s" % (indent, key, value, cr)

    try:
        bak = real + ".marwatu-bak"
        if not os.path.exists(bak):
            shutil.copy2(real, bak)
        fd, tmp = tempfile.mkstemp(prefix=".marwatu-", dir=os.path.dirname(real))
        with os.fdopen(fd, "w", encoding="utf-8", newline="") as out:
            out.write("\n".join(lines))
        shutil.copymode(real, tmp)
        os.replace(tmp, real)
    except OSError as e:
        print("Cannot write %s: %s" % (path, e.strerror or e))
        try:
            os.unlink(tmp)
        except Exception:
            pass
        return 3
    print("ok")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
