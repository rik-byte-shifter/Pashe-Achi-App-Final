import { FieldValue, Firestore, GeoPoint } from 'firebase-admin/firestore';
import { getMessaging } from 'firebase-admin/messaging';

import { coverPrefixes, haversineKm, phoneHash, successor } from './geo';

export interface FanoutRequest {
  db: Firestore;
  senderId: string;
  alertId: string;
  title: string;
  body: string;
  latitude: number;
  longitude: number;
  radiusKm: number;
}

export async function readAlertRadiusKm(db: Firestore): Promise<number> {
  const doc = await db.doc('app_config/ai').get();
  const value = Number(doc.get('alertRadiusKm'));
  if (!Number.isFinite(value) || value <= 0) return 5;
  return value;
}

export async function fanOutNearby(request: FanoutRequest): Promise<number> {
  const prefixes = coverPrefixes(request.latitude, request.longitude, request.radiusKm);
  const recipientIds = new Set<string>();

  for (const prefix of prefixes) {
    const snapshot = await request.db
      .collection('user_presence')
      .where('isOnline', '==', true)
      .orderBy('geohash')
      .startAt(prefix)
      .endBefore(successor(prefix))
      .get();
    snapshot.docs.forEach((doc) => {
      if (doc.id !== request.senderId) recipientIds.add(doc.id);
    });
  }

  let sent = 0;
  for (const uid of recipientIds) {
    const user = await request.db.collection('users').doc(uid).get();
    const location = user.get('lastKnownLocation') as GeoPoint | undefined;
    if (location) {
      const km = haversineKm(
        request.latitude,
        request.longitude,
        location.latitude,
        location.longitude,
      );
      if (km > request.radiusKm) continue;
    }
    const token = user.get('fcmToken');
    await request.db
      .collection('user_notifications')
      .doc(uid)
      .collection('items')
      .doc(`emergency_alert:${request.alertId}`)
      .set({
        targetUserId: uid,
        senderUserId: request.senderId,
        title: request.title,
        body: request.body,
        data: {
          type: 'emergency_alert',
          alertId: request.alertId,
          latitude: String(request.latitude),
          longitude: String(request.longitude),
          title: request.title,
          body: request.body,
        },
        createdAt: FieldValue.serverTimestamp(),
        seen: false,
      });
    if (typeof token === 'string' && token.length > 0) {
      try {
        await getMessaging().send({
          token,
          notification: { title: request.title, body: request.body },
          data: {
            type: 'emergency_alert',
            alertId: request.alertId,
            latitude: String(request.latitude),
            longitude: String(request.longitude),
            title: request.title,
            body: request.body,
          },
          android: {
            priority: 'high',
            notification: { channelId: 'danger_alerts_channel' },
          },
        });
      } catch (error) {
        console.error('FCM send failed', uid, error);
      }
    }
    sent += 1;
  }
  return sent;
}

export async function linkEmergencyContacts(db: Firestore, ownerId: string): Promise<string[]> {
  const contacts = await db.collection('emergency_contacts').where('userId', '==', ownerId).get();
  const linked: string[] = [];
  for (const contact of contacts.docs) {
    const hash = phoneHash(String(contact.get('phoneNumber') ?? ''));
    if (!hash) continue;
    const matches = await db.collection('users_public').where('phoneHash', '==', hash).limit(3).get();
    for (const match of matches.docs) {
      if (match.id === ownerId) continue;
      await db.doc(`sos_access/${ownerId}/readers/${match.id}`).set({
        linkedAt: FieldValue.serverTimestamp(),
      });
      linked.push(match.id);
      const token = (await db.collection('users').doc(match.id).get()).get('fcmToken');
      if (typeof token === 'string' && token.length > 0) {
        try {
          await getMessaging().send({
            token,
            notification: {
              title: 'Emergency contact SOS',
              body: 'Someone who listed you as an emergency contact needs help.',
            },
            data: { type: 'emergency_contact_sos', alertId: ownerId },
            android: {
              priority: 'high',
              notification: { channelId: 'danger_alerts_channel' },
            },
          });
        } catch (error) {
          console.error('Contact FCM failed', match.id, error);
        }
      }
    }
  }
  return linked;
}
