#!/usr/bin/env python3
"""marwatu-xlock.py - the keyboard side of the built-in lock screen under X11 (dwm).

    marwatu-xlock.py grab [--fallback CMD]
        Grabs the whole keyboard (so dwm's key bindings stop working) and prints every key as one JSON line:
            {"t":"grab","ok":true}                      the grab worked   (ok:false + "why" when it did not)
            {"k":"text","v":"a"}  {"k":"backspace"}  {"k":"enter"}  {"k":"clear"}
        Reads commands from stdin: "release" = let go of the keyboard and exit.
        If stdin closes WITHOUT "release" (the bar crashed), CMD (an external locker) is started before the grab is
        let go, so the screen does not stay open.

    marwatu-xlock.py idle
        Prints the idle time in milliseconds every 5 seconds (libXss, else the `xprintidle` program).

Needs python3 and libX11. libxkbcommon (for non-Latin layouts such as Arabic) and libXss are used when present.
"""
import ctypes
import ctypes.util
import json
import os
import select
import signal
import subprocess
import sys
import time

GRAB_MODE_ASYNC = 1
GRAB_SUCCESS = 0
GRAB_ERR = {1: "AlreadyGrabbed", 2: "GrabInvalidTime", 3: "GrabNotViewable", 4: "GrabFrozen"}
KEY_PRESS = 2
CONTROL_MASK, MOD1_MASK, MOD4_MASK = 4, 8, 64
KS_RETURN, KS_KP_ENTER, KS_BACKSPACE, KS_ESCAPE = 0xFF0D, 0xFF8D, 0xFF08, 0xFF1B
KS_CLEAR_KEYS = (0x75, 0x55, 0x77, 0x57)         # u U w W (with Ctrl)


class XKeyEvent(ctypes.Structure):
    _fields_ = [('type', ctypes.c_int), ('serial', ctypes.c_ulong), ('send_event', ctypes.c_int),
                ('display', ctypes.c_void_p), ('window', ctypes.c_ulong), ('root', ctypes.c_ulong),
                ('subwindow', ctypes.c_ulong), ('time', ctypes.c_ulong),
                ('x', ctypes.c_int), ('y', ctypes.c_int), ('x_root', ctypes.c_int), ('y_root', ctypes.c_int),
                ('state', ctypes.c_uint), ('keycode', ctypes.c_uint), ('same_screen', ctypes.c_int)]


class XEvent(ctypes.Union):
    _fields_ = [('type', ctypes.c_int), ('xkey', XKeyEvent), ('pad', ctypes.c_long * 24)]


def load_x11():
    x11 = ctypes.CDLL(ctypes.util.find_library('X11') or 'libX11.so.6')
    x11.XOpenDisplay.restype = ctypes.c_void_p
    x11.XOpenDisplay.argtypes = [ctypes.c_char_p]
    x11.XCloseDisplay.argtypes = [ctypes.c_void_p]
    x11.XDefaultRootWindow.restype = ctypes.c_ulong
    x11.XDefaultRootWindow.argtypes = [ctypes.c_void_p]
    x11.XGrabKeyboard.restype = ctypes.c_int
    x11.XGrabKeyboard.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_ulong]
    x11.XUngrabKeyboard.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
    x11.XPending.restype = ctypes.c_int
    x11.XPending.argtypes = [ctypes.c_void_p]
    x11.XNextEvent.argtypes = [ctypes.c_void_p, ctypes.POINTER(XEvent)]
    x11.XConnectionNumber.restype = ctypes.c_int
    x11.XConnectionNumber.argtypes = [ctypes.c_void_p]
    x11.XLookupString.restype = ctypes.c_int
    x11.XLookupString.argtypes = [ctypes.POINTER(XKeyEvent), ctypes.c_char_p, ctypes.c_int,
                                  ctypes.POINTER(ctypes.c_ulong), ctypes.c_void_p]
    x11.XFlush.argtypes = [ctypes.c_void_p]
    x11.XSync.argtypes = [ctypes.c_void_p, ctypes.c_int]
    dpy = x11.XOpenDisplay(None)
    if not dpy:
        raise SystemExit('cannot open the X display')
    return x11, dpy


def emit(obj):
    sys.stdout.write(json.dumps(obj, separators=(',', ':'), ensure_ascii=False) + '\n')
    sys.stdout.flush()


# ----------------------------------------------------------------------------- keys -> text
def load_xkbcommon():
    name = ctypes.util.find_library('xkbcommon') or 'libxkbcommon.so.0'
    try:
        lib = ctypes.CDLL(name)
        lib.xkb_keysym_to_utf8.restype = ctypes.c_int
        lib.xkb_keysym_to_utf8.argtypes = [ctypes.c_uint32, ctypes.c_char_p, ctypes.c_size_t]
        return lib
    except (OSError, AttributeError):
        return None


def printable(s):
    return s if s and all(ord(c) >= 32 and ord(c) != 127 for c in s) else ''


def key_to_message(xkbc, keysym, latin1, state):
    """One KeyPress -> the JSON object to send (or None)."""
    if state & (MOD1_MASK | MOD4_MASK):              # Alt / Super combinations never type anything
        return None
    if state & CONTROL_MASK:
        return {'k': 'clear'} if keysym in KS_CLEAR_KEYS else None
    if keysym in (KS_RETURN, KS_KP_ENTER):
        return {'k': 'enter'}
    if keysym == KS_BACKSPACE:
        return {'k': 'backspace'}
    if keysym == KS_ESCAPE:
        return {'k': 'clear'}
    text = ''
    if xkbc is not None:                             # any layout: Arabic, Cyrillic ...
        buf = ctypes.create_string_buffer(8)
        if xkbc.xkb_keysym_to_utf8(keysym & 0xFFFFFFFF, buf, 8) > 1:
            text = printable(buf.value.decode('utf-8', 'replace'))
    if not text:
        text = printable(latin1.decode('latin-1'))
    return {'k': 'text', 'v': text} if text else None


# ----------------------------------------------------------------------------- grab
def start_fallback(cmd):
    if not cmd:
        return
    try:
        subprocess.Popen(['sh', '-c', cmd], start_new_session=True,
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except OSError:
        pass


def cmd_grab(fallback):
    x11, dpy = load_x11()
    xkbc = load_xkbcommon()
    root = x11.XDefaultRootWindow(dpy)

    deadline = time.time() + 3.0                     # a menu / another grab can hold the keyboard for a moment
    while True:
        r = x11.XGrabKeyboard(dpy, root, 0, GRAB_MODE_ASYNC, GRAB_MODE_ASYNC, 0)
        if r == GRAB_SUCCESS:
            break
        if time.time() > deadline:
            emit({'t': 'grab', 'ok': False, 'why': GRAB_ERR.get(r, str(r))})
            return 1
        time.sleep(0.05)
    x11.XFlush(dpy)
    emit({'t': 'grab', 'ok': True})

    xfd, ifd = x11.XConnectionNumber(dpy), sys.stdin.fileno()
    ev, buf, ks = XEvent(), ctypes.create_string_buffer(16), ctypes.c_ulong(0)

    def parent_gone():
        start_fallback(fallback)
        time.sleep(0.25)                             # keep the grab while the external locker starts and takes over
        x11.XUngrabKeyboard(dpy, 0)
        x11.XFlush(dpy)
        return 0

    try:
        while True:
            while x11.XPending(dpy):
                x11.XNextEvent(dpy, ctypes.byref(ev))
                if ev.type != KEY_PRESS:
                    continue
                n = x11.XLookupString(ctypes.byref(ev.xkey), buf, 15, ctypes.byref(ks), None)
                msg = key_to_message(xkbc, int(ks.value), buf.raw[:max(n, 0)], ev.xkey.state)
                if msg:
                    try:
                        emit(msg)
                    except (BrokenPipeError, OSError):
                        return parent_gone()
            ready, _, _ = select.select([xfd, ifd], [], [], 1.0)
            if ifd in ready:
                data = os.read(ifd, 4096)
                if not data:                         # the bar is gone and never said "release"
                    return parent_gone()
                if b'release' in data:
                    x11.XUngrabKeyboard(dpy, 0)
                    x11.XFlush(dpy)
                    return 0
    finally:
        try:
            x11.XCloseDisplay(dpy)
        except Exception:
            pass


# ----------------------------------------------------------------------------- idle time
class XScreenSaverInfo(ctypes.Structure):
    _fields_ = [('window', ctypes.c_ulong), ('state', ctypes.c_int), ('kind', ctypes.c_int),
                ('til_or_since', ctypes.c_ulong), ('idle', ctypes.c_ulong), ('event_mask', ctypes.c_ulong)]


def idle_reader():
    try:
        x11, dpy = load_x11()
        xss = ctypes.CDLL(ctypes.util.find_library('Xss') or 'libXss.so.1')
        xss.XScreenSaverAllocInfo.restype = ctypes.POINTER(XScreenSaverInfo)
        xss.XScreenSaverQueryInfo.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.POINTER(XScreenSaverInfo)]
        xss.XScreenSaverQueryInfo.restype = ctypes.c_int
        info = xss.XScreenSaverAllocInfo()
        root = x11.XDefaultRootWindow(dpy)

        def read():
            return int(info.contents.idle) if xss.XScreenSaverQueryInfo(dpy, root, info) else None
        read()
        return read
    except (OSError, AttributeError, SystemExit):
        pass

    def read_cmd():                                  # fallback: the xprintidle program
        try:
            return int(subprocess.run(['xprintidle'], capture_output=True, text=True, timeout=3).stdout.strip())
        except (OSError, ValueError, subprocess.SubprocessError):
            return None
    return read_cmd if read_cmd() is not None else None


def cmd_idle():
    read = idle_reader()
    if read is None:
        print('no idle source: install libxss1 or xprintidle', file=sys.stderr)
        return 3
    while True:
        ms = read()
        if ms is not None:
            print(ms, flush=True)
        time.sleep(5)


def main(argv):
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))      # a plain stop must not start the fallback locker
    cmd = argv[1] if len(argv) > 1 else ''
    if cmd == 'grab':
        fb = argv[argv.index('--fallback') + 1] if '--fallback' in argv and argv.index('--fallback') + 1 < len(argv) else ''
        return cmd_grab(fb)
    if cmd == 'idle':
        return cmd_idle()
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == '__main__':
    try:
        sys.exit(main(sys.argv))
    except (BrokenPipeError, KeyboardInterrupt):
        sys.exit(0)
