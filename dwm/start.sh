libinput-gestures-setup start &
setxkbmap -layout fr,ma -option "" -option grp:caps_toggle &     # keep in step with Config.keyboardLayouts
lxpolkit &
picom --config ./.config/picom/dwm.conf &
xset b off &
qs -c victoria-shell &
