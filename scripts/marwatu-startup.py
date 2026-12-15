#!/usr/bin/env python3
"""marwatu-startup.py - list and switch the lines of dwm's start.sh. Nothing else in the file is touched.

    marwatu-startup.py <file> get            JSON: every program line  { n, cmd, enabled }
    marwatu-startup.py <file> off <n,n,..>   comment those lines out   ("# [MARWATU off] cmd &")
    marwatu-startup.py <file> on <n,n,..>    bring them back
    marwatu-startup.py <file> add <cmd>      append a line (cmd & )
A copy of the original is kept once as <file>.marwatu-bak.
"""
import json, os, re, shutil, sys

OFF = '# [MARWATU off] '


def entries(lines):
    out = []
    for i, ln in enumerate(lines):
        s = ln.strip()
        if s.startswith(OFF.strip()):
            body = s[len(OFF.strip()):].strip()
            out.append({'n': i, 'cmd': body, 'enabled': False})
        elif s and not s.startswith('#') and not s.startswith('!#') and s not in ('fi', 'done', 'then', 'else'):
            out.append({'n': i, 'cmd': s, 'enabled': True})
    return out


def main(a):
    path = os.path.expanduser(a[1])
    cmd = a[2]
    try:
        text = open(path, encoding='utf-8').read() if os.path.exists(path) else ''
    except OSError as e:
        print(json.dumps({'ok': False, 'error': str(e)})); return 1
    lines = text.split('\n')
    if cmd == 'get':
        print(json.dumps({'ok': True, 'exists': os.path.exists(path), 'entries': entries(lines)})); return 0
    ns = set(int(x) for x in a[3].split(',') if x.strip().isdigit()) if cmd in ('on', 'off') else set()
    if cmd == 'off':
        for n in ns:
            if 0 <= n < len(lines) and entries([lines[n]]) and entries([lines[n]])[0]['enabled']:
                lines[n] = OFF + lines[n].strip()
    elif cmd == 'on':
        for n in ns:
            if 0 <= n < len(lines) and lines[n].strip().startswith(OFF.strip()):
                lines[n] = lines[n].strip()[len(OFF.strip()):].strip()
    elif cmd == 'add':
        while lines and lines[-1] == '':
            lines.pop()
        lines.append(a[3])
        lines.append('')
    else:
        print(json.dumps({'ok': False, 'error': 'unknown command'})); return 2
    new = '\n'.join(lines)
    if new != text:
        if os.path.exists(path) and not os.path.exists(path + '.marwatu-bak'):
            shutil.copy2(path, path + '.marwatu-bak')
        os.makedirs(os.path.dirname(path) or '.', exist_ok=True)
        tmp = path + '.tmp'
        open(tmp, 'w', encoding='utf-8').write(new)
        if os.path.exists(path):
            shutil.copymode(path, tmp)
        os.replace(tmp, path)
    print(json.dumps({'ok': True, 'changed': new != text})); return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
