"""Escalate missed check-ins. GitHub Actions can delay this by minutes. It is a safety net, not a guarantee."""
import os, json, datetime as dt
import firebase_admin
from firebase_admin import credentials, firestore, messaging

firebase_admin.initialize_app(credentials.Certificate(json.loads(os.environ['FIREBASE_SA'])))
db = firestore.client()
now = dt.datetime.now(dt.timezone.utc)

query = (db.collection('checkins').where('active', '==', True).where('escalated', '==', False)
         .where('deadline', '<=', now))
for doc in query.stream():
    data = doc.to_dict()
    owner = data['ownerUid']
    tokens = []
    for link in db.collection('circle_links').where('ownerUid', '==', owner).stream():
        user = db.collection('users').document(link.to_dict()['memberUid']).get().to_dict() or {}
        if user.get('fcmToken'):
            tokens.append(user['fcmToken'])
    if tokens:
        messaging.send_each_for_multicast(messaging.MulticastMessage(
            tokens=tokens,
            notification=messaging.Notification(
                title='Check on a friend',
                body=f"{data.get('ownerName', 'Someone in your circle')} has not confirmed arrival. Tap to see the last location."),
            data={'type': 'checkin_overdue', 'ownerUid': owner, 'liveShareId': data.get('liveShareId') or ''},
            android=messaging.AndroidConfig(priority='high')))
    doc.reference.update({'escalated': True, 'escalatedAt': firestore.SERVER_TIMESTAMP})
    print('escalated', doc.id, 'to', len(tokens))
