# Privacy

On-device helpers are opt-in. With them off, Pashe Achi behaves as it does today.

What stays on the phone:

- Shake detection for stealth SOS
- Keyword classification of alert text
- The safety-note answers

What is not collected for these helpers:

- Microphone audio
- Camera frames beyond the photo the person chooses to upload
- Face recognition
- Gender, age range, or occupation as a risk input

Alert photos are re-encoded before upload, which drops camera metadata such as GPS.

Blocking a person writes only your user id and their user id under `blocks`. You can delete that document from the app data you own.

Cloud Functions and paid AI APIs are not used while the project stays on the Spark plan.
