#!/usr/bin/env python3
"""marwatu-xwin.py - close X11 windows by id (the dock's "Close window").

    marwatu-xwin.py close <window id> [<window id> ...]     ids as dwm-msg prints them (decimal) or 0x...

Does what dwm's own killclient does: asks the window to close (a WM_DELETE_WINDOW message) when it supports that, so the
program can ask "save changes?"; a window that does not speak the protocol has its client killed. Needs only python3 and libX11.
"""
import ctypes
import ctypes.util
import sys

CLIENT_MESSAGE = 33


class XClientMessageEvent(ctypes.Structure):
    _fields_ = [
        ('type', ctypes.c_int), ('serial', ctypes.c_ulong), ('send_event', ctypes.c_int),
        ('display', ctypes.c_void_p), ('window', ctypes.c_ulong), ('message_type', ctypes.c_ulong),
        ('format', ctypes.c_int), ('data', ctypes.c_long * 5),
    ]


class XEvent(ctypes.Union):
    _fields_ = [('type', ctypes.c_int), ('xclient', XClientMessageEvent), ('pad', ctypes.c_long * 24)]


def open_display():
    x11 = ctypes.CDLL(ctypes.util.find_library('X11') or 'libX11.so.6')
    x11.XOpenDisplay.restype = ctypes.c_void_p
    x11.XOpenDisplay.argtypes = [ctypes.c_char_p]
    x11.XCloseDisplay.argtypes = [ctypes.c_void_p]
    x11.XSync.argtypes = [ctypes.c_void_p, ctypes.c_int]
    x11.XInternAtom.restype = ctypes.c_ulong
    x11.XInternAtom.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int]
    x11.XFree.argtypes = [ctypes.c_void_p]
    x11.XGetWMProtocols.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.POINTER(ctypes.POINTER(ctypes.c_ulong)),
                                    ctypes.POINTER(ctypes.c_int)]
    x11.XGetWMProtocols.restype = ctypes.c_int
    x11.XSendEvent.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_int, ctypes.c_long, ctypes.POINTER(XEvent)]
    x11.XSendEvent.restype = ctypes.c_int
    x11.XKillClient.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
    dpy = x11.XOpenDisplay(None)
    if not dpy:
        raise SystemExit('cannot open the X display')
    return x11, dpy


def supports_delete(x11, dpy, win, delete_atom):
    protocols = ctypes.POINTER(ctypes.c_ulong)()
    count = ctypes.c_int(0)
    if not x11.XGetWMProtocols(dpy, win, ctypes.byref(protocols), ctypes.byref(count)):
        return False
    found = any(protocols[i] == delete_atom for i in range(count.value))
    x11.XFree(protocols)
    return found


def close_window(x11, dpy, win):
    protocols = x11.XInternAtom(dpy, b'WM_PROTOCOLS', 0)
    delete = x11.XInternAtom(dpy, b'WM_DELETE_WINDOW', 0)
    if supports_delete(x11, dpy, win, delete):
        ev = XEvent()
        ev.xclient.type = CLIENT_MESSAGE
        ev.xclient.window = win
        ev.xclient.message_type = protocols
        ev.xclient.format = 32
        ev.xclient.data[0] = delete
        ev.xclient.data[1] = 0          # CurrentTime
        x11.XSendEvent(dpy, win, 0, 0, ctypes.byref(ev))
    else:
        x11.XKillClient(dpy, win)


def main(argv):
    if len(argv) < 3 or argv[1] != 'close':
        print(__doc__)
        return 2
    wins = []
    for a in argv[2:]:
        try:
            wins.append(int(a, 0))
        except ValueError:
            print('not a window id: ' + a, file=sys.stderr)
    x11, dpy = open_display()
    for w in wins:
        close_window(x11, dpy, w)
    x11.XSync(dpy, 0)
    x11.XCloseDisplay(dpy)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
