from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def fix_assistant_local() -> None:
    p = ROOT / "lib" / "services" / "ai" / "assistant_local.dart"
    t = p.read_text(encoding="utf-8")
    t = re.sub(r"title: L10n\.t\('([^']*)'\)", r"title: '\1'", t)
    if "L10n." not in t:
        t = t.replace("import 'package:pashe_achi_app_project/l10n/l10n.dart';\n", "")
    p.write_text(t, encoding="utf-8")
    print("assistant_local ok")


def fix_safe_timer() -> None:
    p = ROOT / "lib" / "services" / "safe_timer_service.dart"
    t = p.read_text(encoding="utf-8")
    t = t.replace("title: context.tr('Are you OK?'),", "title: L10n.t('Are you OK?'),")
    t = t.replace(
        "body: 'Your safe timer ended. Confirm you are OK, or open SOS.',",
        "body: L10n.t('Your safe timer ended. Mark yourself safe, or open SOS.'),",
    )
    if "import 'package:pashe_achi_app_project/l10n/l10n.dart';" not in t:
        t = "import 'package:pashe_achi_app_project/l10n/l10n.dart';\n" + t
    # dialog already uses context after declaration — rename shadow carefully
    t = t.replace(
        """    final nav = appNavigatorKey.currentState;
    final context = appNavigatorKey.currentContext;
    if (nav == null || context == null || !context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(context.tr('Are you OK?')),
        content: Text(context.tr('Your safe timer ended. Mark yourself safe, or open SOS.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(context.tr('I\\'m OK'))),
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.tr('Open SOS'))),
        ],
      ),
    );""",
        """    final nav = appNavigatorKey.currentState;
    final dialogContext = appNavigatorKey.currentContext;
    if (nav == null || dialogContext == null || !dialogContext.mounted) return;
    final ok = await showDialog<bool>(
      context: dialogContext,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(L10n.t('Are you OK?')),
        content: Text(L10n.t('Your safe timer ended. Mark yourself safe, or open SOS.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(L10n.t("I'm OK"))),
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(L10n.t('Open SOS'))),
        ],
      ),
    );""",
    )
    p.write_text(t, encoding="utf-8")
    print("safe_timer ok")


def fix_notify_contacts() -> None:
    p = ROOT / "lib" / "views" / "home" / "notify_contacts_screen.dart"
    t = p.read_text(encoding="utf-8")
    t = t.replace("context.tr('Cannot open the SMS app')", "L10n.t('Cannot open the SMS app')")
    t = t.replace("context.tr('Cannot open the dialer')", "L10n.t('Cannot open the dialer')")
    p.write_text(t, encoding="utf-8")
    print("notify_contacts ok")


def fix_notification_const() -> None:
    p = ROOT / "lib" / "services" / "notification_service.dart"
    t = p.read_text(encoding="utf-8")
    t = t.replace("const AndroidNotificationChannel channel = AndroidNotificationChannel(", "final channel = AndroidNotificationChannel(")
    t = t.replace("const AndroidNotificationChannel(", "AndroidNotificationChannel(")
    # description still plain english in first channel — localize
    t = t.replace(
        "description: 'Notifications for danger alerts and emergencies'",
        "description: L10n.t('Notifications for danger alerts and emergencies')",
    )
    p.write_text(t, encoding="utf-8")
    print("notification ok")


def strip_remaining_const() -> None:
    # Re-run strip on lingering const Keyword( ... L10n
    from strip_const_around_tr import strip_consts

    for rel in [
        "views/home/emergency_contacts_screen.dart",
        "views/home/map_screen.dart",
        "views/home/unsafe_areas_screen.dart",
        "views/profile/profile_screen.dart",
        "views/women/ride_checkin_screen.dart",
    ]:
        path = ROOT / "lib" / rel
        if not path.exists():
            continue
        orig = path.read_text(encoding="utf-8")
        new = strip_consts(orig)
        # also remove const before DropdownMenuItem / ListTile children patterns with tr on same line
        new = re.sub(r"const\s+(DropdownMenuItem<)", r"\1", new)
        if new != orig:
            path.write_text(new, encoding="utf-8")
            print("stripped", rel)


def main() -> None:
    fix_assistant_local()
    fix_safe_timer()
    fix_notify_contacts()
    fix_notification_const()
    strip_remaining_const()


if __name__ == "__main__":
    main()
