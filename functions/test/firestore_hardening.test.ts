import { readFileSync } from 'fs';
import { join } from 'path';

const rules = readFileSync(join(__dirname, '../../firestore.rules'), 'utf8');

describe('firestore.rules hardening', () => {
  it('lets the signed-in sender create a notification for someone else', () => {
    expect(rules).toMatch(/user_notifications\/\{userId\}\/items\/\{notificationId\}[\s\S]*request\.resource\.data\.senderUserId == request\.auth\.uid/);
    expect(rules).toMatch(/request\.auth\.uid != userId/);
  });

  it('does not leave exact location readable on presence', () => {
    expect(rules).toMatch(/user_presence\/\{userId\}[\s\S]*geohash/);
    expect(rules).not.toMatch(/user_presence[\s\S]{0,400}lastKnownLocation/);
  });

  it('locks server-owned alert fields and config writes', () => {
    expect(rules).toContain("'moderation'");
    expect(rules).toMatch(/match \/app_config\/\{docId\}[\s\S]*allow write: if false/);
    expect(rules).toMatch(/match \/ai_audit\/\{auditId\}[\s\S]*allow read, write: if false/);
    expect(rules).toMatch(/match \/trust_profiles\/\{userId\}[\s\S]*allow write: if false/);
  });
});
