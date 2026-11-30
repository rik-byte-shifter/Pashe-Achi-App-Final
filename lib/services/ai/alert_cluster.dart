/// Duplicate score for two alerts. Emergency SOS is never clustered.
double clusterSimilarity({
  required double distanceKm,
  required bool sameType,
  required double textJaccard,
  required int minutesApart,
  required int windowMin,
  required String alertType,
}) {
  if (alertType == 'Emergency SOS') return 0;
  final window = windowMin <= 0 ? 1 : windowMin;
  final distance = (1 - (distanceKm / 0.4)).clamp(0.0, 1.0);
  final time = (1 - (minutesApart / window)).clamp(0.0, 1.0);
  final text = textJaccard.clamp(0.0, 1.0);
  return 0.45 * distance + (sameType ? 0.25 : 0) + 0.20 * text + 0.10 * time;
}

double tokenJaccard(String left, String right) {
  final a = _tokens(left);
  final b = _tokens(right);
  if (a.isEmpty && b.isEmpty) return 0;
  final intersection = a.intersection(b).length;
  final union = a.union(b).length;
  if (union == 0) return 0;
  return intersection / union;
}

Set<String> _tokens(String text) {
  return text
      .toLowerCase()
      .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
      .where((token) => token.length > 2)
      .toSet();
}

const double kClusterThreshold = 0.55;
