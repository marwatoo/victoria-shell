#!/bin/sh
# Called by FootTheme.qml.  $1 = theme.ini path, $2 = its new content, $3 = 1 to recolour open terminals, $4 = printf format of the OSC sequences,
# $5 = "on" (default) or "off" (following switched off: theme.ini is emptied and the colour lines of your own foot.ini come back)
f="$1"; body="$2"; live="$3"; osc="$4"; mode="${5:-on}"
d=$(dirname "$f"); mkdir -p "$d"
printf '%s\n' "$body" > "$f.tmp" && mv "$f.tmp" "$f"

if [ "$mode" = off ]; then
    ini="$d/foot.ini"
    [ -f "$ini" ] && grep -q '^#marwatu# ' "$ini" && { sed 's/^#marwatu# //' "$ini" > "$ini.tmp" && mv "$ini.tmp" "$ini"; }
    exit 0
fi

# make sure foot.ini includes theme.ini (done once; a backup foot.ini.marwatu-bak is kept)
ini="$d/foot.ini"
if [ ! -f "$ini" ]; then
    printf '[main]\ninclude=%s\n' "$f" > "$ini"
elif ! grep -qF "include=$f" "$ini"; then
    [ -f "$ini.marwatu-bak" ] || cp "$ini" "$ini.marwatu-bak"
    if grep -q '^\[main\]' "$ini"; then
        awk -v inc="include=$f" '!done && /^\[main\]/ { print; print inc; done=1; next } { print }' "$ini" > "$ini.tmp" && mv "$ini.tmp" "$ini"
    else
        { printf '[main]\ninclude=%s\n\n' "$f"; cat "$ini"; } > "$ini.tmp" && mv "$ini.tmp" "$ini"
    fi
fi

# foot reads foot.ini top to bottom and the last value wins, and include= is only valid in [main] (the top), so any colour
# settings of your own further down would override the theme for every NEW window. Comment them out (idempotent, backup kept).
# Everything else in those sections (alpha=, [cursor] style/blink, ...) is left alone.
if grep -qE '^\[colors(-dark|-light)?\]|^(cursor|color)=' "$ini" 2>/dev/null; then
    [ -f "$ini.marwatu-bak" ] || cp "$ini" "$ini.marwatu-bak"
    awk '
        /^\[/ { sec=$0; print; next }
        sec ~ /^\[colors(-dark|-light)?\]/ && /^[a-z0-9-]+[ \t]*=/ && $0 !~ /^alpha[ \t]*=/ { print "#marwatu# " $0; next }
        sec == "[cursor]" && /^color[ \t]*=/ { print "#marwatu# " $0; next }
        { print }
    ' "$ini" > "$ini.tmp" && mv "$ini.tmp" "$ini"
fi

# recolour terminals that are already open (OSC 10/11/12/4 written to your own ptys)
[ "$live" = 1 ] || exit 0
for t in /dev/pts/[0-9]*; do
    [ -O "$t" ] && [ -w "$t" ] && printf "$osc" > "$t" 2>/dev/null
done
exit 0
