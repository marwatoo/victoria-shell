#!/bin/bash
# Prints a mango config with every `source=` line replaced by the content of that file (max 6 levels deep).
# Each included file is wrapped in "#@BEGIN path" / "#@END path" so MangoConf.qml knows where a line came from.
inc() {
    [ "${2:-0}" -gt 6 ] && return
    [ -r "$1" ] || { echo "#@MISSING $1"; return; }
    echo "#@BEGIN $1"
    while IFS= read -r l || [ -n "$l" ]; do
        case "$l" in
            source=*|"source ="*|"source = "*)
                p=${l#*=}
                p=$(printf %s "$p" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
                case "$p" in
                    "~"*) p="$HOME${p#"~"}" ;;
                    /*) ;;
                    *) p="$(dirname "$1")/$p" ;;
                esac
                inc "$p" $(( ${2:-0} + 1 )) ;;
            *) printf '%s\n' "$l" ;;
        esac
    done < "$1"
    echo "#@END $1"
}
inc "$1" 0
