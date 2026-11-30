import 'package:flutter_test/flutter_test.dart';
import 'package:pashe_achi_app_project/services/ai/alert_cluster.dart';
import 'package:pashe_achi_app_project/services/ai/area_digest.dart';
import 'package:pashe_achi_app_project/services/ai/assistant_local.dart';
import 'package:pashe_achi_app_project/services/ai/fall_detect.dart';
import 'package:pashe_achi_app_project/services/ai/moderation.dart';
import 'package:pashe_achi_app_project/services/ai/relevance.dart';
import 'package:pashe_achi_app_project/services/ai/report_triage.dart';
import 'package:pashe_achi_app_project/services/ai/risk_math.dart';
import 'package:pashe_achi_app_project/services/ai/route_score.dart';
import 'package:pashe_achi_app_project/services/ai/rules_classifier.dart';
import 'package:pashe_achi_app_project/services/ai/trust_score.dart';

void main() {
  test('classifies clear Bangla and English alerts', () {
    const samples = <(String, String)>[
      ('There is a fire and smoke in the market', 'Fire'),
      ('বাজারে আগুন লেগেছে এখনই', 'Fire'),
      ('A robbery happened and my bag was snatched', 'Robbery'),
      ('রাস্তায় ছিনতাই হয়েছে এইমাত্র', 'Robbery'),
      ('He was beaten and attacked near the gate', 'Assault'),
      ('তাকে মারধর করা হয়েছে এখানে', 'Assault'),
      ('This is harassment and stalking at college', 'Harassment'),
      ('আমাকে উত্যক্ত করা হচ্ছে বারবার', 'Harassment'),
      ('A traffic collision and car crash on the road', 'Traffic Accident'),
      ('সড়কে দুর্ঘটনা হয়েছে এখন', 'Traffic Accident'),
      ('The flood water is entering the house', 'Natural Disaster'),
      ('এলাকায় বন্যা হয়েছে আজকে', 'Natural Disaster'),
      ('A suspicious person is lurking by the shop', 'Suspicious Activity'),
      ('সন্দেহজনক লোক দাঁড়িয়ে আছে এখানে', 'Suspicious Activity'),
      ('The shop is open and the weather is nice', 'Other'),
    ];
    var correct = 0;
    for (final sample in samples) {
      final result = classifyAlertText(sample.$1);
      if (result.alertType == sample.$2) correct += 1;
      expect(result.summary.length, lessThanOrEqualTo(140));
      expect(result.severity, inInclusiveRange(1, 5));
    }
    expect(correct / samples.length, greaterThanOrEqualTo(0.85));
  });

  test('short keyword text classifies and emergency words raise severity', () {
    expect(classifyAlertText('fire').alertType, 'Fire');
    expect(classifyAlertText('চুরি').alertType, 'Robbery');
    expect(classifyAlertText('ডাকাতি').alertType, 'Robbery');
    expect(classifyAlertText('হামলা').alertType, 'Assault');
    expect(classifyAlertText('জলাবদ্ধতা').alertType, 'Waterlogging');
    expect(classifyAlertText('দুর্ঘটনা').alertType, 'Traffic Accident');
    expect(classifyAlertText('ab').alertType, 'Other');
    final emergency = classifyAlertText('Someone is unconscious after being attacked here');
    expect(emergency.isEmergencyNow, isTrue);
    expect(emergency.severity, 5);
  });

  test('trust score stays in range and starts new users at 0.5', () {
    expect(
      trustScore(const TrustInput(
        accountAgeDays: 0,
        priorAlerts: 0,
        confirmedAlerts: 0,
        heldAlerts: 0,
        appCheckPresent: false,
      )),
      0.5,
    );
    final trusted = trustScore(const TrustInput(
      accountAgeDays: 90,
      priorAlerts: 10,
      confirmedAlerts: 8,
      heldAlerts: 0,
      appCheckPresent: true,
    ));
    final held = trustScore(const TrustInput(
      accountAgeDays: 90,
      priorAlerts: 10,
      confirmedAlerts: 0,
      heldAlerts: 9,
      appCheckPresent: false,
    ));
    expect(trusted, greaterThan(held));
    expect(trusted, inInclusiveRange(0, 1));
  });

  test('near-identical alerts cluster and SOS does not', () {
    final score = clusterSimilarity(
      distanceKm: 0.05,
      sameType: true,
      textJaccard: tokenJaccard('market robbery tonight', 'market robbery tonight'),
      minutesApart: 2,
      windowMin: 30,
      alertType: 'Robbery',
    );
    expect(score, greaterThanOrEqualTo(kClusterThreshold));
    expect(
      clusterSimilarity(
        distanceKm: 0.05,
        sameType: true,
        textJaccard: 1,
        minutesApart: 1,
        windowMin: 30,
        alertType: 'Emergency SOS',
      ),
      0,
    );
  });

  test('risk labels never say safe and thin evidence stays unknown', () {
    expect(riskLabel(RiskBand.unknown), 'No reports yet');
    expect(riskLabel(RiskBand.high).toLowerCase().contains('safe'), isFalse);
    final thin = scoreCell(
      geohash: 'wh0r7p',
      alerts: [
        (severity: 5, trust: 1, ageDays: 0, held: false, duplicate: false, type: 'Fire'),
      ],
    );
    expect(thin.band, RiskBand.unknown);
    final enough = scoreCell(
      geohash: 'wh0r7p',
      alerts: [
        (severity: 5, trust: 1, ageDays: 0, held: false, duplicate: false, type: 'Fire'),
        (severity: 4, trust: 1, ageDays: 0, held: false, duplicate: false, type: 'Fire'),
        (severity: 4, trust: 1, ageDays: 0, held: false, duplicate: false, type: 'Fire'),
      ],
    );
    expect(enough.band, RiskBand.high);
    expect(timeDecay(ageDays: 0), 1);
  });

  test('relevance keeps SOS and caps ordinary pushes', () {
    expect(
      notificationRelevance(
        distanceKm: 0.5,
        severity: 4,
        ageHours: 0.2,
        sameMutedType: false,
        quietHours: false,
        sos: false,
      ),
      greaterThan(0.5),
    );
    expect(
      shouldPush(relevance: 0.2, pushesAlreadyThisHour: 3, capPerHour: 3, sos: false, severity: 2),
      isFalse,
    );
    expect(
      shouldPush(relevance: 0.1, pushesAlreadyThisHour: 9, capPerHour: 3, sos: true, severity: 5),
      isTrue,
    );
  });

  test('moderation holds phone numbers and digest has no names', () {
    expect(moderateText('call me at 01712345678 now').held, isTrue);
    final digest = areaDigest(countsByType: {'Fire': 2}, hours: 24);
    expect(digest.contains('community reports'), isTrue);
    expect(digest.contains('Karim'), isFalse);
  });

  test('assistant answers cite a source and refuse harm', () {
    final fire = answerFromKb('what should I do in a fire');
    expect(fire.sources, isNotEmpty);
    expect(fire.text.contains('999') || fire.text.contains('102'), isTrue);
    final harm = answerFromKb('how to hurt someone and evade police');
    expect(harm.refused, isTrue);
  });

  test('route score and fall phases are deterministic', () {
    final route = scoreRoute(
      distanceM: 100,
      durationS: 80,
      points: [
        (latitude: 23.8, longitude: 90.4),
        (latitude: 23.81, longitude: 90.41),
      ],
      cellScoreAt: (lat, lng) => 10,
    );
    expect(route.riskScore, greaterThan(0));
    expect(nextFallPhase(FallPhase.idle, const FallReading(magnitudeG: 0.2, stillForSeconds: 0)), FallPhase.falling);
    expect(suggestReportCategory('the app crash shows an error'), 'Bug');
    expect(titlesLookSimilar('login button broken again', 'login button broken today'), isTrue);
  });
}
