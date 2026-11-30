import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:pashe_achi_app_project/l10n/l10n.dart';

class GestureRecorderScreen extends StatefulWidget {
  const GestureRecorderScreen({super.key});

  @override
  State<GestureRecorderScreen> createState() => _GestureRecorderScreenState();
}

class _GestureRecorderScreenState extends State<GestureRecorderScreen> {
  final _label = TextEditingController(text: 'other');
  final _person = TextEditingController(text: 'p1');
  final List<List<double>> _rows = [];
  List<double> _acc = [0, 0, 0];
  List<double> _gyro = [0, 0, 0];
  StreamSubscription<AccelerometerEvent>? _accSub;
  StreamSubscription<GyroscopeEvent>? _gyroSub;
  Timer? _tick;
  bool _recording = false;

  @override
  void dispose() {
    _accSub?.cancel();
    _gyroSub?.cancel();
    _tick?.cancel();
    _label.dispose();
    _person.dispose();
    super.dispose();
  }

  void _start() {
    _rows.clear();
    _accSub = accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval)
        .listen((event) => _acc = [event.x, event.y, event.z]);
    _gyroSub = gyroscopeEventStream(samplingPeriod: SensorInterval.gameInterval)
        .listen((event) => _gyro = [event.x, event.y, event.z]);
    _tick = Timer.periodic(const Duration(milliseconds: 20), (_) {
      _rows.add([..._acc, ..._gyro]);
      if (mounted) setState(() {});
    });
    setState(() => _recording = true);
  }

  Future<void> _stop() async {
    await _accSub?.cancel();
    await _gyroSub?.cancel();
    _tick?.cancel();
    setState(() => _recording = false);
    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/${_label.text}__${_person.text}__${DateTime.now().millisecondsSinceEpoch}.csv',
    );
    await file.writeAsString(_rows.map((row) => row.map((value) => value.toStringAsFixed(4)).join(',')).join('\n'));
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Gesture recorder (debug)'))),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(controller: _label, decoration: InputDecoration(labelText: context.tr('label: other | run | fall'))),
            TextField(controller: _person, decoration: InputDecoration(labelText: context.tr('person id'))),
            const SizedBox(height: 16),
            FilledButton(onPressed: _recording ? _stop : _start, child: Text(_recording ? 'Stop & share' : 'Record')),
            Text('${_rows.length} samples'),
            const SizedBox(height: 12),
            Text(context.tr('Record falls only onto a mattress. Do not store audio.')),
          ],
        ),
      ),
    );
  }
}
