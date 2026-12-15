#!/bin/bash
# key=value lines for the About page
os=$( . /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-Linux}" )
echo "os=$os"
echo "kernel=$(uname -sr)"
echo "host=$(hostname 2>/dev/null || cat /etc/hostname 2>/dev/null)"
echo "qs=$(quickshell --version 2>/dev/null | head -n1)"
echo "cpu=$(grep -m1 'model name' /proc/cpuinfo 2>/dev/null | cut -d: -f2 | sed 's/^ *//')"
echo "mem=$(awk '/MemTotal/ {printf "%.1f GiB", $2/1048576}' /proc/meminfo 2>/dev/null)"
echo "uptime=$(uptime -p 2>/dev/null)"
if command -v mango >/dev/null 2>&1; then echo "mango=$(mango -v 2>&1 | head -n1)"; fi
if command -v dwm >/dev/null 2>&1; then echo "dwm=$(dwm -v 2>&1 | head -n1)"; fi
echo "session=${XDG_SESSION_TYPE:-?} / ${XDG_CURRENT_DESKTOP:-${VICTORIA_WM:-?}}"
