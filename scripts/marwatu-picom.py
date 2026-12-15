#!/usr/bin/env python3
"""marwatu-picom.py - read and edit a picom config (libconfig syntax) WITHOUT losing your comments.

    marwatu-picom.py <file> get
    marwatu-picom.py <file> set <key> <json>                    top-level option      (blur-background = false;)
    marwatu-picom.py <file> setin <group> <key> <json>          option inside a group (blur: { strength = 7; })
    marwatu-picom.py <file> rule-add <json>                     {"match": "...", "props": {"shadow": false, "opacity": 0.9}}
    marwatu-picom.py <file> rule-del <index>
    marwatu-picom.py <file> rule-prop <match> <prop> <json|__unset__>   change one property of the rule whose match is <match>
                                                                       (the rule is created at the end if there is none)
    marwatu-picom.py <file> rule-match <index> <match>          change the match string of a rule
    marwatu-picom.py <file> anim-preset <slide|fade|zoom|none> <seconds> <geometry 0|1>

Only the value that changes is touched: every other byte of the file stays as it was. The file is parsed again after the
edit and nothing is written when that fails. A copy of the original is kept once as <file>.marwatu-bak.
The answer is one JSON object on stdout:  {"ok": true, ...}  or  {"ok": false, "error": "..."}.
"""
import json
import os
import re
import shutil
import sys
import tempfile


class ParseError(Exception):
    pass


# ---------------------------------------------------------------------------------------------- tokens
NUM = re.compile(r'[-+]?(0[xX][0-9a-fA-F]+|[0-9]*\.[0-9]+([eE][-+]?[0-9]+)?|[0-9]+\.?([eE][-+]?[0-9]+)?)L{0,2}')
IDENT = re.compile(r'[A-Za-z_*][-A-Za-z0-9_*]*')


def tokenize(src):
    toks = []
    i, n = 0, len(src)
    while i < n:
        c = src[i]
        if c in ' \t\r\n':
            i += 1
        elif c == '#' or src.startswith('//', i):
            j = src.find('\n', i)
            i = n if j < 0 else j + 1
        elif src.startswith('/*', i):
            j = src.find('*/', i + 2)
            if j < 0:
                raise ParseError('unterminated comment')
            i = j + 2
        elif c == '"':
            j, buf = i + 1, []
            while j < n and src[j] != '"':
                if src[j] == '\\' and j + 1 < n:
                    nx = src[j + 1]
                    buf.append({'n': '\n', 't': '\t', 'r': '\r'}.get(nx, nx))
                    j += 2
                else:
                    buf.append(src[j])
                    j += 1
            if j >= n:
                raise ParseError('unterminated string')
            toks.append(('str', i, j + 1, ''.join(buf)))
            i = j + 1
        elif c in '=:;,{}()[]':
            toks.append((c, i, i + 1, c))
            i += 1
        else:
            m = IDENT.match(src, i)
            if m:
                toks.append(('id', i, m.end(), m.group()))
                i = m.end()
                continue
            m = NUM.match(src, i)
            if m and m.end() > i:
                toks.append(('num', i, m.end(), m.group()))
                i = m.end()
                continue
            line = src.count('\n', 0, i) + 1
            raise ParseError('unexpected character %r on line %d' % (c, line))
    return toks


# ---------------------------------------------------------------------------------------------- parser
class Parser:
    def __init__(self, src):
        self.src = src
        self.t = tokenize(src)
        self.i = 0

    def peek(self):
        return self.t[self.i] if self.i < len(self.t) else None

    def next(self):
        tk = self.peek()
        if tk is None:
            raise ParseError('unexpected end of file')
        self.i += 1
        return tk

    def settings(self, closer=None):
        out = []
        while True:
            tk = self.peek()
            if tk is None:
                if closer:
                    raise ParseError('missing "%s"' % closer)
                return out
            if closer and tk[0] == closer:
                return out
            out.append(self.setting())

    def setting(self):
        name = self.next()
        if name[0] != 'id':
            raise ParseError('a setting name was expected at offset %d' % name[1])
        sep = self.next()
        if sep[0] not in '=:':
            raise ParseError('"=" or ":" was expected after "%s"' % name[3])
        val = self.value()
        end = val['end']
        tk = self.peek()
        if tk and tk[0] in ';,':
            self.next()
            end = tk[2]
        return {'name': name[3], 'nstart': name[1], 'vstart': val['start'], 'vend': val['end'], 'end': end, 'value': val}

    def value(self):
        tk = self.next()
        k = tk[0]
        if k == 'str':
            parts, end = [tk[3]], tk[2]
            while self.peek() and self.peek()[0] == 'str':       # "a" "b" is one string in libconfig
                t = self.next()
                parts.append(t[3])
                end = t[2]
            return {'kind': 'scalar', 'type': 'string', 'v': ''.join(parts), 'start': tk[1], 'end': end}
        if k == 'num':
            txt = tk[3].rstrip('L')
            try:
                v = int(txt, 16) if txt.lower().lstrip('+-').startswith('0x') else (int(txt) if re.fullmatch(r'[-+]?\d+', txt) else float(txt))
            except ValueError:
                raise ParseError('bad number %r' % tk[3])
            return {'kind': 'scalar', 'type': 'int' if isinstance(v, int) else 'float', 'v': v, 'start': tk[1], 'end': tk[2]}
        if k == 'id':
            if tk[3].lower() in ('true', 'false'):
                return {'kind': 'scalar', 'type': 'bool', 'v': tk[3].lower() == 'true', 'start': tk[1], 'end': tk[2]}
            raise ParseError('unexpected word "%s"' % tk[3])
        if k == '{':
            st = self.settings('}')
            close = self.next()
            return {'kind': 'group', 'settings': st, 'start': tk[1], 'end': close[2], 'close': close[1]}
        if k in '([':
            closer = ')' if k == '(' else ']'
            items = []
            while True:
                nx = self.peek()
                if nx is None:
                    raise ParseError('missing "%s"' % closer)
                if nx[0] == closer:
                    break
                items.append(self.value())
                if self.peek() and self.peek()[0] == ',':
                    self.next()
            close = self.next()
            return {'kind': 'list' if k == '(' else 'array', 'items': items, 'start': tk[1], 'end': close[2], 'close': close[1]}
        raise ParseError('unexpected "%s" at offset %d' % (tk[3], tk[1]))


def parse(src):
    return Parser(src).settings()


def find(settings, name):
    for s in settings:
        if s['name'] == name:
            return s
    return None


# ---------------------------------------------------------------------------------------------- literals
def lit(v):
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, int):
        return str(v)
    if isinstance(v, float):
        s = repr(round(v, 4))
        return s if ('.' in s or 'e' in s) else s + '.0'
    if isinstance(v, str):
        return '"' + v.replace('\\', '\\\\').replace('"', '\\"') + '"'
    if isinstance(v, list):
        return '[ ' + ', '.join(lit(x) for x in v) + ' ]'
    raise ParseError('cannot write %r' % (v,))


def indent_of(src, pos):
    ls = src.rfind('\n', 0, pos) + 1
    m = re.match(r'[ \t]*', src[ls:pos])
    return m.group() if m else ''


def insert_before_close(src, close_pos, text, base_indent):
    """insert `text` (one or more complete lines, no indentation) before the closing brace at close_pos"""
    ls = src.rfind('\n', 0, close_pos) + 1
    pad = base_indent + '  '
    block = ''.join(pad + ln + '\n' if ln.strip() else '\n' for ln in text.split('\n'))
    if src[ls:close_pos].strip() == '':
        return src[:ls] + block + src[ls:]
    return src[:close_pos] + '\n' + block + base_indent + src[close_pos:]


# ---------------------------------------------------------------------------------------------- reading
def scalars(settings):
    return {s['name']: {'v': s['value']['v'], 't': s['value']['type']} for s in settings if s['value']['kind'] == 'scalar'}


def rule_info(src, i, item):
    props, match = {}, ''
    for s in item['settings']:
        v = s['value']
        if s['name'] == 'match' and v['kind'] == 'scalar':
            match = v['v']
        elif v['kind'] == 'scalar':
            props[s['name']] = v['v']
        elif s['name'] == 'animations':
            props['animations'] = '%d' % len(v.get('items', []))
    return {'i': i, 'match': match, 'props': props, 'raw': src[item['start']:item['end']]}


def anim_info(i, item):
    d = {'i': i, 'triggers': [], 'preset': '', 'props': []}
    for s in item['settings']:
        v = s['value']
        if s['name'] == 'triggers' and v['kind'] in ('array', 'list'):
            d['triggers'] = [x['v'] for x in v['items'] if x['kind'] == 'scalar']
        elif s['name'] == 'preset' and v['kind'] == 'scalar':
            d['preset'] = v['v']
        elif s['name'] == 'duration' and v['kind'] == 'scalar':
            d['duration'] = v['v']
        elif s['name'] != 'triggers':
            d['props'].append(s['name'])
    return d


def cmd_get(src, path):
    top = parse(src)
    out = {'ok': True, 'path': path, 'settings': scalars(top), 'groups': {}, 'rules': [], 'animations': []}
    for s in top:
        if s['value']['kind'] == 'group':
            out['groups'][s['name']] = scalars(s['value']['settings'])
    r = find(top, 'rules')
    if r and r['value']['kind'] == 'list':
        out['rules'] = [rule_info(src, i, it) for i, it in enumerate(r['value']['items']) if it['kind'] == 'group']
    a = find(top, 'animations')
    if a and a['value']['kind'] == 'list':
        out['animations'] = [anim_info(i, it) for i, it in enumerate(a['value']['items']) if it['kind'] == 'group']
    return out, None


# ---------------------------------------------------------------------------------------------- editing
def set_top(src, key, value):
    top = parse(src)
    s = find(top, key)
    text = lit(value)
    if s:
        if s['value']['kind'] != 'scalar':
            raise ParseError('"%s" is not a plain option' % key)
        return src[:s['vstart']] + text + src[s['vend']:]
    return src.rstrip('\n') + '\n' + '%s = %s;\n' % (key, text)


def set_in(src, group, key, value):
    top = parse(src)
    g = find(top, group)
    text = lit(value)
    if g is None:
        return src.rstrip('\n') + '\n\n%s: {\n  %s = %s;\n};\n' % (group, key, text)
    if g['value']['kind'] != 'group':
        raise ParseError('"%s" is not a group' % group)
    s = find(g['value']['settings'], key)
    if s:
        return src[:s['vstart']] + text + src[s['vend']:]
    return insert_before_close(src, g['value']['close'], '%s = %s;' % (key, text), indent_of(src, g['nstart']))


def rules_list(top):
    r = find(top, 'rules')
    if r is None or r['value']['kind'] != 'list':
        return None
    return r


def format_rule(match, props):
    lines = ['{', '  match = %s;' % lit(match)]
    for k, v in props.items():
        lines.append('  %s = %s;' % (k, lit(v)))
    lines.append('}')
    return lines


def append_rule(src, match, props):
    top = parse(src)
    r = rules_list(top)
    body = format_rule(match, props)
    if r is None:
        text = '\nrules = (\n' + '\n'.join('  ' + ln for ln in body) + '\n);\n'
        return src.rstrip('\n') + '\n' + text
    lst = r['value']
    pad = '  '
    block = '\n'.join(pad + ln for ln in body)
    if not lst['items']:
        return src[:lst['close']] + '\n' + block + '\n' + src[lst['close']:]
    last = lst['items'][-1]
    return src[:last['end']] + ',\n\n' + block + src[last['end']:]


def rule_at(top, idx):
    r = rules_list(top)
    if r is None:
        raise ParseError('there are no rules in this file')
    items = [it for it in r['value']['items'] if it['kind'] == 'group']
    if idx < 0 or idx >= len(items):
        raise ParseError('rule %d does not exist' % idx)
    return r, items[idx], items


def delete_rule(src, idx):
    top = parse(src)
    r, item, items = rule_at(top, idx)
    allitems = r['value']['items']
    pos = allitems.index(item)
    floor = allitems[pos - 1]['end'] if pos > 0 else r['value']['start'] + 1     # never cut before this
    start, end = item['start'], item['end']
    ls = src.rfind('\n', 0, start) + 1
    if src[ls:start].strip() == '' and ls >= floor:
        start = ls
        while True:                                  # whole-line comments directly above the rule go with it
            pe = start - 1
            if pe < floor:
                break
            pls = src.rfind('\n', 0, pe) + 1
            line = src[pls:pe].strip()
            if pls >= floor and line and (line.startswith('#') or line.startswith('//')):
                start = pls
            else:
                break
    comma = re.match(r'[ \t]*,', src[end:])
    if comma:                                        # a comma follows: take it with the rule
        end += comma.end()
    elif pos > 0:                                    # the last one: the comma after the previous rule goes with it
        pe = allitems[pos - 1]['end']
        if re.match(r'[ \t\r\n]*,', src[pe:item['start']]):
            return src[:pe] + src[item['end']:]
    # swallow the rest of the line, and one blank line after it
    tail = re.match(r'[ \t]*\n([ \t]*\n)?', src[end:])
    if tail and src[:start].endswith('\n') or (tail and start == 0):
        end += tail.end()
    return src[:start] + src[end:]


def rule_prop(src, match, prop, value, unset):
    top = parse(src)
    r = rules_list(top)
    items = [it for it in (r['value']['items'] if r else []) if it['kind'] == 'group']
    for it in items:
        m = find(it['settings'], 'match')
        if m and m['value']['kind'] == 'scalar' and m['value']['v'].strip() == match.strip():
            s = find(it['settings'], prop)
            if unset:
                if s is None:
                    return src
                ls = src.rfind('\n', 0, s['nstart']) + 1
                le = src.find('\n', s['end'])
                le = len(src) if le < 0 else le + 1
                if src[ls:s['nstart']].strip() == '' and src[s['end']:le].strip() == '':
                    return src[:ls] + src[le:]
                return src[:s['nstart']] + src[s['end']:]
            if s:
                if s['value']['kind'] != 'scalar':
                    raise ParseError('"%s" is not a plain option' % prop)
                return src[:s['vstart']] + lit(value) + src[s['vend']:]
            return insert_before_close(src, it['close'], '%s = %s;' % (prop, lit(value)), indent_of(src, it['start']))
    if unset:
        return src
    return append_rule(src, match, {prop: value})


def rule_match(src, idx, match):
    top = parse(src)
    r, item, items = rule_at(top, idx)
    m = find(item['settings'], 'match')
    if m is None:
        return insert_before_close(src, item['close'], 'match = %s;' % lit(match), indent_of(src, item['start']))
    return src[:m['vstart']] + lit(match) + src[m['vend']:]


# ---------------------------------------------------------------------------------------------- animations
CURVE = 'cubic-bezier(0.2, 1, 0.2, 1)'


def anim_text(kind, dur, geometry):
    d_open = round(dur, 3)
    d_close = round(max(0.05, dur * 0.7), 3)
    d_geo = round(dur * 0.7, 3)
    blocks = []
    if kind == 'slide':
        blocks.append(['{', '  triggers = [ "show", "open" ];',
                       '  opacity  = { curve = "%s"; start = 0; end = 1; duration = %s; };' % (CURVE, d_open),
                       '  offset-y = { curve = "%s"; start = -30; end = 0; duration = %s; };' % (CURVE, d_open), '}'])
        blocks.append(['{', '  triggers = [ "hide", "close" ];',
                       '  opacity  = { curve = "%s"; start = 1; end = 0; duration = %s; };' % (CURVE, d_close),
                       '  offset-y = { curve = "%s"; start = 0; end = 20; duration = %s; };' % (CURVE, d_close), '}'])
    elif kind == 'fade':
        blocks.append(['{', '  triggers = [ "show", "open" ];',
                       '  opacity = { curve = "%s"; start = 0; end = 1; duration = %s; };' % (CURVE, d_open), '}'])
        blocks.append(['{', '  triggers = [ "hide", "close" ];',
                       '  opacity = { curve = "%s"; start = 1; end = 0; duration = %s; };' % (CURVE, d_close), '}'])
    elif kind == 'zoom':
        blocks.append(['{', '  triggers = [ "open", "show" ];', '  preset = "appear";', '  duration = %s;' % d_open, '}'])
        blocks.append(['{', '  triggers = [ "close", "hide" ];', '  preset = "disappear";', '  duration = %s;' % d_close, '}'])
    elif kind != 'none':
        raise ParseError('unknown animation style "%s"' % kind)
    if geometry and kind != 'none':
        # dwm does not map / unmap windows when you change tag: it moves them off screen and back, which is a "geometry" change
        blocks.append(['{', '  triggers = [ "geometry" ];',
                       '  opacity  = { curve = "%s"; start = 1; end = 1; duration = %s; };' % (CURVE, d_geo),
                       '  offset-x = { curve = "%s"; start = -30; end = 0; duration = %s; };' % (CURVE, d_geo), '}'])
    if not blocks:
        return '()'
    out = ['(']
    for i, b in enumerate(blocks):
        out.extend('  ' + ln for ln in b[:-1])
        out.append('  ' + b[-1] + (',' if i < len(blocks) - 1 else ''))
    out.append(')')
    return '\n'.join(out)


def set_animations(src, kind, dur, geometry):
    top = parse(src)
    a = find(top, 'animations')
    text = anim_text(kind, dur, geometry)
    if a is None:
        return src.rstrip('\n') + '\n\nanimations = ' + text + ';\n'
    if a['value']['kind'] != 'list':
        raise ParseError('"animations" is not a list')
    return src[:a['vstart']] + text + src[a['vend']:]


# ---------------------------------------------------------------------------------------------- main
def write_atomic(path, text):
    bak = path + '.marwatu-bak'
    if os.path.exists(path) and not os.path.exists(bak):
        shutil.copy2(path, bak)
    d = os.path.dirname(path) or '.'
    os.makedirs(d, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix='.marwatu-picom-', dir=d)
    try:
        with os.fdopen(fd, 'w', encoding='utf-8') as f:
            f.write(text)
        if os.path.exists(path):
            shutil.copymode(path, tmp)
        os.replace(tmp, path)
    except Exception:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise


def jarg(s):
    try:
        return json.loads(s)
    except ValueError:
        return s          # a bare word is taken as a string


def main(argv):
    if len(argv) < 3:
        print(json.dumps({'ok': False, 'error': 'usage: marwatu-picom.py <file> <command> [args]'}))
        return 2
    path = os.path.expanduser(argv[1])
    cmd, args = argv[2], argv[3:]
    try:
        try:
            with open(path, encoding='utf-8') as f:
                src = f.read()
        except FileNotFoundError:
            if cmd == 'get':
                print(json.dumps({'ok': False, 'missing': True, 'error': 'file not found: ' + path}))
                return 0
            src = ''
        if cmd == 'get':
            out, _ = cmd_get(src, path)
            print(json.dumps(out))
            return 0
        if cmd == 'set':
            new = set_top(src, args[0], jarg(args[1]))
        elif cmd == 'setin':
            new = set_in(src, args[0], args[1], jarg(args[2]))
        elif cmd == 'rule-add':
            spec = json.loads(args[0])
            new = append_rule(src, spec['match'], spec.get('props', {}))
        elif cmd == 'rule-del':
            new = delete_rule(src, int(args[0]))
        elif cmd == 'rule-prop':
            unset = args[2] == '__unset__'
            new = rule_prop(src, args[0], args[1], None if unset else jarg(args[2]), unset)
        elif cmd == 'rule-match':
            new = rule_match(src, int(args[0]), args[1])
        elif cmd == 'anim-preset':
            new = set_animations(src, args[0], float(args[1]), args[2] in ('1', 'true'))
        else:
            raise ParseError('unknown command "%s"' % cmd)
        parse(new)                           # never write something that does not parse
        if new != src:
            write_atomic(path, new)
        print(json.dumps({'ok': True, 'changed': new != src}))
        return 0
    except (ParseError, IndexError, KeyError, ValueError) as e:
        print(json.dumps({'ok': False, 'error': str(e) or e.__class__.__name__}))
        return 1


if __name__ == '__main__':
    sys.exit(main(sys.argv))
