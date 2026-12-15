#!/bin/sh
# Catches typos in the QML files before a reload fails.
#   ./lint.sh            check every .qml file in this folder and its sub-folders
#   ./lint.sh services/Net.qml    check only the files you name
# Debian 13:  sudo apt install qt6-declarative-dev-tools   (provides qmllint)
# Quickshell's own types (Quickshell, Quickshell.Io ...) are not known to plain qmllint, so "import not found"
# and the warnings that follow from it are hidden; real typos (unknown properties, syntax errors) are shown.
cd "$(dirname "$0")" || exit 1

QMLLINT=$(command -v qmllint6 || command -v qmllint || ls /usr/lib/qt6/bin/qmllint 2>/dev/null)
if [ -z "$QMLLINT" ]; then
    echo "qmllint not found. Install it with: sudo apt install qt6-declarative-dev-tools" >&2
    exit 127
fi

[ $# -eq 0 ] && set -- $(find . -name "*.qml" | sort)
status=0
for f in "$@"; do
    out=$("$QMLLINT" "$f" 2>&1 | grep -v -i "could not find\|import.*not found\|Failed to import\|unqualified\|not resolved\|is not a type\|Quickshell" | grep -E "^(Error|Warning)")
    if [ -n "$out" ]; then
        echo "== $f"; echo "$out"; status=1
    fi
done
[ $status -eq 0 ] && echo "qmllint: no problems found in $# file(s)"
exit $status
