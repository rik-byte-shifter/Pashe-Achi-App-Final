import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../services/ai/assistant_context.dart';
import '../home/assistant_screen.dart';
import '../home/safe_route_screen.dart';
import '../home/sos_screen.dart';
import 'calculator_disguise.dart';
import 'checkin_screen.dart';
import 'circle_screen.dart';
import 'evidence_vault_screen.dart';
import 'fake_call.dart';
import 'live_share_screen.dart';
import 'quick_exit.dart';
import 'ride_checkin_screen.dart';
import 'scream_screen.dart';
import 'siren_screen.dart';
import 'support_screen.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class WomenSafetyHub extends StatelessWidget {
  const WomenSafetyHub({super.key});

  @override
  Widget build(BuildContext context) {
    final items = <(IconData, String, String, Color, Widget)>[
      (Icons.warning_rounded, 'Discreet SOS', 'Opens the SOS alert screen with fast confirmation.', AppColors.neonPink, const SosScreen()),
      (
        Icons.support_agent_rounded,
        'Ask help',
        'Safety chatbot with 999 and 109 emergency guidance',
        AppColors.skyAqua,
        const AssistantScreen(
          launch: AssistantLaunchContext(
            source: 'women',
            requestDailyBrief: true,
            seedMessage: 'I need calm safety guidance. What are my options?',
          ),
        ),
      ),
      (Icons.phone_callback_rounded, 'Fake Call', 'Simulate an incoming call to leave safely', Colors.deepPurpleAccent, const FakeCallSetup()),
      (Icons.share_location_rounded, 'Share Trip', 'Broadcast live location to trusted contacts', AppColors.electricSapphire, const LiveShareScreen()),
      (Icons.timer_outlined, 'Check-in Timer', 'Automatic safety timer with delayed alert', Colors.orange, const CheckInScreen()),
      (Icons.alt_route_rounded, 'Safer Route', 'Routes with harassment reporting & street lights', AppColors.raspberryPlum, const SafeRouteScreen(womenMode: true)),
      (Icons.lock_outline_rounded, 'Evidence Vault', 'Private, encrypted, tamper-evident vault', Colors.teal, const EvidenceVaultScreen()),
      (Icons.favorite_rounded, 'I Need Support', 'Calm step-by-step guidance & helpline', AppColors.neonPink, const SupportScreen()),
      (Icons.groups_rounded, 'Trusted Circle', 'Invite contacts with private QR code', AppColors.skyAqua, const CircleScreen()),
      (Icons.campaign_rounded, 'Siren Alert', 'Loud alarm siren to deter threats', Colors.redAccent, const SirenScreen()),
      (Icons.local_taxi_rounded, 'Ride Check-in', 'Monitor CNG, rickshaw or ride-share', Colors.amber, const RideCheckInScreen()),
      (Icons.calculate_outlined, 'Calculator Lock', 'Disguised vault with duress code SOS', Colors.blueGrey, const PinSetupScreen()),
      (Icons.hearing_rounded, 'Scream Detect', 'Automatic audio scream monitoring', AppColors.neonPink, const ScreamScreen()),
    ];

    return WomenScaffold(
      title: context.tr('Women Safety'),
      body: Column(
        children: [
          Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [AppColors.neonPink.withValues(alpha: 0.15), AppColors.surfaceCard],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.neonPink.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.shield_rounded, color: AppColors.neonPink, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    context.tr(
                      'Discreet safety suite: alert trusted people, trigger loud or silent alarms, and access emergency helplines 109 / 999 instantly.',
                    ),
                    style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.35),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(16),
              physics: const BouncingScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.98,
              ),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final (icon, title, subtitle, color, page) = items[index];
                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
                    borderRadius: BorderRadius.circular(18),
                    splashColor: color.withValues(alpha: 0.2),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceCard,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2),
                            blurRadius: 8,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.16),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(icon, size: 26, color: color),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            context.tr(title),
                            style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 14),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            context.tr(subtitle),
                            style: const TextStyle(fontSize: 11, color: Colors.white60, height: 1.25),
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
