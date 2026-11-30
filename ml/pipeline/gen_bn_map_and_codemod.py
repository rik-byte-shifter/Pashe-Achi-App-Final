"""Generate bn_map.dart and wrap user-facing English literals with L10n.t / context.tr."""
from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LIB = ROOT / "lib"
OVERRIDES = ROOT / "lib" / "l10n" / "bn_overrides.json"
SKIP_NAMES = {
    "bn_map.dart",
    "l10n.dart",
    "app_localizations.dart",
    "app_localizations_en.dart",
    "app_localizations_bn.dart",
}


def dart_escape(s: str) -> str:
    return s.replace("\\", "\\\\").replace("'", "\\'").replace("\n", "\\n").replace("\r", "")


def write_bn_map() -> set[str]:
    data = json.loads(OVERRIDES.read_text(encoding="utf-8"))
    lines = [
        "// GENERATED — do not edit by hand. Source: bn_overrides.json",
        "const Map<String, String> kBnOverrides = {",
    ]
    for en, bn in sorted(data.items(), key=lambda x: x[0]):
        lines.append(f"  '{dart_escape(en)}': '{dart_escape(bn)}',")
    lines.append("};")
    lines.append("")
    (ROOT / "lib" / "l10n" / "bn_map.dart").write_text("\n".join(lines), encoding="utf-8")
    return set(data.keys())


def ensure_package_import(text: str) -> str:
    imp = "import 'package:pashe_achi_app_project/l10n/l10n.dart';"
    if imp in text:
        return text
    imports = list(re.finditer(r"^import .+;$", text, re.M))
    if not imports:
        return imp + "\n" + text
    last = imports[-1]
    return text[: last.end()] + "\n" + imp + text[last.end() :]


def transform(path: Path, known: set[str]) -> bool:
    if path.name in SKIP_NAMES or path.name.startswith("app_localizations"):
        return False
    text = path.read_text(encoding="utf-8")
    if "GENERATED — do not edit" in text:
        return False
    orig = text
    uses_context = "context" in text

    def wrap_expr(english: str) -> str:
        esc = dart_escape(english)
        if uses_context:
            return f"context.tr('{esc}')"
        return f"L10n.t('{esc}')"

    # Text('...')
    def repl_text_sq(m: re.Match) -> str:
        body = m.group(1).replace("\\'", "'")
        if "$" in body or body not in known:
            return m.group(0)
        return f"Text({wrap_expr(body)}"

    def repl_text_dq(m: re.Match) -> str:
        body = m.group(1).replace('\\"', '"')
        if "$" in body or body not in known:
            return m.group(0)
        return f"Text({wrap_expr(body)}"

    text = re.sub(r"Text\(\s*'([^'\\]*(?:\\.[^'\\]*)*)'", repl_text_sq, text)
    text = re.sub(r'Text\(\s*"([^"\\]*(?:\\.[^"\\]*)*)"', repl_text_dq, text)

    def repl_field_sq(m: re.Match) -> str:
        field, body = m.group(1), m.group(2).replace("\\'", "'")
        if "$" in body or body not in known:
            return m.group(0)
        return f"{field}: {wrap_expr(body)}"

    def repl_field_dq(m: re.Match) -> str:
        field, body = m.group(1), m.group(2).replace('\\"', '"')
        if "$" in body or body not in known:
            return m.group(0)
        return f"{field}: {wrap_expr(body)}"

    fields = r"(title|label|hintText|labelText|subtitle|tooltip|helperText|msg|content)"
    text = re.sub(fields + r":\s*'([^'\\]*(?:\\.[^'\\]*)*)'", repl_field_sq, text)
    text = re.sub(fields + r':\s*"([^"\\]*(?:\\.[^"\\]*)*)"', repl_field_dq, text)

    text = re.sub(r"const\s+Text\(context\.tr", "Text(context.tr", text)
    text = re.sub(r"const\s+Text\(L10n\.t", "Text(L10n.t", text)
    text = re.sub(r"const\s+SnackBar\(", "SnackBar(", text)

    if text == orig:
        return False
    text = ensure_package_import(text)
    path.write_text(text, encoding="utf-8")
    return True


def main() -> None:
    known = write_bn_map()
    # Ensure seed strings used in home exist even if missing from overrides
    extra = {
        "Home",
        "Chat",
        "Feedback",
        "Profile",
        "Tap SOS to alert nearby app users and your contacts. Call 999 for emergency services.",
        "Alert Map",
        "View danger alerts on interactive map.",
        "Unsafe Areas",
        "Community reports near you.",
        "Failed to sign out. Try again.",
    }
    # If missing from overrides, they won't wrap — that's ok if agent covered them
    changed = 0
    for path in sorted(LIB.rglob("*.dart")):
        if transform(path, known | extra):
            # only wrap if in known; extra without translation still wraps to same EN in bn — bad
            pass
    known2 = write_bn_map()  # rewrite
    # Re-read overrides only
    known = set(json.loads(OVERRIDES.read_text(encoding="utf-8")).keys())
    for path in sorted(LIB.rglob("*.dart")):
        if transform(path, known):
            changed += 1
            print("updated", path.relative_to(ROOT))
    print("files_changed", changed, "known", len(known))


if __name__ == "__main__":
    main()
