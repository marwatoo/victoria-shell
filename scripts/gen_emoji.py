#!/usr/bin/env python3
"""gen_emoji.py - writes emoji.json for the victoria-shell emoji picker (Emoji.qml).

Needs `pip install emoji` (Arch: python-emoji). Run it again after upgrading the package:
    python3 scripts/gen_emoji.py    # writes data/emoji.json
Grouping and ordering are the same heuristic as emoji_tui.py.
"""
import json
import os
import sys
import unicodedata

try:
    import emoji
except ImportError:
    sys.exit("gen_emoji.py needs the 'emoji' package:  pip install emoji")

def fold(s):
    s = unicodedata.normalize("NFKD", s.lower())
    return "".join(c for c in s if not unicodedata.combining(c))

def is_complex(ch):
    for c in ch:
        o = ord(c)
        if c in ("‍", "⃣") or 0x1F1E6 <= o <= 0x1F1FF or 0xE0020 <= o <= 0xE007F:
            return True
    return False

# The `emoji` package has no categories, so emojis are grouped by code point.
# It is a heuristic (a handful land in a neighbouring group) but reads far
# better than the package's arbitrary order.
GROUPS = ["SMILEYS & PEOPLE", "ANIMALS & NATURE", "FOOD & DRINK", "TRAVEL & PLACES",
          "ACTIVITIES", "OBJECTS", "SYMBOLS", "FLAGS"]
SMI, ANI, FOO, TRA, ACT, OBJ, SYM, FLG = range(8)
RANGES = [
    # flags
    (0x1F1E6, 0x1F1FF, FLG), (0x1F3F3, 0x1F3F4, FLG), (0x1F3C1, 0x1F3C1, FLG),
    (0x1F6A9, 0x1F6A9, FLG), (0x1F38C, 0x1F38C, FLG),
    # exceptions that sit inside bigger ranges below
    (0x1F48D, 0x1F48E, OBJ), (0x1F490, 0x1F490, ANI), (0x1F492, 0x1F492, TRA),
    (0x1F4A1, 0x1F4A1, OBJ), (0x1F6A3, 0x1F6A3, SMI), (0x1F3C7, 0x1F3C7, SMI),
    # smileys & people
    (0x1F600, 0x1F64F, SMI), (0x1F90C, 0x1F93E, SMI), (0x1F970, 0x1F97A, SMI),
    (0x1F440, 0x1F450, SMI), (0x1F464, 0x1F487, SMI), (0x1F48B, 0x1F49F, SMI),
    (0x1F4A2, 0x1F4AF, SMI), (0x1F9B4, 0x1F9B9, SMI), (0x1F9BB, 0x1F9BB, SMI),
    (0x1F9BE, 0x1F9BF, SMI), (0x1F9D0, 0x1F9E1, SMI), (0x1FAC0, 0x1FAC5, SMI),
    (0x1FAE0, 0x1FAE8, SMI), (0x1FAF0, 0x1FAF8, SMI), (0x1F6B4, 0x1F6B6, SMI),
    (0x1F6C0, 0x1F6C0, SMI), (0x1F6CC, 0x1F6CC, SMI), (0x1F3C2, 0x1F3C4, SMI),
    (0x1F3CA, 0x1F3CC, SMI), (0x1F441, 0x1F441, SMI), (0x1F5E3, 0x1F5E3, SMI),
    (0x1F5E8, 0x1F5E8, SMI), (0x1F5EF, 0x1F5EF, SMI), (0x1F5A4, 0x1F5A4, SMI),
    (0x2639, 0x263A, SMI), (0x2620, 0x2620, SMI), (0x261D, 0x261D, SMI),
    (0x270A, 0x270D, SMI), (0x2763, 0x2764, SMI),
    # animals & nature
    (0x1F400, 0x1F43F, ANI), (0x1F331, 0x1F335, ANI), (0x1F337, 0x1F33C, ANI),
    (0x1F33E, 0x1F33F, ANI), (0x1F340, 0x1F344, ANI), (0x1F940, 0x1F940, ANI),
    (0x1F980, 0x1F9AF, ANI), (0x1FAB0, 0x1FABF, ANI), (0x1FACE, 0x1FACF, ANI),
    (0x1F54A, 0x1F54A, ANI), (0x1F577, 0x1F578, ANI), (0x1F3F5, 0x1F3F5, ANI),
    (0x2618, 0x2618, ANI),
    # food & drink
    (0x1F345, 0x1F37F, FOO), (0x1F330, 0x1F330, FOO), (0x1F336, 0x1F336, FOO),
    (0x1F33D, 0x1F33D, FOO), (0x1F32D, 0x1F32F, FOO), (0x1F950, 0x1F96F, FOO),
    (0x1F9C0, 0x1F9CB, FOO), (0x1FAD0, 0x1FADB, FOO), (0x2615, 0x2615, FOO),
    (0x1F3FA, 0x1F3FA, FOO),
    # activities
    (0x1F383, 0x1F38B, ACT), (0x1F38D, 0x1F393, ACT), (0x1F396, 0x1F397, ACT),
    (0x1F39E, 0x1F39F, ACT), (0x1F3A3, 0x1F3A3, ACT), (0x1F3A8, 0x1F3A8, ACT),
    (0x1F3AD, 0x1F3B4, ACT), (0x1F3C5, 0x1F3C6, ACT), (0x1F3C8, 0x1F3C9, ACT),
    (0x1F3CF, 0x1F3D3, ACT), (0x1F3F8, 0x1F3F9, ACT), (0x1F93F, 0x1F94F, ACT),
    (0x1F9E7, 0x1F9E9, ACT), (0x1F9FF, 0x1F9FF, ACT), (0x1FA80, 0x1FA86, ACT),
    (0x26BD, 0x26BE, ACT), (0x26F3, 0x26F3, ACT), (0x26F8, 0x26F8, ACT),
    (0x265F, 0x265F, ACT), (0x1F0CF, 0x1F0CF, ACT), (0x1F004, 0x1F004, ACT),
    # travel & places
    (0x1F300, 0x1F32F, TRA), (0x1F3A0, 0x1F3A2, TRA), (0x1F3AA, 0x1F3AA, TRA),
    (0x1F3D4, 0x1F3F0, TRA), (0x1F5FA, 0x1F5FF, TRA), (0x1F680, 0x1F6A8, TRA),
    (0x1F6B2, 0x1F6B2, TRA), (0x1F6D5, 0x1F6D7, TRA), (0x1F6E3, 0x1F6E5, TRA),
    (0x1F6E9, 0x1F6EC, TRA), (0x1F6F0, 0x1F6FC, TRA), (0x2600, 0x2604, TRA),
    (0x2614, 0x2614, TRA), (0x26C4, 0x26C5, TRA), (0x26C8, 0x26C8, TRA),
    (0x26EA, 0x26FA, TRA), (0x2708, 0x2708, TRA), (0x2693, 0x2693, TRA),
    (0x231A, 0x231B, TRA), (0x23F0, 0x23F3, TRA), (0x1F550, 0x1F567, TRA),
    (0x1F525, 0x1F525, TRA), (0x1F4A7, 0x1F4A7, TRA),
    # symbols
    (0x1F500, 0x1F506, SYM), (0x1F518, 0x1F524, SYM), (0x1F530, 0x1F53D, SYM),
    (0x1F4F3, 0x1F4F6, SYM), (0x1F6AB, 0x1F6AB, SYM), (0x1F6AD, 0x1F6B1, SYM),
    (0x1F6B3, 0x1F6B3, SYM), (0x1F6B7, 0x1F6BC, SYM), (0x1F6C2, 0x1F6C5, SYM),
    (0x1F6D0, 0x1F6D0, SYM), (0x1F7E0, 0x1F7F0, SYM),
]
FACES = [(0x1F600, 0x1F644), (0x1F910, 0x1F915), (0x1F917, 0x1F917),
         (0x1F920, 0x1F92F), (0x1F970, 0x1F97A), (0x1FAE0, 0x1FAE3)]


def group_of(ch):
    cp = ord(ch[0])
    for lo, hi, g in RANGES:
        if lo <= cp <= hi:
            return g
    return OBJ if cp >= 0x1F300 else SYM


def sort_key(e):
    cp = ord(e.char[0])
    face = e.group == SMI and any(lo <= cp <= hi for lo, hi in FACES)
    return (e.group, 0 if face else 1, [ord(c) for c in e.char])



def main():
    fq = getattr(emoji, "STATUS", {}).get("fully_qualified")
    items = []
    for ch, data in emoji.EMOJI_DATA.items():
        st = data.get("status")
        if fq is not None and st is not None and st != fq:
            continue
        code = data.get("en", "")
        name = code.strip(":").replace("_", " ").strip()
        if not name:
            continue
        aliases = [a.strip(":").replace("_", " ").strip() for a in data.get("alias", [])]
        aliases = [a for a in aliases if a]
        items.append((sort_key(type("E", (), {"char": ch, "group": group_of(ch)})), {
            "c": ch,
            "n": name,
            "k": code,
            "g": group_of(ch),
            "v": data.get("E"),
            "a": aliases,
            "s": [fold(n) for n in [name] + aliases],     # pre-folded search terms
            "t": 1 if "skin tone" in name else 0,         # skin-tone variant
            "z": 1 if is_complex(ch) else 0,              # ZWJ / flag / keycap sequence
        }))
    items.sort(key=lambda r: r[0])
    out = {"groups": GROUPS, "emojis": [r[1] for r in items]}
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data", "emoji.json")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
    print("wrote %d emojis to %s" % (len(items), path))


if __name__ == "__main__":
    main()
