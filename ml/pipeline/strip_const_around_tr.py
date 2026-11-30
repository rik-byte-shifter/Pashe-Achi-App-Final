"""Remove `const` from constructor calls whose args contain context.tr / L10n.t."""
from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "lib"


def strip_consts(text: str) -> str:
    # Repeatedly find `const Identifier(` / `const _Foo(` and drop const if body has tr.
    pattern = re.compile(r"\bconst\s+([A-Za-z_][\w\.]*)\s*\(")
    changed = True
    while changed:
        changed = False
        for m in pattern.finditer(text):
            start = m.start()
            open_paren = m.end() - 1
            depth = 0
            i = open_paren
            while i < len(text):
                ch = text[i]
                if ch == "(":
                    depth += 1
                elif ch == ")":
                    depth -= 1
                    if depth == 0:
                        body = text[open_paren : i + 1]
                        if "context.tr(" in body or "L10n.t(" in body:
                            # delete 'const '
                            text = text[:start] + text[m.start(1) :]
                            changed = True
                        break
                i += 1
            if changed:
                break
    return text


def main() -> None:
    n = 0
    for path in ROOT.rglob("*.dart"):
        orig = path.read_text(encoding="utf-8")
        if "context.tr(" not in orig and "L10n.t(" not in orig:
            continue
        new = strip_consts(orig)
        if new != orig:
            path.write_text(new, encoding="utf-8")
            n += 1
            print("fixed", path)
    print("files", n)


if __name__ == "__main__":
    main()
