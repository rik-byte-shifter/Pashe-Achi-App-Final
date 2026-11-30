"""Extract likely user-facing English string literals from lib/."""
from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "lib"
PATTERNS = [
    re.compile(r"""Text\(\s*'([^'\\]*(?:\\.[^'\\]*)*)'"""),
    re.compile(r'''Text\(\s*"([^"\\]*(?:\\.[^"\\]*)*)"'''),
    re.compile(r"""(?:title|label|hintText|labelText|subtitle|tooltip|helperText|semanticsLabel):\s*'([^'\\]*(?:\\.[^'\\]*)*)'"""),
    re.compile(r'''(?:title|label|hintText|labelText|subtitle|tooltip|helperText|semanticsLabel):\s*"([^"\\]*(?:\\.[^"\\]*)*)"'''),
    re.compile(r"""msg:\s*'([^'\\]*(?:\\.[^'\\]*)*)'"""),
    re.compile(r'''msg:\s*"([^"\\]*(?:\\.[^"\\]*)*)"'''),
]


def looks_english(s: str) -> bool:
    if len(s) < 2:
        return False
    if s.startswith("$") or s.startswith("${"):
        return False
    letters = [c for c in s if c.isalpha()]
    if not letters:
        return False
    # skip pure bangla
    ascii_letters = sum(1 for c in letters if ord(c) < 128)
    return ascii_letters / len(letters) > 0.6


def main() -> None:
    seen: dict[str, str] = {}
    for path in ROOT.rglob("*.dart"):
        text = path.read_text(encoding="utf-8", errors="ignore")
        for pat in PATTERNS:
            for m in pat.finditer(text):
                s = m.group(1).replace("\\'", "'").replace('\\"', '"').strip()
                if looks_english(s) and s not in seen:
                    seen[s] = str(path.relative_to(ROOT)).replace("\\", "/")
    out = ROOT.parents[0] / "ml" / "pipeline" / "ui_strings_extracted.json"
    out.write_text(json.dumps({"count": len(seen), "strings": seen}, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"Wrote {len(seen)} strings to {out}")


if __name__ == "__main__":
    main()
