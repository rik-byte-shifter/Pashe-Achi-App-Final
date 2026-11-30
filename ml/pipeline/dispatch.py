"""Closed-app FCM fanout for SOS and high-severity alerts. Best-effort; cron can lag 5-15 minutes."""
import os, json, datetime as dt
import firebase_admin
from firebase_admin import credentials, firestore, messaging
import pygeohash as pgh

firebase_admin.initialize_app(credentials.Certificate(json.loads(os.environ['FIREBASE_SA'])))
db = firestore.client()
now = dt.datetime.now(dt.timezone.utc)
cursor_ref = db.collection('hazard_state').document('dispatch')
cursor = cursor_ref.get().to_dict() or {}
since = cursor.get('lastAt') or (now - dt.timedelta(minutes=30))
sent = set(cursor.get('sentAlertIds') or [])

def neighbors(hash5):
    # coarse fanout: the cell plus a small offset set
    lat, lng = pgh.decode(hash5)
    out = {hash5}
    for dlat in (-0.05, 0, 0.05):
        for dlng in (-0.05, 0, 0.05):
            out.add(pgh.encode(lat + dlat, lng + dlng, precision=5))
    return out

def push_topics(topics, title, body, data):
    for topic in topics:
        messaging.send(messaging.Message(
            topic=topic,
            notification=messaging.Notification(title=title, body=body),
            data={k: str(v) for k, v in data.items()},
            android=messaging.AndroidConfig(priority='high'),
        ))

new_sent = list(sent)[-200:]
for collection in ('sos_alerts', 'danger_alerts'):
    query = db.collection(collection).where('timestamp', '>', since).stream()
    for doc in query:
        if doc.id in sent:
            continue
        data = doc.to_dict() or {}
        point = data.get('location')
        if point is None:
            continue
        severity = int(data.get('severity', 5 if collection == 'sos_alerts' else 1))
        alert_type = data.get('alertType') or ('Emergency SOS' if collection == 'sos_alerts' else 'Other')
        if collection != 'sos_alerts' and severity < 4:
            continue
        if collection != 'sos_alerts' and data.get('trust') is not None and data.get('trust', 0) < 0.5 and not data.get('verified'):
            continue
        hash5 = pgh.encode(point.latitude, point.longitude, precision=5)
        topics = [f'gh5_{cell}' for cell in neighbors(hash5)]
        title = 'Emergency nearby' if collection == 'sos_alerts' else 'High-severity alert nearby'
        body = 'Open Pashe Achi for details. Call 999 if someone is in danger.'
        push_topics(topics, title, body, {
            'type': 'emergency_alert',
            'alertId': doc.id,
            'lat': point.latitude,
            'lng': point.longitude,
            'titleBn': 'কাছাকাছি জরুরি সতর্কতা',
            'bodyBn': 'বিস্তারিত দেখতে অ্যাপ খুলুন। বিপদে ৯৯৯-এ কল করুন।',
        })
        new_sent.append(doc.id)
        print('pushed', collection, doc.id, 'topics', len(topics))

cursor_ref.set({'lastAt': now, 'sentAlertIds': new_sent[-300:], 'updatedAt': firestore.SERVER_TIMESTAMP})
