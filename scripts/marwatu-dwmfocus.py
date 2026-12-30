#!/usr/bin/env python3
"""marwatu-dwmfocus.py <window id> <dwm-msg command ...> - bring a window forward under dwm (the dock's click).

dwm-msg has no "focus this window" command, so this walks there (focusmon, view, focusstack), reading dwm's
state again after every step, then puts the pointer on the window. Without that last step dwm's
focus-follows-mouse gives the focus to whatever the pointer crosses on its way up from the dock.
"""
import ctypes
import ctypes.util
import json
import subprocess
import sys
import time


def ask(base, *args):
    out = subprocess.run(base + list(args), capture_output=True, text=True, timeout=2).stdout
    return json.loads(out)


def run(base, name, arg):
    subprocess.run(base + ['run_command', name, str(arg)], capture_output=True, timeout=2)
    time.sleep(0.02)


def focus(base, win):
    """True once dwm's selected window on its selected monitor is `win`."""
    steps = 0
    limit = None
    while True:
        mons = ask(base, 'get_monitors')
        mi = next((i for i, m in enumerate(mons) if win in m['clients']['all']), None)
        if mi is None:
            return False
        mon = mons[mi]
        if limit is None:
            limit = len(mons) + len(mon['clients']['all']) + 3
        if steps >= limit:
            return False
        steps += 1
        if not mon['is_selected']:
            run(base, 'focusmon', 1)
            continue
        tags = ask(base, 'get_dwm_client', str(win))['tags']
        if isinstance(tags, dict):
            tags = tags['current']
        if not tags & mon['tag_state']['selected']:
            run(base, 'view', tags & -tags)
            continue
        if mon['clients']['selected'] == win:
            return True
        run(base, 'focusstack', 1)


def warp(base, win):
    """Pointer to the middle of the window."""
    g = ask(base, 'get_dwm_client', str(win))['geometry']['current']
    x11 = ctypes.CDLL(ctypes.util.find_library('X11') or 'libX11.so.6')
    x11.XOpenDisplay.restype = ctypes.c_void_p
    x11.XOpenDisplay.argtypes = [ctypes.c_char_p]
    x11.XDefaultRootWindow.restype = ctypes.c_ulong
    x11.XDefaultRootWindow.argtypes = [ctypes.c_void_p]
    x11.XWarpPointer.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_ulong, ctypes.c_int, ctypes.c_int,
                                 ctypes.c_uint, ctypes.c_uint, ctypes.c_int, ctypes.c_int]
    x11.XCloseDisplay.argtypes = [ctypes.c_void_p]
    dpy = x11.XOpenDisplay(None)
    if not dpy:
        return
    x11.XWarpPointer(dpy, 0, x11.XDefaultRootWindow(dpy), 0, 0, 0, 0,
                     g['x'] + g['width'] // 2, g['y'] + g['height'] // 2)
    x11.XCloseDisplay(dpy)


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 2
    win, base = int(argv[1], 0), argv[2:]
    try:
        if not focus(base, win):
            print('dwm did not focus window %d' % win, file=sys.stderr)
            return 1
        warp(base, win)
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as e:
        print('marwatu-dwmfocus: %s' % e, file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
