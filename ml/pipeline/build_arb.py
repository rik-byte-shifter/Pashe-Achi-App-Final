"""Build app_en.arb / app_bn.arb from extracted UI strings + curated BN translations."""
from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
EXTRACT = Path(__file__).with_name("ui_strings_extracted.json")
L10N = ROOT / "lib" / "l10n"

# Seed keys that already exist / are important
SEED_EN = {
    "appTitle": "Pashe Achi",
    "home": "Home",
    "chat": "Chat",
    "feedback": "Feedback",
    "profile": "Profile",
    "call999": "Call 999",
    "imSafe": "I'm safe",
    "sosSaved": "SOS saved. Nearby app users and your contacts are being notified. This app does not contact police. Call 999 for emergency services.",
    "sosQueued": "Queued. Will send when online. Notify contacts by SMS now, or call 999.",
    "hazards": "Hazards",
    "resilience": "Resilience",
    "waterlogging": "Waterlogging",
    "metro": "Metro (scheduled)",
    "safeTimer": "Safe timer",
    "language": "Language",
    "insufficientData": "Insufficient data",
    "login": "Login",
    "signUp": "Sign Up",
    "logoutFailed": "Failed to sign out. Try again.",
    "sosHint": "Tap SOS to alert nearby app users and your contacts. Call 999 for emergency services.",
    "alertMap": "Alert Map",
    "alertMapSub": "View danger alerts on interactive map.",
    "unsafeAreas": "Unsafe Areas",
    "unsafeAreasSub": "Community reports near you.",
    "routeSuggestions": "Route suggestions",
    "routeSuggestionsSub": "Compare walks using community reports.",
    "safetyNotes": "Safety notes",
    "safetyNotesSub": "Verified guidance stored on this phone.",
    "womenSafety": "Women safety",
    "womenSafetySub": "Discreet help and 999 or 109. This cannot stop an offender.",
    "nearestHelp": "Nearest help",
    "nearestHelpSub": "Police, hospital, fire station, pharmacy.",
    "scamCheck": "Scam check",
    "scamCheckSub": "Check a bKash, Nagad, or job message.",
    "hazardsSub": "Flood, heat, air, storm and community risk tiles.",
    "weatherQuakes": "Weather & quakes",
    "weatherQuakesSub": "OpenWeather and USGS alerts near you.",
    "metroSub": "Static Dhaka Metro notes. Not live train positions.",
    "safeTimerSub": "Local check-in timer. Opens SOS only if you choose.",
    "communityReports": "Community Reports",
    "communityReportsSub": "Stay updated on safety concerns.",
    "emergencyContacts": "Emergency Contacts",
    "emergencyContactsSub": "Quickly contact authorities and help centers.",
    "switchToEn": "EN",
    "switchToBn": "বাংলা",
    "cancel": "Cancel",
    "ok": "OK",
    "save": "Save",
    "send": "Send",
    "retry": "Retry",
    "errorGeneric": "Something went wrong. Please try again.",
    "loading": "Loading...",
    "initializing": "Initializing...",
    "areYouOk": "Are you OK?",
    "openSos": "Open SOS",
    "imOk": "I'm OK",
    "sosNotSent": "SOS not sent",
    "sosQueuedTitle": "SOS queued",
    "sendingSos": "Sending SOS",
    "newMessage": "New message",
    "welcomeTitle": "Stay Safe, Stay Alert",
    "welcomeBody": "Join us in making our city safer. Get instant alerts and help at your fingertips.",
    "forgotPassword": "Forgot Password?",
    "resetPassword": "Reset Password",
    "email": "Email",
    "password": "Password",
    "fullName": "Full Name",
    "confirmPassword": "Confirm Password",
    "rememberMe": "Remember me",
    "continueWithGoogle": "Continue with Google",
    "welcomeBack": "Welcome Back!",
    "loginToContinue": "Login to continue",
    "createAccount": "Create Account",
    "signUpToStart": "Sign up to get started",
    "alreadyHaveAccount": "Already have an account?",
    "dontHaveAccount": "Don't have an account?",
    "backToLogin": "Back to Login",
    "messages": "Messages",
    "search": "Search...",
    "noConversations": "No conversations yet.",
    "today": "Today",
    "block": "Block",
    "call": "Call",
    "active": "Active",
    "people": "People",
    "recents": "Recents",
    "authErrorGeneric": "Sign-in failed. Check your details and try again.",
    "passwordResetSent": "Password Reset Email Sent",
    "forgotPasswordBody": "Enter your email address and we'll send you a link to reset your password.",
}

SEED_BN = {
    "appTitle": "পাশে আছি",
    "home": "হোম",
    "chat": "চ্যাট",
    "feedback": "মতামত",
    "profile": "প্রোফাইল",
    "call999": "৯৯৯-এ কল",
    "imSafe": "আমি নিরাপদ",
    "sosSaved": "এসওএস সংরক্ষিত হয়েছে। কাছের অ্যাপ ব্যবহারকারী ও আপনার পরিচিতদের জানানো হচ্ছে। এই অ্যাপ পুলিশকে কল করে না। জরুরি সেবার জন্য ৯৯৯-এ কল করুন।",
    "sosQueued": "অফলাইনে সারিবদ্ধ। ইন্টারনেট এলে পাঠানো হবে। এখন এসএমএস দিয়ে জানান, অথবা ৯৯৯-এ কল করুন।",
    "hazards": "ঝুঁকি",
    "resilience": "সহনশীলতা",
    "waterlogging": "জলাবদ্ধতা",
    "metro": "মেট্রো (নির্ধারিত)",
    "safeTimer": "নিরাপদ টাইমার",
    "language": "ভাষা",
    "insufficientData": "পর্যাপ্ত তথ্য নেই",
    "login": "লগইন",
    "signUp": "সাইন আপ",
    "logoutFailed": "সাইন আউট করা যায়নি। আবার চেষ্টা করুন।",
    "sosHint": "কাছের অ্যাপ ব্যবহারকারী ও পরিচিতদের জানাতে এসওএস ট্যাপ করুন। জরুরি সেবার জন্য ৯৯৯-এ কল করুন।",
    "alertMap": "সতর্ক মানচিত্র",
    "alertMapSub": "ইন্টারঅ্যাকটিভ মানচিত্রে বিপদের সতর্কতা দেখুন।",
    "unsafeAreas": "অনিরাপদ এলাকা",
    "unsafeAreasSub": "আপনার কাছের কমিউনিটি রিপোর্ট।",
    "routeSuggestions": "রুট পরামর্শ",
    "routeSuggestionsSub": "কমিউনিটি রিপোর্ট দিয়ে হাঁটার পথ তুলনা করুন।",
    "safetyNotes": "নিরাপত্তা নোট",
    "safetyNotesSub": "এই ফোনে সংরক্ষিত যাচাইকৃত নির্দেশনা।",
    "womenSafety": "নারী নিরাপত্তা",
    "womenSafetySub": "গোপন সাহায্য এবং ৯৯৯ বা ১০৯। এটি অপরাধীকে থামাতে পারে না।",
    "nearestHelp": "নিকটতম সাহায্য",
    "nearestHelpSub": "পুলিশ, হাসপাতাল, ফায়ার স্টেশন, ফার্মেসি।",
    "scamCheck": "স্ক্যাম যাচাই",
    "scamCheckSub": "বিকাশ, নগদ বা চাকরির বার্তা যাচাই করুন।",
    "hazardsSub": "বন্যা, গরম, বায়ু, ঝড় ও কমিউনিটি ঝুঁকির টালি।",
    "weatherQuakes": "আবহাওয়া ও ভূমিকম্প",
    "weatherQuakesSub": "আপনার কাছের ওপেন-মেটিও ও ইউএসজিএস সতর্কতা।",
    "metroSub": "স্থির ঢাকা মেট্রো নোট। লাইভ ট্রেন অবস্থান নয়।",
    "safeTimerSub": "লোকাল চেক-ইন টাইমার। আপনি চাইলেই এসওএস খুলবে।",
    "communityReports": "কমিউনিটি রিপোর্ট",
    "communityReportsSub": "নিরাপত্তা বিষয়ে আপডেট থাকুন।",
    "emergencyContacts": "জরুরি যোগাযোগ",
    "emergencyContactsSub": "কর্তৃপক্ষ ও সাহায্য কেন্দ্রে দ্রুত যোগাযোগ।",
    "switchToEn": "EN",
    "switchToBn": "বাংলা",
    "cancel": "বাতিল",
    "ok": "ঠিক আছে",
    "save": "সংরক্ষণ",
    "send": "পাঠান",
    "retry": "আবার চেষ্টা",
    "errorGeneric": "কিছু ভুল হয়েছে। আবার চেষ্টা করুন।",
    "loading": "লোড হচ্ছে...",
    "initializing": "শুরু হচ্ছে...",
    "areYouOk": "আপনি কি ঠিক আছেন?",
    "openSos": "এসওএস খুলুন",
    "imOk": "আমি ঠিক আছি",
    "sosNotSent": "এসওএস পাঠানো হয়নি",
    "sosQueuedTitle": "এসওএস সারিতে আছে",
    "sendingSos": "এসওএস পাঠানো হচ্ছে",
    "newMessage": "নতুন বার্তা",
    "welcomeTitle": "নিরাপদ থাকুন, সতর্ক থাকুন",
    "welcomeBody": "শহরকে নিরাপদ করতে আমাদের সাথে যোগ দিন। তাৎক্ষণিক সতর্কতা ও সাহায্য আপনার হাতের মুঠোয়।",
    "forgotPassword": "পাসওয়ার্ড ভুলে গেছেন?",
    "resetPassword": "পাসওয়ার্ড রিসেট",
    "email": "ইমেইল",
    "password": "পাসওয়ার্ড",
    "fullName": "পূর্ণ নাম",
    "confirmPassword": "পাসওয়ার্ড নিশ্চিত করুন",
    "rememberMe": "মনে রাখুন",
    "continueWithGoogle": "গুগল দিয়ে চালিয়ে যান",
    "welcomeBack": "ফিরে আসার জন্য স্বাগতম!",
    "loginToContinue": "চালিয়ে যেতে লগইন করুন",
    "createAccount": "অ্যাকাউন্ট তৈরি করুন",
    "signUpToStart": "শুরু করতে সাইন আপ করুন",
    "alreadyHaveAccount": "ইতিমধ্যে অ্যাকাউন্ট আছে?",
    "dontHaveAccount": "অ্যাকাউন্ট নেই?",
    "backToLogin": "লগইনে ফিরুন",
    "messages": "বার্তা",
    "search": "খুঁজুন...",
    "noConversations": "এখনও কোনো কথোপকথন নেই।",
    "today": "আজ",
    "block": "ব্লক",
    "call": "কল",
    "active": "সক্রিয়",
    "people": "মানুষ",
    "recents": "সাম্প্রতিক",
    "authErrorGeneric": "সাইন-ইন ব্যর্থ। তথ্য পরীক্ষা করে আবার চেষ্টা করুন।",
    "passwordResetSent": "পাসওয়ার্ড রিসেট ইমেইল পাঠানো হয়েছে",
    "forgotPasswordBody": "আপনার ইমেইল ঠিকানা দিন, আমরা পাসওয়ার্ড রিসেট লিংক পাঠাব।",
}


def key_for(text: str, used: set[str]) -> str:
    base = re.sub(r"[^a-zA-Z0-9]+", " ", text).strip()
    parts = base.split()
    if not parts:
        parts = ["msg"]
    key = parts[0].lower() + "".join(p.capitalize() for p in parts[1:40])
    key = re.sub(r"^[0-9]", "n", key)[:60] or "msg"
    if not key[0].isalpha():
        key = "s" + key
    orig = key
    i = 2
    while key in used:
        key = f"{orig}{i}"
        i += 1
    used.add(key)
    return key


def translate_heuristic(en: str) -> str:
    """Fallback BN: keep digits/symbols; mark remaining with careful common replacements."""
    # Prefer curated phrase map for common fragments
    phrases = {
        "Failed": "ব্যর্থ",
        "Error": "ত্রুটি",
        "Please": "অনুগ্রহ করে",
        "Try again": "আবার চেষ্টা করুন",
        "Loading": "লোড হচ্ছে",
        "Save": "সংরক্ষণ",
        "Cancel": "বাতিল",
        "Delete": "মুছুন",
        "Send": "পাঠান",
        "Share": "শেয়ার",
        "Settings": "সেটিংস",
        "Notifications": "নোটিফিকেশন",
        "Location": "অবস্থান",
        "Camera": "ক্যামেরা",
        "Gallery": "গ্যালারি",
        "Submit": "জমা দিন",
        "Continue": "চালিয়ে যান",
        "Next": "পরবর্তী",
        "Back": "পিছনে",
        "Close": "বন্ধ",
        "Yes": "হ্যাঁ",
        "No": "না",
        "SOS": "এসওএস",
        "Alert": "সতর্কতা",
        "Danger": "বিপদ",
        "Safe": "নিরাপদ",
        "Map": "মানচিত্র",
        "Route": "রুট",
        "Police": "পুলিশ",
        "Hospital": "হাসপাতাল",
        "Pharmacy": "ফার্মেসি",
        "Fire": "অগ্নি",
        "Help": "সাহায্য",
        "Contact": "যোগাযোগ",
        "Message": "বার্তা",
        "Photo": "ছবি",
        "Report": "রিপোর্ট",
        "Community": "কমিউনিটি",
        "Women": "নারী",
        "Safety": "নিরাপত্তা",
        "Timer": "টাইমার",
        "Check-in": "চেক-ইন",
        "Offline": "অফলাইন",
        "Online": "অনলাইন",
        "Permission": "অনুমতি",
        "Required": "প্রয়োজন",
    }
    out = en
    # Longer phrases first
    for eng, bn in sorted(phrases.items(), key=lambda x: -len(x[0])):
        out = re.sub(re.escape(eng), bn, out, flags=re.IGNORECASE)
    return out


def main() -> None:
    data = json.loads(EXTRACT.read_text(encoding="utf-8"))
    strings: dict[str, str] = data["strings"]

    en: dict[str, str] = dict(SEED_EN)
    bn: dict[str, str] = dict(SEED_BN)
    used = set(en.keys())
    reverse: dict[str, str] = {v: k for k, v in SEED_EN.items()}

    meta_en = {"@@locale": "en"}
    meta_bn = {"@@locale": "bn"}

    for text, _src in strings.items():
        if "$" in text or "${" in text:
            continue
        if "\\" in text and "n" in text and text.count("\\n") and len(text) > 80:
            # keep simple; skip heavy escaped multiline setup copy for now
            pass
        if text in reverse:
            continue
        # skip if already a seed value
        if text in SEED_EN.values():
            continue
        key = key_for(text, used)
        en[key] = text
        bn[key] = translate_heuristic(text)
        reverse[text] = key

    # Write ARBs
    arb_en = {**meta_en, **en}
    arb_bn = {**meta_bn, **bn}
    L10N.mkdir(parents=True, exist_ok=True)
    (L10N / "app_en.arb").write_text(json.dumps(arb_en, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    (L10N / "app_bn.arb").write_text(json.dumps(arb_bn, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    # Reverse map for codemod
    (L10N / "string_key_map.json").write_text(
        json.dumps(reverse, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    print(f"EN keys={len(en)} BN keys={len(bn)} map={len(reverse)}")


if __name__ == "__main__":
    main()
