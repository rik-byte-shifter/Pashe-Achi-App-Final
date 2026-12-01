import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/app_colors.dart';
import '../../core/di/backend_locator.dart';
import '../../widgets/custom_bottom_nav_bar.dart';
import '../auth/login_screen.dart';
import 'package:pashe_achi_app_project/views/profile/profile_screen.dart';
import 'package:pashe_achi_app_project/views/home/report_screen.dart';
import 'package:pashe_achi_app_project/views/home/sos_screen.dart';
import 'package:pashe_achi_app_project/views/home/danger_alert_screen.dart';
import 'package:pashe_achi_app_project/views/home/map_screen.dart';
import 'package:pashe_achi_app_project/views/home/unsafe_areas_screen.dart';
import 'package:pashe_achi_app_project/views/home/safe_route_screen.dart';
import 'package:pashe_achi_app_project/views/home/assistant_screen.dart';
import 'package:pashe_achi_app_project/services/ai/assistant_context.dart';
import 'package:pashe_achi_app_project/core/feature_flags.dart';
import 'package:pashe_achi_app_project/services/ai/ai_consent.dart';
import 'package:pashe_achi_app_project/models/danger_alert.dart';
import 'package:pashe_achi_app_project/services/danger_alert_service.dart';
import 'package:pashe_achi_app_project/services/ai/area_digest.dart';
import 'package:pashe_achi_app_project/views/home/hazard_screen.dart';
import 'package:pashe_achi_app_project/views/home/hazards_v2_screen.dart';
import 'package:pashe_achi_app_project/core/locale_controller.dart';
import 'package:pashe_achi_app_project/views/women/circle_screen.dart';
import 'package:pashe_achi_app_project/views/women/women_safety_hub.dart';
import 'package:pashe_achi_app_project/views/home/circle_sos_detail_screen.dart';
import 'package:pashe_achi_app_project/views/home/connections_screen.dart';
import 'package:pashe_achi_app_project/views/home/scam_check_screen.dart';
import 'package:pashe_achi_app_project/views/home/nearest_help_screen.dart';
import 'package:pashe_achi_app_project/views/home/emergency_contacts_screen.dart';
import 'package:pashe_achi_app_project/views/home/safe_timer_screen.dart';
import 'package:pashe_achi_app_project/services/auth_service.dart';
import 'package:pashe_achi_app_project/services/stealth_sos_service.dart';
import 'package:pashe_achi_app_project/views/chat/chat_list_screen.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  _HomeScreenState createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    StealthSosService.instance.refreshFromPreferences();
  }

  final List<Widget> _screens = [
    const HomeContent(),
    const ChatListScreen(),
    const ReportScreen(),
    const ProfileScreen(),
  ];

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: _screens,
      ),
      bottomNavigationBar: CustomBottomNavBar(
        selectedIndex: _selectedIndex,
        onItemTapped: _onItemTapped,
      ),
    );
  }
}

class HomeContent extends StatelessWidget {
  const HomeContent({super.key});

  void _handleSOS(BuildContext context) {
    // Navigate to SOS screen for emergency alert
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => SosScreen()),
    );
  }

  Future<void> _handleLogout(BuildContext context) async {
    try {
      await AuthService().signOut();
      if (context.mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => LoginScreen()),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Failed to sign out. Try again.'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Scaffold(
          backgroundColor: isDark ? AppColors.backgroundDark : const Color(0xFFF4F6FB),
          floatingActionButton: Container(
            decoration: BoxDecoration(
              gradient: AppColors.accentGradient,
              borderRadius: BorderRadius.circular(30),
              boxShadow: [
                BoxShadow(
                  color: AppColors.skyAqua.withValues(alpha: 0.4),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: FloatingActionButton.extended(
              heroTag: 'ask_help_fab',
              backgroundColor: Colors.transparent,
              elevation: 0,
              highlightElevation: 0,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.support_agent, size: 22),
              label: Text(
                context.tr('Ask help'),
                style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.5),
              ),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const AssistantScreen(
                    launch: AssistantLaunchContext(
                      source: 'home',
                      requestDailyBrief: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
          appBar: AppBar(
            elevation: 0,
            scrolledUnderElevation: 0,
            backgroundColor: isDark ? AppColors.surfaceDark : AppColors.primary,
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    gradient: AppColors.sosGradient,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.shield_outlined, size: 20, color: Colors.white),
                ),
                const SizedBox(width: 10),
                Text(
                  context.l10n.home,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
            iconTheme: const IconThemeData(color: Colors.white),
            actions: [
              Container(
                margin: const EdgeInsets.only(right: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: TextButton(
                  onPressed: () => LocaleController.instance.toggle(),
                  child: Text(
                    LocaleController.instance.languageCode == 'bn' ? 'EN' : 'বাংলা',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.exit_to_app, color: Colors.white70),
                onPressed: () => _handleLogout(context),
              ),
            ],
          ),
          body: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Column(
              children: [
                const _ActiveCircleSosBanner(),
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isDark
                          ? [AppColors.surfaceDark, AppColors.surfaceCard]
                          : [Colors.white, const Color(0xFFEEF2FF)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: isDark ? Colors.white.withValues(alpha: 0.08) : AppColors.primary.withValues(alpha: 0.1),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.06),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      Center(
                        child: GestureDetector(
                          onTap: () => _handleSOS(context),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Container(
                                width: 170,
                                height: 170,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppColors.neonPink.withValues(alpha: 0.12),
                                  border: Border.all(
                                    color: AppColors.neonPink.withValues(alpha: 0.3),
                                    width: 2,
                                  ),
                                ),
                              ),
                              Container(
                                width: 146,
                                height: 146,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.neonPink.withValues(alpha: 0.45),
                                      blurRadius: 28,
                                      spreadRadius: 4,
                                    ),
                                  ],
                                ),
                                child: Lottie.asset(
                                  'assets/animations/sos_animation.json',
                                  width: 146,
                                  repeat: true,
                                  reverse: true,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        context.tr('Tap SOS to alert nearby app users and your contacts. Call 999 for emergency services.'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.4,
                          color: isDark ? Colors.white70 : Colors.black87,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children: [
                    _buildFeatureCard(
                      icon: Icons.shield_moon_rounded,
                      title: context.tr('Close Circle'),
                      subtitle: context.tr('Select trusted people who get your SOS & live location.'),
                      color: AppColors.neonPink,
                      context: context,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const CircleScreen()),
                      ),
                    ),
                    _buildFeatureCard(
                      icon: Icons.people_alt_rounded,
                      title: context.tr('Connections'),
                      subtitle: context.tr('Find and add registered users to your network.'),
                      color: AppColors.electricSapphire,
                      context: context,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const ConnectionsScreen()),
                      ),
                    ),
                    _buildFeatureCard(
                      icon: Icons.map_rounded,
                      title: context.tr('Alert Map'),
                      subtitle: context.tr('View danger alerts on interactive map.'),
                      color: AppColors.primary,
                      context: context,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const MapScreen()),
                      ),
                    ),
                    _buildFeatureCard(
                      icon: Icons.warning_amber_rounded,
                      title: context.tr('Unsafe Areas'),
                      subtitle: context.tr('Community reports near you.'),
                      color: AppColors.raspberryPlum,
                      context: context,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) =>
                              (FeatureFlags.instance.riskMap || AiConsent.instance.riskMap)
                                  ? const UnsafeAreasScreen()
                                  : const MapScreen(initialMinSeverity: 3),
                        ),
                      ),
                    ),
                    if (FeatureFlags.instance.safeRoute || AiConsent.instance.safeRoute)
                      _buildFeatureCard(
                        icon: Icons.alt_route,
                        title: context.tr('Route suggestions'),
                        subtitle: context.tr('Compare walks using community reports.'),
                        color: AppColors.electricSapphire,
                        context: context,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const SafeRouteScreen()),
                        ),
                      ),
                    _buildFeatureCard(
                      icon: Icons.support_agent,
                      title: context.tr('Ask help'),
                      subtitle: context.tr('Safety chatbot with verified notes, SOS, and scam check.'),
                      color: AppColors.skyAqua,
                      context: context,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const AssistantScreen(
                            launch: AssistantLaunchContext(
                              source: 'home',
                              requestDailyBrief: true,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (FeatureFlags.instance.areaDigest || AiConsent.instance.areaDigest)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: StreamBuilder<List<DangerAlert>>(
                          initialData: const <DangerAlert>[],
                          stream: DangerAlertService().getActiveAlerts(),
                          builder: (context, snapshot) {
                            final counts = <String, int>{};
                            final since = DateTime.now().subtract(const Duration(hours: 24));
                            for (final alert in snapshot.data ?? const <DangerAlert>[]) {
                              if (alert.timestamp.toDate().isAfter(since)) {
                                counts[alert.alertType] = (counts[alert.alertType] ?? 0) + 1;
                              }
                            }
                            return Text(
                              areaDigest(countsByType: counts, hours: 24),
                              style: const TextStyle(color: Colors.white70),
                            );
                          },
                        ),
                      ),
                    if (FeatureFlags.instance.womenSafety || AiConsent.instance.womenSafety)
                      _buildFeatureCard(
                        icon: Icons.favorite,
                        title: context.tr('Women safety'),
                        subtitle: context.tr('Discreet help and 999 or 109. This cannot stop an offender.'),
                        color: AppColors.neonPink,
                        context: context,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const WomenSafetyHub()),
                        ),
                      ),
                    _buildFeatureCard(
                      icon: Icons.local_hospital,
                      title: context.tr('Nearest help'),
                      subtitle: context.tr('Police, hospital, fire station, pharmacy.'),
                      color: AppColors.skyAqua,
                      context: context,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const NearestHelpScreen()),
                      ),
                    ),
                    _buildFeatureCard(
                      icon: Icons.shield_outlined,
                      title: context.tr('Scam check'),
                      subtitle: context.tr('Check a bKash, Nagad, or job message.'),
                      color: AppColors.neonPink,
                      context: context,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const ScamCheckScreen()),
                      ),
                    ),
                    if (FeatureFlags.instance.hazardsV2 || AiConsent.instance.hazardsV2)
                      _buildFeatureCard(
                        icon: Icons.thunderstorm,
                        title: context.l10n.hazards,
                        subtitle: context.tr('Flood, heat, air, storm and community risk tiles.'),
                        color: AppColors.skyAqua,
                        context: context,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const HazardsV2Screen()),
                        ),
                      )
                    else
                      _buildFeatureCard(
                        icon: Icons.thunderstorm,
                        title: context.tr('Weather & quakes'),
                        subtitle: context.tr('OpenWeather and USGS alerts near you.'),
                        color: AppColors.skyAqua,
                        context: context,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const HazardScreen()),
                        ),
                      ),
                    if (FeatureFlags.instance.safeTimer || AiConsent.instance.safeTimer)
                      _buildFeatureCard(
                        icon: Icons.timer,
                        title: context.l10n.safeTimer,
                        subtitle: context.tr('Local check-in timer. Opens SOS only if you choose.'),
                        color: AppColors.electricSapphire,
                        context: context,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const SafeTimerScreen()),
                        ),
                      ),
                    _buildFeatureCard(
                      icon: Icons.people_alt,
                      title: context.tr('Community Reports'),
                      subtitle: context.tr('Stay updated on safety concerns.'),
                      color: AppColors.success,
                      context: context,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => DangerAlertScreen()),
                      ),
                    ),
                    _buildFeatureCard(
                      icon: Icons.local_hospital,
                      title: context.tr('Emergency Contacts'),
                      subtitle: context.tr('Quickly contact authorities and help centers.'),
                      color: AppColors.neonPink,
                      context: context,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const EmergencyContactsScreen()),
                      ),
                    ),
                    const SizedBox(height: 80),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
  }

  // 📌 Feature Card Widget
  Widget _buildFeatureCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required BuildContext context,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          splashColor: color.withValues(alpha: 0.15),
          highlightColor: color.withValues(alpha: 0.08),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceCard : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.04),
              ),
              boxShadow: [
                BoxShadow(
                  color: isDark ? Colors.black.withValues(alpha: 0.25) : Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, size: 26, color: color),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87,
                          letterSpacing: 0.2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark ? Colors.white60 : Colors.black54,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 16,
                  color: isDark ? Colors.white30 : Colors.black26,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActiveCircleSosBanner extends StatefulWidget {
  const _ActiveCircleSosBanner();

  @override
  State<_ActiveCircleSosBanner> createState() => _ActiveCircleSosBannerState();
}

class _ActiveCircleSosBannerState extends State<_ActiveCircleSosBanner> {
  static const _dismissedPrefsKey = 'dismissed_circle_sos_ids';
  List<Map<String, dynamic>> _active = const [];
  Set<String> _dismissedIds = {};
  StreamSubscription? _wsSub;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _initAndLoad();
    _wsSub = BackendLocator.instance.wsClient.events.listen((event) {
      if (event.eventType == 'sos_alert' ||
          event.eventType == 'sos.created' ||
          event.eventType == 'sos.resolved' ||
          event.eventType == 'sos.acknowledged' ||
          event.eventType == 'circle_added' ||
          event.eventType == 'notification') {
        _load();
      }
    });
    _timer = Timer.periodic(const Duration(seconds: 8), (_) => _load());
  }

  Future<void> _initAndLoad() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _dismissedIds = (prefs.getStringList(_dismissedPrefsKey) ?? const []).toSet();
    } catch (_) {}
    await _load();
  }

  Future<void> _dismiss(String sosId) async {
    setState(() {
      _dismissedIds.add(sosId);
      _active = _active.where((s) => s['id']?.toString() != sosId).toList();
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_dismissedPrefsKey, _dismissedIds.take(100).toList());
    } catch (_) {}
  }

  bool _isHandledByMe(Map<String, dynamic> sos, String myUserId) {
    final id = sos['id']?.toString() ?? '';
    if (_dismissedIds.contains(id)) return true;
    final acks = sos['acknowledgements'];
    if (acks is List) {
      for (final a in acks) {
        if (a is Map && a['user_id']?.toString() == myUserId) {
          return true;
        }
      }
    }
    return false;
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final user = BackendLocator.instance.authRepository.currentUser;
    if (user == null) return;
    try {
      final raw = await BackendLocator.instance.apiClient
          .get<List<dynamic>>('/sos/circle/feed', queryParameters: {'active_only': true});
      if (!mounted) return;
      final unhandled = raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((sos) => !_isHandledByMe(sos, user.id))
          .toList();
      setState(() {
        _active = unhandled;
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_active.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        children: [
          for (final sos in _active)
            Card(
              color: Colors.red.shade900,
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: ListTile(
                leading: const Icon(Icons.sos, color: Colors.white, size: 30),
                title: Text(
                  '🚨 ${sos['sender_name'] ?? 'Circle Member'} triggered SOS!',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  sos['description']?.toString() ?? 'Tap to view live location and help',
                  style: const TextStyle(color: Colors.white70),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Dismiss from Home',
                      icon: const Icon(Icons.close, color: Colors.white70, size: 18),
                      onPressed: () => _dismiss(sos['id'].toString()),
                    ),
                    const Icon(Icons.arrow_forward_ios, color: Colors.white, size: 16),
                  ],
                ),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CircleSosDetailScreen(
                        sosId: sos['id'].toString(),
                        initialData: sos,
                      ),
                    ),
                  ).then((_) => _load());
                },
              ),
            ),
        ],
      ),
    );
  }
}