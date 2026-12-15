#!/usr/bin/env python3
"""A small QML reader for gen_remote_settings.py: turns a .qml file into a tree of objects { type, props, children, line }.
It understands just enough QML for the settings pages (nested objects, property bindings, handlers, functions, strings, comments).
Property values stay raw text; lit() / jsval() turn the simple ones (strings, numbers, arrays and objects of those) into Python values."""
import json, re

CONT_START = ("+", "-", "*", "/", "?", ":", "&&", "||", ".", ",", "=", "<", ">", "!=", "%", "|", "&")
CONT_END = ("+", "-", "*", "/", "?", ":", "&&", "||", ",", "=", "<", ">", "(", "[", "{", "%", "|", "&", "!")


class Node:
    def __init__(self, typ, line):
        self.type, self.props, self.children, self.line = typ, {}, [], line

    def __repr__(self):
        return "<%s %s>" % (self.type, list(self.props))


class Reader:
    def __init__(self, text):
        self.s, self.i, self.n = text, 0, len(text)

    def line(self):
        return self.s.count("\n", 0, self.i) + 1

    def ws(self):
        s = self.s
        while self.i < self.n:
            c = s[self.i]
            if c in " \t\r\n;":
                self.i += 1
            elif s.startswith("//", self.i):
                j = s.find("\n", self.i)
                self.i = self.n if j < 0 else j
            elif s.startswith("/*", self.i):
                j = s.find("*/", self.i + 2)
                self.i = self.n if j < 0 else j + 2
            else:
                break

    def ident(self):
        m = re.compile(r"[A-Za-z_][\w.]*").match(self.s, self.i)
        if not m:
            return None
        self.i = m.end()
        return m.group(0)

    def skip_string(self, i):
        q = self.s[i]
        i += 1
        while i < self.n:
            c = self.s[i]
            if c == "\\":
                i += 2
                continue
            if c == q:
                return i + 1
            i += 1
        return i

    def skip_balanced(self, i):
        """i is at an opening bracket: -> index after its closing bracket"""
        depth = 0
        s = self.s
        while i < self.n:
            c = s[i]
            if c in "\"'`":
                i = self.skip_string(i)
                continue
            if s.startswith("//", i):
                j = s.find("\n", i)
                i = self.n if j < 0 else j
                continue
            if s.startswith("/*", i):
                j = s.find("*/", i + 2)
                i = self.n if j < 0 else j + 2
                continue
            if c in "([{":
                depth += 1
            elif c in ")]}":
                depth -= 1
                if depth == 0:
                    return i + 1
            i += 1
        return i

    def statement(self):
        """the raw text of a value: up to the end of the line / ';' at depth 0, continued over lines that obviously go on"""
        s, start, depth = self.s, self.i, 0
        i = self.i
        while i < self.n:
            c = s[i]
            if c in "\"'`":
                i = self.skip_string(i)
                continue
            if s.startswith("//", i):
                j = s.find("\n", i)
                if depth == 0:
                    break
                i = self.n if j < 0 else j
                continue
            if s.startswith("/*", i):
                j = s.find("*/", i + 2)
                i = self.n if j < 0 else j + 2
                continue
            if c in "([{":
                depth += 1
            elif c in ")]}":
                if depth == 0:
                    break                       # the closing brace of the object (value on the same line: "Foo { a: 1 }")
                depth -= 1
            elif depth == 0 and c == ";":
                break
            elif depth == 0 and c == "\n":
                cur = s[start:i].rstrip()
                j = i
                while j < self.n and s[j] in " \t\r\n":
                    j += 1
                nxt = s[j:j + 2]
                if cur.endswith(CONT_END) and not cur.endswith(("++", "--")) or nxt.startswith(CONT_START) and not nxt.startswith(("//", "/*")):
                    i += 1
                    continue
                break
            i += 1
        self.i = i
        return s[start:i].strip()

    def object(self, typ):
        """self.i is just after the opening brace"""
        node = Node(typ, self.line())
        while True:
            self.ws()
            if self.i >= self.n:
                return node
            if self.s[self.i] == "}":
                self.i += 1
                return node
            name = self.ident()
            if name is None:
                self.i += 1
                continue
            self.ws()
            c = self.s[self.i] if self.i < self.n else ""
            if name in ("property", "readonly", "required", "default"):
                # property [type] name: value   |   readonly property ...
                while True:
                    self.ws()
                    m = re.compile(r"[A-Za-z_][\w.<>]*").match(self.s, self.i)
                    if not m:
                        break
                    w = m.group(0)
                    self.i = m.end()
                    if w in ("property", "readonly", "required", "default"):
                        continue
                    # w is the type; the name follows (or w is the name when there is "alias"/"var")
                    self.ws()
                    m2 = re.compile(r"[A-Za-z_]\w*").match(self.s, self.i)
                    pname = w
                    if m2 and not self.s.startswith(":", self.i):
                        pname = m2.group(0)
                        self.i = m2.end()
                    self.ws()
                    if self.i < self.n and self.s[self.i] == ":":
                        self.i += 1
                        self.ws()
                        node.props["property " + pname] = self.statement()
                    break
                continue
            if name == "signal":
                self.statement()
                continue
            if name == "function" or name == "async":
                j = self.s.find("{", self.i)
                self.i = self.skip_balanced(j) if j >= 0 else self.n
                continue
            if name == "component":
                self.statement()
                continue
            if c == ":":
                self.i += 1
                self.ws()
                node.props[name] = self.statement()
            elif c == "{":
                self.i += 1
                child = self.object(name)
                if name[:1].isupper():
                    node.children.append(child)
            elif self.s.startswith("on", self.i) and name in ("Behavior", "Transition", "State", "Connections"):
                j = self.s.find("{", self.i)
                self.i = self.skip_balanced(j) if j >= 0 else self.n
            else:
                # "Behavior on x {" and similar
                j = self.s.find("{", self.i)
                if j < 0:
                    self.i = self.n
                else:
                    self.i = self.skip_balanced(j)
        return node


def parse(text):
    r = Reader(text)
    # skip imports / pragmas
    while True:
        r.ws()
        if r.s.startswith("import", r.i) or r.s.startswith("pragma", r.i):
            j = r.s.find("\n", r.i)
            r.i = r.n if j < 0 else j
            continue
        break
    typ = r.ident()
    r.ws()
    if r.i < r.n and r.s[r.i] == "{":
        r.i += 1
        return r.object(typ)
    raise ValueError("no root object")


# ----------------------------------------------------------------------------- literal values
_str_re = re.compile(r'"(?:[^"\\]|\\.)*"|\'(?:[^\'\\]|\\.)*\'')


def _tokens(raw):
    """split into string literals and the rest"""
    out, pos = [], 0
    for m in _str_re.finditer(raw):
        out.append(("c", raw[pos:m.start()]))
        out.append(("s", m.group(0)))
        pos = m.end()
    out.append(("c", raw[pos:]))
    return out


def jsval(raw):
    """a JS literal (string, number, bool, array / object of those, "a" + "b") -> python value; raises ValueError when it is not one"""
    if raw is None:
        raise ValueError("none")
    raw = raw.strip()
    raw = re.sub(r"//[^\n]*", "", raw) if "//" in raw and not _str_re.search(raw) else raw
    parts = []
    for kind, t in _tokens(raw):
        if kind == "s":
            body = t[1:-1]
            body = body.replace("\\'", "'") if t[0] == "'" else body
            parts.append(json.dumps(json.loads('"' + body.replace('"', '\\"') + '"')) if t[0] == "'" else t)
        else:
            t = re.sub(r"([{,]\s*)([A-Za-z_]\w*)\s*:", r'\1"\2":', t)
            t = re.sub(r"^(\s*)([A-Za-z_]\w*)\s*:", r'\1"\2":', t)
            t = re.sub(r",(\s*[\]}])", r"\1", t)
            t = re.sub(r"\bundefined\b", "null", t)
            parts.append(t)
    js = "".join(parts)
    js = re.sub(r'"\s*\+\s*"', "", js)             # "a" + "b"
    js = re.sub(r"\(\{", "{", js)
    js = re.sub(r"\}\)", "}", js)
    try:
        return json.loads(js)
    except ValueError:
        raise ValueError("not a literal: " + raw[:60])


def lit(raw, default=None):
    try:
        return jsval(raw)
    except (ValueError, TypeError):
        return default
