import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/app_colors.dart';
import '../../services/hazard_service.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class HazardScreen extends StatefulWidget {
  const HazardScreen({super.key});

  @override
  State<HazardScreen> createState() => _HazardScreenState();
}

class _HazardScreenState extends State<HazardScreen> {
  late final Future<List<Hazard>> _future = _load();

  Future<List<Hazard>> _load() async {
    final position = await Geolocator.getCurrentPosition();
    return HazardService().check(position.latitude, position.longitude);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(backgroundColor: AppColors.surfaceDark, title: Text(context.tr('Weather and quakes'))),
      body: FutureBuilder<List<Hazard>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text(context.tr('Could not load public hazard feeds.'), style: TextStyle(color: Colors.white70)));
          }
          final hazards = snapshot.data ?? const <Hazard>[];
          if (hazards.isEmpty) {
            return Center(child: Text(context.tr('No thunderstorm, strong wind, or nearby quake in the public feeds right now.'), style: TextStyle(color: Colors.white70)));
          }
          return ListView(
            children: [
              for (final hazard in hazards)
                ListTile(
                  title: Text(hazard.title, style: const TextStyle(color: Colors.white)),
                  subtitle: Text(hazard.detail, style: const TextStyle(color: Colors.white70)),
                ),
            ],
          );
        },
      ),
    );
  }
}
