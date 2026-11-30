/// Deterministic alert classifier. Used when the LLM flag is off or the
/// callable cannot be reached. Bangla, Banglish, and English keywords.
class AlertSuggestion {
  const AlertSuggestion({
    required this.alertType,
    required this.severity,
    required this.confidence,
    required this.language,
    required this.summary,
    required this.isEmergencyNow,
    required this.reasons,
  });

  final String alertType;
  final int severity;
  final double confidence;
  final String language;
  final String summary;
  final bool isEmergencyNow;
  final List<String> reasons;
}

const List<String> kAlertTypes = [
  'Robbery',
  'Assault',
  'Suspicious Activity',
  'Harassment',
  'Stalking / Being followed',
  'Traffic Accident',
  'Fire',
  'Natural Disaster',
  'Waterlogging',
  'Open Manhole',
  'Fallen Tree or Pole',
  'Live Wire',
  'Road Blocked',
  'Other',
];

const Map<String, List<String>> _keywords = {
  'Fire': [
    'fire',
    'blaze',
    'smoke',
    'burning',
    'on fire',
    'আগুন',
    'অগ্নি',
    'অগ্নিকাণ্ড',
    'অগ্নিকান্ড',
    'ধোঁয়া',
    'ধোয়া',
    'পুড়ছে',
    'পুরছে',
    'জ্বলছে',
  ],
  'Robbery': [
    'robbery',
    'robbed',
    'mugging',
    'mugger',
    'snatched',
    'snatch',
    'theft',
    'stolen',
    'steal',
    'looting',
    'looted',
    'burglary',
    'bag snatch',
    'phone snatch',
    'ডাকাতি',
    'ডাকাত',
    'ছিনতাই',
    'ছিনতাইকারী',
    'চুরি',
    'চোর',
    'লুট',
    'লুটপাট',
    'মোবাইল কেড়ে',
    'কেড়ে নিল',
    'কেড়ে নিল',
  ],
  'Assault': [
    'assault',
    'stabbed',
    'beaten',
    'attacked',
    'attack',
    'violence',
    'fighting',
    'মারধর',
    'মারামারি',
    'আক্রমণ',
    'হামলা',
    'কুপিয়েছে',
    'কুপিয়েছে',
    'ধর্ষণ',
    'পা ছুরি',
  ],
  'Harassment': [
    'harassment',
    'harassed',
    'eve teasing',
    'eveteasing',
    'catcall',
    'উত্যক্ত',
    'উত্ত্যক্ত',
    'ইভটিজিং',
    'ইভ টিজিং',
    'হয়রানি',
    'হয়রানি',
  ],
  'Stalking / Being followed': [
    'being followed',
    'following me',
    'stalking',
    'stalked',
    'someone following',
    'পিছু নিচ্ছে',
    'পিছু নিয়েছে',
    'ফলো করছে',
    'পিছনে আসছে',
    'পেছনে আসছে',
  ],
  'Traffic Accident': [
    'collision',
    'accident',
    'crash',
    'car accident',
    'road accident',
    'hit and run',
    'দুর্ঘটনা',
    'ধাক্কা',
    'গাড়ি চাপা',
    'গাড়ি চাপা',
    'বাসের ধাক্কা',
    'মোটরসাইকেল দুর্ঘটনা',
  ],
  'Natural Disaster': [
    'earthquake',
    'cyclone',
    'flood',
    'landslide',
    'tornado',
    'ভূমিকম্প',
    'ঘূর্ণিঝড়',
    'ঘূর্ণিঝড়',
    'বন্যা',
    'জলোচ্ছ্বাস',
    'ভূমিধস',
  ],
  'Waterlogging': [
    'waterlogging',
    'water logged',
    'waterlogged',
    'flooded road',
    'flooded street',
    'জলাবদ্ধতা',
    'জলাবদ্ধ',
    'পানি জমে',
    'পানি জমা',
    'রাস্তায় পানি',
    'রাস্তায় পানি',
    'rain water',
    'heavy water',
  ],
  'Open Manhole': [
    'manhole',
    'open drain',
    'open sewer',
    'ম্যানহোল',
    'ম্যান হোল',
    'খোলা নর্দমা',
    'নর্দমার মুখ',
    'উন্মুক্ত ড্রেন',
  ],
  'Fallen Tree or Pole': [
    'fallen tree',
    'fallen pole',
    'tree fell',
    'pole down',
    'electric pole down',
    'গাছ পড়েছে',
    'গাছ পড়েছে',
    'গাছ ভেঙে',
    'খুঁটি পড়ে',
    'খুঁটি পড়ে',
    'খুটি ভেঙে',
    'বিদ্যুৎ খুঁটি',
  ],
  'Live Wire': [
    'live wire',
    'broken wire',
    'sparking wire',
    'electric wire',
    'exposed wire',
    'তার ছিঁড়ে',
    'তার ছিড়ে',
    'বিদ্যুৎ তার',
    'লাইভ তার',
    'স্পার্ক',
    'বিদ্যুৎ স্ফুলিঙ্গ',
  ],
  'Road Blocked': [
    'road blocked',
    'roadblock',
    'road closed',
    'street blocked',
    'রাস্তা বন্ধ',
    'রাস্তা আটকে',
    'রাস্তা অবরোধ',
    'অবরোধ',
    'চলাচল বন্ধ',
  ],
  'Suspicious Activity': [
    'suspicious',
    'lurking',
    'strange person',
    'সন্দেহজনক',
    'সন্দেহ',
    'আজব লোক',
    'সন্দেহভাজন',
  ],
};

const Map<String, int> _baseSeverity = {
  'Fire': 4,
  'Robbery': 4,
  'Assault': 4,
  'Harassment': 3,
  'Stalking / Being followed': 4,
  'Traffic Accident': 3,
  'Natural Disaster': 4,
  'Waterlogging': 3,
  'Open Manhole': 4,
  'Fallen Tree or Pole': 3,
  'Live Wire': 5,
  'Road Blocked': 3,
  'Suspicious Activity': 2,
  'Other': 1,
};

const List<String> _emergencyWords = [
  'shooting',
  'gunshot',
  'not breathing',
  'unconscious',
  'dying',
  'অচেতন',
  'গুলি',
  'গুলিবিদ্ধ',
];

AlertSuggestion classifyAlertText(String text) {
  final trimmed = text.trim();
  final haystack = _normalize(trimmed);
  final language = _languageOf(trimmed);

  String bestType = 'Other';
  var bestHits = 0;
  String? matchedWord;
  for (final entry in _keywords.entries) {
    var hits = 0;
    for (final word in entry.value) {
      if (_containsWord(haystack, _normalize(word))) {
        hits += 1;
        matchedWord ??= word;
      }
    }
    if (hits > bestHits) {
      bestHits = hits;
      bestType = entry.key;
    }
  }

  // Short text is fine when a clear keyword hits (e.g. "চুরি", "fire").
  if (bestHits == 0 && trimmed.runes.length < 3) {
    return AlertSuggestion(
      alertType: 'Other',
      severity: 1,
      confidence: 0.2,
      language: language,
      summary: _summary(trimmed),
      isEmergencyNow: false,
      reasons: const ['Too little text to classify'],
    );
  }

  final emergency = _emergencyWords.any((word) => _containsWord(haystack, _normalize(word)));
  var severity = _baseSeverity[bestType] ?? 1;
  if (bestType == 'Live Wire') severity = mathMax(severity, 4);
  if (emergency) severity = 5;
  final confidence = bestHits == 0
      ? (trimmed.length < 15 ? 0.2 : 0.25)
      : (bestHits >= 2 ? 0.95 : 0.9);
  final reasons = <String>[];
  if (bestHits == 0) {
    reasons.add('No clear incident type');
  } else if (matchedWord != null) {
    reasons.add('Matched "$matchedWord"');
  } else {
    reasons.add('Matched ${bestType.toLowerCase()} wording');
  }
  return AlertSuggestion(
    alertType: bestType,
    severity: severity,
    confidence: confidence,
    language: language,
    summary: _summary(trimmed),
    isEmergencyNow: emergency || severity >= 5,
    reasons: reasons.take(3).toList(),
  );
}

int mathMax(int a, int b) => a > b ? a : b;

String _normalize(String text) {
  // Lowercase Latin; keep Bangla; collapse whitespace; unify common variants.
  return text
      .toLowerCase()
      .replaceAll('্য', '্য')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

bool _containsWord(String text, String word) {
  if (word.isEmpty) return false;
  if (RegExp(r'[\u0980-\u09FF]').hasMatch(word)) {
    return text.contains(word);
  }
  // Latin / Banglish: allow substring for multi-word phrases, word-boundary for single tokens.
  if (word.contains(' ')) {
    return text.contains(word);
  }
  return RegExp('\\b${RegExp.escape(word)}\\b', caseSensitive: false).hasMatch(text);
}

String _languageOf(String text) {
  final hasBn = RegExp(r'[\u0980-\u09FF]').hasMatch(text);
  final hasEn = RegExp(r'[A-Za-z]').hasMatch(text);
  if (hasBn && hasEn) return 'mixed';
  if (hasBn) return 'bn';
  return 'en';
}

String _summary(String text) {
  final compact = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (compact.length <= 140) return compact;
  return compact.substring(0, 140);
}
