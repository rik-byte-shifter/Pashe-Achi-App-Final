# Security checklist

| Check | Result |
|---|---|
| Firestore rules deployed for the free plan | Pass. Clients can create notifications only as the signed-in sender, for someone else. |
| Votes and blocks | Pass in `firestore.rules`. One vote create per user. Block list is owner-only. |
| App Check | Initialized. Not enforced, so current installs keep working. |
| Maps key | Restricted key in `local.properties`, not in the manifest source. |
| Signed Cloudinary uploads | Not deployed. Unsigned preset remains the upload path. |
| API keys in the client | No LLM key is in the app. |
| Rate limits | Local helpers do not call a paid API. |
| applicationId | Still `com.example.pashe_achi_app_project`. Not changed. |
