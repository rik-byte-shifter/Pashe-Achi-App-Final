class ModerationDecision {
  const ModerationDecision({required this.held, required this.reasons});

  final bool held;
  final List<String> reasons;
}

final RegExp _phone = RegExp(r'(?<!\d)(?:\+?8801\d{9}|01\d{9})(?!\d)');
final RegExp _nid = RegExp(r'\b\d{10}\b|\b\d{13}\b|\b\d{17}\b');

const List<String> _sexual = ['porn', 'xxx', 'nude photo'];
final RegExp _namedPerson = RegExp(r"\b(named|name is)\s+[A-Z][a-z]{2,}\b");
final RegExp _banglaName = RegExp(r'নাম\s*[:：]\s*\S+');

/// Holds text that exposes a phone number, an NID-like number, or explicit
/// sexual content. Does not use demographic fields.
ModerationDecision moderateText(String text) {
  final reasons = <String>[];
  if (_phone.hasMatch(text)) reasons.add('phone number');
  if (_nid.hasMatch(text)) reasons.add('id number');
  final folded = text.toLowerCase();
  if (_sexual.any(folded.contains)) reasons.add('sexual content');
  if (_namedPerson.hasMatch(text) || _banglaName.hasMatch(text)) {
    reasons.add('names a person');
  }
  return ModerationDecision(held: reasons.isNotEmpty, reasons: reasons);
}

/// Advisory photo check. Never blocks the upload.
bool photoLooksPlausible({
  required String alertType,
  required List<String> labels,
}) {
  if (labels.isEmpty) return true;
  const expected = {
    'Fire': ['fire', 'smoke', 'flame'],
    'Traffic Accident': ['car', 'vehicle', 'road', 'wreck'],
    'Natural Disaster': ['flood', 'water', 'debris'],
    'Robbery': ['person', 'street', 'bag'],
    'Assault': ['person'],
    'Harassment': ['person'],
    'Suspicious Activity': ['person', 'street'],
  };
  final wanted = expected[alertType];
  if (wanted == null) return true;
  final folded = labels.map((label) => label.toLowerCase()).toList();
  return wanted.any((word) => folded.any((label) => label.contains(word)));
}
