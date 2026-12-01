import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../../../core/logger.dart';
import 'tflite_isolate_runner.dart';

/// Offline Bangla / Banglish scam classifier.
///
/// Heuristics are the source of truth for receipts and clear PIN/OTP scams.
/// The optional TFLite model may only *raise* confidence on already-suspicious
/// messages — it never overrides a `likely_ok` receipt.
class BanglaSafetyClassifier {
  BanglaSafetyClassifier._();
  static final BanglaSafetyClassifier instance = BanglaSafetyClassifier._();

  static const assetModel = 'assets/ml/bangla_safety.tflite';
  static const assetVocab = 'assets/ml/bangla_safety_vocab.json';
  static const featureSize = 256;

  static const scamLabels = ['likely_ok', 'suspicious', 'scam'];

  TfliteIsolateRunner? _runner;
  Map<String, int> _vocab = {};
  bool _ready = false;
  bool _initialized = false;

  bool get isReady => _ready;

  Future<void> init() async {
    if (_initialized || onDeviceMlForceHeuristics) {
      _initialized = true;
      return;
    }
    _initialized = true;
    try {
      _runner = await TfliteIsolateRunner.load(assetModel);
      try {
        final raw = await rootBundle.loadString(assetVocab);
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          _vocab = {
            for (final e in decoded.entries)
              e.key.toString(): (e.value as num).toInt(),
          };
        }
      } catch (_) {
        _vocab = {};
      }
      _ready = _runner != null;
      appLog('BanglaSafetyClassifier ready=$_ready vocab=${_vocab.length}');
    } catch (error, stack) {
      _ready = false;
      appLog('BanglaSafetyClassifier init failed', error, stack);
    }
  }

  Future<Map<String, dynamic>> classifyScam(String message) async {
    if (!_initialized) await init();
    final heuristic = checkScamLocalHeuristic(message);

    // Never let the weak TFLite model override a clear receipt / likely_ok.
    if (heuristic['verdict'] == 'likely_ok') {
      return heuristic;
    }

    if (_ready && _runner != null && message.trim().length >= 8) {
      final features = _featurize(message);
      final scores = await _runner!.runFlat(
        input: features,
        inputShape: [1, featureSize],
        outputLength: scamLabels.length,
      );
      if (scores != null && scores.length >= scamLabels.length) {
        final scamScores = scores.sublist(0, scamLabels.length);
        var bestIdx = 0;
        var best = scamScores[0];
        for (var i = 1; i < scamScores.length; i++) {
          if (scamScores[i] > best) {
            best = scamScores[i];
            bestIdx = i;
          }
        }
        final modelVerdict = scamLabels[bestIdx];
        // Only upgrade suspicious → scam when model is confident.
        if (heuristic['verdict'] == 'suspicious' &&
            modelVerdict == 'scam' &&
            best >= 0.65) {
          final language = heuristic['language'] as String? ?? 'en';
          return {
            'verdict': 'scam',
            'reasons': [
              if (language == 'bn') 'অন-ডিভাইস মডেল নিশ্চিত করেছে'
              else 'On-device model confirms scam patterns',
              ...((heuristic['reasons'] as List?)?.cast<String>() ?? const []).take(3),
            ].take(4).toList(),
            'advice': heuristic['advice'],
            'language': language,
            'source': 'tflite',
            'confidence': best,
          };
        }
      }
    }
    return heuristic;
  }

  List<double> _featurize(String text) {
    final out = List<double>.filled(featureSize, 0);
    final folded = text.toLowerCase();
    if (_vocab.isNotEmpty) {
      final tokens = folded.split(RegExp(r'\s+'));
      for (final token in tokens) {
        final idx = _vocab[token];
        if (idx != null && idx >= 0 && idx < featureSize) {
          out[idx] += 1;
        }
      }
      for (var n = 2; n <= 4; n++) {
        for (var i = 0; i + n <= folded.length; i++) {
          final gram = folded.substring(i, i + n);
          final h = gram.hashCode.abs() % featureSize;
          out[h] += 0.25;
        }
      }
    } else {
      for (var i = 0; i < folded.length; i++) {
        out[folded.codeUnitAt(i) % featureSize] += 1;
      }
    }
    final norm = math.sqrt(out.fold<double>(0, (a, b) => a + b * b));
    if (norm > 0) {
      for (var i = 0; i < out.length; i++) {
        out[i] /= norm;
      }
    }
    return out;
  }
}

Map<String, dynamic> checkScamLocalHeuristic(String message) {
  return _builtinScamHeuristic(message);
}

Map<String, dynamic> _builtinScamHeuristic(String message) {
  final text = message.trim();
  final folded = text.toLowerCase();
  final language = RegExp(r'[\u0980-\u09FF]').hasMatch(text) ? 'bn' : 'en';

  if (text.length < 8) {
    return {
      'verdict': 'suspicious',
      'reasons': [
        language == 'bn'
            ? 'বার্তা খুব ছোট—আরও লেখা দিয়ে আবার চেষ্টা করুন'
            : 'Message is too short to judge. Paste the full SMS.',
      ],
      'advice': language == 'bn'
          ? 'কখনো পিন বা ওটিপি শেয়ার করবেন না। সন্দেহ হলে ৯৯৯ বা অ্যাপ সাপোর্টে যোগাযোগ করুন।'
          : 'Never share a PIN or OTP. If unsure, call 999 or your app support.',
      'language': language,
      'source': 'local',
    };
  }

  bool has(String s) => folded.contains(s.toLowerCase()) || text.contains(s);

  final hasTrx = RegExp(r'\btrxid\b', caseSensitive: false).hasMatch(folded) ||
      has('trx id') ||
      has('ট্রানজেকশন');
  final hasMoneyAmount = RegExp(
        r'(tk|bdt|৳)\s*[\d,]+',
        caseSensitive: false,
      ).hasMatch(folded) ||
      RegExp(r'[\d,]+\s*(tk|bdt)', caseSensitive: false).hasMatch(folded);
  final looksLikeReceipt = (has('cash in') ||
          has('cash out') ||
          has('received') ||
          has('payment') ||
          has('paid') ||
          hasTrx ||
          has('balance tk') ||
          has('fee tk') ||
          has('সফল') ||
          has('ব্যালেন্স') ||
          (hasMoneyAmount && (has('successful') || has('success') || hasTrx))) &&
      (has('successful') ||
          has('success') ||
          hasTrx ||
          has('ট্রানজেকশন') ||
          has('completed'));

  // Mentions OTP/PIN somewhere — not automatically a scam.
  final mentionsSecret = has('otp') ||
      has('ওটিপি') ||
      has('pin') ||
      has('পিন') ||
      has('password') ||
      has('পাসওয়ার্ড');

  // Scam pattern: someone asks YOU to send/share/give OTP or PIN.
  final asksSecret = mentionsSecret &&
      (has('send otp') ||
          has('send pin') ||
          has('share otp') ||
          has('share pin') ||
          has('give otp') ||
          has('give pin') ||
          has('provide otp') ||
          has('provide pin') ||
          has('reply with otp') ||
          has('reply otp') ||
          has('otp to') ||
          has('pin to') ||
          has('ওটিপি দিন') ||
          has('পিন দিন') ||
          has('ওটিপি পাঠান') ||
          has('পিন পাঠান') ||
          has('ওটিপি শেয়ার') ||
          has('পিন শেয়ার') ||
          has('otp পাঠান') ||
          has('pin পাঠান'));

  // Legitimate MFS OTP delivery: "your OTP is 123456" + often "do not share".
  final deliversOtp = RegExp(
        r'\b(otp|pin|ওটিপি|পিন)\b.{0,40}\b\d{4,8}\b',
        caseSensitive: false,
      ).hasMatch(folded) ||
      RegExp(
        r'\b\d{4,8}\b.{0,40}\b(otp|pin|ওটিপি|পিন)\b',
        caseSensitive: false,
      ).hasMatch(folded) ||
      has('your otp') ||
      has('your pin') ||
      has('otp for') ||
      has('otp is') ||
      has('আপনার ওটিপি') ||
      has('আপনার পিন');
  final warnsDoNotShare = has('do not share') ||
      has('don\'t share') ||
      has('do not give') ||
      has('never share') ||
      has('শেয়ার করবেন না') ||
      has('কাউকে দেবেন না') ||
      has('কারো সাথে শেয়ার');
  final looksLikeOfficialOtp = deliversOtp &&
      !asksSecret &&
      (warnsDoNotShare ||
          has('expires') ||
          has('valid for') ||
          has('bkash') ||
          has('nagad') ||
          has('rocket') ||
          has('বিকাশ') ||
          has('নগদ') ||
          has('রকেট') ||
          has('railway') ||
          has('payment of'));

  final officialAppLink = RegExp(
    r'https?://([a-z0-9-]+\.)*(bka\.sh|bkash\.com|nagad\.com\.bd|rocket\.co\.bd|upaybd\.com|mybl\.digital|banglalink\.net|grameenphone\.com|mygp\.li|robi\.com\.bd|airtel\.com\.bd|teletalk\.com\.bd|shohoj\.com|pathao\.com)\b',
    caseSensitive: false,
  ).hasMatch(folded);

  final pressureMoney = has('send money') ||
      has('return money') ||
      has('টাকা পাঠান') ||
      has('টাকা ফেরত') ||
      has('ভুল করে') ||
      has('by mistake');

  final urgentThreat = has('account will close') ||
      has('account blocked') ||
      has('সাসপেন্ড') ||
      has('বন্ধ হয়ে যাবে') ||
      has('verify now') ||
      has('click here') ||
      has('লিংকে ক্লিক');

  final baitWords = has('lottery') ||
      has('prize') ||
      has('won') ||
      has('লটারি') ||
      has('পুরস্কার') ||
      has('জিতেছেন') ||
      has('visa') ||
      has('ভিসা') ||
      has('job offer') ||
      has('চাকরি');

  final looksLikeTelecomNotice = (has('banglalink') ||
          has('বাংলালিংক') ||
          has('mybl') ||
          has('grameenphone') ||
          has('গ্রামীণফোন') ||
          has('mygp') ||
          has('robi') ||
          has('রবি') ||
          has('airtel') ||
          has('এয়ারটেল') ||
          has('teletalk') ||
          has('টেলিটক')) &&
      (has('রিচার্জ') ||
          has('ব্যালেন্স') ||
          has('অফার') ||
          has('জিবি') ||
          has('মিনিট') ||
          has('gb') ||
          has('min') ||
          has('recharge') ||
          has('balance') ||
          has('offer') ||
          RegExp(r'\*[\d\u09E6-\u09EF]+#').hasMatch(folded));

  // Official OTP SMS that warns not to share — not a scam.
  if (looksLikeOfficialOtp) {
    return {
      'verdict': 'likely_ok',
      'reasons': [
        language == 'bn'
            ? 'মনে হচ্ছে অফিসিয়াল ওটিপি/পেমেন্ট বার্তা—শেয়ার করতে বলেনি'
            : 'Looks like an official OTP/payment SMS — it does not ask you to share secrets',
      ],
      'advice': language == 'bn'
          ? 'এটি সাধারণ ওটিপি বার্তা হতে পারে। তবু ওটিপি/পিন কারও সাথে শেয়ার করবেন না।'
          : 'This looks like a normal OTP SMS. Still never share the OTP or PIN with anyone.',
      'language': language,
      'source': 'local',
    };
  }

  // Real merchant / MFS receipts must never be labelled scam.
  if (looksLikeReceipt && !asksSecret) {
    return {
      'verdict': 'likely_ok',
      'reasons': [
        language == 'bn'
            ? 'মনে হচ্ছে স্বাভাবিক পেমেন্ট/লেনদেনের রসিদ'
            : 'Looks like a normal payment / transaction receipt',
      ],
      'advice': language == 'bn'
          ? 'রসিদ মনে হচ্ছে। তবু কারও সাথে পিন/ওটিপি শেয়ার করবেন না।'
          : 'Looks like a receipt. Still never share a PIN or OTP with anyone.',
      'language': language,
      'source': 'local',
    };
  }

  // Official telecom balance / data pack / promo SMS without scam triggers.
  if (looksLikeTelecomNotice && !asksSecret && !pressureMoney && !urgentThreat && !baitWords) {
    return {
      'verdict': 'likely_ok',
      'reasons': [
        language == 'bn'
            ? 'মনে হচ্ছে অফিসিয়াল টেলিকম অফার বা ব্যালেন্স বার্তা'
            : 'Looks like an official telecom balance or offer SMS',
      ],
      'advice': language == 'bn'
          ? 'এটি সাধারণ মোবাইল অপারেটর বার্তা মনে হচ্ছে। তবু কখনো পিন বা ওটিপি শেয়ার করবেন না।'
          : 'This looks like a normal mobile operator SMS. Still never share a PIN or OTP.',
      'language': language,
      'source': 'local',
    };
  }

  final reasons = <String>[];
  var score = 0;

  if (asksSecret) {
    score += 4;
    reasons.add(language == 'bn' ? 'পিন/ওটিপি চাওয়া/পাঠাতে বলা হয়েছে' : 'Asks you to send/share PIN or OTP');
  } else if (mentionsSecret && !deliversOtp) {
    // Vague OTP mention without delivery pattern — mild signal only.
    score += 1;
    reasons.add(language == 'bn' ? 'পিন/ওটিপি উল্লেখ আছে' : 'Mentions PIN/OTP');
  }

  final wallet = has('bkash') ||
      has('bKash') ||
      has('নগদ') ||
      has('nagad') ||
      has('rocket') ||
      has('রকেট') ||
      has('বিকাশ');
  if (wallet) {
    score += 1;
    reasons.add(language == 'bn' ? 'মোবাইল ব্যাংকিং উল্লেখ' : 'Mentions mobile money');
  }

  if (pressureMoney) {
    score += 3;
    reasons.add(language == 'bn' ? 'টাকা পাঠানো/ফেরতের চাপ' : 'Pressure to send or return money');
  }

  if (urgentThreat) {
    score += 3;
    reasons.add(language == 'bn' ? 'জরুরি/ভয় দেখানো ভাষা বা লিংক' : 'Urgent threat or click-link wording');
  }

  if (baitWords) {
    score += 2;
    reasons.add(language == 'bn' ? 'পুরস্কার/ভিসা/চাকরির প্রলোভন' : 'Prize, visa, or job bait');
  }

  final hasLink = RegExp(r'https?://|bit\.ly|tinyurl|t\.me/', caseSensitive: false).hasMatch(folded);
  if (hasLink && !officialAppLink) {
    score += 2;
    reasons.add(language == 'bn' ? 'সন্দেহজনক লিংক আছে' : 'Contains a link');
  }

  if (has('nid') ||
      has('এনআইডি') ||
      has('electricity') ||
      has('বিদ্যুৎ বিল') ||
      has('customs') ||
      has('কাস্টমস') ||
      has('police') ||
      has('পুলিশ')) {
    score += 2;
    reasons.add(language == 'bn' ? 'সরকারি/বিল/পুলিশ পরিচয়ের চেষ্টা' : 'Impersonates official / bill / police');
  }

  String verdict;
  if (score >= 5) {
    verdict = 'scam';
  } else if (score >= 2) {
    verdict = 'suspicious';
  } else {
    verdict = 'likely_ok';
  }

  if (reasons.isEmpty) {
    reasons.add(language == 'bn'
        ? 'স্পষ্ট স্ক্যাম ইঙ্গিত পাওয়া যায়নি—তবু সতর্ক থাকুন'
        : 'No strong scam signals, but stay cautious');
  }

  final advice = verdict == 'likely_ok'
      ? (language == 'bn'
          ? 'মনে হচ্ছে নিরাপদ হতে পারে। তবু পিন/ওটিপি কাউকে দেবেন না।'
          : 'Looks relatively okay. Still never share a PIN or OTP.')
      : (language == 'bn'
          ? 'এটি স্ক্যাম হতে পারে। টাকা পাঠাবেন না, লিংকে ক্লিক করবেন না, পিন শেয়ার করবেন না।'
          : 'Treat this as a possible scam. Do not send money, open links, or share a PIN.');

  return {
    'verdict': verdict,
    'reasons': reasons.take(4).toList(),
    'advice': advice,
    'language': language,
    'source': 'local',
  };
}
