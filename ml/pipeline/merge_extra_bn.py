import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
p = ROOT / "lib" / "l10n" / "bn_overrides.json"
d = json.loads(p.read_text(encoding="utf-8"))
extra = {
    "Discreet SOS": "গোপন এসওএস",
    "Opens the SOS screen. You still confirm.": "এসওএস স্ক্রিন খোলে। আপনাকে এখনও নিশ্চিত করতে হবে।",
    "Fake call": "নকল কল",
    "Leave a situation while the app is open": "অ্যাপ খোলা অবস্থায় পরিস্থিতি ছেড়ে যান",
    "Share my trip": "আমার যাত্রা শেয়ার",
    "Live location to trusted people": "বিশ্বস্ত মানুষের কাছে লাইভ অবস্থান",
    "Check-in timer": "চেক-ইন টাইমার",
    "Alert if I do not arrive": "আমি না পৌঁছালে সতর্ক করুন",
    "Safer route": "নিরাপদতর রুট",
    "Fewer harassment reports, where lighting is mapped": "যেখানে আলো ম্যাপ করা আছে, কম হয়রানির রিপোর্ট",
    "Evidence vault": "প্রমাণ ভল্ট",
    "Private, encrypted, tamper-evident": "ব্যক্তিগত, এনক্রিপ্টেড, পরিবর্তন-সনাক্তযোগ্য",
    "I need support": "আমার সহায়তা দরকার",
    "Calm, step-by-step help": "শান্ত, ধাপে ধাপে সাহায্য",
    "Trusted circle": "বিশ্বস্ত বৃত্ত",
    "Invite with a QR code. No phone numbers": "কিউআর কোড দিয়ে আমন্ত্রণ। ফোন নম্বর নেই",
    "Siren": "সাইরেন",
    "Only when you tap": "শুধু আপনি ট্যাপ করলে",
    "Ride check-in": "রাইড চেক-ইন",
    "CNG, rickshaw, or ride-share": "সিএনজি, রিকশা বা রাইড-শেয়ার",
    "Online threats": "অনলাইন হুমকি",
    "Keep the messages. Do not pay": "বার্তা রাখুন। টাকা দেবেন না",
    "Calculator lock": "ক্যালকুলেটর লক",
    "A second code sends a silent SOS": "দ্বিতীয় কোড নীরব এসওএস পাঠায়",
    "Scream detection": "চিৎকার সনাক্তকরণ",
    "Opt-in. It asks before sending SOS": "ঐচ্ছিক। এসওএস পাঠানোর আগে জিজ্ঞাসা করে",
    "Women Safety": "নারী নিরাপত্তা",
    "This app cannot stop a determined offender. It can alert people you trust, help you leave a situation, keep notes on this phone, and point you to 999 and 109.": "এই অ্যাপ দৃঢ়প্রতিজ্ঞ অপরাধীকে থামাতে পারে না। এটি আপনার বিশ্বস্ত মানুষকে সতর্ক করতে, পরিস্থিতি ছাড়তে, এই ফোনে নোট রাখতে এবং ৯৯৯ ও ১০৯-এর দিকে নির্দেশ দিতে পারে।",
    "Danger Alerts": "বিপদ সতর্কতা",
    "Notifications for danger alerts and emergencies": "বিপদ সতর্কতা ও জরুরি অবস্থার নোটিফিকেশন",
    "Emergency and safety alerts": "জরুরি ও নিরাপত্তা সতর্কতা",
    "Private reminders with hidden lock-screen text": "লক-স্ক্রিনে লুকানো টেক্সটসহ ব্যক্তিগত রিমাইন্ডার",
}
d.update(extra)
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
