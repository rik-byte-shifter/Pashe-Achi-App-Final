"""Trust, duplicate clusters, expiry, and risk cells. Requires FIREBASE_SA."""
import os, json, math, datetime as dt, collections, re, hashlib
from zoneinfo import ZoneInfo
import firebase_admin
from firebase_admin import credentials, firestore
import pygeohash as pgh

firebase_admin.initialize_app(credentials.Certificate(json.loads(os.environ['FIREBASE_SA'])))
db = firestore.client()
NOW = dt.datetime.now(dt.timezone.utc)
DHAKA = ZoneInfo('Asia/Dhaka')
SEV_W = [0, 1, 2, 4, 7, 10]
HALF_LIFE_D, SIGMA_KM = 30.0, 0.5
DEDUPE_KM, DEDUPE_MIN = 0.4, 180
LAT_STEP, LON_STEP = 0.0055, 0.011
TTL_H = {
    'Traffic Accident': 3,
    'Suspicious Activity': 12,
    'Fire': 6,
    'Waterlogging': 6,
    'Open Manhole': 48,
    'Fallen Tree or Pole': 24,
    'Live Wire': 12,
    'Road Blocked': 12,
}
LOOKBACK_DAYS = 45  # Cap reads for Spark quota.

def hav(a, b, c, d):
    radius = 6371.0
    p1, p2 = math.radians(a), math.radians(c)
    dp, dl = p2 - p1, math.radians(d - b)
    h = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * radius * math.asin(math.sqrt(h))

def toks(text):
    return {token for token in re.split(r'[^\w]+', text.lower()) if len(token) > 2}

def jacc(left, right):
    a, b = toks(left), toks(right)
    return len(a & b) / len(a | b) if a | b else 0.0

def similarity(left, right):
    if left['alertType'] == 'Emergency SOS':
        return 0.0
    km = hav(left['lat'], left['lng'], right['lat'], right['lng'])
    mins = abs((left['ts'] - right['ts']).total_seconds()) / 60
    return (0.45 * max(0, 1 - km / DEDUPE_KM)
            + (0.25 if left['alertType'] == right['alertType'] else 0)
            + 0.20 * jacc(left['text'], right['text'])
            + 0.10 * max(0, 1 - mins / DEDUPE_MIN))

def stable_cluster_id(members):
    earliest = min(members, key=lambda item: (item['ts'], item['id']))
    return 'c_' + hashlib.sha1(earliest['id'].encode('utf-8')).hexdigest()[:12]

# One collection-group pass instead of N+1 subcollection reads.
votes_by_alert = collections.defaultdict(collections.Counter)
for vote in db.collection_group('votes').stream():
    parent = vote.reference.parent.parent
    if parent is None or parent.parent.id != 'danger_alerts':
        continue
    choice = (vote.to_dict() or {}).get('choice')
    if choice:
        votes_by_alert[parent.id][choice] += 1

alerts = []
for doc in db.collection('danger_alerts').where('timestamp', '>=', NOW - dt.timedelta(days=LOOKBACK_DAYS)).stream():
    data = doc.to_dict() or {}
    point = data.get('location')
    if point is None or data.get('timestamp') is None:
        continue
    votes = votes_by_alert.get(doc.id, collections.Counter())
    uid = data.get('userId')
    if uid == 'anon':
        owner = doc.reference.collection('private').document('owner').get()
        if owner.exists:
            uid = (owner.to_dict() or {}).get('ownerUid') or uid
    alerts.append(dict(
        id=doc.id, ref=doc.reference, uid=uid, alertType=data.get('alertType', 'Other'),
        sev=int(data.get('severity', 1)), lat=point.latitude, lng=point.longitude, ts=data['timestamp'],
        text=f"{data.get('title', '')} {data.get('description', '')}", active=data.get('isActive', True),
        depth=data.get('depth'),
        conf=votes['confirm'], deny=votes['deny'], resolved=votes['resolved']))
alerts.sort(key=lambda item: item['ts'])

cluster_of, clusters = {}, []
for alert in alerts:
    best, best_score = None, 0.55
    for index, members in enumerate(clusters):
        score = max(similarity(alert, member) for member in members[-5:])
        if score >= best_score:
            best, best_score = index, score
    if best is None:
        clusters.append([alert])
        cluster_of[alert['id']] = len(clusters) - 1
    else:
        clusters[best].append(alert)
        cluster_of[alert['id']] = best

cluster_ids = {index: stable_cluster_id(members) for index, members in enumerate(clusters)}

by_user = collections.defaultdict(list)
for alert in alerts:
    by_user[alert['uid']].append(alert)
trust = {}
for uid, items in by_user.items():
    count = len(items)
    confirmed = sum(1 for item in items if item['conf'] >= 2 or len({member['uid'] for member in clusters[cluster_of[item['id']]]}) >= 2)
    disputed = sum(1 for item in items if item['deny'] >= 3 and item['deny'] > item['conf'])
    age = min((NOW - items[0]['ts']).days, 90) / 90
    score = 0.45 + 0.15 * age + 0.35 * (confirmed / count) - 0.40 * (disputed / count)
    trust[uid] = max(0.0, min(1.0, score))
    db.collection('trust_profiles').document(uid).set({
        'score': round(trust[uid], 3), 'n': count, 'confirmed': confirmed, 'disputed': disputed,
        'updatedAt': firestore.SERVER_TIMESTAMP})

batch, ops = db.batch(), 0
for alert in alerts:
    members = clusters[cluster_of[alert['id']]]
    is_dup = alert['id'] != members[0]['id'] and alert['alertType'] != 'Emergency SOS'
    update = {
        'clusterId': cluster_ids[cluster_of[alert['id']]], 'isDuplicate': is_dup,
        'confirmCount': alert['conf'], 'denyCount': alert['deny'],
        'trust': round(trust.get(alert['uid'], 0.5), 3),
        'verified': alert['conf'] >= 2 or len({member['uid'] for member in members}) >= 2,
    }
    if alert['resolved'] >= 2:
        update['isActive'] = False
        update['outcome'] = 'resolved'
    ttl = TTL_H.get(alert['alertType'], 48)
    if alert['active'] and (NOW - alert['ts']).total_seconds() > ttl * 3600 and alert['alertType'] != 'Emergency SOS':
        update['isActive'] = False
    batch.update(alert['ref'], update)
    ops += 1
    if ops == 400:
        batch.commit()
        batch, ops = db.batch(), 0
if ops:
    batch.commit()

cells = collections.defaultdict(lambda: {'score': 0.0, 'w': 0.0, 'types': collections.Counter(), 'hourly': [0.0] * 24, 'h': 0.0, 'hhourly': [0.0] * 24})
flood_cells = collections.defaultdict(float)
daily_used = collections.Counter()
for alert in alerts:
    disputed = alert['deny'] >= 3 and alert['deny'] > alert['conf']
    is_dup = alert['id'] != clusters[cluster_of[alert['id']]][0]['id']
    if disputed or is_dup:
        continue
    if (NOW - alert['ts']).total_seconds() < 86400:
        daily_used[alert['uid']] += 1
        if daily_used[alert['uid']] > 8:
            continue
    age_days = (NOW - alert['ts']).total_seconds() / 86400
    is_h = alert['alertType'] in ('Harassment', 'Stalking / Being followed')
    contrib = SEV_W[min(max(alert['sev'], 1), 5)] * max(0.5, trust.get(alert['uid'], 0.5)) * math.exp(-age_days / HALF_LIFE_D)
    hour = alert['ts'].astimezone(DHAKA).hour
    nearby = {pgh.encode(alert['lat'] + dy * LAT_STEP, alert['lng'] + dx * LON_STEP, 6)
              for dy in (-1, 0, 1) for dx in (-1, 0, 1)}
    for cell in nearby:
        clat, clng = pgh.decode(cell)
        weight = math.exp(-(hav(alert['lat'], alert['lng'], float(clat), float(clng)) ** 2) / (2 * SIGMA_KM ** 2))
        if weight < 0.05:
            continue
        bucket = cells[cell]
        bucket['score'] += contrib * weight
        bucket['w'] += weight
        bucket['types'][alert['alertType']] += contrib * weight
        bucket['hourly'][hour] += contrib * weight
        if is_h:
            bucket['h'] += contrib * weight
            bucket['hhourly'][hour] += contrib * weight
    if alert['alertType'] == 'Waterlogging' and alert.get('depth') in ('knee', 'waist', 'impassable'):
        # 2 h half-life flood layer at geohash7
        age_h = (NOW - alert['ts']).total_seconds() / 3600
        flood_cells[pgh.encode(alert['lat'], alert['lng'], 7)] += math.exp(-age_h / 2) * (2 if alert['depth'] == 'impassable' else 1)

def band(score, weight):
    if weight < 3:
        return 'unknown'
    return 'few' if score < 8 else 'moderate' if score < 24 else 'high'

existing = {doc.id for doc in db.collection('risk_cells').stream()}
batch, ops, written = db.batch(), 0, set()
for cell, bucket in cells.items():
    hourly = bucket['hourly']
    smooth = [(hourly[i - 1] * .25 + hourly[i] * .5 + hourly[(i + 1) % 24] * .25) for i in range(24)]
    total = sum(smooth) or 1.0
    hourly_h = bucket['hhourly']
    smooth_h = [(hourly_h[i - 1] * .25 + hourly_h[i] * .5 + hourly_h[(i + 1) % 24] * .25) for i in range(24)]
    total_h = sum(smooth_h) or 1.0
    payload = {
        'score': round(bucket['score'], 2), 'weighted': round(bucket['w'], 2), 'band': band(bucket['score'], bucket['w']),
        'dominantType': bucket['types'].most_common(1)[0][0],
        'hourly': [round(value / total, 4) for value in smooth],
        'hScore': round(bucket['h'], 2),
        'hHourly': [round(value / total_h, 4) for value in smooth_h],
        'updatedAt': firestore.SERVER_TIMESTAMP}
    batch.set(db.collection('risk_cells').document(cell), payload)
    written.add(cell)
    ops += 1
    if ops == 400:
        batch.commit()
        batch, ops = db.batch(), 0
for stale in existing - written:
    batch.delete(db.collection('risk_cells').document(stale))
    ops += 1
    if ops == 400:
        batch.commit()
        batch, ops = db.batch(), 0
if ops:
    batch.commit()

batch, ops = db.batch(), 0
existing_flood = {doc.id for doc in db.collection('flood_cells').stream()}
written_flood = set()
for cell, score in flood_cells.items():
    batch.set(db.collection('flood_cells').document(cell), {
        'score': round(score, 3),
        'updatedAt': firestore.SERVER_TIMESTAMP,
    })
    written_flood.add(cell)
    ops += 1
    if ops == 400:
        batch.commit()
        batch, ops = db.batch(), 0
for stale in existing_flood - written_flood:
    batch.delete(db.collection('flood_cells').document(stale))
    ops += 1
if ops:
    batch.commit()
print(f'alerts={len(alerts)} cells={len(written)} flood_cells={len(written_flood)} stale_removed={len(existing - written)}')
