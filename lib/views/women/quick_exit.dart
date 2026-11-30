import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../../services/weather/openweather_service.dart';
import '../../services/women/privacy_channel.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class QuickExit {
  static Future<void> trigger(BuildContext context, {bool closeApp = false}) async {
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const DecoyWeatherScreen()),
      (_) => false,
    );
    if (closeApp) await SystemNavigator.pop();
  }
}

class DecoyWeatherScreen extends StatefulWidget {
  const DecoyWeatherScreen({super.key});

  @override
  State<DecoyWeatherScreen> createState() => _DecoyWeatherScreenState();
}

class _DecoyWeatherScreenState extends State<DecoyWeatherScreen> {
  String _temp = '--';
  String _label = 'Looking up the sky';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final position = await Geolocator.getCurrentPosition().timeout(const Duration(seconds: 8));
      final current = await OpenWeatherService().current(position.latitude, position.longitude);
      if (!mounted) return;
      setState(() {
        _temp = '${current.tempC.round()}°C';
        _label = current.description;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _temp = '31°C';
          _label = 'Partly cloudy';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1E3A5F),
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.wb_cloudy, color: Colors.white, size: 72),
          const SizedBox(height: 12),
          Text(_temp, style: const TextStyle(color: Colors.white, fontSize: 56)),
          Text(_label, style: const TextStyle(color: Colors.white70, fontSize: 18)),
        ]),
      ),
    );
  }
}

class WomenScaffold extends StatefulWidget {
  const WomenScaffold({super.key, required this.title, required this.body, this.actions = const []});

  final String title;
  final Widget body;
  final List<Widget> actions;

  @override
  State<WomenScaffold> createState() => _WomenScaffoldState();
}

class _WomenScaffoldState extends State<WomenScaffold> {
  @override
  void initState() {
    super.initState();
    setSecureScreen(true);
  }

  @override
  void dispose() {
    setSecureScreen(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          ...widget.actions,
          IconButton(
            tooltip: context.tr('Quick exit'),
            icon: const Icon(Icons.close),
            onPressed: () => QuickExit.trigger(context),
          ),
        ],
      ),
      body: widget.body,
    );
  }
}
