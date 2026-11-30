import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/geo/haversine.dart';
import '../../services/routing/safe_places_service.dart';
import '../home/safe_route_screen.dart';
import 'quick_exit.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class OccFinderScreen extends StatefulWidget {
  const OccFinderScreen({super.key});

  @override
  State<OccFinderScreen> createState() => _OccFinderScreenState();
}

class _OccFinderScreenState extends State<OccFinderScreen> {
  late final Future<List<(Map<String, dynamic>, double)>> _future = _load();

  Future<List<(Map<String, dynamic>, double)>> _load() async {
    final position = await Geolocator.getCurrentPosition();
    final raw = jsonDecode(await rootBundle.loadString('assets/kb/occ.json'));
    final list = (raw as List).whereType<Map>().map((item) => item.cast<String, dynamic>()).toList();
    final ranked = [
      for (final item in list.where((item) => (item['lat'] as num?) != 0 && item['lat'] != null))
        (item, haversineKm(position.latitude, position.longitude, (item['lat'] as num).toDouble(), (item['lng'] as num).toDouble())),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    return ranked.take(5).toList();
  }

  @override
  Widget build(BuildContext context) {
    return WomenScaffold(
      title: context.tr('One-Stop Crisis Centres'),
      actions: [
        TextButton(onPressed: () => launchUrl(Uri.parse('tel:109')), child: const Text('109')),
      ],
      body: FutureBuilder<List<(Map<String, dynamic>, double)>>(
        future: _future,
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final rows = snapshot.data!;
          return ListView(children: [
            ListTile(title: Text(context.tr('Call 109 to confirm the nearest centre before you travel. The bundled list can be out of date.'))),
            if (rows.isEmpty)
              ListTile(
                title: Text(context.tr('No centre is in the list yet. Call 109 and ask which hospital has a crisis centre.')),
                trailing: const Icon(Icons.local_hospital),
                onTap: () async {
                  final position = await Geolocator.getCurrentPosition();
                  final places = await SafePlacesService().nearest(position.latitude, position.longitude, 'hospital');
                  if (!context.mounted || places.isEmpty) return;
                  final place = places.first;
                  Navigator.push(context, MaterialPageRoute(builder: (_) => SafeRouteScreen(destination: LatLng(place.lat, place.lng), destName: place.name)));
                },
              ),
            for (final (item, km) in rows)
              ListTile(
                title: Text(item['name'] as String? ?? 'OCC'),
                subtitle: Text('${km.toStringAsFixed(1)} km · verified ${item['lastVerified'] ?? 'unknown'}'),
                trailing: const Icon(Icons.directions),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => SafeRouteScreen(
                    destination: LatLng((item['lat'] as num).toDouble(), (item['lng'] as num).toDouble()),
                    destName: item['name'] as String?,
                  )),
                ),
              ),
          ]);
        },
      ),
    );
  }
}
