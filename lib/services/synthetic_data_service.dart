import '../core/models/geo_types.dart';

import '../core/fair_demo.dart';
import '../core/geo/geohash.dart';
import '../core/geo/haversine.dart';
import '../models/chat_contact.dart';
import '../models/chat_thread.dart';
import '../models/danger_alert.dart';
import '../models/report_model.dart';
import 'routing/safe_places_service.dart';

/// Labeled FairDemo / USE_SEED_ALERTS catalog. Anchored to the user's GPS.
class SyntheticDataService {
  SyntheticDataService._();
  static final SyntheticDataService instance = SyntheticDataService._();

  static bool get allowSamples => FairDemo.enabled || FairDemo.useSeedAlerts;

  static const _reporters = <(String, String)>[
    ('demo_user_01', 'Nusrat H.'),
    ('demo_user_02', 'Karim A.'),
    ('demo_user_03', 'Sadia R.'),
    ('demo_user_04', 'Rafiul I.'),
    ('demo_user_05', 'Mehnaz T.'),
    ('demo_user_06', 'Imran K.'),
    ('demo_user_07', 'Farzana B.'),
    ('demo_user_08', 'Tanvir M.'),
  ];

  // Master list of real Bangladesh emergency facilities (OSM fallback).
  static final List<SafePlace> _masterPlaces = [
    SafePlace('Dhaka Medical College Hospital (DMCH)', 23.7258, 90.3976, 0, 'hospital', note: '24/7 Level-1 Trauma & Emergency Room'),
    SafePlace('Square Hospital, Dhanmondi', 23.7531, 90.3816, 0, 'hospital', note: '24/7 ICU & Emergency Ambulance Service'),
    SafePlace('United Hospital, Gulshan 2', 23.7997, 90.4184, 0, 'hospital', note: '24/7 Emergency Care & Bypass Corridor'),
    SafePlace('Kurmitola General Hospital, Cantt', 23.8223, 90.4128, 0, 'hospital', note: '24/7 Government Emergency Care'),
    SafePlace('Labaid Specialized Hospital, Dhanmondi', 23.7423, 90.3828, 0, 'hospital', note: '24/7 Cardiac & Trauma Center'),
    SafePlace('Chittagong Medical College Hospital', 22.3592, 91.8285, 0, 'hospital', note: '24/7 Regional Emergency Center'),
    SafePlace('Sylhet MAG Osmani Medical College Hospital', 24.8988, 91.8546, 0, 'hospital', note: '24/7 Emergency Care'),
    SafePlace('Dhanmondi Model Police Station', 23.7461, 90.3751, 0, 'police', note: '24/7 Emergency Control Room & Helpdesk'),
    SafePlace('Mirpur Model Police Station', 23.8073, 90.3684, 0, 'police', note: '24/7 Crime Control & Response Unit'),
    SafePlace('Gulshan Police Station', 23.7925, 90.4158, 0, 'police', note: '24/7 Diplomatic & Public Safety Desk'),
    SafePlace('Ramna Model Thana, Shahbagh', 23.7371, 90.4011, 0, 'police', note: '24/7 Central Control Desk'),
    SafePlace('Tejgaon Industrial Area Thana', 23.7628, 90.3985, 0, 'police', note: '24/7 Emergency Patrol Unit'),
    SafePlace('Kotwali Model Thana, Chittagong', 22.3361, 91.8344, 0, 'police', note: '24/7 Chittagong Central Police Station'),
    SafePlace('Fire Service & Civil Defence HQ, Fulbaria', 23.7241, 90.4068, 0, 'fire_station', note: '24/7 Central Fire & Rescue Command'),
    SafePlace('Mirpur Fire Station & Rescue Unit', 23.8051, 90.3642, 0, 'fire_station', note: '24/7 Heavy Equipment & Water Pump Unit'),
    SafePlace('Dhanmondi Fire Station', 23.7482, 90.3789, 0, 'fire_station', note: '24/7 Emergency Response Unit'),
    SafePlace('Kurmitola Fire Station', 23.8265, 90.4156, 0, 'fire_station', note: '24/7 Rapid Response Fire Unit'),
    SafePlace('Agrabad Fire Station, Chittagong', 22.3288, 91.8152, 0, 'fire_station', note: '24/7 Chittagong Main Fire Station'),
    SafePlace('Lazz Pharma 24/7, Kalabagan', 23.7455, 90.3802, 0, 'pharmacy', note: '24/7 Medicine & First Aid Supply'),
    SafePlace('Tamanna Pharmacy 24/7, Mirpur 10', 23.8062, 90.3681, 0, 'pharmacy', note: '24/7 Emergency Medicine'),
    SafePlace('Prestige Pharma 24/7, Gulshan 2', 23.7948, 90.4132, 0, 'pharmacy', note: '24/7 Prescriptions & Oxygen Cylinders'),
    SafePlace('Dhaka Central Relief & Assembly Point', 23.7286, 90.4125, 0, 'shelter', note: 'Flood & Monsoon Assembly Zone'),
    SafePlace('Mirpur Cyclone & Disaster Relief Shelter', 23.8115, 90.3612, 0, 'shelter', note: 'Emergency Disaster Relief Camp'),
    SafePlace('Chittagong Port Coastal Relief Shelter', 22.3168, 91.8021, 0, 'shelter', note: 'Cyclone & Tidal Flood Shelter'),
  ];

  /// Labeled OSM fallback — only places within 70 km.
  List<SafePlace> getNearestPlaces(double userLat, double userLng, String kind) {
    final filtered = _masterPlaces.where((p) => p.kind == kind).map((p) {
      final distM = haversineKm(userLat, userLng, p.lat, p.lng) * 1000;
      return SafePlace(
        p.name,
        p.lat,
        p.lng,
        distM,
        p.kind,
        note: 'Demo sample — live map data unavailable. ${p.note ?? ''}'.trim(),
        isDemo: true,
      );
    }).where((p) => p.distanceM <= 70000).toList();

    filtered.sort((a, b) => a.distanceM.compareTo(b.distanceM));
    return filtered;
  }

  DangerAlert _alert({
    required String id,
    required int reporterIndex,
    required String title,
    required String description,
    required double lat,
    required double lng,
    required String locationName,
    required Duration ago,
    required String alertType,
    required int severity,
    String? depth,
  }) {
    final reporter = _reporters[reporterIndex % _reporters.length];
    return DangerAlert(
      id: id,
      userId: reporter.$1,
      userName: reporter.$2,
      title: '[Sample] $title',
      description: 'Demo sample — not a live community post. $description',
      location: GeoPoint(lat, lng),
      locationName: locationName,
      timestamp: Timestamp.fromDate(DateTime.now().subtract(ago)),
      alertType: alertType,
      severity: severity,
      isActive: true,
      geohash: GeoHash.encode(lat, lng, precision: 9),
      depth: depth,
      isDemo: true,
    );
  }

  /// ~15 nearby danger alerts around the user for map / Ask Help / routing.
  List<DangerAlert> getSyntheticAlerts(double userLat, double userLng) {
    final o = <(double, double, String)>[
      (0.0032, 0.0028, 'Near your area — north road'),
      (-0.0041, 0.0051, 'Community road (east)'),
      (0.0065, -0.0034, 'Market lane (west)'),
      (-0.0028, -0.0062, 'Residential block (south)'),
      (0.0015, 0.0071, 'Bus stand approach'),
      (0.0082, 0.0012, 'School gate road'),
      (-0.0074, 0.0025, 'Underpass entry'),
      (0.0048, -0.0078, 'Park perimeter'),
      (-0.0012, 0.0090, 'Intersection (NE)'),
      (0.0095, -0.0045, 'Construction corridor'),
      (-0.0055, -0.0038, 'Drainage canal side'),
      (0.0022, -0.0018, 'Local bazaar alley'),
      (-0.0088, 0.0065, 'Railway crossing approach'),
      (0.0055, 0.0088, 'Hospital approach road'),
      (-0.0035, 0.0010, 'Mosque courtyard road'),
    ];

    return [
      _alert(
        id: 'syn_water_knee',
        reporterIndex: 0,
        title: 'Knee-deep waterlogging',
        description: 'Knee-deep water on the access road after heavy rain.',
        lat: userLat + o[0].$1,
        lng: userLng + o[0].$2,
        locationName: o[0].$3,
        ago: const Duration(minutes: 18),
        alertType: 'Waterlogging',
        severity: 4,
        depth: 'knee',
      ),
      _alert(
        id: 'syn_water_ankle',
        reporterIndex: 1,
        title: 'Ankle-deep overflow',
        description: 'Ankle-deep drainage overflow near the footpath.',
        lat: userLat + o[1].$1,
        lng: userLng + o[1].$2,
        locationName: o[1].$3,
        ago: const Duration(minutes: 42),
        alertType: 'Waterlogging',
        severity: 3,
        depth: 'ankle',
      ),
      _alert(
        id: 'syn_water_waist',
        reporterIndex: 2,
        title: 'Waist-deep flooding',
        description: 'Waist-deep water reported; avoid walking through this stretch.',
        lat: userLat + o[2].$1,
        lng: userLng + o[2].$2,
        locationName: o[2].$3,
        ago: const Duration(hours: 1, minutes: 5),
        alertType: 'Waterlogging',
        severity: 5,
        depth: 'waist',
      ),
      _alert(
        id: 'syn_manhole',
        reporterIndex: 3,
        title: 'Open manhole',
        description: 'Uncovered manhole beside the curb — high trip risk.',
        lat: userLat + o[3].$1,
        lng: userLng + o[3].$2,
        locationName: o[3].$3,
        ago: const Duration(hours: 1, minutes: 40),
        alertType: 'Open Manhole',
        severity: 4,
      ),
      _alert(
        id: 'syn_live_wire',
        reporterIndex: 4,
        title: 'Live wire down',
        description: 'Fallen cable near standing water. Stay clear and call 999.',
        lat: userLat + o[4].$1,
        lng: userLng + o[4].$2,
        locationName: o[4].$3,
        ago: const Duration(minutes: 55),
        alertType: 'Live Wire',
        severity: 5,
      ),
      _alert(
        id: 'syn_tree',
        reporterIndex: 5,
        title: 'Fallen tree blocking lane',
        description: 'Large branch blocking one lane after wind gusts.',
        lat: userLat + o[5].$1,
        lng: userLng + o[5].$2,
        locationName: o[5].$3,
        ago: const Duration(hours: 2, minutes: 10),
        alertType: 'Fallen Tree or Pole',
        severity: 3,
      ),
      _alert(
        id: 'syn_blocked',
        reporterIndex: 6,
        title: 'Road blocked',
        description: 'Temporary barricade / debris blocking through traffic.',
        lat: userLat + o[6].$1,
        lng: userLng + o[6].$2,
        locationName: o[6].$3,
        ago: const Duration(hours: 2, minutes: 45),
        alertType: 'Road Blocked',
        severity: 3,
      ),
      _alert(
        id: 'syn_harass',
        reporterIndex: 7,
        title: 'Harassment report',
        description: 'Community report of harassment near a dimly lit stretch.',
        lat: userLat + o[7].$1,
        lng: userLng + o[7].$2,
        locationName: o[7].$3,
        ago: const Duration(hours: 3),
        alertType: 'Harassment',
        severity: 4,
      ),
      _alert(
        id: 'syn_hazard_light',
        reporterIndex: 0,
        title: 'Streetlight blackout',
        description: 'Several lights out on this stretch after dusk.',
        lat: userLat + o[8].$1,
        lng: userLng + o[8].$2,
        locationName: o[8].$3,
        ago: const Duration(hours: 3, minutes: 30),
        alertType: 'Hazard',
        severity: 2,
      ),
      _alert(
        id: 'syn_hazard_drain',
        reporterIndex: 1,
        title: 'Broken drainage cover',
        description: 'Broken cover creates a trip hazard on the walkway.',
        lat: userLat + o[9].$1,
        lng: userLng + o[9].$2,
        locationName: o[9].$3,
        ago: const Duration(hours: 4),
        alertType: 'Hazard',
        severity: 3,
      ),
      _alert(
        id: 'syn_water_imp',
        reporterIndex: 2,
        title: 'Impassable waterlogging',
        description: 'Road impassable for walking; seek an alternate corridor.',
        lat: userLat + o[10].$1,
        lng: userLng + o[10].$2,
        locationName: o[10].$3,
        ago: const Duration(minutes: 70),
        alertType: 'Waterlogging',
        severity: 5,
        depth: 'impassable',
      ),
      _alert(
        id: 'syn_pole',
        reporterIndex: 3,
        title: 'Leaning utility pole',
        description: 'Utility pole leaning toward the carriageway.',
        lat: userLat + o[11].$1,
        lng: userLng + o[11].$2,
        locationName: o[11].$3,
        ago: const Duration(hours: 5),
        alertType: 'Fallen Tree or Pole',
        severity: 3,
      ),
      _alert(
        id: 'syn_road2',
        reporterIndex: 4,
        title: 'Construction debris',
        description: 'Debris narrowing the lane near the crossing.',
        lat: userLat + o[12].$1,
        lng: userLng + o[12].$2,
        locationName: o[12].$3,
        ago: const Duration(hours: 6),
        alertType: 'Road Blocked',
        severity: 2,
      ),
      _alert(
        id: 'syn_water2',
        reporterIndex: 5,
        title: 'Standing water near hospital road',
        description: 'Knee-deep patch on the hospital approach.',
        lat: userLat + o[13].$1,
        lng: userLng + o[13].$2,
        locationName: o[13].$3,
        ago: const Duration(minutes: 95),
        alertType: 'Waterlogging',
        severity: 4,
        depth: 'knee',
      ),
      _alert(
        id: 'syn_harass2',
        reporterIndex: 6,
        title: 'Unsafe crowd report',
        description: 'Report of intimidation near a quiet courtyard road.',
        lat: userLat + o[14].$1,
        lng: userLng + o[14].$2,
        locationName: o[14].$3,
        ago: const Duration(hours: 4, minutes: 20),
        alertType: 'Harassment',
        severity: 3,
      ),
    ];
  }

  /// Fixed Dhaka samples when GPS is unavailable (global alert list filler).
  List<DangerAlert> getDefaultSeedAlerts() {
    final now = DateTime.now();
    return [
      DangerAlert(
        id: 'seed_mirpur_10',
        userId: 'demo_user_01',
        userName: 'Nusrat H.',
        title: '[Sample] Mirpur 10 Waterlogging',
        description: 'Demo sample — not a live community post. Knee-deep waterlogging near Mirpur 10 bus stand.',
        location: const GeoPoint(23.8069, 90.3687),
        locationName: 'Mirpur 10 Circle, Dhaka',
        timestamp: Timestamp.fromDate(now.subtract(const Duration(minutes: 35))),
        alertType: 'Waterlogging',
        severity: 4,
        isActive: true,
        geohash: GeoHash.encode(23.8069, 90.3687, precision: 9),
        depth: 'knee',
        isDemo: true,
      ),
      DangerAlert(
        id: 'seed_dhanmondi_27',
        userId: 'demo_user_02',
        userName: 'Karim A.',
        title: '[Sample] Streetlight Blackout',
        description: 'Demo sample — not a live community post. Broken drainage cover near Dhanmondi 27.',
        location: const GeoPoint(23.7509, 90.3754),
        locationName: 'Dhanmondi 27, Dhaka',
        timestamp: Timestamp.fromDate(now.subtract(const Duration(hours: 2))),
        alertType: 'Hazard',
        severity: 3,
        isActive: true,
        geohash: GeoHash.encode(23.7509, 90.3754, precision: 9),
        isDemo: true,
      ),
      DangerAlert(
        id: 'seed_motijheel_shapla',
        userId: 'demo_user_03',
        userName: 'Sadia R.',
        title: '[Sample] Motijheel Congestion',
        description: 'Demo sample — not a live community post. Ankle-deep drainage overflow around Shapla Chattar.',
        location: const GeoPoint(23.7275, 90.4194),
        locationName: 'Motijheel Commercial Area, Dhaka',
        timestamp: Timestamp.fromDate(now.subtract(const Duration(hours: 4))),
        alertType: 'Waterlogging',
        severity: 3,
        isActive: true,
        geohash: GeoHash.encode(23.7275, 90.4194, precision: 9),
        depth: 'ankle',
        isDemo: true,
      ),
    ];
  }

  List<ReportModel> getSyntheticReports() {
    final now = DateTime.now();
    return [
      ReportModel(
        id: 'syn_rep_1',
        userId: 'demo_user_01',
        userName: 'Nusrat H.',
        title: 'Safe walking route avoided flooded lane',
        description: 'The route planner redirected around knee-deep water near Mirpur 10 and saved 12 minutes.',
        timestamp: Timestamp.fromDate(now.subtract(const Duration(hours: 2))),
        status: 'resolved',
        category: 'General feedback',
        locationName: 'Mirpur 10, Dhaka',
        isDemo: true,
      ),
      ReportModel(
        id: 'syn_rep_2',
        userId: 'demo_user_02',
        userName: 'Karim A.',
        title: 'Broken street light & open drain marker',
        description: 'Pinned the unlit alley behind Farmgate foot-over bridge so evening commuters can avoid it.',
        timestamp: Timestamp.fromDate(now.subtract(const Duration(hours: 5))),
        status: 'in_progress',
        category: 'Bug report',
        locationName: 'Farmgate, Dhaka',
        isDemo: true,
      ),
      ReportModel(
        id: 'syn_rep_3',
        userId: 'demo_user_03',
        userName: 'Sadia R.',
        title: 'Ask Help found nearest hospital quickly',
        description: 'Bilingual assistant immediately showed Dhaka Medical College Hospital and 999 call action.',
        timestamp: Timestamp.fromDate(now.subtract(const Duration(hours: 8))),
        status: 'resolved',
        category: 'General feedback',
        locationName: 'Shahbagh, Dhaka',
        isDemo: true,
      ),
      ReportModel(
        id: 'syn_rep_4',
        userId: 'demo_user_04',
        userName: 'Rafiul I.',
        title: 'Scam SMS detector caught fake bKash OTP',
        description: 'On-device BanglaSafetyClassifier flagged a fraudulent prize-claim SMS without sending my message online.',
        timestamp: Timestamp.fromDate(now.subtract(const Duration(days: 1))),
        status: 'resolved',
        category: 'General feedback',
        locationName: 'Dhanmondi, Dhaka',
        isDemo: true,
      ),
      ReportModel(
        id: 'syn_rep_5',
        userId: 'demo_user_05',
        userName: 'Mehnaz T.',
        title: 'Women safety fake call & quick exit',
        description: 'Triggered fake incoming call and calculator disguise in a crowded bus — worked smoothly.',
        timestamp: Timestamp.fromDate(now.subtract(const Duration(hours: 12))),
        status: 'resolved',
        category: 'Feature request',
        locationName: 'TSC Campus, Dhaka',
        isDemo: true,
      ),
      ReportModel(
        id: 'syn_rep_6',
        userId: 'demo_user_06',
        userName: 'Imran K.',
        title: 'Live weather & flood risk forecast',
        description: 'Hourly rain chart and heat index alerts matched afternoon weather changes accurately.',
        timestamp: Timestamp.fromDate(now.subtract(const Duration(hours: 15))),
        status: 'resolved',
        category: 'General feedback',
        locationName: 'Uttara, Dhaka',
        isDemo: true,
      ),
      ReportModel(
        id: 'syn_rep_7',
        userId: 'demo_user_07',
        userName: 'Farzana B.',
        title: 'Fall & drop SOS countdown test',
        description: 'Drop detection opened the 5-minute "Are you OK?" timer and cancelled cleanly when I tapped OK.',
        timestamp: Timestamp.fromDate(now.subtract(const Duration(hours: 20))),
        status: 'in_progress',
        category: 'Feature request',
        locationName: 'Banani, Dhaka',
        isDemo: true,
      ),
      ReportModel(
        id: 'syn_rep_8',
        userId: 'demo_user_08',
        userName: 'Tanvir M.',
        title: 'Emergency contacts one-tap SMS template',
        description: 'Custom SOS SMS template included my live tracking link and Google Maps coordinates.',
        timestamp: Timestamp.fromDate(now.subtract(const Duration(hours: 3))),
        status: 'resolved',
        category: 'General feedback',
        locationName: 'Motijheel, Dhaka',
        isDemo: true,
      ),
    ];
  }

  /// Specs for FairDemo risk cells: (dLat, dLng, score, band, dominantType, hScore).
  /// Bands are lowercase: few | moderate | high (matches unsafe_areas UI).
  List<(double, double, double, String, String, double)> getSyntheticRiskCellSpecs() {
    return const [
      (0.0, 0.0, 42, 'moderate', 'Waterlogging', 22),
      (0.005, 0.005, 72, 'high', 'Waterlogging', 35),
      (-0.005, -0.005, 28, 'few', 'Hazard', 12),
      (0.006, -0.004, 58, 'moderate', 'Live Wire', 18),
      (-0.004, 0.007, 81, 'high', 'Harassment', 62),
      (0.008, 0.002, 35, 'few', 'Road Blocked', 10),
      (-0.007, 0.003, 66, 'high', 'Open Manhole', 20),
      (0.003, -0.008, 48, 'moderate', 'Waterlogging', 28),
      (0.004, 0.004, 55, 'moderate', 'Fallen Tree or Pole', 16),
      (-0.006, -0.002, 88, 'high', 'Waterlogging', 30),
    ];
  }

  /// Avoid circles for RoutePlanner (lat, lng, radiusM, type).
  List<({double lat, double lng, double radiusM, String type})> getSyntheticHazardPoints(
    double lat,
    double lng,
  ) {
    return [
      for (final alert in getSyntheticAlerts(lat, lng))
        if (_isRouteHazard(alert))
          (
            lat: alert.location.latitude,
            lng: alert.location.longitude,
            radiusM: alert.alertType == 'Live Wire' || alert.depth == 'impassable'
                ? 150.0
                : (alert.alertType == 'Waterlogging' ? 100.0 : 60.0),
            type: alert.alertType,
          ),
    ];
  }

  bool _isRouteHazard(DangerAlert alert) {
    final waterBad = alert.alertType == 'Waterlogging' &&
        (alert.depth == 'knee' || alert.depth == 'waist' || alert.depth == 'impassable');
    final urban = alert.alertType == 'Open Manhole' ||
        alert.alertType == 'Fallen Tree or Pole' ||
        alert.alertType == 'Live Wire' ||
        alert.alertType == 'Road Blocked';
    return waterBad || urban;
  }

  List<Map<String, dynamic>> getSyntheticNotifications() {
    final now = DateTime.now();
    return [
      {
        'id': 'syn_notif_1',
        'title': '[Sample] Circle check-in',
        'body': 'Demo sample — Nusrat H. shared a live location nearby.',
        'seen': false,
        'createdAt': Timestamp.fromDate(now.subtract(const Duration(minutes: 12))),
        'data': <String, dynamic>{'type': 'demo_sample'},
        'isDemo': true,
      },
      {
        'id': 'syn_notif_2',
        'title': '[Sample] High severity alert nearby',
        'body': 'Demo sample — Live wire reported within 500 m of your area.',
        'seen': false,
        'createdAt': Timestamp.fromDate(now.subtract(const Duration(minutes: 40))),
        'data': <String, dynamic>{'type': 'demo_sample'},
        'isDemo': true,
      },
      {
        'id': 'syn_notif_3',
        'title': '[Sample] Chat message',
        'body': 'Demo sample — Karim A.: “Are you on the safer route?”',
        'seen': true,
        'createdAt': Timestamp.fromDate(now.subtract(const Duration(hours: 2))),
        'data': <String, dynamic>{'type': 'demo_sample'},
        'isDemo': true,
      },
    ];
  }

  ChatContact getSyntheticChatContact() {
    return const ChatContact(
      uid: 'demo_user_02',
      name: '[Sample] Karim A.',
      email: 'sample@pashe-achi.demo',
      photoUrl: null,
    );
  }

  ChatThread getSyntheticChatThread(String myUid) {
    final peer = getSyntheticChatContact();
    return ChatThread(
      id: 'syn_thread_$myUid',
      participants: [myUid, peer.uid]..sort(),
      lastMessage: '[Sample] Are you on the safer route?',
      lastMessageSenderId: peer.uid,
      lastMessageAt: Timestamp.fromDate(DateTime.now().subtract(const Duration(minutes: 25))),
      unreadCounts: {myUid: 1, peer.uid: 0},
      participantNames: {myUid: 'You', peer.uid: peer.name},
      participantPhotos: {myUid: '', peer.uid: ''},
    );
  }

  List<String> getSyntheticCircleMembers() => const [
        '[Sample] Nusrat H. (demo peer)',
      ];
}
