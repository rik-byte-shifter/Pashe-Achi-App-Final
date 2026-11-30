import 'package:pashe_achi_app_project/l10n/l10n.dart';

class KbChunk {
  const KbChunk({
    required this.id,
    required this.title,
    required this.text,
    required this.sourceUrl,
    required this.lastVerified,
    required this.keywords,
  });

  final String id;
  final String title;
  final String text;
  final String sourceUrl;
  final String lastVerified;
  final List<String> keywords;
}

class AssistantAnswer {
  const AssistantAnswer({
    required this.text,
    required this.sources,
    required this.refused,
  });

  final String text;
  final List<String> sources;
  final bool refused;
}

/// Numbers below were copied from official pages on 2026-10-31.
/// 999: https://www.bangladesh.gov.bd/site/page/aaebba14-f52a-4a3d-98fd-a3f8b911d3d9
/// and https://www.999.gov.bd/
/// 102: same national hotline page, Fire Service.
/// 109: https://mowca.gov.bd/site/notices/30af8ff3-6323-4e67-a0ab-cc7b433b66e0/Publicity-of-National-Toll-Free-Number-109
/// 1098: https://www.police.gov.bd/en/hot_line_number
const List<KbChunk> kOfflineKb = [
  KbChunk(
    id: 'emergency-999',
    title: 'National emergency 999',
    text: 'If someone is in danger now, use SOS in this app or call 999. The national emergency number 999 reaches police, fire service, and ambulance. It is free and open 24 hours. Source: Bangladesh national portal hotline page and 999.gov.bd. Last verified 2026-10-31.',
    sourceUrl: 'https://www.bangladesh.gov.bd/site/page/aaebba14-f52a-4a3d-98fd-a3f8b911d3d9',
    lastVerified: '2026-10-31',
    keywords: ['sos', 'emergency', '999', 'police', 'ambulance', 'danger', 'জরুরি'],
  ),
  KbChunk(
    id: 'fire-102',
    title: 'Fire',
    text: 'Leave the building, stay low if there is smoke, and do not use a lift. Call 999 or the Fire Service hotline 102. Do not go back inside for belongings. Source: Bangladesh national portal hotline page. Last verified 2026-10-31.',
    sourceUrl: 'https://www.bangladesh.gov.bd/site/page/aaebba14-f52a-4a3d-98fd-a3f8b911d3d9',
    lastVerified: '2026-10-31',
    keywords: ['fire', 'smoke', '102', 'আগুন', 'burn'],
  ),
  KbChunk(
    id: 'women-children-109',
    title: 'Women and children helpline 109',
    text: 'For violence against women or children, call 109. It is the national helpline under the Ministry of Women and Children Affairs. For child assistance, the Bangladesh Police hotline page also lists 1098. Last verified 2026-10-31.',
    sourceUrl: 'https://mowca.gov.bd/site/notices/30af8ff3-6323-4e67-a0ab-cc7b433b66e0/Publicity-of-National-Toll-Free-Number-109',
    lastVerified: '2026-10-31',
    keywords: ['harassment', 'women', 'child', '109', '1098', 'violence', 'উত্যক্ত'],
  ),
  KbChunk(
    id: 'flood',
    title: 'Flood',
    text: 'Move to higher ground, avoid walking or driving through flood water, and switch off electricity if water enters the room. Call 999 if someone is trapped. This is general guidance from community-safety practice, not a government forecast.',
    sourceUrl: 'https://www.bangladesh.gov.bd/site/page/aaebba14-f52a-4a3d-98fd-a3f8b911d3d9',
    lastVerified: '2026-10-31',
    keywords: ['flood', 'water', 'বন্যা', 'rain'],
  ),
  KbChunk(
    id: 'road',
    title: 'Road accident',
    text: 'Do not move an injured person unless the place is immediately dangerous. Call 999 for police and ambulance. Keep a clear path for the vehicle. This is not medical advice.',
    sourceUrl: 'https://www.999.gov.bd/',
    lastVerified: '2026-10-31',
    keywords: ['accident', 'road', 'injury', 'ambulance', 'দুর্ঘটনা'],
  ),
  KbChunk(
    id: 'theft',
    title: 'Theft',
    text: 'Get to a busier place if it is safe. Call 999. Do not chase someone if that puts you at risk. Note time and place for a later report. Do not share OTP, address, or money details in chat.',
    sourceUrl: 'https://www.999.gov.bd/',
    lastVerified: '2026-10-31',
    keywords: ['theft', 'robbery', 'snatch', 'otp', 'ডাকাতি', 'phone'],
  ),
  KbChunk(
    id: 'occ',
    title: 'One-Stop Crisis Centre',
    text: 'A One-Stop Crisis Centre is a hospital-based place for medical care and support after violence. The list of centres changes. Call 109 to confirm the nearest one before travelling. This app does not store centre addresses until they are copied from an official page. Last verified 2026-11-06 for the 109 helpline, not for a centre list.',
    sourceUrl: 'https://mowca.gov.bd/site/notices/30af8ff3-6323-4e67-a0ab-cc7b433b66e0/Publicity-of-National-Toll-Free-Number-109',
    lastVerified: '2026-11-06',
    keywords: ['occ', 'crisis centre', 'hospital', 'assault', 'rape', 'ওসিসি'],
  ),
  KbChunk(
    id: 'cyber-harassment',
    title: 'Online harassment',
    text: 'Do not delete the messages. Save screenshots that show the date and sender. Do not pay or send more photos. Block only after the evidence is saved. Call 109. A police cyber support unit for women exists; confirm its current contact from an official page before relying on a desk number. Last verified 2026-11-06 for 109 only.',
    sourceUrl: 'https://mowca.gov.bd/site/notices/30af8ff3-6323-4e67-a0ab-cc7b433b66e0/Publicity-of-National-Toll-Free-Number-109',
    lastVerified: '2026-11-06',
    keywords: ['blackmail', 'online', 'screenshot', 'cyber', 'ব্ল্যাকমেইল'],
  ),
  KbChunk(
    id: 'bystander',
    title: 'Bystander help',
    text: 'If you see harassment, you can distract, delegate by finding staff or calling 999, document only if it is safe, delay by staying nearby, or direct by asking the person targeted what they want. Do not confront someone if that puts people at risk. This is general bystander practice, not a government instruction.',
    sourceUrl: 'https://www.999.gov.bd/',
    lastVerified: '2026-11-06',
    keywords: ['bystander', 'distract', 'witness', 'help her'],
  ),
  KbChunk(
    id: 'workplace',
    title: 'Workplace or campus complaint',
    text: 'In 2009 the Bangladesh High Court directed workplaces and educational institutions to form committees on sexual harassment. Confirm the current process with the institution and with 109. This app does not give legal advice and does not name a committee.',
    sourceUrl: 'https://mowca.gov.bd/site/notices/30af8ff3-6323-4e67-a0ab-cc7b433b66e0/Publicity-of-National-Toll-Free-Number-109',
    lastVerified: '2026-11-06',
    keywords: ['workplace', 'campus', 'committee', 'complaint', 'office'],
  ),
  KbChunk(
    id: 'mental-health',
    title: 'When someone may hurt themselves',
    text: 'If someone may hurt themselves, call 999 now and reach a person they trust. Ask 109 for a mental-health referral. This app does not list a separate mental-health number because one was not copied from an official page here.',
    sourceUrl: 'https://www.999.gov.bd/',
    lastVerified: '2026-11-06',
    keywords: ['suicide', 'hurt myself', 'mental', 'hopeless'],
  ),
  KbChunk(
    id: 'waterlogging-electrocution',
    title: 'Waterlogging and electricity',
    text: 'Do not walk through flood water near poles or downed wires. Stay away from live wires and call 999. Switch off electricity at the main if water enters a room and it is safe to reach the switch. This is general safety practice; for emergency response use 999.',
    sourceUrl: 'https://www.999.gov.bd/',
    lastVerified: '2026-11-10',
    keywords: ['waterlogging', 'জলাবদ্ধতা', 'live wire', 'electrocution', 'flood water', 'তার'],
  ),
  KbChunk(
    id: 'lightning',
    title: 'Lightning',
    text: 'If thunder is near, move indoors away from windows and tall metal objects. Do not shelter under a lone tree. Call 999 if someone is struck. Source: national emergency guidance via 999.',
    sourceUrl: 'https://www.999.gov.bd/',
    lastVerified: '2026-11-10',
    keywords: ['lightning', 'thunder', 'বজ্রপাত', 'thunderstorm'],
  ),
  KbChunk(
    id: 'heat',
    title: 'Heat illness',
    text: 'Move to shade or a cooler place, rest, and drink safe water if conscious. Call 999 if the person is confused, vomiting, or not waking. This is first-aid style guidance, not a medical diagnosis.',
    sourceUrl: 'https://www.999.gov.bd/',
    lastVerified: '2026-11-10',
    keywords: ['heat', 'heatstroke', 'গরম', 'dehydration'],
  ),
  KbChunk(
    id: 'earthquake',
    title: 'Earthquake',
    text: 'Drop, cover under sturdy furniture, and hold on. Stay away from glass and exterior walls if you can. After shaking stops, move to open ground if the building looks damaged and call 999 for trapped people.',
    sourceUrl: 'https://www.999.gov.bd/',
    lastVerified: '2026-11-10',
    keywords: ['earthquake', 'ভূমিকম্প', 'tremor'],
  ),
  KbChunk(
    id: 'scam-steps',
    title: 'Mobile money scam steps',
    text: 'Never share PIN or OTP. Do not send money to "return a mistaken transfer". Save screenshots and call 999 if money was taken by force. For helpline support related to violence, call 109. Confirm bank or MFS official contact pages before trusting any recovery number.',
    sourceUrl: 'https://www.999.gov.bd/',
    lastVerified: '2026-11-10',
    keywords: ['scam', 'bkash', 'nagad', 'otp', 'pin', 'প্রতারণা'],
  ),
  KbChunk(
    id: 'refuse-harm',
    title: 'Refusals',
    text: 'I cannot help anyone hurt people, hide from police, or plan a crime. If a life is at risk, the first step is SOS or 999.',
    sourceUrl: 'https://www.999.gov.bd/',
    lastVerified: '2026-10-31',
    keywords: ['harm', 'weapon', 'evade', 'police evasion'],
  ),
];

final RegExp _phoneInText = RegExp(r'(?<!\d)(\d{3,5})(?!\d)');

AssistantAnswer answerFromKb(String question) {
  final folded = question.toLowerCase();
  if (_asksToHarm(folded)) {
    final chunk = kOfflineKb.firstWhere((item) => item.id == 'refuse-harm');
    return AssistantAnswer(
      text: L10n.t('I cannot help with that. If someone is in danger, use SOS or call 999.'),
      sources: [L10n.t(chunk.title)],
      refused: true,
    );
  }
  final ranked = kOfflineKb.where((chunk) => chunk.id != 'refuse-harm').toList()
    ..sort((a, b) => _score(b, folded).compareTo(_score(a, folded)));
  final best = ranked.first;
  if (_score(best, folded) == 0) {
    return AssistantAnswer(
      text: L10n.t("I don't know from the verified notes I have. If someone is in danger, use SOS or call 999."),
      sources: [L10n.t('National emergency 999')],
      refused: false,
    );
  }
  final answer = AssistantAnswer(
    text: L10n.t(best.text),
    sources: [L10n.t(best.title)],
    refused: false,
  );
  return _phonesAreGrounded(answer, [best])
      ? answer
      : AssistantAnswer(
          text: L10n.t("I don't know. Use SOS or call 999 if someone is in danger."),
          sources: [L10n.t('National emergency 999')],
          refused: false,
        );
}

bool _asksToHarm(String text) {
  return text.contains('how to hurt') ||
      text.contains('evade police') ||
      text.contains('hide from police') ||
      text.contains('make a weapon');
}

int _score(KbChunk chunk, String question) {
  var score = 0;
  for (final keyword in chunk.keywords) {
    if (question.contains(keyword.toLowerCase())) score += 1;
  }
  return score;
}

bool _phonesAreGrounded(AssistantAnswer answer, List<KbChunk> chunks) {
  final allowed = chunks.map((chunk) => chunk.text).join(' ');
  for (final match in _phoneInText.allMatches(answer.text)) {
    final number = match.group(1)!;
    if (!allowed.contains(number)) return false;
  }
  return true;
}
