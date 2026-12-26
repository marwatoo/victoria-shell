#!/usr/bin/env bash
# Prints the most recently visited YouTube video URL from all browsers' history (nothing if none).
# Used by Yt.qml. Needs sqlite3. The history files are copied first because browsers keep them locked.
shopt -s nullglob

declare -a CANDIDATES=()
TMPDIR_="${XDG_RUNTIME_DIR:-/tmp}"

# Firefox-based (Firefox, Zen, LibreWolf): last_visit_date is µs since the Unix epoch
query_firefox_db() {
    local db="$1" tmp
    tmp=$(mktemp "$TMPDIR_/places_XXXXXX.sqlite")
    cp "$db" "$tmp" 2>/dev/null || { rm -f "$tmp"; return; }
    sqlite3 "$tmp" \
        "SELECT CAST(last_visit_date / 1000000 AS INTEGER) || '|' || url
         FROM moz_places
         WHERE (url LIKE '%youtube.com/watch%' OR url LIKE '%youtu.be/%')
           AND last_visit_date IS NOT NULL
         ORDER BY last_visit_date DESC
         LIMIT 1;" 2>/dev/null
    rm -f "$tmp"
}

collect_firefox_like() {
    local base="$1" db row
    [[ -d "$base" ]] || return
    while IFS= read -r db; do
        row=$(query_firefox_db "$db")
        [[ -n "$row" ]] && CANDIDATES+=("$row")
    done < <(find "$base" -name "places.sqlite" 2>/dev/null)
}

for base in \
    "$HOME/.mozilla/firefox" \
    "$HOME/.config/mozilla/firefox" \
    "$HOME/.var/app/org.mozilla.firefox/.mozilla/firefox" \
    "$HOME/.zen" \
    "$HOME/.var/app/app.zen_browser.zen" \
    "$HOME/.librewolf" \
    "$HOME/.var/app/io.gitlab.librewolf-community/.librewolf"
do
    collect_firefox_like "$base"
done

# Chromium-based: last_visit_time is µs since 1601-01-01 UTC (subtract 11,644,473,600 s for the Unix epoch)
query_chromium_db() {
    local db="$1" tmp
    tmp=$(mktemp "$TMPDIR_/chromium_history_XXXXXX.db")
    cp "$db" "$tmp" 2>/dev/null || { rm -f "$tmp"; return; }
    sqlite3 "$tmp" \
        "SELECT CAST(last_visit_time / 1000000 - 11644473600 AS INTEGER) || '|' || url
         FROM urls
         WHERE (url LIKE '%youtube.com/watch%' OR url LIKE '%youtu.be/%')
           AND last_visit_time IS NOT NULL
         ORDER BY last_visit_time DESC
         LIMIT 1;" 2>/dev/null
    rm -f "$tmp"
}

collect_chromium_like() {
    local db="$1" row
    [[ -f "$db" ]] || return
    row=$(query_chromium_db "$db")
    [[ -n "$row" ]] && CANDIDATES+=("$row")
}

for cfg in \
    "$HOME/.config/google-chrome" \
    "$HOME/.config/chromium" \
    "$HOME/.config/BraveSoftware/Brave-Browser" \
    "$HOME/.config/BraveSoftware/Brave-Origin" \
    "$HOME/.config/BraveSoftware/Brave-Origin-Nightly" \
    "$HOME/.config/vivaldi" \
    "$HOME/.config/microsoft-edge" \
    "$HOME/.var/app/com.google.Chrome/config/google-chrome" \
    "$HOME/.var/app/org.chromium.Chromium/config/chromium" \
    "$HOME/.var/app/com.brave.Browser/config/BraveSoftware/Brave-Browser"
do
    for db in "$cfg"/Default/History "$cfg"/Profile\ */History; do
        collect_chromium_like "$db"
    done
done
collect_chromium_like "$HOME/.config/opera/History"

# the newest one across all browsers
BEST_TS=0
BEST_URL=""
for entry in "${CANDIDATES[@]}"; do
    ts="${entry%%|*}"
    url="${entry#*|}"
    [[ "$ts" =~ ^[0-9]+$ ]] || continue
    (( ts > BEST_TS )) && { BEST_TS="$ts"; BEST_URL="$url"; }
done

[[ -n "$BEST_URL" ]] && printf '%s\n' "$BEST_URL"
exit 0
