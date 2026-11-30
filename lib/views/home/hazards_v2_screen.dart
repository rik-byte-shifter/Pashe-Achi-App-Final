import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_colors.dart';
import '../../core/bd_regions.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';
import '../../models/hazard_snapshot.dart';
import '../../services/hazards/hazard_aggregator.dart';
import '../../services/hazards/resilience_score.dart';
import 'safe_route_screen.dart';

class HazardsV2Screen extends StatefulWidget {
  const HazardsV2Screen({super.key});

  @override
  State<HazardsV2Screen> createState() => _HazardsV2ScreenState();
}

class _HazardsV2ScreenState extends State<HazardsV2Screen> {
  HazardSnapshot? _snapshot;
  ResilienceResult? _resilience;
  ResilienceWeights _weights = const ResilienceWeights();
  String? _error;
  bool _loading = true;
  String _regionLabel = 'GPS';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({double? lat, double? lng, String? label}) async {
    setState(() {
      _loading = true;
      _error = null;
      if (label != null) _regionLabel = label;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      _weights = ResilienceWeights.fromMap({
        for (final key in ['flood', 'heat', 'air', 'storm', 'community'])
          key: prefs.getDouble('resilience_$key') ?? (key == 'flood' ? 30 : key == 'heat' ? 20 : key == 'community' ? 20 : 15),
      });
      late final double latitude;
      late final double longitude;
      if (lat != null && lng != null) {
        latitude = lat;
        longitude = lng;
      } else {
        final position = await Geolocator.getCurrentPosition();
        latitude = position.latitude;
        longitude = position.longitude;
        _regionLabel = 'GPS';
      }
      final snapshot = await HazardAggregator().load(latitude, longitude);
      if (!mounted) return;
      setState(() {
        _snapshot = snapshot;
        _resilience = computeResilience(snapshot, _weights);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load hazards. Pull to retry.';
        _loading = false;
      });
    }
  }

  Color _bandColor(String band) {
    switch (band) {
      case 'Severe':
      case 'High':
        return AppColors.neonPink;
      case 'Moderate':
        return Colors.orange;
      case 'Low':
        return AppColors.skyAqua;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    final resilience = _resilience;
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceDark,
        elevation: 0,
        title: Text(
          context.l10n.hazards,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
        ),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded, color: AppColors.skyAqua)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            if (_loading) const LinearProgressIndicator(color: AppColors.skyAqua, minHeight: 3),
            if (_error != null)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.orange.withValues(alpha: 0.4)),
                ),
                child: Text(_error!, style: const TextStyle(color: Colors.orange, fontSize: 13)),
              ),
            
            // Location Chips
            Row(
              children: [
                const Icon(Icons.location_on_outlined, color: AppColors.skyAqua, size: 18),
                const SizedBox(width: 6),
                Text('Location: $_regionLabel', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                children: [
                  ChoiceChip(
                    label: Text(context.tr('GPS'), style: TextStyle(color: _regionLabel == 'GPS' ? Colors.black : Colors.white)),
                    selected: _regionLabel == 'GPS',
                    selectedColor: AppColors.skyAqua,
                    backgroundColor: AppColors.surfaceCard,
                    onSelected: (_) => _load(),
                  ),
                  for (final entry in kBdDivisions.entries)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: ChoiceChip(
                        label: Text(entry.value.$3, style: TextStyle(color: _regionLabel == entry.key ? Colors.black : Colors.white)),
                        selected: _regionLabel == entry.key,
                        selectedColor: AppColors.skyAqua,
                        backgroundColor: AppColors.surfaceCard,
                        onSelected: (_) => _load(lat: entry.value.$1, lng: entry.value.$2, label: entry.key),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            
            if (resilience != null)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [AppColors.surfaceDark, AppColors.surfaceCard],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: _bandColor(resilience.band).withValues(alpha: 0.4)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          context.l10n.resilience,
                          style: const TextStyle(color: Colors.white70, fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: _bandColor(resilience.band).withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _bandColor(resilience.band).withValues(alpha: 0.5)),
                          ),
                          child: Text(
                            resilience.band,
                            style: TextStyle(color: _bandColor(resilience.band), fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      resilience.score == null ? context.l10n.insufficientData : '${resilience.score}/100',
                      style: TextStyle(color: _bandColor(resilience.band), fontSize: 34, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      resilience.why,
                      style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.35),
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: AppColors.skyAqua),
                        onPressed: () async {
                          await showModalBottomSheet<void>(
                            context: context,
                            builder: (context) => _WeightsSheet(weights: _weights, onChanged: (next) async {
                              final prefs = await SharedPreferences.getInstance();
                              for (final entry in next.toMap().entries) {
                                await prefs.setDouble('resilience_${entry.key}', entry.value);
                              }
                              if (!mounted) return;
                              setState(() {
                                _weights = next;
                                if (_snapshot != null) _resilience = computeResilience(_snapshot!, next);
                              });
                            }),
                          );
                        },
                        icon: const Icon(Icons.tune_rounded, size: 16),
                        label: Text(context.tr('Edit weights')),
                      ),
                    ),
                  ],
                ),
              ),
            
            const SizedBox(height: 18),
            if (snapshot != null) ...[
              Text(
                context.tr('Live Hazard Indices'),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final item in snapshot.components.where((c) => ['flood', 'heat', 'air', 'storm', 'community'].contains(c.id)))
                    _Tile(item: item, color: _bandColor(item.band)),
                ],
              ),
              const SizedBox(height: 20),
              _RainTrendCard(snapshot: snapshot),
              const SizedBox(height: 16),
              if ((snapshot.byId('flood')?.score ?? 0) >= 70)
                Container(
                  width: double.infinity,
                  height: 50,
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.neonPink,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SafeRouteScreen(womenMode: false))),
                    icon: const Icon(Icons.warning_amber_rounded, color: Colors.white),
                    label: Text(
                      (snapshot.byId('flood')?.band == 'Severe' || (snapshot.byId('flood')?.score ?? 0) >= 85)
                          ? context.tr('Flood Mode / Bypass Corridor')
                          : context.tr('Flood mode: open route suggestions'),
                      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RainTrendCard extends StatelessWidget {
  const _RainTrendCard({required this.snapshot});
  final HazardSnapshot snapshot;

  static double barHeight(double mm, double maxMm, {double chartH = 78}) {
    if (mm <= 0) return 2;
    final scale = maxMm <= 0 ? 1.0 : maxMm;
    return (mm / scale * (chartH - 6)).clamp(6.0, chartH);
  }

  @override
  Widget build(BuildContext context) {
    final hours = snapshot.hourlyRainMm;
    final labels = snapshot.hourlyRainLabels;
    final total = snapshot.rainNext12hTotal;
    final maxMm = hours.isEmpty ? 0.0 : hours.reduce((a, b) => a > b ? a : b);
    final scaleMax = maxMm < 1.0 && total > 0 ? 1.0 : (maxMm < 0.05 ? 1.0 : maxMm);
    final dry = total < 0.05 && maxMm < 0.05;
    final noData = snapshot.rainSource == 'none' || hours.isEmpty;
    final hh = snapshot.fetchedAt.toLocal().hour.toString().padLeft(2, '0');
    final mm = snapshot.fetchedAt.toLocal().minute.toString().padLeft(2, '0');
    final sourceName = switch (snapshot.rainSource) {
      'open-meteo' => 'Open-Meteo hourly',
      'openweather' => 'OpenWeather (3h spread)',
      _ => 'No rain source',
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.water_drop_rounded, color: AppColors.skyAqua, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.tr('Next 12 h rain (mm)'),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
              Text(
                noData ? '—' : '${total.toStringAsFixed(total >= 10 ? 0 : 1)} mm',
                style: TextStyle(
                  color: dry || noData ? Colors.white54 : AppColors.skyAqua,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (noData)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Text(
                'Rain forecast unavailable. Pull to refresh.',
                style: TextStyle(color: Colors.orangeAccent, fontSize: 13),
              ),
            )
          else if (dry)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 88,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var i = 0; i < hours.length; i++)
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Container(
                                  margin: const EdgeInsets.symmetric(horizontal: 2),
                                  height: 2,
                                  decoration: BoxDecoration(
                                    color: Colors.white24,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  i < labels.length ? labels[i] : '',
                                  style: const TextStyle(color: Colors.white38, fontSize: 9),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'No measurable rain expected in the next 12 hours.',
                    style: TextStyle(color: Colors.white70, fontSize: 12.5),
                  ),
                ],
              ),
            )
          else
            SizedBox(
              height: 102,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < hours.length; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1.5),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (hours[i] >= 0.1)
                              Text(
                                hours[i] >= 1 ? hours[i].round().toString() : hours[i].toStringAsFixed(1),
                                style: const TextStyle(color: Colors.white54, fontSize: 9),
                              ),
                            const SizedBox(height: 2),
                            Container(
                              height: barHeight(hours[i], scaleMax),
                              decoration: BoxDecoration(
                                color: hours[i] <= 0
                                    ? Colors.white24
                                    : AppColors.skyAqua.withValues(alpha: 0.9),
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              i < labels.length ? labels[i] : '',
                              style: const TextStyle(color: Colors.white38, fontSize: 9),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          Text(
            'Fetched $hh:$mm · $sourceName',
            style: const TextStyle(color: Colors.white54, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.item, required this.color});
  final HazardComponent item;
  final Color color;

  IconData _iconFor(String id) {
    switch (id) {
      case 'flood':
        return Icons.water_damage_rounded;
      case 'heat':
        return Icons.thermostat_rounded;
      case 'cold_wave':
        return Icons.ac_unit_rounded;
      case 'air':
        return Icons.air_rounded;
      case 'storm':
        return Icons.thunderstorm_rounded;
      default:
        return Icons.shield_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: (MediaQuery.sizeOf(context).width - 42) / 2,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.5)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),
              const SizedBox(width: 6),
              Icon(_iconFor(item.id), color: color, size: 20),
            ],
          ),
          const SizedBox(height: 8),
          Text(item.score < 0 ? '—' : '${item.score}', style: TextStyle(color: color, fontSize: 26, fontWeight: FontWeight.bold)),
          const SizedBox(height: 2),
          Text(item.band, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12)),
        ],
      ),
    );
  }
}

class _WeightsSheet extends StatefulWidget {
  const _WeightsSheet({required this.weights, required this.onChanged});
  final ResilienceWeights weights;
  final ValueChanged<ResilienceWeights> onChanged;

  @override
  State<_WeightsSheet> createState() => _WeightsSheetState();
}

class _WeightsSheetState extends State<_WeightsSheet> {
  late double flood = widget.weights.flood;
  late double heat = widget.weights.heat;
  late double air = widget.weights.air;
  late double storm = widget.weights.storm;
  late double community = widget.weights.community;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final entry in [('Flood', flood, (v) => flood = v), ('Heat', heat, (v) => heat = v), ('Air', air, (v) => air = v), ('Storm', storm, (v) => storm = v), ('Community', community, (v) => community = v)])
          Row(children: [
            SizedBox(width: 90, child: Text(entry.$1)),
            Expanded(child: Slider(value: entry.$2, min: 0, max: 40, onChanged: (value) => setState(() => (entry.$3 as void Function(double))(value)))),
            Text(entry.$2.round().toString()),
          ]),
        FilledButton(
          onPressed: () {
            widget.onChanged(ResilienceWeights(flood: flood, heat: heat, air: air, storm: storm, community: community));
            Navigator.pop(context);
          },
          child: Text(context.tr('Save weights')),
        ),
      ]),
    );
  }
}
