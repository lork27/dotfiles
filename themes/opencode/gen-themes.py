#!/usr/bin/env python3
"""Generate OpenCode V1-format theme JSON files from the Ghostty palettes.

OpenCode v2 auto-migrates the simple {defs, theme} "V1" document format when a
theme is loaded from ~/.config/opencode/themes/, so each output file only needs
the 49 required color names (see packages/theme/src/tui/v1.ts upstream), plus
the optional backgroundMenu for menu surfaces. The
values are plain hex colors; they apply to both light and dark modes, and
change-theme pins the mode explicitly in ~/.config/opencode/cli.json.

Run from the dotfiles root after editing themes/ghostty/*:

    python3 themes/opencode/gen-themes.py
"""
from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GHOSTTY_DIR = ROOT / "themes" / "ghostty"
OUT_DIR = Path(__file__).resolve().parent

# Output filename (== OpenCode theme name == catalog id) -> Ghostty palette file.
SOURCES = {
    "yorha-light": "yorha",
    "yorha-light-v2": "yorha-light-v2",
    "yorha-dark": "yorha-dark",
    "yorha-dark-v2": "yorha-dark-v2",
    "yorha-oled": "yorha-oled",
    "yorha-oled-v2": "yorha-oled-v2",
    "oxocarbon-oled": "oxocarbon-oled",
}

KEY = re.compile(r"^([a-z-]+)\s*=\s*(\S+)\s*$")


def parse_ghostty(path: Path) -> dict[str, str]:
    """Return background, foreground, palette 0-15, and selection-background."""
    out: dict[str, str] = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        m = KEY.match(line)
        if not m:
            continue
        key, value = m.groups()
        if key == "background":
            out["bg"] = "#" + value.lstrip("#")
        elif key == "foreground":
            out["fg"] = "#" + value.lstrip("#")
        elif key == "palette" and "=" in value:
            idx, _, color = value.partition("=")
            if idx.isdigit() and int(idx) < 16:
                out[f"p{idx}"] = "#" + color.lstrip("#")
    missing = ({"bg", "fg"} | {f"p{i}" for i in range(16)}) - set(out)
    if missing:
        raise SystemExit(f"{path}: missing {sorted(missing)}")
    return out


def blend(a: str, b: str, amount: float) -> str:
    """Linear RGB blend of two #rrggbb hex colors."""
    a, b = a.lstrip("#"), b.lstrip("#")
    ra, ga, ba = (int(a[i : i + 2], 16) for i in (0, 2, 4))
    rb, gb, bb = (int(b[i : i + 2], 16) for i in (0, 2, 4))
    return "#{:02x}{:02x}{:02x}".format(
        *(round(x + (y - x) * amount) for x, y in ((ra, rb), (ga, gb), (ba, bb)))
    )


def build(pal: dict[str, str]) -> dict:
    bg, fg = pal["bg"], pal["fg"]
    p = [pal[f"p{i}"] for i in range(16)]
    defs = {
        "paper": bg,
        "ink": fg,
        "muted": p[8],
        "brightMuted": p[7],
        "red": p[1],
        "green": p[2],
        "yellow": p[3],
        "blue": p[4],
        "magenta": p[5],
        "cyan": p[6],
        "brightRed": p[9],
        "brightGreen": p[10],
        "brightYellow": p[11],
        "brightBlue": p[12],
        "brightMagenta": p[13],
        "brightCyan": p[14],
        "panel": blend(bg, fg, 0.06),
        "element": blend(bg, fg, 0.12),
        "menu": blend(bg, fg, 0.18),
        "addedBg": blend(bg, p[2], 0.18),
        "removedBg": blend(bg, p[1], 0.18),
        "contextBg": blend(bg, p[6], 0.12),
        "addedLineBg": blend(bg, p[2], 0.30),
        "removedLineBg": blend(bg, p[1], 0.30),
    }
    theme = {
        "primary": "blue",
        "secondary": "cyan",
        "accent": "brightMagenta",
        "error": "red",
        "warning": "yellow",
        "success": "green",
        "info": "cyan",
        "text": "ink",
        "textMuted": "muted",
        "background": "paper",
        "backgroundPanel": "panel",
        "backgroundElement": "element",
        "backgroundMenu": "menu",
        "border": "muted",
        "borderActive": "brightMuted",
        "diffAdded": "green",
        "diffRemoved": "red",
        "diffContext": "cyan",
        "diffHunkHeader": "blue",
        "diffHighlightAdded": "green",
        "diffHighlightRemoved": "red",
        "diffAddedBg": "addedBg",
        "diffRemovedBg": "removedBg",
        "diffContextBg": "contextBg",
        "diffLineNumber": "muted",
        "diffAddedLineNumberBg": "addedLineBg",
        "diffRemovedLineNumberBg": "removedLineBg",
        "markdownText": "ink",
        "markdownHeading": "magenta",
        "markdownLink": "blue",
        "markdownLinkText": "cyan",
        "markdownCode": "green",
        "markdownBlockQuote": "yellow",
        "markdownEmph": "yellow",
        "markdownStrong": "yellow",
        "markdownHorizontalRule": "muted",
        "markdownListItem": "green",
        "markdownListEnumeration": "cyan",
        "markdownImage": "cyan",
        "markdownImageText": "cyan",
        "markdownCodeBlock": "ink",
        "syntaxComment": "muted",
        "syntaxKeyword": "magenta",
        "syntaxFunction": "blue",
        "syntaxVariable": "brightBlue",
        "syntaxString": "green",
        "syntaxNumber": "brightRed",
        "syntaxType": "yellow",
        "syntaxOperator": "brightMuted",
        "syntaxPunctuation": "brightMuted",
    }
    return {"$schema": "https://opencode.ai/theme.json", "defs": defs, "theme": theme}


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for name, source in SOURCES.items():
        palette = parse_ghostty(GHOSTTY_DIR / source)
        doc = build(palette)
        out = OUT_DIR / f"{name}.json"
        out.write_text(json.dumps(doc, indent=2) + "\n", encoding="utf-8")
        print(f"wrote {out.relative_to(ROOT)} (from themes/ghostty/{source})")


if __name__ == "__main__":
    main()