/// Relevance used to decide push vs in-app. SOS and severity 5 stay high.
double notificationRelevance({
  required double distanceKm,
  required int severity,
  required double ageHours,
  required bool sameMutedType,
  required bool quietHours,
  required bool sos,
}) {
  if (sos || severity >= 5) return 1;
  if (sameMutedType) return 0;
  final distance = (1 - (distanceKm / 10)).clamp(0.0, 1.0);
  final fresh = (1 - (ageHours / 12)).clamp(0.0, 1.0);
  final severityPart = (severity / 5).clamp(0.0, 1.0);
  var score = 0.45 * distance + 0.35 * severityPart + 0.20 * fresh;
  if (quietHours && severity < 4) score *= 0.4;
  return score.clamp(0.0, 1.0);
}

bool shouldPush({
  required double relevance,
  required int pushesAlreadyThisHour,
  required int capPerHour,
  required bool sos,
  required int severity,
}) {
  if (sos || severity >= 5) return true;
  if (pushesAlreadyThisHour >= capPerHour) return false;
  return relevance >= 0.55;
}
