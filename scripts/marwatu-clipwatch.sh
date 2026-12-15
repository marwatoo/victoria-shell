#!/bin/sh
# Clipboard watcher for the X11 (dwm) session, started by Clip.qml. It polls the CLIPBOARD selection (no extra daemon).
#   marwatu-clipwatch.sh text          one record per change:  <state> 0x1f <text> 0x1e     (state: data | image)
#   marwatu-clipwatch.sh image <dir>   a copied picture is saved as <dir>/<hash>.img and its path is printed + 0x1e
# Needs xclip (sudo apt install xclip). xsel is enough for text only.

mode="$1"
have() { command -v "$1" >/dev/null 2>&1; }

if ! have xclip && { [ "$mode" = image ] || ! have xsel; }; then
    echo "xclip not found" >&2
    exit 127
fi

targets() { xclip -selection clipboard -o -t TARGETS 2>/dev/null; }
get_text() { if have xclip; then xclip -selection clipboard -o 2>/dev/null; else xsel -bo 2>/dev/null; fi; }

case "$mode" in
text)
    f=$(mktemp "${XDG_RUNTIME_DIR:-/tmp}/victoria-shell-clip.XXXXXX") || exit 1      # private (mode 600): the clipboard may hold secrets
    trap 'rm -f "$f"' EXIT HUP INT TERM
    last=x
    while :; do
        get_text | head -c 1000000 > "$f"
        h=$(sha1sum < "$f")
        if [ "$h" != "$last" ]; then
            last=$h
            s=data
            # no text: a picture was copied (leave it alone), or the clipboard was emptied (the source app closed)
            if [ ! -s "$f" ] && have xclip; then
                case "$(targets)" in *image/*) s=image ;; esac
            fi
            printf '%s\037' "$s"
            cat "$f"
            printf '\036'
        fi
        sleep 0.6
    done
    ;;
image)
    d="$2"
    [ -n "$d" ] || exit 2
    mkdir -p "$d"; chmod 700 "$d" 2>/dev/null
    last=
    t="$d/.in.$$"
    trap 'rm -f "$t"' EXIT HUP INT TERM
    while :; do
        sleep 0.8
        case "$(targets)" in
            *image/png*) ;;
            *) last=; continue ;;
        esac
        xclip -selection clipboard -o -t image/png 2>/dev/null | head -c 12582912 > "$t"
        if [ -s "$t" ]; then
            h=$(sha1sum < "$t" | cut -c1-16)
            if [ "$h" != "$last" ]; then
                last=$h
                mv -f "$t" "$d/$h.img"
                printf '%s\036' "$d/$h.img"
            fi
        fi
        rm -f "$t"
    done
    ;;
*)
    echo "usage: $0 text | image <dir>" >&2
    exit 2
    ;;
esac
