/// Transparent trust score. Demographics are not inputs.
///
/// Weights: start 0.45, account age up to 90 days +0.15, confirmed fraction
/// +0.35, held fraction −0.40, App Check present +0.05. New accounts with no
/// alerts stay at 0.5.
class TrustInput {
  const TrustInput({
    required this.accountAgeDays,
    required this.priorAlerts,
    required this.confirmedAlerts,
    required this.heldAlerts,
    required this.appCheckPresent,
  });

  final int accountAgeDays;
  final int priorAlerts;
  final int confirmedAlerts;
  final int heldAlerts;
  final bool appCheckPresent;
}

double trustScore(TrustInput input) {
  if (input.priorAlerts <= 0 && input.accountAgeDays < 1) return 0.5;
  final age = (input.accountAgeDays.clamp(0, 90)) / 90.0;
  final confirm = input.priorAlerts <= 0
      ? 0.0
      : (input.confirmedAlerts / input.priorAlerts).clamp(0.0, 1.0);
  final held = input.priorAlerts <= 0
      ? 0.0
      : (input.heldAlerts / input.priorAlerts).clamp(0.0, 1.0);
  final raw = 0.45 +
      0.15 * age +
      0.35 * confirm -
      0.40 * held +
      (input.appCheckPresent ? 0.05 : 0.0);
  return raw.clamp(0.0, 1.0);
}
