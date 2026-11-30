import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
p = ROOT / "lib" / "l10n" / "bn_overrides.json"
d = json.loads(p.read_text(encoding="utf-8"))
d.update(
    {
        "Email is required": "ইমেইল প্রয়োজন",
        "Enter a valid email": "সঠিক ইমেইল দিন",
        "Password is required": "পাসওয়ার্ড প্রয়োজন",
        "Password must be at least 6 characters": "পাসওয়ার্ড কমপক্ষে ৬ অক্ষরের হতে হবে",
        "Please enter a title": "অনুগ্রহ করে একটি শিরোনাম দিন",
        "Title is too long": "শিরোনাম খুব বড়",
        "Please enter a description": "অনুগ্রহ করে বিবরণ দিন",
        "Description is too long": "বিবরণ খুব বড়",
        "Please enter a location": "অনুগ্রহ করে অবস্থান দিন",
        "Sign-in failed. Check your details and try again.": "সাইন-ইন ব্যর্থ। তথ্য পরীক্ষা করে আবার চেষ্টা করুন।",
        "That email is already registered.": "এই ইমেইল ইতিমধ্যে নিবন্ধিত।",
        "Please choose a stronger password.": "অনুগ্রহ করে আরও শক্তিশালী পাসওয়ার্ড বেছে নিন।",
        "Network error. Check your connection and try again.": "নেটওয়ার্ক ত্রুটি। সংযোগ পরীক্ষা করে আবার চেষ্টা করুন।",
        "Too many attempts. Please wait and try again.": "অনেকবার চেষ্টা হয়েছে। কিছুক্ষণ অপেক্ষা করে আবার চেষ্টা করুন।",
        "This account has been disabled.": "এই অ্যাকাউন্ট নিষ্ক্রিয় করা হয়েছে।",
        "Something went wrong. Please try again.": "কিছু ভুল হয়েছে। আবার চেষ্টা করুন।",
        "Emergency alert": "জরুরি সতর্কতা",
        "A nearby alert was reported.": "কাছাকাছি একটি সতর্কতা জানানো হয়েছে।",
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
