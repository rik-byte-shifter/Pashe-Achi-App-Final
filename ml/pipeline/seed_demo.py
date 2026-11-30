"""Seed demo hazard/alert data. Refuse production unless --confirm."""
import argparse, datetime as dt, hashlib, random
import firebase_admin
from firebase_admin import credentials, firestore
import pygeohash as pgh
import json, os

parser = argparse.ArgumentParser()
parser.add_argument('--confirm', action='store_true')
parser.add_argument('--project-hint', default='')
args = parser.parse_args()
if not args.confirm:
    raise SystemExit('Refusing to seed without --confirm')

firebase_admin.initialize_app(credentials.Certificate(json.loads(os.environ['FIREBASE_SA'])))
db = firestore.client()
rng = random.Random(42)
now = dt.datetime.now(dt.timezone.utc)

cities = {
    'dhaka': (23.8103, 90.4125),
    'rajshahi': (24.3745, 88.6042),
    'khulna': (22.8456, 89.5403),
    'chattogram': (22.3569, 91.7832),
}
types = [
    ('Waterlogging', 'ankle'),
    ('Waterlogging', 'knee'),
    ('Open Manhole', None),
    ('Live Wire', None),
    ('Harassment', None),
]

batch = db.batch()
ops = 0
for city, (lat0, lng0) in cities.items():
    for i in range(6):
        lat = lat0 + rng.uniform(-0.03, 0.03)
        lng = lng0 + rng.uniform(-0.03, 0.03)
        alert_type, depth = types[i % len(types)]
        doc = db.collection('danger_alerts').document(f'demo_{city}_{i}')
        payload = {
            'userId': 'demo_seed',
            'userName': 'Demo',
            'title': f'[Sample] Demo {alert_type} {city}',
            'description': 'Seeded demo alert for evaluation. Not a real incident.',
            'location': firestore.GeoPoint(lat, lng),
            'locationName': city,
            'timestamp': now - dt.timedelta(minutes=10 * i),
            'alertType': alert_type,
            'severity': 4 if alert_type == 'Live Wire' else 3,
            'isActive': True,
            'geohash': pgh.encode(lat, lng, precision=9),
            'isDemo': True,
            'demo': True,
        }
        if depth:
            payload['depth'] = depth
        batch.set(doc, payload)
        ops += 1
batch.commit()
print('seeded', ops, 'demo alerts')
