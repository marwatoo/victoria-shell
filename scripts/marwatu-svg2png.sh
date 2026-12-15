#!/bin/sh
# Called by Icons.qml when Qt has no svg plugin.   $1 = svg / svgz file   $2 = size in pixels
# Renders it to a PNG (kept in ~/.cache/marwatu/svg, so each icon is converted once) and prints the PNG path.
# Prints nothing when it cannot be done (no rsvg-convert, inkscape or imagemagick, or a broken file).
src="$1"; size="${2:-128}"
[ -f "$src" ] || exit 0
dir="${XDG_CACHE_HOME:-$HOME/.cache}/marwatu/svg"
mkdir -p "$dir" 2>/dev/null || exit 0

key=$(printf '%s %s %s\n' "$src" "$size" "$(stat -c %Y "$src" 2>/dev/null)" | md5sum | cut -d' ' -f1)
out="$dir/$key.png"
if [ -s "$out" ]; then printf '%s\n' "$out"; exit 0; fi

tmp="$dir/.$key.$$.png"          # the extension matters: some converters pick the format from it
in="$src"; unz=""
case "$src" in
    *.svgz) unz="$dir/.$key.$$.svg"; zcat "$src" > "$unz" 2>/dev/null || { rm -f "$unz"; exit 0; }; in="$unz" ;;
esac
trap 'rm -f "$tmp" "$unz"' EXIT

render() {
    if command -v rsvg-convert >/dev/null 2>&1; then
        rsvg-convert -w "$size" -h "$size" --keep-aspect-ratio -o "$tmp" "$in" 2>/dev/null && [ -s "$tmp" ] && return 0
    fi
    if command -v inkscape >/dev/null 2>&1; then
        inkscape "$in" --export-type=png --export-filename="$tmp" -w "$size" -h "$size" >/dev/null 2>&1 && [ -s "$tmp" ] && return 0
    fi
    for im in magick convert; do
        if command -v "$im" >/dev/null 2>&1; then
            "$im" -background none -density 384 "$in" -resize "${size}x${size}" "$tmp" >/dev/null 2>&1 && [ -s "$tmp" ] && return 0
        fi
    done
    return 1
}

if render; then mv "$tmp" "$out" && printf '%s\n' "$out"; fi
exit 0
