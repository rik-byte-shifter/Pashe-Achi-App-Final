import '../../../core/logger.dart';
import 'acoustic_event_classifier.dart';
import 'bangla_safety_classifier.dart';
import 'disaster_vision_classifier.dart';
import 'flood_lstm_predictor.dart';
import 'har_crash_classifier.dart';

export 'acoustic_event_classifier.dart';
export 'bangla_safety_classifier.dart';
export 'disaster_vision_classifier.dart';
export 'flood_lstm_predictor.dart';
export 'har_crash_classifier.dart';
export 'tflite_isolate_runner.dart';

/// Lazy facade for all on-device TFLite classifiers.
class OnDeviceMl {
  OnDeviceMl._();
  static final OnDeviceMl instance = OnDeviceMl._();

  bool _started = false;

  AcousticEventClassifier get acoustic => AcousticEventClassifier.instance;
  DisasterVisionClassifier get vision => DisasterVisionClassifier.instance;
  FloodLstmPredictor get flood => FloodLstmPredictor.instance;
  BanglaSafetyClassifier get bangla => BanglaSafetyClassifier.instance;
  HarCrashClassifier get har => HarCrashClassifier.instance;

  /// Non-blocking warm-up — failures leave heuristic fallbacks active.
  Future<void> init() async {
    if (_started) return;
    _started = true;
    try {
      await Future.wait([
        acoustic.init(),
        vision.init(),
        flood.init(),
        bangla.init(),
        har.init(),
      ]);
      appLog(
        'OnDeviceMl ready '
        'acoustic=${acoustic.isReady} vision=${vision.isReady} '
        'flood=${flood.isReady} bangla=${bangla.isReady} har=${har.isReady}',
      );
    } catch (error, stack) {
      appLog('OnDeviceMl init partial failure', error, stack);
    }
  }
}
