#!/usr/bin/env bash

setxkbmap -layout fr,ma -option grp:caps_toggle &
dbus-update-activation-environment --systemd WAYLAND_DISPLAY DISPLAY XDG_CURRENT_DESKTOP MANGO_INSTANCE_SIGNATURE && systemctl --user restart xdg-desktop-portal-wlr xdg-desktop-portal-gtk xdg-desktop-portal &
xhost +SI:localuser:root &
qs -c victoria-shell &
lxpolkit &

