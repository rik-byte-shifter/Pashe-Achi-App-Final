import { Firestore, GeoPoint } from 'firebase-admin/firestore';

import { encodeGeohash } from '../geo';

async function fill(db: Firestore, collection: string, precision: number): Promise<number> {
  const snapshot = await db.collection(collection).get();
  let updated = 0;
  for (const doc of snapshot.docs) {
    if (typeof doc.get('geohash') === 'string' && String(doc.get('geohash')).length >= precision) {
      continue;
    }
    const location = doc.get('location') ?? doc.get('lastKnownLocation');
    if (!(location instanceof GeoPoint)) continue;
    await doc.ref.set(
      { geohash: encodeGeohash(location.latitude, location.longitude, precision) },
      { merge: true },
    );
    updated += 1;
  }
  return updated;
}

export async function backfillGeohashes(db: Firestore): Promise<number> {
  const alerts = await fill(db, 'danger_alerts', 9);
  const sos = await fill(db, 'sos_alerts', 9);
  const presence = await fill(db, 'user_presence', 6);
  return alerts + sos + presence;
}
