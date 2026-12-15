#!/bin/bash
# Called by Clean.qml.   marwatu-clean.sh scan | tmp | core | cache | trash | all | startup-core
#   scan          prints   tmp=<bytes> core=<bytes> cache=<bytes> trash=<bytes>        (nothing is deleted)
#   tmp ...all    deletes, then prints   freed=<bytes> items=<n> skipped=<n>
#   startup-core  removes core dumps (called each time the bar starts), notifies when it removed some
#
# What each one touches (only ever YOUR files):
#   tmp    entries of /tmp and /var/tmp that you own and that nothing inside was changed in the last 10 minutes. Sockets and the usual live ones
#          (.X11-unix, tmux-*, ssh-*, systemd-private-* ...) are left alone, so running programs keep working.
#   core   ~/core and ~/core.* in the top of your home folder: core.<number> (core.22301) always, anything else
#          (core, core.old ...) only when it really is an ELF core dump (checked from its header), so ~/core.py is never deleted.
#   cache  everything in ~/.cache (or $XDG_CACHE_HOME) except ~/.cache/marwatu, the bar's own icon cache.
#   trash  the trash can: ~/.local/share/Trash (files, info, expunged).
act="${1:-scan}"
home="${HOME:-}"
case "$home" in ""|"/") echo "no home folder" >&2; exit 1;; esac
uid=$(id -u)
cache="${XDG_CACHE_HOME:-$home/.cache}"
trash="${XDG_DATA_HOME:-$home/.local/share}/Trash"
case "$cache" in ""|"/") exit 1;; esac

# ---- candidate lists (NUL separated)
TMPDIRS="${MARWATU_TMP_DIRS:-/tmp /var/tmp}"      # overridable for testing
list_tmp() {
    local d p
    for d in $TMPDIRS; do
        [ -d "$d" ] || continue
        while IFS= read -r -d '' p; do
            # a folder whose mtime is old can still hold a file somebody wrote a minute ago: leave those alone too
            [ -n "$(find "$p" -mmin -10 -print -quit 2>/dev/null)" ] && continue
            printf '%s\0' "$p"
        done < <(find "$d" -mindepth 1 -maxdepth 1 -uid "$uid" ! -type s \
            ! -name '.X11-unix' ! -name '.ICE-unix' ! -name '.XIM-unix' ! -name '.font-unix' ! -name '.Test-unix' \
            ! -name 'tmux-*' ! -name 'ssh-*' ! -name 'systemd-private-*' ! -name 'runtime-*' ! -name 'pulse-*' \
            ! -name 'dbus-*' ! -name 'gpg-*' ! -name '.s.PGSQL*' -print0 2>/dev/null)
    done
}

# ELF magic + e_type 4 (ET_CORE) in either byte order
is_core() {
    [ "$(head -c4 -- "$1" 2>/dev/null | od -An -tx1 | tr -d ' \n')" = 7f454c46 ] || return 1
    case "$(od -An -tu1 -j16 -N2 -- "$1" 2>/dev/null | tr -s ' ' | sed 's/^ //')" in
        "4 0"|"0 4") return 0;;
    esac
    return 1
}
list_core() {
    local f
    while IFS= read -r -d '' f; do
        # core.<pid> (what the kernel names a dump) is taken by its name; any other core / core.xxx must really be an ELF core file
        if [[ "$(basename -- "$f")" =~ ^core\.[0-9]+$ ]] || is_core "$f"; then printf '%s\0' "$f"; fi
    done < <(find "$home" -maxdepth 1 -type f \( -name core -o -name 'core.*' \) -print0 2>/dev/null)
}

list_cache() { [ -d "$cache" ] && find "$cache" -mindepth 1 -maxdepth 1 ! -name marwatu -print0 2>/dev/null; }
list_trash() { [ -d "$trash/files" ] && find "$trash/files" -mindepth 1 -maxdepth 1 -print0 2>/dev/null; }

# ---- measuring
size_of() {   # stdin = NUL list; prints the total size in bytes
    xargs -0 -r du -sb -- 2>/dev/null | awk '{ s += $1 } END { print s + 0 }'
}

# ---- deleting
FREED=0; ITEMS=0; SKIPPED=0
purge() {     # stdin = NUL list
    local p s
    while IFS= read -r -d '' p; do
        s=$(du -sb -- "$p" 2>/dev/null | cut -f1)
        [ -L "$p" ] || chmod -R u+rwX -- "$p" 2>/dev/null      # read-only trees (go module cache, trashed read-only folders)
        rm -rf -- "$p" 2>/dev/null
        if [ -e "$p" ] || [ -L "$p" ]; then SKIPPED=$((SKIPPED + 1)); else FREED=$((FREED + ${s:-0})); ITEMS=$((ITEMS + 1)); fi
    done
}
clean_tmp()   { purge < <(list_tmp); }
clean_core()  { purge < <(list_core); }
clean_cache() { purge < <(list_cache); }
clean_trash() {
    purge < <(list_trash)
    # the bookkeeping that belongs to the removed files
    local d
    for d in info expunged; do
        [ -d "$trash/$d" ] && find "$trash/$d" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} + 2>/dev/null
    done
    rm -f -- "$trash/directorysizes" 2>/dev/null
}
report() { echo "freed=$FREED"; echo "items=$ITEMS"; echo "skipped=$SKIPPED"; }

human() { awk -v b="$1" 'BEGIN { split("B KB MB GB TB", u, " "); i = 1; while (b >= 1024 && i < 5) { b /= 1024; i++ } printf (i == 1 ? "%d %s" : "%.1f %s"), b, u[i] }'; }

case "$act" in
    scan)
        echo "tmp=$(list_tmp | size_of)"
        echo "core=$(list_core | size_of)"
        echo "cache=$(list_cache | size_of)"
        echo "trash=$(list_trash | size_of)"
        ;;
    tmp)   clean_tmp;   report ;;
    core)  clean_core;  report ;;
    cache) clean_cache; report ;;
    trash) clean_trash; report ;;
    all)   clean_tmp; clean_core; clean_cache; clean_trash; report ;;
    startup-core)
        clean_core
        [ "$ITEMS" -gt 0 ] && notify-send -a victoria-shell -u low "victoria-shell" "Removed $ITEMS core dump file(s) from your home folder ($(human "$FREED"))" 2>/dev/null
        exit 0
        ;;
    *) echo "unknown action: $act" >&2; exit 2 ;;
esac
exit 0
