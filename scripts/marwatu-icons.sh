#!/bin/sh
# Called by Icons.qml.   $1 = svg mode (auto | native | convert)   $2 = cached | scan
#
# Prints one line per icon:  <icon name> TAB <best file>   plus a first line  "#svg" TAB 1|0  (can Qt draw svg files?).
#   cached : answers at once from the last scan (~/.cache/marwatu/icons.tsv)
#   scan   : walks every icon folder (themes, /usr/share/pixmaps, flatpak, snap), refreshes the cache, prints the result
# Plain POSIX sh + awk (mawk is fine), nothing to install.
mode="${1:-auto}"; what="${2:-scan}"
cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/marwatu"
cache="$cache_dir/icons.tsv"

# ---- can Qt draw svg? it needs its image plugin (Debian: libqt6svg6)
svg_ok() {
    case "$mode" in native) echo 1; return;; convert) echo 0; return;; esac
    for d in $(printf '%s' "$QT_PLUGIN_PATH" | tr ':' ' ') /usr/lib/*/qt6/plugins /usr/lib/qt6/plugins /usr/lib64/qt6/plugins /usr/lib/qt/plugins /usr/local/lib/qt6/plugins; do
        [ -e "$d/imageformats/libqsvg.so" ] && { echo 1; return; }
    done
    echo 0
}
svgok=$(svg_ok)

if [ "$what" = "cached" ]; then
    printf '#svg\t%s\n' "$svgok"
    cat "$cache" 2>/dev/null
    exit 0
fi

# ---- the icon theme in use (files from it win over the same icon in other themes)
theme="$QS_ICON_THEME"
if [ -z "$theme" ] && command -v gsettings >/dev/null 2>&1; then
    theme=$(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d "'")
fi
if [ -z "$theme" ]; then
    for f in "${XDG_CONFIG_HOME:-$HOME/.config}/gtk-3.0/settings.ini" "${XDG_CONFIG_HOME:-$HOME/.config}/gtk-4.0/settings.ini"; do
        theme=$(sed -n 's/^gtk-icon-theme-name[ \t]*=[ \t]*//p' "$f" 2>/dev/null | head -n 1)
        [ -n "$theme" ] && break
    done
fi
[ -n "$theme" ] || theme=hicolor

# ---- every folder that can hold icons, yours first (the first of two equal files wins)
dirs() {
    data="${XDG_DATA_HOME:-$HOME/.local/share}"
    printf '%s\n' "$HOME/.icons" "$data/icons" "$data/flatpak/exports/share/icons" \
        /var/lib/flatpak/exports/share/icons /var/lib/snapd/desktop/icons /usr/share/pixmaps
    old=$IFS; IFS=:
    for d in ${XDG_DATA_DIRS:-/usr/local/share:/usr/share}; do printf '%s\n%s\n' "$d/icons" "$d/pixmaps"; done
    IFS=$old
}

mkdir -p "$cache_dir" 2>/dev/null
tmp="$cache.$$.tmp"

dirs | awk '!seen[$0]++' | while IFS= read -r d; do
    [ -d "$d" ] && nice -n 10 find -L "$d" -type f \( -name '*.svg' -o -name '*.svgz' -o -name '*.png' -o -name '*.xpm' \) 2>/dev/null
done | awk -v theme="$theme" -v svgok="$svgok" '
{
    p = $0
    n = p; sub(/^.*\//, "", n)
    if (!match(n, /\.(svgz|svg|png|xpm)$/)) next
    ext = substr(n, RSTART + 1); name = substr(n, 1, RSTART - 1)

    # which theme folder is it in?  current theme > hicolor > any other theme > loose files (pixmaps)
    rank = 2
    if (p ~ /\/pixmaps\//) rank = 1
    else if (match(p, /\/\.?icons\/[^\/]+\//)) {
        t = substr(p, RSTART, RLENGTH); sub(/^\/\.?icons\//, "", t); sub(/\/$/, "", t)
        rank = (t == theme) ? 4 : (t == "hicolor" ? 3 : 2)
    }

    # size: svg (when Qt can draw it) beats everything, then the biggest png up to 256
    if (ext == "svg" || ext == "svgz" || p ~ /\/scalable\//) s = (svgok == 1) ? 1000 : 40
    else if (ext == "xpm") s = 0.5
    else if (match(p, /\/[0-9]+x[0-9]+(@[0-9]+x?)?\//)) { d = substr(p, RSTART + 1, RLENGTH - 2); sub(/x.*/, "", d); s = d + 0 }
    else if (match(p, /\/[0-9]+\/[^\/]+$/))            { d = substr(p, RSTART + 1, RLENGTH - 1); sub(/\/.*/, "", d); s = d + 0 }
    else s = 48
    if (s > 256 && s < 1000) s = 256
    if (p ~ /\/symbolic\//) s = s / 100

    score = rank * 100000 + s
    if (!(name in best) || score > best[name]) { best[name] = score; file[name] = p }
}
END { for (k in file) printf "%s\t%s\n", k, file[k] }
' > "$tmp"

if [ -s "$tmp" ]; then mv "$tmp" "$cache"; else rm -f "$tmp"; fi
printf '#svg\t%s\n' "$svgok"
cat "$cache" 2>/dev/null
