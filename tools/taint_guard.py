#!/usr/bin/env python3
"""Taint guard (#27, like VendorFloor #115/#116): addon code must not touch the game's popups,
UI panels or options. Scans every addon file in the .toc (not Libs/), with comments and strings
removed, and fails on any forbidden name or on a write to _G[...] other than BINDING_NAME_."""
import re
import sys
from pathlib import Path

FORBIDDEN = [
    r"StaticPopup\w*", r"UIPanelWindows", r"ShowUIPanel", r"HideUIPanel", r"CloseSpecialWindows",
    r"CloseAllWindows", r"SettingsPanel", r"OpenToCategory", r"ToggleGameMenu", r"GameMenuFrame",
    r"SetPropagateKeyboardInput", r"setglobal",
]
FORBIDDEN_RE = re.compile(r"\b(" + "|".join(FORBIDDEN) + r")\b")
G_WRITE_RE = re.compile(r"_G\s*\[[^\]]*\]\s*=[^=]")


def strip(src):
    """Lua source with comments removed and string contents blanked (newlines kept)."""
    out, i, n = [], 0, len(src)
    while i < n:
        c = src[i]
        long_open = re.match(r"\[(=*)\[", src[i:])
        if src.startswith("--", i):
            m = re.match(r"--\[(=*)\[", src[i:])
            if m:
                close = "]" + m.group(1) + "]"
                j = src.find(close, i)
                j = n if j < 0 else j + len(close)
            else:
                j = src.find("\n", i)
                j = n if j < 0 else j
            out.append("\n" * src.count("\n", i, j))
            i = j
        elif long_open:
            close = "]" + long_open.group(1) + "]"
            j = src.find(close, i)
            j = n if j < 0 else j + len(close)
            out.append('""' + "\n" * src.count("\n", i, j))
            i = j
        elif c in "\"'":
            j = i + 1
            while j < n and src[j] != c:
                j += 2 if src[j] == "\\" else 1
            out.append('""')
            i = j + 1
        else:
            out.append(c)
            i += 1
    return "".join(out)


def main(root):
    root = Path(root)
    toc = next(root.glob("*.toc"))
    files = [l.strip().replace("\\", "/") for l in toc.read_text(encoding="utf-8").splitlines()]
    files = [f for f in files if f.endswith(".lua") and not f.startswith("Libs/")]
    bad = []
    for f in files:
        raw = (root / f).read_text(encoding="utf-8")
        code = strip(raw)
        rawlines = raw.splitlines()
        for ln, line in enumerate(code.splitlines(), 1):
            for m in FORBIDDEN_RE.finditer(line):
                bad.append(f"{f}:{ln}: {m.group(1)} (the game's popups, panels and options stay untouched)")
            if G_WRITE_RE.search(line) and "BINDING_NAME_" not in rawlines[ln - 1]:
                bad.append(f"{f}:{ln}: write to _G[...] (only BINDING_NAME_ is allowed)")
    for b in bad:
        print(b)
    print(f"taint guard: {len(files)} file(s), {len(bad)} finding(s)")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else "."))
