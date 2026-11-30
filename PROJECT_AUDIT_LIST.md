# Pashe Achi App – Full project audit

Summary of **errors**, **not working / placeholder** items, **issues**, and **upgrades** after a full pass through the project.

---

## 1. ERRORS (fixed in this pass)

| # | Item | Location | Status |
|---|------|----------|--------|
| 1 | **Mixin conflict** – `SingleTickerProviderStateMixin` and `TickerProviderStateMixin` both define `_tickerModeNotifier` | `lib/views/home/danger_alert_screen.dart` | **Fixed** – use only `TickerProviderStateMixin` |

---

## 2. WARNINGS (fixed in this pass)

| # | Item | Location | Status |
|---|------|----------|--------|
| 1 | Unused import `firebase_auth` | `lib/main.dart` | **Fixed** – removed |
| 2 | Unused import `cloud_firestore` | `lib/services/auth_service.dart` | **Fixed** – removed |
| 3 | Unused imports `firebase_auth`, `lottie`, `animated_text_kit` | `lib/views/home/danger_alert_screen.dart` | **Fixed** – removed |

---

## 3. NOT WORKING / PLACEHOLDER BEHAVIOUR

| # | Item | Location | What’s wrong | Suggestion |
|---|------|----------|--------------|------------|
| 1 | **Unsafe Areas** card | `lib/views/home/home_screen.dart` (~155) | `onTap` only calls `print("Unsafe Areas Clicked")` – no navigation or real action | Implement screen or action (e.g. open map with “unsafe” filter or a dedicated list). |
| 2 | **Chat attach button** | `lib/views/chat/chat_thread_screen.dart` (~198) | `onPressed: () {}` – no-op | Implement image/file attachment (e.g. pick image, upload, send as message). |
| 3 | **Report screen notification bell** | `lib/views/home/report_screen.dart` | Tap shows snackbar “Notifications” – not linked to real notifications | Wire to your notification list or in-app notifications. |

---

## 4. ISSUES (code quality / consistency)

### 4.1 Production use of `print` (avoid_print)

Many files use `print(...)` in production paths. Lint recommends avoiding that.

**Files with multiple `print` calls:**

- `lib/services/notification_service.dart` (many)
- `lib/services/auth_service.dart`
- `lib/services/user_service.dart`
- `lib/views/home/sos_screen.dart`
- `lib/services/cloudinary_storage_service.dart`
- `lib/services/app_state_service.dart`
- `lib/services/danger_alert_service.dart`
- `lib/views/home/danger_alert_screen.dart`
- `lib/views/home/map_screen.dart`
- `lib/main.dart` (background message handler)
- Others (see full `flutter analyze` output)

**Suggestion:** Use a logger (e.g. `logger` package) or at least `debugPrint` and guard with `kDebugMode` so production builds don’t log to console.

---

### 4.2 Deprecated API: `Color.withOpacity`

`Color.withOpacity(double)` is deprecated in favour of `Color.withValues(alpha: ...)`.

**Affected files (replace with `withValues(alpha: x)`):**

- `lib/views/home/danger_alert_screen.dart` (multiple)
- `lib/views/home/map_screen.dart`
- `lib/widgets/osm_map_widget.dart`
- `lib/widgets/cloudinary_status.dart`
- `lib/widgets/cloudinary_setup_checker.dart`

---

### 4.3 BuildContext across async gaps (use_build_context_synchronously)

Using `context` after `await` without checking `mounted` can cause issues if the widget is disposed.

**Affected files (add `if (!mounted) return` or use `context.mounted`):**

- `lib/views/auth/login_screen.dart` (2)
- `lib/views/auth/signup_screen.dart` (2)
- `lib/views/home/sos_screen.dart` (multiple)
- `lib/views/home/emergency_contacts_screen.dart`
- `lib/views/profile/profile_screen.dart`
- `lib/views/profile/update_profile_screen.dart` (3)
- `lib/widgets/osm_map_widget.dart`

---

### 4.4 Rethrow (use_rethrow_when_possible)

In `catch (e) { ... throw e; }`, prefer `rethrow` to preserve stack trace.

**Affected:**  
`lib/services/auth_service.dart`, `lib/services/user_service.dart`, `lib/services/danger_alert_service.dart` (multiple).

---

### 4.5 Other lint / style (info only)

- **use_key_in_widget_constructors** – Several screens (e.g. `ForgotPasswordScreen`, `LoginScreen`, `SignupScreen`, `SosScreen`) could add a `key` parameter to public widget constructors.
- **library_private_types_in_public_api** – Public APIs expose private types (e.g. `_LoginScreenState` in `createState()`); consider renaming to a public name if these are part of a public API.
- **use_super_parameters** – Many `Key? key` parameters could be `super.key`.
- **sized_box_for_whitespace** – Prefer `SizedBox` over `Container` for fixed-size spacing where applicable (e.g. `danger_alert_screen.dart`).
- **prefer_const_constructors_in_immutables** – Use `const` constructors where possible.
- **dialogTheme** – One use of deprecated `dialogBackgroundColor` (e.g. in date picker theme) can be replaced with `DialogThemeData.backgroundColor`.

---

## 5. FIRESTORE RULES

- All collections used in the app have matching rules in `firestore.rules`.
- No missing rules detected for: `users`, `users_public`, `user_presence`, `danger_alerts`, `sos_alerts`, `emergency_contacts`, `reports`, `user_notifications`, `chat_threads` and subcollection `messages`.

**Reminder:** After any rule change, run:

```bash
firebase deploy --only firestore:rules
```

---

## 6. DEPENDENCIES (pubspec.yaml)

- **SDK:** `sdk: ^3.7.0` – fine for current Flutter.
- **Packages:** Many are on recent versions. To check for upgrades:

  ```bash
  flutter pub outdated
  ```

- **Unused (or barely used) after cleanup:**  
  `lottie` and `animated_text_kit` were removed from `danger_alert_screen` imports; if they are not used anywhere else, consider removing them from `pubspec.yaml` to reduce size.

---

## 7. UPGRADES / IMPROVEMENTS

| # | Area | Suggestion |
|---|------|------------|
| 1 | **Logging** | Introduce a single logging approach (e.g. `logger`), replace `print`/`debugPrint` in services and key flows, and respect `kDebugMode` in production. |
| 2 | **Deprecations** | Replace all `withOpacity` with `withValues(alpha: ...)` in the files listed in §4.2. |
| 3 | **Async safety** | Add `if (!mounted) return` (or `context.mounted`) after every `await` before using `context` in the files listed in §4.3. |
| 4 | **Unsafe Areas** | Implement real behaviour (e.g. map filter or list of unsafe areas) and remove the `print` placeholder. |
| 5 | **Chat attachments** | Implement attach (e.g. image picker + upload + send) so the attach button is functional. |
| 6 | **Report notifications** | Connect the Report screen bell to the app’s notification list or in-app notifications. |
| 7 | **Error handling** | In catch blocks where you rethrow, use `rethrow` instead of `throw e` where appropriate. |
| 8 | **Tests** | Add unit/widget tests for critical flows (auth, report submit, alert list, chat). |

---

## 8. QUICK REFERENCE – FILE COUNTS

- **Analyzer:** 1 error (mixin conflict) – fixed; remaining are warnings and info.
- **Rough issue counts:** ~4 unused imports (3 fixed), 50+ `avoid_print`, 20+ `withOpacity`, 15+ `use_build_context_synchronously`, several `use_rethrow_when_possible`, plus style/const/super parameter suggestions.

If you tell me which area you want to tackle first (e.g. “fix all withOpacity” or “fix BuildContext in auth”), I can apply the changes file by file.
