import { initializeApp } from 'firebase-admin/app';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';
import { onDocumentCreated } from 'firebase-functions/v2/firestore';
import { HttpsError, onCall } from 'firebase-functions/v2/https';
import { defineSecret } from 'firebase-functions/params';
import { setGlobalOptions } from 'firebase-functions/v2';

import { backfillGeohashes } from './admin/backfillGeohash';
import { fanOutNearby, linkEmergencyContacts, readAlertRadiusKm } from './fanout';
import { cloudinarySignature } from './geo';

initializeApp();
setGlobalOptions({ region: 'asia-south1' });

const cloudinaryApiSecret = defineSecret('CLOUDINARY_API_SECRET');
const cloudinaryApiKey = defineSecret('CLOUDINARY_API_KEY');

const ALLOWED_FOLDERS = [
  'pashe_achi/danger_alerts',
  'pashe_achi/profiles',
  'pashe_achi/chat',
];

export const onAlertCreated = onDocumentCreated('danger_alerts/{alertId}', async (event) => {
  const data = event.data?.data();
  if (!data) return;
  if (data.alertType === 'Emergency SOS') return;
  if (Number(data.severity ?? 0) < 4) return;
  const location = data.location;
  if (!location || typeof location.latitude !== 'number') return;
  const db = getFirestore();
  const radiusKm = await readAlertRadiusKm(db);
  await fanOutNearby({
    db,
    senderId: String(data.userId ?? ''),
    alertId: event.params.alertId,
    title: `🚨 ${String(data.title ?? 'Danger alert')}`,
    body: `${String(data.alertType ?? 'Alert')} reported at ${String(data.locationName ?? 'a nearby place')}`,
    latitude: location.latitude,
    longitude: location.longitude,
    radiusKm,
  });
});

export const onSosCreated = onDocumentCreated('sos_alerts/{sosId}', async (event) => {
  const data = event.data?.data();
  if (!data) return;
  const location = data.location;
  if (!location || typeof location.latitude !== 'number') return;
  const db = getFirestore();
  const senderId = String(data.userId ?? '');
  const radiusKm = await readAlertRadiusKm(db);
  const alertId = String(data.dangerAlertId ?? event.params.sosId);
  await fanOutNearby({
    db,
    senderId,
    alertId,
    title: '🚨 EMERGENCY SOS ALERT',
    body: 'Someone nearby needs urgent help.',
    latitude: location.latitude,
    longitude: location.longitude,
    radiusKm,
  });
  await linkEmergencyContacts(db, senderId);
});

export const onMessageCreated = onDocumentCreated(
  'chat_threads/{threadId}/messages/{messageId}',
  async (event) => {
    const data = event.data?.data();
    if (!data) return;
    const db = getFirestore();
    const flags = await db.doc('app_config/feature_flags').get();
    if (flags.get('serverPushFanout') !== true) return;
    const thread = await db.collection('chat_threads').doc(event.params.threadId).get();
    const participants = (thread.get('participants') as string[] | undefined) ?? [];
    const senderId = String(data.senderId ?? '');
    const peerId = participants.find((id) => id !== senderId);
    if (!peerId) return;
    const preview = data.type === 'image' ? 'Photo' : String(data.text ?? '').slice(0, 140);
    await db.collection('user_notifications').doc(peerId).collection('items').doc(event.params.messageId).set({
      targetUserId: peerId,
      senderUserId: senderId,
      title: 'New message',
      body: preview,
      data: {
        type: 'chat_message',
        threadId: event.params.threadId,
        senderId,
      },
      createdAt: FieldValue.serverTimestamp(),
      seen: false,
    });
  },
);

export const getCloudinarySignature = onCall(
  { secrets: [cloudinaryApiSecret, cloudinaryApiKey] },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError('unauthenticated', 'Sign in required');
    }
    const folder = String(request.data?.folder ?? '');
    if (!ALLOWED_FOLDERS.includes(folder)) {
      throw new HttpsError('invalid-argument', 'Folder is not allowed');
    }
    const timestamp = Math.floor(Date.now() / 1000).toString();
    const signature = cloudinarySignature({ folder, timestamp }, cloudinaryApiSecret.value());
    return {
      cloudName: process.env.CLOUDINARY_CLOUD_NAME || 'dt0khtgmj',
      apiKey: cloudinaryApiKey.value(),
      timestamp: Number(timestamp),
      signature,
      folder,
    };
  },
);

export const backfillGeohash = onCall(async (request) => {
  const token = request.auth?.token as { admin?: boolean } | undefined;
  if (token?.admin !== true) {
    throw new HttpsError('permission-denied', 'Admin claim required');
  }
  const updated = await backfillGeohashes(getFirestore());
  return { updated };
});
