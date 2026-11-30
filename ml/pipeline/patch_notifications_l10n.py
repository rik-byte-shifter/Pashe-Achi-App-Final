from pathlib import Path

p = Path(__file__).resolve().parents[2] / "lib" / "services" / "notification_service.dart"
t = p.read_text(encoding="utf-8")
t = t.replace("'Danger Alerts'", "L10n.t('Danger Alerts')")
t = t.replace(
    "channelDescription: 'Notifications for danger alerts and emergencies'",
    "channelDescription: L10n.t('Notifications for danger alerts and emergencies')",
)
t = t.replace(
    "channelDescription: 'Emergency and safety alerts'",
    "channelDescription: L10n.t('Emergency and safety alerts')",
)
t = t.replace(
    "channelDescription: 'Private reminders with hidden lock-screen text'",
    "channelDescription: L10n.t('Private reminders with hidden lock-screen text')",
)
t = t.replace("const NotificationDetails(", "NotificationDetails(")
t = t.replace("const AndroidNotificationDetails(", "AndroidNotificationDetails(")
t = t.replace("const AndroidNotificationChannel(", "AndroidNotificationChannel(")
import re

t = re.sub(r"L10n\.t\(L10n\.t\(([^)]+)\)\)", r"L10n.t(\1)", t)
p.write_text(t, encoding="utf-8")
print("patched", t.count("L10n.t('Danger Alerts')"))
