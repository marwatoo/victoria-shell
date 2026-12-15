#!/usr/bin/env bash
# Thumbnails + titles for the YouTube picker (YtList.qml).
#   yt-meta.sh <cache dir> <video id>...
# For every id it downloads the thumbnail (<dir>/<id>.jpg) and the oEmbed info (<dir>/<id>.json) once, then prints
#   <id> TAB <1 if the thumbnail is there, else 0> TAB <oEmbed json on one line, or nothing>
# as soon as that video is done (4 at a time), so the picker fills in while it works. Needs curl.
# A failed download (offline, private video...) is retried after an hour. Cache files older than 30 days are deleted.

if [[ "$1" == "--one" ]]; then
    dir="$2"; id="$3"
    [[ "$id" =~ ^[A-Za-z0-9_-]{11}$ ]] || exit 0
    jpg="$dir/$id.jpg"; js="$dir/$id.json"; fail="$dir/$id.fail"

    recent_fail=""
    [[ -f "$fail" ]] && recent_fail=$(find "$fail" -mmin -60 2>/dev/null)

    if [[ ! -s "$jpg" && -z "$recent_fail" ]]; then
        # mqdefault = 320x180 without the black bars of hqdefault
        if curl -fsSL --max-time 12 -o "$jpg.part" "https://i.ytimg.com/vi/$id/mqdefault.jpg" 2>/dev/null; then
            mv -f "$jpg.part" "$jpg"
        else
            rm -f "$jpg.part"; : > "$fail"
        fi
    fi
    if [[ ! -s "$js" && -z "$recent_fail" ]]; then
        if curl -fsSL --max-time 12 -o "$js.part" \
             "https://www.youtube.com/oembed?format=json&url=https%3A%2F%2Fwww.youtube.com%2Fwatch%3Fv%3D$id" 2>/dev/null; then
            mv -f "$js.part" "$js"
        else
            rm -f "$js.part"; : > "$fail"
        fi
    fi

    have=0; [[ -s "$jpg" ]] && have=1
    json=""; [[ -s "$js" ]] && json=$(tr -d '\n\t\r' < "$js")
    printf '%s\t%s\t%s\n' "$id" "$have" "$json"
    exit 0
fi

dir="$1"; shift
[[ -n "$dir" && $# -gt 0 ]] || exit 0
mkdir -p "$dir" && chmod 700 "$dir"
find "$dir" -type f -mtime +30 -delete 2>/dev/null
command -v curl >/dev/null 2>&1 || exit 0

printf '%s\n' "$@" | xargs -P 4 -I{} bash "$0" --one "$dir" {}
exit 0
