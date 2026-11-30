/// Plain-language digest from counts only. Never includes names.
String areaDigest({
  required Map<String, int> countsByType,
  required int hours,
}) {
  final total = countsByType.values.fold<int>(0, (sum, value) => sum + value);
  if (total == 0) {
    return 'Based on community reports. No alerts in the last $hours hours. This is not official crime data.';
  }
  final ranked = countsByType.entries.where((entry) => entry.value > 0).toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final top = ranked.take(3).map((entry) => '${entry.key}: ${entry.value}').join(', ');
  return 'Based on community reports. $total alerts in the last $hours hours. $top. This is not a guarantee and not official crime data.';
}
