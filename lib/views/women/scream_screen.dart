import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../services/ai/ai_consent.dart';
import '../../services/stealth_sos_service.dart';
import 'quick_exit.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class ScreamScreen extends StatefulWidget {
  const ScreamScreen({super.key});

  @override
  State<ScreamScreen> createState() => _ScreamScreenState();
}

class _ScreamScreenState extends State<ScreamScreen> {
  StreamSubscription<({double level, double confidence})>? _levelSub;
  bool _on = false;
  String? _note;
  double _level = 0;
  double _confidence = 0;

  @override
  void initState() {
    super.initState();
    _on = StealthSosService.instance.isScreamActive || AiConsent.instance.voiceTrigger;
    if (_on) {
      _note = _statusNote(StealthSosService.instance.screamBackend);
    }
    _levelSub = StealthSosService.instance.screamLevels.listen((sample) {
      if (!mounted) return;
      setState(() {
        _level = sample.level;
        _confidence = sample.confidence;
      });
    });
  }

  String _statusNote(String backend) {
    return backend == 'tflite'
        ? 'Listening across the whole app with YAMNet + loudness fallback. Scream or shout near the phone — an "Are you OK?" confirm dialog appears anywhere in the app before SOS.'
        : 'Listening across the whole app with on-device loudness detection. Scream or shout near the phone — an "Are you OK?" confirm dialog appears anywhere in the app before SOS.';
  }

  Future<void> _toggle(bool value) async {
    if (kIsWeb && value) {
      setState(() {
        _on = false;
        _note = 'Always-on microphone scream detection is only available on mobile devices.';
      });
      return;
    }
    final started = await StealthSosService.instance.setScreamEnabled(value);
    if (!mounted) return;
    if (!value) {
      setState(() {
        _on = false;
        _level = 0;
        _confidence = 0;
        _note = null;
      });
      return;
    }
    if (!started) {
      setState(() {
        _on = false;
        _note = 'Microphone permission is required. Detection stays off until you allow it.';
      });
      return;
    }
    setState(() {
      _on = true;
      _note = _statusNote(StealthSosService.instance.screamBackend);
    });
  }

  @override
  void dispose() {
    _levelSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WomenScaffold(
      title: context.tr('Scream detection'),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(context.tr(
          'This is experimental and off until you turn it on. Audio is not stored or uploaded. Crowds, children, and television can trigger it, so it always asks before SOS. It only listens while this app process is open.',
        )),
        SwitchListTile(
          value: _on,
          onChanged: _toggle,
          title: Text(context.tr('Always-on scream detection')),
          subtitle: Text(
            context.tr('Keeps listening across all screens while the app is open.'),
          ),
        ),
        if (_on) ...[
          const SizedBox(height: 8),
          Text(
            'Mic level',
            style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: _level.clamp(0.0, 1.0),
              minHeight: 14,
              backgroundColor: Colors.white12,
              color: _confidence >= 0.52 ? Colors.redAccent : Colors.lightGreenAccent,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Confidence ${(_confidence * 100).round()}% · bar should jump when you shout',
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ],
        if (_note != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(_note!, style: const TextStyle(fontWeight: FontWeight.w500)),
          ),
        ],
        const SizedBox(height: 12),
        const Text(
          'Tip: hold the phone near your mouth and shout for 1–2 seconds. '
          'When the green bar spikes and confidence rises, the confirm dialog should open. '
          'Use Siren, Fake call, or SOS for a manual path.',
        ),
      ]),
    );
  }
}
