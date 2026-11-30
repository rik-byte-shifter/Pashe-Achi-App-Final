import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:torch_light/torch_light.dart';

/// Starts only when the user taps. A loud alarm can deter or escalate.
class SirenService {
  final _player = AudioPlayer();
  Timer? _strobe;
  bool on = false;

  Future<void> start() async {
    on = true;
    await _player.setReleaseMode(ReleaseMode.loop);
    await _player.setVolume(1);
    await _player.play(AssetSource('audio/siren.wav'));
    var lit = false;
    _strobe = Timer.periodic(const Duration(milliseconds: 300), (_) async {
      try {
        if (lit) {
          await TorchLight.disableTorch();
        } else {
          await TorchLight.enableTorch();
        }
        lit = !lit;
      } catch (_) {}
    });
  }

  Future<void> stop() async {
    on = false;
    _strobe?.cancel();
    await _player.stop();
    try {
      await TorchLight.disableTorch();
    } catch (_) {}
  }

  Future<void> dispose() async {
    await stop();
    await _player.dispose();
  }
}
