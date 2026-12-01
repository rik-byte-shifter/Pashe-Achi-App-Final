import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/di/backend_locator.dart';

import '../../core/logger.dart';
import '../../core/sos_countdown.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';
import '../../services/sos_service.dart';
import '../../services/women/circle_service.dart';
import '../../services/women/siren_service.dart';
import '../../widgets/sos_countdown_button.dart';
import '../women/circle_screen.dart';
import 'notify_contacts_screen.dart';

class SosScreen extends StatefulWidget {
  const SosScreen({super.key});

  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> {
  final _audioPlayer = AudioPlayer();
  final _sosCountdown = SosCountdown();
  final _siren = SirenService();
  Timer? _countdownTimer;
  bool _isLoading = false;
  bool _silentSosMode = false;
  String _status = 'idle';
  String? _statusDetail;
  String? _shareToken;
  int _circleMemberCount = 0;
  StreamSubscription? _wsAckSub;
  final List<String> _liveAcks = [];

  @override
  void initState() {
    super.initState();
    _loadUserPreferences();
    _loadCircleSummary();
    _listenAcknowledgements();
    SosService.instance.flushQueue();
  }

  Future<void> _loadCircleSummary() async {
    try {
      final overview = await CircleService().getOverview();
      if (!mounted) return;
      setState(() => _circleMemberCount = overview.myMembers.length);
    } catch (_) {}
  }

  void _listenAcknowledgements() {
    _wsAckSub = BackendLocator.instance.wsClient.events.listen((event) {
      if (event.eventType == 'sos.acknowledged' && mounted) {
        final data = (event.data['data'] as Map?) ?? event.data;
        final name = data['display_name']?.toString() ?? 'Circle member';
        final note = data['note']?.toString() ?? 'Acknowledged';
        setState(() {
          _liveAcks.add('$name: $note');
        });
      }
    });
  }

  Future<void> _loadUserPreferences() async {
    final user = BackendLocator.instance.authRepository.currentUser;
    if (user == null) return;
    try {
      final data = await BackendLocator.instance.apiClient.get<Map<String, dynamic>>('/users/me');
      final prefs = (data['preferences'] as Map<String, dynamic>?) ?? {};
      if (!mounted) return;
      setState(() => _silentSosMode = prefs['silentSosMode'] == true);
    } catch (error, stack) {
      appLog('SOS prefs load failed', error, stack);
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _wsAckSub?.cancel();
    _audioPlayer.dispose();
    _siren.dispose();
    super.dispose();
  }

  void _startSosCountdown() {
    if (_isLoading || _sosCountdown.isRunning) return;
    setState(() {
      _sosCountdown.start();
      _status = 'countdown';
      _statusDetail = null;
    });
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final shouldSend = _sosCountdown.tick();
      setState(() {});
      if (shouldSend) {
        timer.cancel();
        await _sendSosAlert();
      }
    });
  }

  void _cancelSosCountdown() {
    _countdownTimer?.cancel();
    setState(() {
      _sosCountdown.cancel();
      _status = 'idle';
    });
  }

  Future<void> _playSound() async {
    if (_silentSosMode) return;
    try {
      await _audioPlayer.stop();
      await _audioPlayer.play(AssetSource('audio/sos_alert.mp3'), volume: 1);
      HapticFeedback.heavyImpact();
      await Future.delayed(const Duration(seconds: 1));
      await _audioPlayer.stop();
    } catch (error, stack) {
      appLog('SOS sound failed', error, stack);
    }
  }

  Future<void> _sendSosAlert() async {
    setState(() {
      _isLoading = true;
      _status = 'sending';
      _statusDetail = null;
    });
    await _playSound();
    final result = await SosService.instance.send();
    if (!mounted) return;
    if (result is SosCreated) {
      setState(() {
        _status = 'saved';
        _shareToken = result.shareToken;
        _statusDetail = result.lastKnown
            ? 'Saved with last-known location (approximate).'
            : context.l10n.sosSaved;
        _isLoading = false;
      });
      await showNotifyContactsSheet(
        context,
        latitude: result.latitude,
        longitude: result.longitude,
        shareToken: result.shareToken,
      );
      return;
    }
    if (result is SosQueuedOffline) {
      setState(() {
        _status = 'queued';
        _statusDetail = context.l10n.sosQueued;
        _isLoading = false;
      });
      await showNotifyContactsSheet(
        context,
        latitude: result.latitude,
        longitude: result.longitude,
      );
      return;
    }
    if (result is SosFailed) {
      setState(() {
        _status = 'failed';
        _statusDetail = result.reason;
        _isLoading = false;
      });
    }
  }

  Future<void> _markSafe() async {
    await SosService.instance.markSafe();
    if (!mounted) return;
    setState(() {
      _status = 'idle';
      _shareToken = null;
      _statusDetail = 'Share ended.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Emergency SOS')), backgroundColor: Colors.red, foregroundColor: Colors.white),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Icon(Icons.warning_amber_rounded, size: 72, color: Colors.red),
            const SizedBox(height: 12),
            Text(context.tr('Emergency SOS'), textAlign: TextAlign.center, style: theme.textTheme.headlineSmall?.copyWith(color: Colors.red, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(
              context.tr(
                'This saves an SOS in the app, notifies your safety circle when possible, and creates a share link for contacts. It does not message random nearby strangers or contact police. Call 999 for that.',
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            InkWell(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CircleScreen()),
                ).then((_) => _loadCircleSummary());
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.red.withValues(alpha: 0.35)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.shield, color: Colors.redAccent, size: 18),
                    const SizedBox(width: 8),
                    Text(
                      _circleMemberCount > 0
                          ? 'Notifies $_circleMemberCount Close Circle member${_circleMemberCount == 1 ? '' : 's'}'
                          : 'No Close Circle members yet · Tap to add',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
            if (_liveAcks.isNotEmpty) ...[
              const SizedBox(height: 10),
              Card(
                color: Colors.green.shade900.withValues(alpha: 0.3),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '✅ Circle Responses',
                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.greenAccent),
                      ),
                      const SizedBox(height: 4),
                      for (final ack in _liveAcks)
                        Text(ack, style: const TextStyle(color: Colors.white)),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.red, minimumSize: const Size.fromHeight(52)),
              onPressed: () => launchUrl(Uri.parse('tel:999')),
              icon: const Icon(Icons.call),
              label: Text(context.l10n.call999),
            ),
            const SizedBox(height: 16),
            if (_sosCountdown.remaining > 0)
              Card(
                color: Colors.orange.shade50,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(children: [
                    Text('Sending in ${_sosCountdown.remaining}…', style: const TextStyle(fontWeight: FontWeight.bold)),
                    TextButton(onPressed: _cancelSosCountdown, child: Text(context.tr('Cancel'))),
                  ]),
                ),
              ),
            if (_statusDetail != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(_statusDetail!, textAlign: TextAlign.center, style: TextStyle(color: _status == 'failed' ? Colors.red : Colors.black87)),
              ),
            if (_shareToken != null)
              SelectableText('Share link: ${SosService.shareUrl(_shareToken!)}', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Center(
              child: SosCountdownButton(
                countdown: _sosCountdown.remaining,
                isLoading: _isLoading,
                onStart: _startSosCountdown,
                onCancel: _cancelSosCountdown,
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () async {
                if (_siren.on) {
                  await _siren.stop();
                } else {
                  await _siren.start();
                }
                if (mounted) setState(() {});
              },
              child: Text(_siren.on ? 'Stop siren' : 'Siren and light'),
            ),
            if (_shareToken != null)
              FilledButton.tonal(onPressed: _markSafe, child: Text(context.l10n.imSafe)),
            Text(
              'Status: ${_status.toUpperCase()}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }
}
