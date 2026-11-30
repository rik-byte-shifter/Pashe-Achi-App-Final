"""Merge seed BN overrides, write bn_map.dart, wrap literals with context.tr / L10n.t."""
from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LIB = ROOT / "lib"
OV_PATH = ROOT / "lib" / "l10n" / "bn_overrides.json"

EXTRA = {
    "Home": "হোম",
    "Chat": "চ্যাট",
    "Feedback": "মতামত",
    "Profile": "প্রোফাইল",
    "Tap SOS to alert nearby app users and your contacts. Call 999 for emergency services.": "কাছের অ্যাপ ব্যবহারকারী ও পরিচিতদের জানাতে এসওএস ট্যাপ করুন। জরুরি সেবার জন্য ৯৯৯-এ কল করুন।",
    "Alert Map": "সতর্ক মানচিত্র",
    "View danger alerts on interactive map.": "ইন্টারঅ্যাকটিভ মানচিত্রে বিপদের সতর্কতা দেখুন।",
    "Unsafe Areas": "অনিরাপদ এলাকা",
    "Community reports near you.": "আপনার কাছের কমিউনিটি রিপোর্ট।",
    "Failed to sign out. Try again.": "সাইন আউট করা যায়নি। আবার চেষ্টা করুন।",
    "Route suggestions": "রুট পরামর্শ",
    "Compare walks using community reports.": "কমিউনিটি রিপোর্ট দিয়ে হাঁটার পথ তুলনা করুন।",
    "Safety notes": "নিরাপত্তা নোট",
    "Verified guidance stored on this phone.": "এই ফোনে সংরক্ষিত যাচাইকৃত নির্দেশনা।",
    "Women safety": "নারী নিরাপত্তা",
    "Discreet help and 999 or 109. This cannot stop an offender.": "গোপন সাহায্য এবং ৯৯৯ বা ১০৯। এটি অপরাধীকে থামাতে পারে না।",
    "Nearest help": "নিকটতম সাহায্য",
    "Police, hospital, fire station, pharmacy.": "পুলিশ, হাসপাতাল, ফায়ার স্টেশন, ফার্মেসি।",
    "Scam check": "স্ক্যাম যাচাই",
    "Check a bKash, Nagad, or job message.": "বিকাশ, নগদ বা চাকরির বার্তা যাচাই করুন।",
    "Flood, heat, air, storm and community risk tiles.": "বন্যা, গরম, বায়ু, ঝড় ও কমিউনিটি ঝুঁকির টালি।",
    "Weather & quakes": "আবহাওয়া ও ভূমিকম্প",
    "OpenWeather and USGS alerts near you.": "আপনার কাছের OpenWeather ও USGS সতর্কতা।",
    "Static Dhaka Metro notes. Not live train positions.": "স্থির ঢাকা মেট্রো নোট। লাইভ ট্রেন অবস্থান নয়।",
    "Local check-in timer. Opens SOS only if you choose.": "লোকাল চেক-ইন টাইমার। আপনি চাইলেই এসওএস খুলবে।",
    "Community Reports": "কমিউনিটি রিপোর্ট",
    "Stay updated on safety concerns.": "নিরাপত্তা বিষয়ে আপডেট থাকুন।",
    "Emergency Contacts": "জরুরি যোগাযোগ",
    "Quickly contact authorities and help centers.": "কর্তৃপক্ষ ও সাহায্য কেন্দ্রে দ্রুত যোগাযোগ।",
    "Hazards": "ঝুঁকি",
    "Metro (scheduled)": "মেট্রো (নির্ধারিত)",
    "Safe timer": "নিরাপদ টাইমার",
    "Initializing...": "শুরু হচ্ছে...",
}

SKIP = {
    "bn_map.dart",
    "l10n.dart",
    "app_localizations.dart",
    "app_localizations_en.dart",
    "app_localizations_bn.dart",
}


def dart_escape(s: str) -> str:
    return s.replace("\\", "\\\\").replace("'", "\\'").replace("\n", "\\n").replace("\r", "")


def main() -> None:
    data = json.loads(OV_PATH.read_text(encoding="utf-8"))
    data.update(EXTRA)
    OV_PATH.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    lines = [
        "// GENERATED — do not edit by hand. Source: bn_overrides.json",
        "const Map<String, String> kBnOverrides = {",
    ]
    for en, bn in sorted(data.items()):
        lines.append(f"  '{dart_escape(en)}': '{dart_escape(bn)}',")
    lines.append("};")
    lines.append("")
    (ROOT / "lib" / "l10n" / "bn_map.dart").write_text("\n".join(lines), encoding="utf-8")

    known = set(data.keys())
    changed = 0
    for path in sorted(LIB.rglob("*.dart")):
        if path.name in SKIP or path.name.startswith("app_localizations"):
            continue
        text = path.read_text(encoding="utf-8")
        orig = text
        uses_context = "context" in text

        def wrap(en: str) -> str:
            esc = dart_escape(en)
            return f"context.tr('{esc}')" if uses_context else f"L10n.t('{esc}')"

        def rts(m: re.Match) -> str:
            body = m.group(1).replace("\\'", "'")
            if "$" in body or body not in known:
                return m.group(0)
            return f"Text({wrap(body)}"

        def rtd(m: re.Match) -> str:
            body = m.group(1).replace('\\"', '"')
            if "$" in body or body not in known:
                return m.group(0)
            return f"Text({wrap(body)}"

        text = re.sub(r"Text\(\s*'([^'\\]*(?:\\.[^'\\]*)*)'", rts, text)
        text = re.sub(r'Text\(\s*"([^"\\]*(?:\\.[^"\\]*)*)"', rtd, text)

        fields = r"(title|label|hintText|labelText|subtitle|tooltip|helperText|msg)"

        def rfs(m: re.Match) -> str:
            field, body = m.group(1), m.group(2).replace("\\'", "'")
            if "$" in body or body not in known:
                return m.group(0)
            return f"{field}: {wrap(body)}"

        def rfd(m: re.Match) -> str:
            field, body = m.group(1), m.group(2).replace('\\"', '"')
            if "$" in body or body not in known:
                return m.group(0)
            return f"{field}: {wrap(body)}"

        text = re.sub(fields + r":\s*'([^'\\]*(?:\\.[^'\\]*)*)'", rfs, text)
        text = re.sub(fields + r':\s*"([^"\\]*(?:\\.[^"\\]*)*)"', rfd, text)
        text = re.sub(r"const\s+Text\(context\.tr", "Text(context.tr", text)
        text = re.sub(r"const\s+Text\(L10n\.t", "Text(L10n.t", text)
        text = re.sub(r"const\s+SnackBar\(", "SnackBar(", text)

        if text == orig:
            continue

        imp = "import 'package:pashe_achi_app_project/l10n/l10n.dart';"
        if imp not in text:
            imports = list(re.finditer(r"^import .+;$", text, re.M))
            if imports:
                last = imports[-1]
                text = text[: last.end()] + "\n" + imp + text[last.end() :]
            else:
                text = imp + "\n" + text

        path.write_text(text, encoding="utf-8")
        changed += 1
        print("updated", path.relative_to(ROOT))

    print("files_changed", changed, "strings", len(known))


if __name__ == "__main__":
    main()
