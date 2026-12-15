# dwm start script  (~/.config/dwm/start.sh, run by `autostart[]` in config.h)
# Rewritten for victoria-shell / MARWATU: the programs it now replaces are switched off with "# [MARWATU off]".
# Settings > Startup shows this file and switches the lines back on or off (nothing is ever deleted).

# ---- the shell: bar, notifications, popups, settings window
qs -c victoria-shell &

# ---- still needed
picom --config ~/.config/picom/dwm.conf &
libinput-gestures-setup start &
setxkbmap -layout fr,ma -option "" -option grp:caps_toggle &     # keep in step with Config.keyboardLayouts
xset b off &
lxpolkit &
parcellite &
xfce4-power-manager &
# [MARWATU off] xfce4-screensaver &       # the built-in lock screen (Lock.qml) replaces it: it would lock the screen a second time

# ---- replaced by MARWATU (wallpaper picker, bar, notifications, network, audio, keyboard, bluetooth)
# [MARWATU off] nitrogen --restore &
# [MARWATU off] /usr/lib/x86_64-linux-gnu/xfce4/notifyd/xfce4-notifyd &
# [MARWATU off] nm-applet &
# [MARWATU off] gxkb &
# [MARWATU off] blueman-applet &
# [MARWATU off] slstatus &
# [MARWATU off] pnmixer &
