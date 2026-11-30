# Women safety module — evaluation and ethics

This app cannot stop a determined offender. It can reduce exposure on a route, alert a trusted circle sooner, make help visible, speed up a call to 999 or 109, keep evidence on the phone, and point someone to real services. Do not write that it prevents rape.

Do not test with real survivors. Use volunteers in role-play, with supervisor and ethics approval. Record no personal data in the results.

| Component | What to measure | Result in this repository |
|---|---|---|
| Disguise / duress | Seconds from cold start to silent SOS; success over 20 trials; whether observers recognise a safety app | Not measured. Codes are stored as salted hashes. |
| Fake call / siren | Time to trigger; realism 1–5 | Not measured. Both start only while the app is open, and the siren never starts by itself. |
| Circle + live share | Push latency; location age; offline failure | Not measured. Exact location is readable only by the owner and circle members. |
| Check-in escalation | Minutes from a missed deadline to a push; 20 trials | Not measured. GitHub Actions can delay the job by many minutes. Treat it as a safety net. |
| Harassment routing | Share of routes avoiding the top-decile harassment cells; extra minutes; lit coverage | Not measured. Lighting is used only where OpenStreetMap has `lit=yes`. |
| Evidence vault | Tamper one hash and confirm the chain fails; decrypt round-trip | Chain math is covered by `test/women_safety_test.dart`. A phone an abuser can unlock remains a risk. The chain is not a promise of court admissibility. |
| Support flow | Counsellor or doctor review of the "just happened" text; find a centre in under 60 seconds | Review is still required before release. `assets/kb/occ.json` is empty until official rows are added. Call 109 to confirm a centre. |
| Scream detector | False alarms per hour; detection on staged screams | Not measured. The YAMNet file is not bundled, so detection stays off. It would always ask before SOS. |
| Whole module | SUS and a 5-point "felt prepared" scale from 15–20 volunteer women | Not run. |

## Harms designed against

- Location leaks: strangers get an approximate area. Exact location goes to the trusted circle.
- Someone checking the phone: calculator disguise, a second code, quick exit, and a hidden recents preview.
- False accusations: phone numbers, ID numbers, and "named person" wording are held. Alerts should describe places and behaviour.
- Over-reliance: 999 and 109 stay visible. The scheduled check-in job and the free language model are best-effort.

The "just happened" wording in `lib/features/support/support_flow.dart` is flagged for review by a counsellor or doctor before release. No extra phone numbers or centre addresses were added.
