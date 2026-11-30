import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'quick_exit.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class FakeCall {
  static void scheduleIn(BuildContext context, Duration delay, {String name = 'Ammu'}) {
    Timer(delay, () {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(fullscreenDialog: true, builder: (_) => FakeCallScreen(callerName: name)),
      );
    });
  }
}

class FakeCallSetup extends StatefulWidget {
  const FakeCallSetup({super.key});

  @override
  State<FakeCallSetup> createState() => _FakeCallSetupState();
}

class _FakeCallSetupState extends State<FakeCallSetup> {
  final _name = TextEditingController(text: 'Ammu');
  final _recorder = AudioRecorder();
  bool _recording = false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      final saved = prefs.getString('fake_call_name');
      if (saved != null && mounted) _name.text = saved;
    });
  }

  Future<void> _toggleRecord() async {
    if (_recording) {
      final path = await _recorder.stop();
      if (path != null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('fake_call_clip', path);
      }
      if (mounted) setState(() => _recording = false);
      return;
    }
    if (!await _recorder.hasPermission()) return;
    final directory = await getTemporaryDirectory();
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc),
      path: '${directory.path}/fake_call_clip.m4a',
    );
    setState(() => _recording = true);
  }

  Future<void> _schedule(Duration delay) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('fake_call_name', _name.text.trim().isEmpty ? 'Ammu' : _name.text.trim());
    if (!mounted) return;
    FakeCall.scheduleIn(context, delay, name: _name.text.trim().isEmpty ? 'Ammu' : _name.text.trim());
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('The call will appear while this app is open.'))));
  }

  @override
  void dispose() {
    _name.dispose();
    _recorder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WomenScaffold(
      title: context.tr('Fake call'),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(context.tr('This works while the app is open. It is a way to leave a situation. It is not a real phone call.')),
          TextField(controller: _name, decoration: InputDecoration(labelText: context.tr('Caller name'))),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            for (final item in [(const Duration(seconds: 5), '5 s'), (const Duration(seconds: 30), '30 s'), (const Duration(minutes: 2), '2 min')])
              ActionChip(label: Text(item.$2), onPressed: () => _schedule(item.$1)),
          ]),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _toggleRecord,
            child: Text(_recording ? 'Stop clip' : 'Record a short voice clip (optional)'),
          ),
        ],
      ),
    );
  }
}

class FakeCallScreen extends StatefulWidget {
  const FakeCallScreen({super.key, required this.callerName});
  final String callerName;

  @override
  State<FakeCallScreen> createState() => _FakeCallScreenState();
}

class _FakeCallScreenState extends State<FakeCallScreen> {
  final _player = AudioPlayer();
  Timer? _clock;
  Timer? _buzz;
  bool _answered = false;
  int _sec = 0;

  @override
  void initState() {
    super.initState();
    _player.setReleaseMode(ReleaseMode.loop);
    _player.play(AssetSource('audio/ringtone.wav'));
    _buzz = Timer.periodic(const Duration(seconds: 1), (_) => HapticFeedback.vibrate());
  }

  Future<void> _answer() async {
    await _player.stop();
    _buzz?.cancel();
    setState(() => _answered = true);
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _sec++);
    });
    final prefs = await SharedPreferences.getInstance();
    final clip = prefs.getString('fake_call_clip');
    if (clip != null && File(clip).existsSync()) {
      await _player.setReleaseMode(ReleaseMode.release);
      await _player.play(DeviceFileSource(clip));
    }
  }

  @override
  void dispose() {
    _player.dispose();
    _clock?.cancel();
    _buzz?.cancel();
    super.dispose();
  }

  String get _time => '${(_sec ~/ 60).toString().padLeft(2, '0')}:${(_sec % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF101820),
      body: SafeArea(
        child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Column(children: [
            const SizedBox(height: 80),
            const CircleAvatar(radius: 48, child: Icon(Icons.person, size: 56)),
            const SizedBox(height: 16),
            Text(widget.callerName, style: const TextStyle(color: Colors.white, fontSize: 32)),
            Text(_answered ? _time : 'Incoming call…', style: const TextStyle(color: Colors.white70)),
          ]),
          Padding(
            padding: const EdgeInsets.only(bottom: 56),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              FloatingActionButton(
                heroTag: 'end',
                backgroundColor: Colors.red,
                onPressed: () => Navigator.of(context).pop(),
                child: const Icon(Icons.call_end),
              ),
              if (!_answered)
                FloatingActionButton(
                  heroTag: 'ans',
                  backgroundColor: Colors.green,
                  onPressed: _answer,
                  child: const Icon(Icons.call),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}
