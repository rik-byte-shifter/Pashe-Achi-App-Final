import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
p = ROOT / "lib" / "l10n" / "bn_overrides.json"
d = json.loads(p.read_text(encoding="utf-8"))
d.update(
    {
        "I cannot help with that. If someone is in danger, use SOS or call 999.": "আমি এতে সাহায্য করতে পারি না। কেউ বিপদে থাকলে এসওএস ব্যবহার করুন বা ৯৯৯-এ কল করুন।",
        "I don't know from the verified notes I have. If someone is in danger, use SOS or call 999.": "যাচাইকৃত নোটে উত্তর নেই। কেউ বিপদে থাকলে এসওএস ব্যবহার করুন বা ৯৯৯-এ কল করুন।",
        "I don't know. Use SOS or call 999 if someone is in danger.": "জানি না। কেউ বিপদে থাকলে এসওএস ব্যবহার করুন বা ৯৯৯-এ কল করুন।",
        "National emergency 999": "জাতীয় জরুরি ৯৯৯",
    }
)
p.write_text(json.dumps(d, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def esc(s: str) -> str:
    return s.replace("\\", "\\\\").replace("'", "\\'").replace("\n", "\\n")


lines = [
    "// GENERATED — do not edit by hand. Source: bn_overrides.json",
    "const Map<String, String> kBnOverrides = {",
]
for en, bn in sorted(d.items()):
    lines.append(f"  '{esc(en)}': '{esc(bn)}',")
lines += ["};", ""]
(ROOT / "lib" / "l10n" / "bn_map.dart").write_text("\n".join(lines), encoding="utf-8")
print(len(d))
