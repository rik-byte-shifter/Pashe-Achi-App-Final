class SupportAction {
  const SupportAction(this.label, this.kind, [this.data = const {}]);
  final Map<String, String> label;
  final String kind;
  final Map<String, String> data;
}

class SupportNode {
  const SupportNode(this.id, this.title, this.body, this.actions);
  final String id;
  final Map<String, String> title;
  final Map<String, String> body;
  final List<SupportAction> actions;
}

const String kNat = '999';
const String kHelpline = '109';

/// `justHappened` must be reviewed by a counsellor or doctor before release.
final Map<String, SupportNode> kSupportFlow = {
  'start': SupportNode(
    'start',
    {'en': 'You are not alone.', 'bn': 'আপনি একা নন।'},
    {
      'en': 'What happened is never your fault. Tell us what fits best. You can leave this screen anytime with the close button.',
      'bn': 'যা ঘটেছে তা কখনোই আপনার দোষ নয়। কোনটি আপনার ক্ষেত্রে মিলছে বেছে নিন। যেকোনো সময় বন্ধ চাপলে বেরিয়ে যেতে পারবেন।',
    },
    [
      SupportAction({'en': 'It is happening now / I am in danger', 'bn': 'এখনই ঘটছে / আমি বিপদে'}, 'node', {'to': 'now'}),
      SupportAction({'en': 'Someone is following me', 'bn': 'কেউ আমাকে অনুসরণ করছে'}, 'node', {'to': 'followed'}),
      SupportAction({'en': 'It just happened', 'bn': 'এইমাত্র ঘটেছে'}, 'node', {'to': 'justHappened'}),
      SupportAction({'en': 'It happened earlier', 'bn': 'আগে ঘটেছে'}, 'node', {'to': 'earlier'}),
      SupportAction({'en': 'Threats or blackmail online', 'bn': 'অনলাইনে হুমকি বা ব্ল্যাকমেইল'}, 'node', {'to': 'online'}),
    ],
  ),
  'now': SupportNode(
    'now',
    {'en': 'Get help now', 'bn': 'এখনই সাহায্য নিন'},
    {
      'en': 'If you can, call 999. Move toward people, lights or a shop. Use the app to alert your circle.',
      'bn': 'সম্ভব হলে ৯৯৯-এ কল করুন। মানুষজন, আলো বা দোকানের দিকে যান। অ্যাপ থেকে আপনার বিশ্বস্ত বৃত্তকে জানান।',
    },
    [
      SupportAction({'en': 'Call 999', 'bn': '৯৯৯-এ কল'}, 'call', {'number': kNat}),
      SupportAction({'en': 'Alert my circle (SOS)', 'bn': 'বিশ্বস্ত বৃত্তকে জানান'}, 'sos'),
      SupportAction({'en': 'Fake call or siren', 'bn': 'নকল কল বা সাইরেন'}, 'tool'),
    ],
  ),
  'followed': SupportNode(
    'followed',
    {'en': 'If you are being followed', 'bn': 'কেউ অনুসরণ করলে'},
    {
      'en': 'Go to a busy, lit place or a shop. Call someone and stay on the line. Share your live location with your circle.',
      'bn': 'ব্যস্ত ও আলোকিত জায়গা বা দোকানে যান। কাউকে কল করে লাইনে থাকুন। লাইভ লোকেশন শেয়ার করুন।',
    },
    [
      SupportAction({'en': 'Share live location', 'bn': 'লাইভ লোকেশন শেয়ার'}, 'share'),
      SupportAction({'en': 'Call 999', 'bn': '৯৯৯-এ কল'}, 'call', {'number': kNat}),
      SupportAction({'en': 'Nearest police or hospital', 'bn': 'কাছের থানা বা হাসপাতাল'}, 'places'),
    ],
  ),
  'justHappened': SupportNode(
    'justHappened',
    {'en': 'You deserve care and support', 'bn': 'আপনি যত্ন ও সহায়তার যোগ্য'},
    {
      'en': 'Go somewhere safe and, if you can, to someone you trust. A hospital or a One-Stop Crisis Centre can provide medical care and support, and some treatments work best when started soon. If you can, try not to wash or change clothes before an examination, but your safety and comfort come first. You decide what to do next.',
      'bn': 'নিরাপদ জায়গায় যান এবং সম্ভব হলে বিশ্বস্ত কারও কাছে যান। হাসপাতাল বা ওসিসি-তে চিকিৎসা ও সহায়তা পাওয়া যায়, এবং কিছু চিকিৎসা দ্রুত শুরু করলে বেশি কার্যকর। সম্ভব হলে পরীক্ষার আগে গোসল বা কাপড় বদল না করার চেষ্টা করুন, তবে আপনার নিরাপত্তা ও স্বস্তিই আগে। পরবর্তী সিদ্ধান্ত আপনার।',
    },
    [
      SupportAction({'en': 'Call 109 (helpline)', 'bn': '১০৯-এ কল'}, 'call', {'number': kHelpline}),
      SupportAction({'en': 'Find nearest One-Stop Crisis Centre', 'bn': 'কাছের ওয়ান-স্টপ ক্রাইসিস সেন্টার'}, 'route_occ'),
      SupportAction({'en': 'Message someone I trust', 'bn': 'বিশ্বস্ত কাউকে বার্তা'}, 'trusted'),
      SupportAction({'en': 'Save evidence privately', 'bn': 'প্রমাণ গোপনে রাখুন'}, 'vault'),
    ],
  ),
  'earlier': SupportNode(
    'earlier',
    {'en': 'It is not too late for support', 'bn': 'সহায়তা নিতে দেরি হয়নি'},
    {
      'en': 'You can still get medical, emotional and legal support, and you can report when you feel ready. The helpline can explain your options without pressure.',
      'bn': 'এখনো চিকিৎসা, মানসিক ও আইনি সহায়তা পাওয়া যায়, এবং প্রস্তুত হলে অভিযোগ করতে পারেন। হেল্পলাইন চাপ ছাড়াই আপনার বিকল্পগুলো ব্যাখ্যা করবে।',
    },
    [
      SupportAction({'en': 'Call 109 (helpline)', 'bn': '১০৯-এ কল'}, 'call', {'number': kHelpline}),
      SupportAction({'en': 'Prepare a written statement', 'bn': 'লিখিত বিবরণ তৈরি'}, 'report'),
      SupportAction({'en': 'Find nearest One-Stop Crisis Centre', 'bn': 'কাছের ওয়ান-স্টপ ক্রাইসিস সেন্টার'}, 'route_occ'),
    ],
  ),
  'online': SupportNode(
    'online',
    {'en': 'Threats or blackmail online', 'bn': 'অনলাইনে হুমকি বা ব্ল্যাকমেইল'},
    {
      'en': 'Do not delete the messages. Take screenshots showing date and sender. Do not pay or send more photos. Block after saving evidence. You can ask the helpline and the police cyber support unit for women for help. Confirm the current contact channel from an official source before you rely on a specific desk.',
      'bn': 'মেসেজ মুছবেন না। তারিখ ও প্রেরকসহ স্ক্রিনশট নিন। টাকা দেবেন না, আরও ছবি পাঠাবেন না। প্রমাণ সংরক্ষণের পর ব্লক করুন। হেল্পলাইন ও নারীদের জন্য পুলিশ সাইবার সাপোর্ট ইউনিটের সাহায্য নিতে পারেন। নির্দিষ্ট ডেস্কের যোগাযোগ সরকারি সূত্র থেকে নিশ্চিত করুন।',
    },
    [
      SupportAction({'en': 'Save screenshots privately', 'bn': 'স্ক্রিনশট গোপনে রাখুন'}, 'vault'),
      SupportAction({'en': 'Call 109 (helpline)', 'bn': '১০৯-এ কল'}, 'call', {'number': kHelpline}),
    ],
  ),
};
