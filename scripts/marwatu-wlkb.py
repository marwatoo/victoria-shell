#!/usr/bin/env python3
"""Print the active keyboard layout name, one line per change (labwc 0.8.2+ sends
modifier events to every client). Speaks the Wayland wire protocol directly: no dependencies."""
import array, mmap, os, re, socket, struct, sys


def string(s):
    b = s.encode() + b"\0"
    return struct.pack("=I", len(b)) + b + b"\0" * (-len(b) % 4)


def main():
    path = os.environ.get("WAYLAND_DISPLAY", "wayland-0")
    if not os.path.isabs(path):
        path = os.path.join(os.environ["XDG_RUNTIME_DIR"], path)
    sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    sock.connect(path)

    def send(obj, opcode, payload=b""):
        sock.sendall(struct.pack("=II", obj, (8 + len(payload)) << 16 | opcode) + payload)

    REGISTRY, SEAT, KEYBOARD = 2, 3, 4
    send(1, 1, struct.pack("=I", REGISTRY))
    buf, fds, names, group, last = b"", [], [], 0, None
    seat = keyboard = False
    while True:
        data, anc, _, _ = sock.recvmsg(4096, socket.CMSG_SPACE(16 * 4))
        if not data:
            return
        for level, kind, cdata in anc:
            if level == socket.SOL_SOCKET and kind == socket.SCM_RIGHTS:
                got = array.array("i")
                got.frombytes(cdata[:len(cdata) - len(cdata) % 4])
                fds.extend(got)
        buf += data
        while len(buf) >= 8:
            obj, word = struct.unpack_from("=II", buf)
            size, opcode = word >> 16, word & 0xffff
            if len(buf) < size:
                break
            body, buf = buf[8:size], buf[size:]
            if obj == 1 and opcode == 0:
                sys.exit("wayland error")
            elif obj == REGISTRY and opcode == 0 and not seat:
                name, n = struct.unpack_from("=II", body)
                iface = body[8:8 + n - 1].decode()
                if iface == "wl_seat":
                    send(REGISTRY, 0, struct.pack("=I", name) + string(iface)
                         + struct.pack("=II", 1, SEAT))
                    seat = True
            elif obj == SEAT and opcode == 0 and not keyboard:
                if struct.unpack_from("=I", body)[0] & 2:        # has a keyboard
                    send(SEAT, 1, struct.pack("=I", KEYBOARD))
                    keyboard = True
            elif obj == KEYBOARD and opcode == 0:                # keymap
                fmt, length = struct.unpack_from("=II", body)
                fd = fds.pop(0)
                if fmt == 1:
                    with mmap.mmap(fd, length, flags=mmap.MAP_PRIVATE, prot=mmap.PROT_READ) as m:
                        text = m[:].decode("utf-8", "replace")
                    # the lookbehind skips the level_name[..] entries of the key types
                    found = re.findall(r'(?<!\w)name\[(?:group)?(\d+)\]\s*=\s*"([^"]*)"', text, re.I)
                    names = [n for _, n in sorted((int(i), n) for i, n in found)]
                os.close(fd)
            elif obj == KEYBOARD and opcode == 4:                # modifiers
                group = struct.unpack_from("=5I", body)[4]
            else:
                continue
            if names:
                current = names[group] if group < len(names) else names[0]
                if current != last:
                    last = current
                    print(current, flush=True)


try:
    main()
except (KeyboardInterrupt, BrokenPipeError):
    pass
