#!/usr/bin/env bash
# Prints the most recent YouTube video visits of every browser, one per line:
#   <browser> TAB <unix time> TAB <url> TAB <page title>
# Used by YtList.qml (the SUPER+CTRL+v picker).   Usage: yt-list.sh [max rows per history file]
# Needs sqlite3. History files are copied first (together with the -wal file, which holds the newest
# visits of Firefox-like browsers) because the browsers keep the originals locked.
shopt -s nullglob

LIMIT="${1:-36}"
[[ "$LIMIT" =~ ^[0-9]+$ ]] || LIMIT=36

WORK=$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/yt-list_XXXXXX") || exit 0
trap 'rm -rf "$WORK"' EXIT

# page titles may contain tabs / newlines: flatten them so one visit = one line
TITLE_SQL="replace(replace(replace(coalesce(title,''), char(9), ' '), char(10), ' '), char(13), ' ')"
URL_SQL="(url LIKE '%youtube.com/watch?%v=%' OR url LIKE '%youtu.be/%' OR url LIKE '%youtube.com/shorts/%')"

# copy_db <db> -> prints the path of a private copy (with its -wal, if any)
copy_db() {
    local db="$1" n
    n=$(mktemp -u "$WORK/db_XXXXXX")
    cp "$db" "$n" 2>/dev/null || return 1
    [[ -f "$db-wal" ]] && cp "$db-wal" "$n-wal" 2>/dev/null
    printf '%s' "$n"
}

# Firefox-based (Firefox, Zen, LibreWolf): last_visit_date is µs since the Unix epoch
query_firefox_db() {
    local label="$1" db="$2" tmp
    tmp=$(copy_db "$db") || return
    sqlite3 -separator $'\t' "$tmp" \
        "SELECT '$label', CAST(last_visit_date / 1000000 AS INTEGER), url, $TITLE_SQL
         FROM moz_places
         WHERE $URL_SQL AND last_visit_date IS NOT NULL
         ORDER BY last_visit_date DESC
         LIMIT $LIMIT;" 2>/dev/null
    rm -f "$tmp" "$tmp-wal" "$tmp-shm"
}

collect_firefox_like() {
    local label="$1" base="$2" db
    [[ -d "$base" ]] || return
    while IFS= read -r db; do
        query_firefox_db "$label" "$db"
    done < <(find "$base" -name "places.sqlite" 2>/dev/null)
}

collect_firefox_like "Firefox"   "$HOME/.mozilla/firefox"
collect_firefox_like "Firefox"   "$HOME/.config/mozilla/firefox"
collect_firefox_like "Firefox"   "$HOME/.var/app/org.mozilla.firefox/.mozilla/firefox"
collect_firefox_like "Zen"       "$HOME/.zen"
collect_firefox_like "Zen"       "$HOME/.var/app/app.zen_browser.zen"
collect_firefox_like "LibreWolf" "$HOME/.librewolf"
collect_firefox_like "LibreWolf" "$HOME/.var/app/io.gitlab.librewolf-community/.librewolf"

# Chromium-based: last_visit_time is µs since 1601-01-01 UTC (subtract 11,644,473,600 s for the Unix epoch)
query_chromium_db() {
    local label="$1" db="$2" tmp
    [[ -f "$db" ]] || return
    tmp=$(copy_db "$db") || return
    sqlite3 -separator $'\t' "$tmp" \
        "SELECT '$label', CAST(last_visit_time / 1000000 - 11644473600 AS INTEGER), url, $TITLE_SQL
         FROM urls
         WHERE $URL_SQL AND last_visit_time IS NOT NULL
         ORDER BY last_visit_time DESC
         LIMIT $LIMIT;" 2>/dev/null
    rm -f "$tmp" "$tmp-wal" "$tmp-shm"
}

collect_chromium_like() {
    local label="$1" cfg="$2" db
    for db in "$cfg"/Default/History "$cfg"/Profile\ */History; do
        query_chromium_db "$label" "$db"
    done
}

collect_chromium_like "Chrome"   "$HOME/.config/google-chrome"
collect_chromium_like "Chrome"   "$HOME/.var/app/com.google.Chrome/config/google-chrome"
collect_chromium_like "Chromium" "$HOME/.config/chromium"
collect_chromium_like "Chromium" "$HOME/.var/app/org.chromium.Chromium/config/chromium"
collect_chromium_like "Brave"    "$HOME/.config/BraveSoftware/Brave-Browser"
collect_chromium_like "Brave"    "$HOME/.config/BraveSoftware/Brave-Origin"
collect_chromium_like "Brave"    "$HOME/.config/BraveSoftware/Brave-Origin-Nightly"
collect_chromium_like "Brave"    "$HOME/.var/app/com.brave.Browser/config/BraveSoftware/Brave-Browser"
collect_chromium_like "Vivaldi"  "$HOME/.config/vivaldi"
collect_chromium_like "Edge"     "$HOME/.config/microsoft-edge"
query_chromium_db     "Opera"    "$HOME/.config/opera/History"

exit 0
