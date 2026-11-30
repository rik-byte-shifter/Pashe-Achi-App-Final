# Pashe Achi 2.0 — Authentication API Documentation

Base prefix: `/api/v1/auth`

## Security Model
- **Password Hashing**: Argon2id (`time_cost=3`, `memory_cost=65536`, `parallelism=4`).
- **Access Tokens**: Short-lived HS256 JWT (15 min default) containing `sub`, `sid`, `roles`, `iss`, `aud`, `exp`, `iat`, `jti`.
- **Refresh Tokens**: 48-byte URL-safe opaque token stored as a SHA-256 hash in `user_sessions`. Rotated on every `/refresh` call; replaying a rotated token revokes the entire `token_family_id`.
- **Browser Support**: Sending header `X-Client-Type: browser` sets `HttpOnly`, `Secure`, `SameSite` cookies (`pashe_access_token`, `pashe_refresh_token`) in addition to the JSON payload.
- **Mobile Storage**: Flutter stores tokens in `flutter_secure_storage` (never `SharedPreferences`).

---

## Endpoints

### 1. Register (`POST /api/v1/auth/register`)
**Request:**
```json
{
  "email": "raisa@example.com",
  "password": "StrongPassword123",
  "display_name": "Raisa",
  "preferred_language": "bn",
  "device": {
    "device_fingerprint": "pixel-7-abc123",
    "platform": "android",
    "app_version": "2.0.0"
  }
}
```
**Response (`201 Created`):**
```json
{
  "access_token": "<jwt>",
  "refresh_token": "<opaque-token>",
  "token_type": "bearer",
  "expires_in": 900,
  "session_id": "3f9a...-...",
  "user": {
    "id": "a12b...-...",
    "email": "raisa@example.com",
    "display_name": "Raisa",
    "preferred_language": "bn",
    "email_verified": false,
    "roles": ["user"],
    "created_at": "2026-11-27T09:00:00Z"
  }
}
```

### 2. Login (`POST /api/v1/auth/login`) — Rate-limited
**Request:**
```json
{
  "email": "raisa@example.com",
  "password": "StrongPassword123",
  "device": {
    "device_fingerprint": "pixel-7-abc123",
    "platform": "android"
  }
}
```
**Response (`200 OK`):** Same `AuthTokenResponse` shape as `/register`.

### 3. Google Sign-In (`POST /api/v1/auth/google`) — Rate-limited
Verifies Google ID token signature (Google JWKS), `aud == GOOGLE_CLIENT_ID`, `iss`, `exp`, and `email_verified == true`.
**Request:**
```json
{
  "id_token": "<google-id-token>",
  "device": { "device_fingerprint": "pixel-7-abc123", "platform": "android" }
}
```

### 4. Refresh Token (`POST /api/v1/auth/refresh`)
**Request:**
```json
{ "refresh_token": "<opaque-token>" }
```
**Response (`200 OK`):** Rotated `AuthTokenResponse`.

### 5. Logout Current Device (`POST /api/v1/auth/logout`)
Requires `Authorization: Bearer <access_token>`.
**Response (`200 OK`):** `{ "message": "Logged out of current session" }`

### 6. Logout All Devices (`POST /api/v1/auth/logout-all`)
Requires `Authorization: Bearer <access_token>`.
**Response (`200 OK`):** `{ "message": "Revoked 2 active session(s)" }`

### 7. List & Revoke Individual Sessions
- `GET /api/v1/auth/sessions` → returns list of user sessions (`id`, `device_id`, `expires_at`, `revoked_at`, `created_at`).
- `DELETE /api/v1/auth/sessions/{session_id}` → revokes a specific device session.

### 8. Current User (`GET /api/v1/auth/me`)
Requires `Authorization: Bearer <access_token>`. Returns `UserProfileResponse`.

### 9. Change Password (`POST /api/v1/auth/change-password`)
Requires `Authorization: Bearer <access_token>`. Revokes all active sessions after update.
**Request:**
```json
{ "current_password": "StrongPassword123", "new_password": "NewStrongPassword456" }
```

### 10. Password Recovery & Email Verification
- `POST /api/v1/auth/forgot-password` `{ "email": "..." }` → Always returns generic `200` (prevents account enumeration).
- `POST /api/v1/auth/reset-password` `{ "token": "...", "new_password": "..." }` → Resets password and revokes all sessions.
- `POST /api/v1/auth/verify-email` `{ "token": "..." }` → Marks `email_verified = true`.
- `POST /api/v1/auth/resend-verification` `{ "email": "..." }` → Generic `200`.

### 11. RBAC Protected Admin Routes
- `GET /api/v1/admin/ping` (`require_admin`)
- `GET /api/v1/admin/moderation/ping` (`require_moderator`)
