/// How the safety chatbot was opened, plus optional situational context.
class AssistantLaunchContext {
  const AssistantLaunchContext({
    this.seedMessage,
    this.alertSummary,
    this.scamText,
    this.source,
    this.autoSendSeed = false,
    this.requestDailyBrief = false,
  });

  /// Prefills the composer, or is auto-sent when [autoSendSeed] is true.
  final String? seedMessage;

  /// Compact alert context (type, severity, place) — no personal names.
  final String? alertSummary;

  /// SMS/message to check for scams inside the chat.
  final String? scamText;

  /// UI origin for analytics-style hints (home, alert, scam, women).
  final String? source;

  final bool autoSendSeed;
  final bool requestDailyBrief;
}

/// Phrases that should force crisis UI (SOS / 999) immediately.
/// Softened so casual "help me find a hospital" style questions are not hijacked.
bool looksLikeCrisis(String raw) {
  final text = raw.toLowerCase().trim();
  if (text.isEmpty) return false;
  const markers = <String>[
    'help me now',
    'emergency now',
    'call police now',
    'someone is attacking',
    'being attacked',
    'i am in danger',
    "i'm in danger",
    'feel followed',
    'being followed',
    'someone following',
    'এখনই সাহায্য',
    'জরুরি অবস্থা',
    'বিপদে আছি',
    'আক্রমণ',
    'পিছনে কেউ',
    'কেউ পিছনে',
    'বাঁচাও',
    'বাচাও',
  ];
  for (final marker in markers) {
    if (text.contains(marker)) return true;
  }
  // Exact short SOS intents only (not "help me check a scam").
  if (text == 'help me' || text == 'i need help' || text == 'emergency' || text == 'সাহায্য করো' || text == 'সাহায্য কর') {
    return true;
  }
  return false;
}

bool looksLikeScamQuery(String raw) {
  final text = raw.toLowerCase();
  return text.contains('scam') ||
      text.contains('otp') ||
      text.contains('bkash') ||
      text.contains('bKash'.toLowerCase()) ||
      text.contains('nagad') ||
      text.contains('rocket') ||
      text.contains('প্রতারণা') ||
      text.contains('স্ক্যাম') ||
      text.contains('is this sms') ||
      text.contains('check this message') ||
      text.contains('paste');
}
