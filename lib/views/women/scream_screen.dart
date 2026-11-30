import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../services/sos_service.dart';
import '../../services/women/scream_detector.dart';
import '../home/notify_contacts_screen.dart';
import '../home/sos_screen.dart';
import 'quick_exit.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class ScreamScreen extends StatefulWidget {
  const ScreamScreen({super.key});

  @override
  State<ScreamScreen> createState() => _ScreamScreenState();
}

class _ScreamScreenState extends State<ScreamScreen> {
  ScreamDetector? _detector;
  bool _on = false;
  bool _dialogOpen = false;
  String? _note;
  double _level = 0;
  double _confidence = 0;

  Future<void> _toggle(bool value) async {
    if (!value) {
      await _detector?.stop();
      setState(() {
        _on = false;
        _detector = null;
        _level = 0;
        _confidence = 0;
      });
      return;
    }
    final detector = ScreamDetector(
      onDetected: _confirm,
      onLevel: (level, confidence) {
        if (!mounted || _dialogOpen) return;
        setState(() {
          _level = level;
          _confidence = confidence;
        });
      },
    );
    final started = await detector.start();
    if (!started) {
      setState(() => _note = 'Microphone permission is required. Detection stays off until you allow it.');
      return;
    }
    setState(() {
      _detector = detector;
      _on = true;
      _note = detector.backend == 'tflite'
          ? 'Listening with YAMNet + loudness fallback. Scream or shout near the phone — a confirm dialog appears before SOS.'
          : 'Listening with on-device loudness detection. Scream or shout near the phone — a confirm dialog appears before SOS.';
    });
  }

  void _confirm() {
    if (!mounted || _dialogOpen) return;
    _dialogOpen = true;
    var seconds = 300;
    Timer? timer;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(builder: (context, setLocal) {
          timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
            seconds -= 1;
            if (seconds <= 0) {
              timer?.cancel();
              Navigator.pop(dialogContext);
              _dialogOpen = false;
              _sendAutoSos();
              return;
            }
            if (context.mounted) {
              setLocal(() {});
            }
          });
          final mins = (seconds ~/ 60).toString().padLeft(2, '0');
          final secs = (seconds % 60).toString().padLeft(2, '0');
          return AlertDialog(
            title: Text(context.tr('Are you OK?')),
            content: Text(
              'Loud emergency voice/scream detected.\nSending SOS to your emergency contacts in $mins:$secs unless you tap "I am OK".',
            ),
            actions: [
              TextButton(
                onPressed: () {
                  timer?.cancel();
                  Navigator.pop(dialogContext);
                  _dialogOpen = false;
                  _detector?.resetTrigger();
                },
                child: Text(context.tr('I am OK')),
              ),
              FilledButton(
                onPressed: () {
                  timer?.cancel();
                  Navigator.pop(dialogContext);
                  _dialogOpen = false;
                  _sendAutoSos();
                },
                child: Text(context.tr('Send SOS now')),
              ),
            ],
          );
        });
      },
    ).whenComplete(() => _dialogOpen = false);
  }

  Future<void> _sendAutoSos() async {
    final result = await SosService.instance.send(isStealth: true);
    if (!mounted) return;
    if (result is SosCreated || result is SosQueuedOffline) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result is SosQueuedOffline
                ? context.tr('SOS queued offline. Will send automatically when online.')
                : context.tr('SOS alert sent to your emergency contacts.'),
          ),
        ),
      );
      return;
    }
    await _send();
  }

  Future<void> _send() async {
    if (!mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const SosScreen()));
    try {
      final position = await Geolocator.getCurrentPosition();
      if (!mounted) return;
      await showNotifyContactsSheet(context, latitude: position.latitude, longitude: position.longitude);
    } catch (_) {}
  }

  @override
  void dispose() {
    _detector?.stop();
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
          title: Text(context.tr('Listen while this screen is open')),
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
