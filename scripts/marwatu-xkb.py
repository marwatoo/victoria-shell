#!/usr/bin/env python3
"""marwatu-xkb.py - keyboard layout group of an X11 session (feeds the bar's keyboard indicator).

    marwatu-xkb.py get        print "<index> <code> <code> ..."   e.g.  "0 fr ma"  (index = the active layout)
    marwatu-xkb.py watch      the same line, again every time the active layout changes (stays running)
    marwatu-xkb.py next       switch to the next layout
    marwatu-xkb.py set <n>    switch to layout number n (0 = the first)

Needs only python3 and libX11 (no xkb-switch / xkblayout-state). The layout list is read from the X server itself
(the _XKB_RULES_NAMES property on the root window, the same one `setxkbmap -query` prints) on every poll, so a layout list
changed by setxkbmap after the bar started is noticed at once. `setxkbmap -query` is only the fallback.
"""
# this script stays running (watch), so subprocess and ctypes.util are imported only if needed: saves memory
import ctypes
import sys
import time

XKB_USE_CORE_KBD = 0x0100


class XkbStateRec(ctypes.Structure):
    _fields_ = [
        ('group', ctypes.c_ubyte), ('base_group', ctypes.c_ushort), ('latched_group', ctypes.c_ushort),
        ('locked_group', ctypes.c_ubyte),
        ('mods', ctypes.c_ubyte), ('base_mods', ctypes.c_ubyte), ('latched_mods', ctypes.c_ubyte),
        ('locked_mods', ctypes.c_ubyte), ('compat_state', ctypes.c_ubyte), ('grab_mods', ctypes.c_ubyte),
        ('compat_grab_mods', ctypes.c_ubyte), ('lookup_mods', ctypes.c_ubyte), ('compat_lookup_mods', ctypes.c_ubyte),
        ('ptr_buttons', ctypes.c_ushort),
    ]


def open_display():
    try:
        x11 = ctypes.CDLL('libX11.so.6')
    except OSError:
        from ctypes.util import find_library
        x11 = ctypes.CDLL(find_library('X11') or 'libX11.so')
    x11.XOpenDisplay.restype = ctypes.c_void_p
    x11.XOpenDisplay.argtypes = [ctypes.c_char_p]
    x11.XCloseDisplay.argtypes = [ctypes.c_void_p]
    x11.XFlush.argtypes = [ctypes.c_void_p]
    x11.XSync.argtypes = [ctypes.c_void_p, ctypes.c_int]
    x11.XkbGetState.argtypes = [ctypes.c_void_p, ctypes.c_uint, ctypes.POINTER(XkbStateRec)]
    x11.XkbLockGroup.argtypes = [ctypes.c_void_p, ctypes.c_uint, ctypes.c_uint]
    x11.XInternAtom.restype = ctypes.c_ulong
    x11.XInternAtom.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int]
    x11.XDefaultRootWindow.restype = ctypes.c_ulong
    x11.XDefaultRootWindow.argtypes = [ctypes.c_void_p]
    x11.XFree.argtypes = [ctypes.c_void_p]
    x11.XGetWindowProperty.argtypes = [
        ctypes.c_void_p, ctypes.c_ulong, ctypes.c_ulong, ctypes.c_long, ctypes.c_long, ctypes.c_int, ctypes.c_ulong,
        ctypes.POINTER(ctypes.c_ulong), ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_ulong),
        ctypes.POINTER(ctypes.c_ulong), ctypes.POINTER(ctypes.POINTER(ctypes.c_ubyte))]
    dpy = x11.XOpenDisplay(None)
    if not dpy:
        raise SystemExit('cannot open the X display')
    return x11, dpy


def server_layouts(x11, dpy):
    """Layout codes from the root property _XKB_RULES_NAMES = rules \\0 model \\0 layout \\0 variant \\0 options."""
    try:
        atom = x11.XInternAtom(dpy, b'_XKB_RULES_NAMES', 1)
        if not atom:
            return []
        typ, fmt, n, after = ctypes.c_ulong(), ctypes.c_int(), ctypes.c_ulong(), ctypes.c_ulong()
        data = ctypes.POINTER(ctypes.c_ubyte)()
        r = x11.XGetWindowProperty(dpy, x11.XDefaultRootWindow(dpy), atom, 0, 1024, 0, 0,
                                   ctypes.byref(typ), ctypes.byref(fmt), ctypes.byref(n), ctypes.byref(after), ctypes.byref(data))
        if r != 0 or not data:
            return []
        try:
            raw = ctypes.string_at(data, n.value) if fmt.value == 8 else b''
        finally:
            x11.XFree(data)
        parts = raw.split(b'\0')
        if len(parts) < 3:
            return []
        return [c.strip() for c in parts[2].decode('utf-8', 'replace').split(',') if c.strip()]
    except Exception:
        return []


def layouts():
    import subprocess
    try:
        out = subprocess.run(['setxkbmap', '-query'], capture_output=True, text=True, timeout=3).stdout
    except (OSError, subprocess.SubprocessError):
        return []
    for line in out.splitlines():
        if line.startswith('layout:'):
            return [c.strip() for c in line.split(':', 1)[1].split(',') if c.strip()]
    return []


def lock(x11, dpy, want):
    """Lock layout group `want`; returns the group that is active afterwards."""
    x11.XkbLockGroup(dpy, XKB_USE_CORE_KBD, want)
    x11.XSync(dpy, 0)                                # wait for the server: the state read below must be the new one
    return current(x11, dpy)


def current(x11, dpy):
    st = XkbStateRec()
    if x11.XkbGetState(dpy, XKB_USE_CORE_KBD, ctypes.byref(st)) != 0:
        return 0
    return int(st.group)


def line(x11, dpy, codes):
    g = current(x11, dpy)
    return '%d %s' % (g, ' '.join(codes) if codes else '')


def main(argv):
    cmd = argv[1] if len(argv) > 1 else 'get'
    x11, dpy = open_display()
    codes = server_layouts(x11, dpy) or layouts()
    if cmd == 'get':
        print(line(x11, dpy, codes))
    elif cmd == 'watch':
        last = None
        tick = 0
        while True:
            tick += 1
            codes = server_layouts(x11, dpy) or codes          # cheap: one property read, so a changed list shows at once
            if tick % 40 == 0:                       # fallback for servers without the property (every ~10 s)
                codes = server_layouts(x11, dpy) or layouts() or codes
            cur = line(x11, dpy, codes)
            if cur != last:
                print(cur, flush=True)
                last = cur
            time.sleep(0.25)
    elif cmd in ('next', 'set'):
        g = current(x11, dpy)
        if codes:
            n = max(1, len(codes))
            want = (g + 1) % n if cmd == 'next' else int(argv[2]) % n
            lock(x11, dpy, want)
        else:
            # unknown number of layouts: try the wanted group, and wrap to 0 when the server refuses it (it does not exist)
            want = g + 1 if cmd == 'next' else int(argv[2])
            if lock(x11, dpy, want) != want:
                lock(x11, dpy, 0)
        x11.XFlush(dpy)
    else:
        print('usage: marwatu-xkb.py get|watch|next|set <n>', file=sys.stderr)
        return 2
    x11.XCloseDisplay(dpy)
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main(sys.argv))
    except (BrokenPipeError, KeyboardInterrupt):
        sys.exit(0)
