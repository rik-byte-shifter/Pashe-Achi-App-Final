/// Feedback category suggestion. Same idea as alert classification, local only.
String suggestReportCategory(String text) {
  final folded = text.toLowerCase();
  if (folded.contains('crash') || folded.contains('bug') || folded.contains('error')) {
    return 'Bug';
  }
  if (folded.contains('please add') || folded.contains('suggestion') || folded.contains('could you')) {
    return 'Suggestion';
  }
  if (folded.contains('cannot') || folded.contains("can't") || folded.contains('problem')) {
    return 'Problem';
  }
  if (folded.contains('sos') || folded.contains('emergency') || folded.contains('danger')) {
    return 'Problem';
  }
  return 'General feedback';
}

bool feedbackLooksLikeEmergency(String text) {
  final folded = text.toLowerCase();
  return folded.contains('help me') ||
      folded.contains('being attacked') ||
      folded.contains('আগুন') ||
      folded.contains('sos');
}

bool titlesLookSimilar(String left, String right) {
  final a = left.toLowerCase().split(RegExp(r'\s+')).where((w) => w.length > 3).toSet();
  final b = right.toLowerCase().split(RegExp(r'\s+')).where((w) => w.length > 3).toSet();
  if (a.isEmpty || b.isEmpty) return false;
  final overlap = a.intersection(b).length;
  return overlap / a.union(b).length >= 0.5;
}
