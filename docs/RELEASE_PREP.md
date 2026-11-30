# Release hardening prep (waiting for confirmation)

Do **not** apply without an explicit go-ahead:

1. Change `applicationId` away from `com.example.*`
2. Add release `signingConfig` via gitignored `key.properties`
3. Enable minify/R8 with keep rules for TFLite / ML Kit / Firebase
4. Bump `versionName` / `versionCode`
5. Play Data safety text draft (location, contacts, photos, diagnostics)
6. Foreground-service justification text if stealth FGS ships

Already done / ready:

- Honest SOS states and offline queue
- Rules hardening for reports / notifications / depth / sos_shares
- Hazard + push pipelines without Blaze
- Debug key still used for local release builds until signing is approved
