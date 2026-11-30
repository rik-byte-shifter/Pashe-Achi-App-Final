export function trustScore(input: {
  accountAgeDays: number;
  priorAlerts: number;
  confirmedAlerts: number;
  heldAlerts: number;
  appCheckPresent: boolean;
}): number {
  if (input.priorAlerts <= 0 && input.accountAgeDays < 1) return 0.5;
  const age = Math.min(90, Math.max(0, input.accountAgeDays)) / 90;
  const confirm = input.priorAlerts <= 0 ? 0 : Math.min(1, input.confirmedAlerts / input.priorAlerts);
  const held = input.priorAlerts <= 0 ? 0 : Math.min(1, input.heldAlerts / input.priorAlerts);
  const raw = 0.45 + 0.15 * age + 0.35 * confirm - 0.4 * held + (input.appCheckPresent ? 0.05 : 0);
  return Math.min(1, Math.max(0, raw));
}

export function redact(text: string): string {
  return text
    .replace(/(?:\+?8801\d{9}|01\d{9})/g, '[phone]')
    .replace(/\b\d{10}\b|\b\d{13}\b|\b\d{17}\b/g, '[id]')
    .replace(/-?\d{1,3}\.\d{4,}/g, '[coord]');
}
