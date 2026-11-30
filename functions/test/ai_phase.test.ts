import { redact, trustScore } from '../src/ai/trustScore';

describe('phase 1 helpers', () => {
  it('redacts phones and keeps new users at 0.5', () => {
    expect(redact('call 01712345678')).toContain('[phone]');
    expect(trustScore({
      accountAgeDays: 0,
      priorAlerts: 0,
      confirmedAlerts: 0,
      heldAlerts: 0,
      appCheckPresent: false,
    })).toBe(0.5);
  });
});
